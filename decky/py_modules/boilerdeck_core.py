"""Boilerdeck installer logic, kept free of Decky imports so it can be tested
on any machine. main.py wraps these functions for the Decky frontend."""

from __future__ import annotations

import glob
import json
import os
import re
import shutil
import ssl
import tempfile
import urllib.request
import zipfile
from dataclasses import dataclass, field

ADDON_NAME = "Boilerdeck"
# Boilerdeck was called DeckHand until v0.4.18 (folder Interface/AddOns/
# DeckHand). Renamed because another WoW Forever add-on uses "Deckhand".
LEGACY_NAME = "DeckHand"
LEGACY_AUTHOR = "sajense"
ASSET_NAME = "Boilerdeck-addon.zip"
PLUGIN_ASSET_NAME = "boilerdeck-decky.zip"
DEFAULT_REPO = "sajense/boilerdeck-wow"

# Game-type folders inside a WoW install that Boilerdeck supports.
FLAVOR_DIRS = ("_retail_", "_forever_")

USER_AGENT = "Boilerdeck-Decky"


# --------------------------------------------------------------------------
# Settings
# --------------------------------------------------------------------------

CHANNELS = ("stable", "preview")


@dataclass
class Settings:
    repo: str = DEFAULT_REPO
    auto_update: bool = True
    channel: str = "stable"          # "stable", or "preview" for betas too
    custom_paths: list = field(default_factory=list)
    disabled_targets: list = field(default_factory=list)

    @classmethod
    def load(cls, path: str) -> "Settings":
        try:
            with open(path, "r", encoding="utf-8") as f:
                data = json.load(f)
        except (OSError, ValueError):
            return cls()
        s = cls()
        for key in ("repo", "auto_update", "channel", "custom_paths", "disabled_targets"):
            if key in data:
                setattr(s, key, data[key])
        if s.channel not in CHANNELS:
            s.channel = "stable"
        return s

    def save(self, path: str) -> None:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(self.__dict__, f, indent=2)
        os.replace(tmp, path)


# --------------------------------------------------------------------------
# Finding WoW installs
# --------------------------------------------------------------------------

def _prefix_globs(home: str) -> list:
    """Places a Wine/Proton drive_c commonly lives on a Steam Deck."""
    return [
        # Battle.net added to Steam as a non-Steam game (Proton)
        f"{home}/.local/share/Steam/steamapps/compatdata/*/pfx/drive_c",
        f"{home}/.steam/steam/steamapps/compatdata/*/pfx/drive_c",
        "/run/media/*/steamapps/compatdata/*/pfx/drive_c",
        "/run/media/*/*/steamapps/compatdata/*/pfx/drive_c",
        # Lutris
        f"{home}/Games/*/drive_c",
        # Heroic
        f"{home}/Games/Heroic/Prefixes/*/*/drive_c",
        # Bottles (Flatpak)
        f"{home}/.var/app/com.usebottles.bottles/data/bottles/bottles/*/drive_c",
        # Faugus Launcher
        f"{home}/Faugus/*/drive_c",
        # Plain Wine
        f"{home}/.wine/drive_c",
    ]


def _search_bases(home: str) -> list:
    """Folders people put games in by hand (e.g. from Desktop Mode)."""
    bases = [os.path.join(home, d) for d in
             ("Documents", "Downloads", "Desktop", "Games", "Applications")]
    bases += glob.glob("/run/media/*") + glob.glob("/run/media/*/*")
    bases = [b for b in bases if os.path.isdir(b)]
    # /run/media/<user> and /run/media/<user>/<card> overlap: walk each
    # folder once, from its outermost base.
    return [b for b in bases
            if not any(b != o and b.startswith(o.rstrip(os.sep) + os.sep) for o in bases)]


def _walk_for_wow(base: str, max_depth: int = 4) -> list:
    """Find 'World of Warcraft' folders under base, a few levels deep,
    skipping hidden folders and Proton prefixes (already covered)."""
    found = []
    base_depth = base.rstrip(os.sep).count(os.sep)
    for dirpath, dirnames, _ in os.walk(base):
        depth = dirpath.count(os.sep) - base_depth
        if os.path.basename(dirpath).lower() == "world of warcraft":
            found.append(dirpath)
            dirnames[:] = []
            continue
        if depth >= max_depth:
            dirnames[:] = []
            continue
        dirnames[:] = [d for d in dirnames
                       if not d.startswith(".") and d not in ("compatdata", "shadercache")]
    return found


def find_wow_roots(home: str) -> list:
    candidates = []
    for pattern in _prefix_globs(home):
        for drive_c in glob.glob(pattern):
            candidates += glob.glob(os.path.join(drive_c, "*", "World of Warcraft"))
            candidates.append(os.path.join(drive_c, "World of Warcraft"))
    for base in _search_bases(home):
        candidates += _walk_for_wow(base)

    roots, seen = [], set()
    for root in candidates:
        if not os.path.isdir(root) or not flavor_dirs(root):
            continue
        real = os.path.realpath(root)
        if real not in seen:
            seen.add(real)
            roots.append(root)
    return roots


def flavor_dirs(wow_root: str) -> list:
    return [
        os.path.join(wow_root, name)
        for name in FLAVOR_DIRS
        if os.path.isdir(os.path.join(wow_root, name))
    ]


def resolve_addons_dir(path: str) -> list:
    """Accept a WoW root, a flavor folder, or an AddOns folder and return
    the AddOns folder(s) it points at."""
    path = os.path.expanduser(path.strip())
    if not os.path.isdir(path):
        return []
    if os.path.basename(path.rstrip("/")) == "AddOns":
        return [path]
    if os.path.basename(path.rstrip("/")) in FLAVOR_DIRS:
        return [os.path.join(path, "Interface", "AddOns")]
    flavors = flavor_dirs(path)
    return [os.path.join(f, "Interface", "AddOns") for f in flavors]


def _label_for(addons_dir: str) -> str:
    parts = addons_dir.split(os.sep)
    flavor = next((p for p in parts if p in FLAVOR_DIRS), "?")
    flavor_name = {"_retail_": "Retail / Forever", "_forever_": "Forever"}.get(flavor, flavor)
    m = re.search(r"compatdata/(\d+)/", addons_dir)
    where = f"Proton prefix {m.group(1)}" if m else "Custom folder"
    if not m:
        for name in ("Documents", "Downloads", "Desktop"):
            if f"/{name}/" in addons_dir:
                where = name
        if addons_dir.startswith("/run/media/"):
            where = "SD card / external drive"
    if "/Heroic/" in addons_dir:
        where = "Heroic"
    elif "/bottles/" in addons_dir:
        where = "Bottles"
    elif "/Games/" in addons_dir and "/drive_c/" in addons_dir and not m:
        where = "Lutris"
    return f"{flavor_name} · {where}"


def disabled_dir(addons_dir: str) -> str:
    """Turned-off add-ons live in Interface/AddOns.disabled, where WoW never
    looks, so they're off for every character."""
    return os.path.join(os.path.dirname(addons_dir.rstrip(os.sep)), "AddOns.disabled")


def disabled_path(addons_dir: str, name: str = ADDON_NAME) -> str:
    _migrate_legacy_disabled(addons_dir)
    return os.path.join(disabled_dir(addons_dir), name)


def _migrate_legacy_disabled(addons_dir: str) -> None:
    # DeckHand v0.2 kept a turned-off copy at Interface/DeckHand.disabled.
    legacy = os.path.join(os.path.dirname(addons_dir.rstrip(os.sep)), f"{LEGACY_NAME}.disabled")
    if os.path.isdir(legacy):
        target = os.path.join(disabled_dir(addons_dir), LEGACY_NAME)
        os.makedirs(disabled_dir(addons_dir), exist_ok=True)
        if not os.path.exists(target):
            os.rename(legacy, target)


def legacy_folder(addons_dir: str) -> str | None:
    """The old DeckHand folder in this AddOns folder (on or turned off), if
    it's this add-on: its TOC must say Author sajense, so another add-on
    called Deckhand is never touched."""
    for folder in (os.path.join(addons_dir, LEGACY_NAME), disabled_path(addons_dir, LEGACY_NAME)):
        meta = _read_toc(folder, LEGACY_NAME) if os.path.isdir(folder) else None
        if meta and meta.get("author", "").strip() == LEGACY_AUTHOR:
            return folder
    return None


def _addon_name_here(addons_dir: str) -> str:
    """Boilerdeck, or the old DeckHand folder if only that is here."""
    if _addon_state_of(addons_dir, ADDON_NAME) == "missing" and legacy_folder(addons_dir):
        return LEGACY_NAME
    return ADDON_NAME


def addon_state(addons_dir: str, name: str = ADDON_NAME) -> str:
    """'enabled', 'disabled' or 'missing'. For Boilerdeck itself, an old
    DeckHand folder counts until the next install moves it."""
    if name == ADDON_NAME:
        name = _addon_name_here(addons_dir)
    return _addon_state_of(addons_dir, name)


def _addon_state_of(addons_dir: str, name: str) -> str:
    if os.path.isdir(os.path.join(addons_dir, name)):
        return "enabled"
    if os.path.isdir(disabled_path(addons_dir, name)):
        return "disabled"
    return "missing"


def _valid_addon_name(name: str) -> bool:
    return bool(name) and "/" not in name and name not in (".", "..") and not name.startswith(".")


def set_addon_enabled(addons_dir: str, enabled: bool, name: str = ADDON_NAME) -> str:
    """Move an add-on into or out of AddOns. Returns the new state."""
    if not _valid_addon_name(name):
        raise ValueError(f"bad add-on name: {name!r}")
    if name == ADDON_NAME:
        name = _addon_name_here(addons_dir)
    state = _addon_state_of(addons_dir, name)
    live = os.path.join(addons_dir, name)
    off = disabled_path(addons_dir, name)
    if enabled and state == "disabled":
        os.makedirs(addons_dir, exist_ok=True)
        os.rename(off, live)
    elif not enabled and state == "enabled":
        os.makedirs(disabled_dir(addons_dir), exist_ok=True)
        if os.path.exists(off):
            shutil.rmtree(off)
        os.rename(live, off)
    return _addon_state_of(addons_dir, name)


def _read_toc(folder: str, name: str) -> dict | None:
    """Read the add-on's TOC (Name.toc or a flavor variant like Name_Mainline.toc)."""
    candidates = [os.path.join(folder, f"{name}.toc")]
    candidates += sorted(glob.glob(os.path.join(glob.escape(folder), f"{glob.escape(name)}[_-]*.toc")))
    for toc in candidates:
        try:
            with open(toc, "r", encoding="utf-8-sig", errors="replace") as f:
                meta = {}
                for line in f:
                    m = re.match(r"##\s*([\w-]+)\s*:\s*(.*?)\s*$", line)
                    if m:
                        meta.setdefault(m.group(1).lower(), m.group(2))
                return meta
        except OSError:
            continue
    return None


def _clean_title(title: str) -> str:
    # Strip WoW colour codes and texture escapes from TOC titles.
    title = re.sub(r"\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t", "", title)
    return title.strip()


def list_addons(addons_dir: str) -> list:
    """All add-ons in AddOns and AddOns.disabled, sorted by name."""
    found = {}
    for folder_root, enabled in ((addons_dir, True), (disabled_dir(addons_dir), False)):
        try:
            names = os.listdir(folder_root)
        except OSError:
            continue
        for name in names:
            folder = os.path.join(folder_root, name)
            if not os.path.isdir(folder) or not _valid_addon_name(name):
                continue
            meta = _read_toc(folder, name)
            if meta is None:
                continue
            found[name] = {
                "name": name,
                "title": _clean_title(meta.get("title", name)) or name,
                "version": meta.get("version"),
                "enabled": enabled,
            }
    return sorted(found.values(), key=lambda a: a["name"].lower())


def installed_version(addons_dir: str) -> str | None:
    _migrate_legacy_disabled(addons_dir)
    name = _addon_name_here(addons_dir)
    folder = os.path.join(addons_dir, name)
    if not os.path.isdir(folder) and os.path.isdir(disabled_path(addons_dir, name)):
        folder = disabled_path(addons_dir, name)
    toc = os.path.join(folder, f"{name}.toc")
    try:
        with open(toc, "r", encoding="utf-8", errors="replace") as f:
            for line in f:
                m = re.match(r"##\s*Version:\s*(\S+)", line)
                if m:
                    return m.group(1)
    except OSError:
        return None
    return "unknown"


def list_targets(home: str, settings: Settings, roots: list | None = None) -> list:
    """AddOns folders to manage. `roots` lets the caller reuse an earlier
    find_wow_roots() result, since searching the disks is the slow part."""
    dirs, seen = [], set()
    for root in (find_wow_roots(home) if roots is None else roots):
        for flavor in flavor_dirs(root):
            dirs.append((os.path.join(flavor, "Interface", "AddOns"), None))
    for custom in settings.custom_paths:
        dirs.extend((d, custom) for d in resolve_addons_dir(custom))

    targets = []
    for d, custom in dirs:
        real = os.path.realpath(d)
        if real in seen:
            continue
        seen.add(real)
        targets.append({
            "path": d,
            "label": _label_for(d),
            "installed": installed_version(d),
            "addonState": addon_state(d),
            "enabled": d not in settings.disabled_targets,
            "customSource": custom,
        })
    return targets


# --------------------------------------------------------------------------
# GitHub releases
# --------------------------------------------------------------------------

def _ssl_context() -> ssl.SSLContext:
    # Decky's bundled Python may not find the system CA store on its own.
    for cafile in ("/etc/ssl/certs/ca-certificates.crt", "/etc/ssl/cert.pem"):
        if os.path.exists(cafile):
            return ssl.create_default_context(cafile=cafile)
    return ssl.create_default_context()


MAX_DOWNLOAD = 50 * 1024 * 1024      # release zips are well under 1 MB
MAX_UNPACKED = 50 * 1024 * 1024


def _get(url: str, timeout: int = 20) -> bytes:
    req = urllib.request.Request(url, headers={
        "User-Agent": USER_AGENT,
        "Accept": "application/vnd.github+json",
    })
    with urllib.request.urlopen(req, timeout=timeout, context=_ssl_context()) as resp:
        data = resp.read(MAX_DOWNLOAD + 1)
    if len(data) > MAX_DOWNLOAD:
        raise InstallError(f"Download too large: {url}")
    return data


def parse_release(data: dict) -> dict | None:
    assets = {a.get("name"): a for a in data.get("assets", [])}
    asset = assets.get(ASSET_NAME)
    if not asset:
        return None
    plugin_asset = assets.get(PLUGIN_ASSET_NAME)
    return {
        "version": normalize_version(data.get("tag_name", "")),
        "tag": data.get("tag_name", ""),
        "name": data.get("name") or data.get("tag_name", ""),
        "url": asset["browser_download_url"],
        "pluginUrl": plugin_asset["browser_download_url"] if plugin_asset else None,
        "published": data.get("published_at", ""),
        "notes": (data.get("body") or "")[:600],
    }


def fetch_latest_release(repo: str, fetch=_get, channel: str = "stable") -> dict | None:
    """The release to install. Stable: GitHub's latest release, which never
    includes ones marked as pre-releases. Preview: the newest of the recent
    releases, pre-releases (betas) included, so a stable release that's
    newer than the last beta wins too."""
    if channel != "preview":
        data = json.loads(fetch(f"https://api.github.com/repos/{repo}/releases/latest"))
        return parse_release(data)
    best = None
    for data in json.loads(fetch(f"https://api.github.com/repos/{repo}/releases?per_page=30")):
        if data.get("draft"):
            continue
        release = parse_release(data)
        if release and (best is None or _version_key(release["version"]) > _version_key(best["version"])):
            release["prerelease"] = bool(data.get("prerelease"))
            best = release
    return best


def normalize_version(v: str) -> str:
    return v.strip().lstrip("vV")


def _version_key(v: str):
    """Sortable key: 0.6.0-beta2 < 0.6.0 < 0.6.1. A pre-release (anything
    after "-") sorts before the stable version with the same numbers."""
    v = normalize_version(v)
    base, _, pre = v.partition("-")
    numbers = tuple(int(p) for p in re.findall(r"\d+", base))
    if not numbers:
        return ()
    numbers = (numbers + (0, 0, 0))[:3] + numbers[3:]
    if not pre:
        return numbers + (1,)
    return numbers + (0,) + tuple(int(p) for p in re.findall(r"\d+", pre))


def is_newer(latest: str, installed: str | None) -> bool:
    if not installed or installed == "unknown":
        return True
    a, b = _version_key(latest), _version_key(installed)
    if a and b:
        return a > b
    return normalize_version(latest) != normalize_version(installed)


# --------------------------------------------------------------------------
# Installing
# --------------------------------------------------------------------------

class InstallError(Exception):
    pass


def extract_addon(zip_path: str, work_dir: str) -> str:
    """Safely extract the release zip and return the path of the Boilerdeck
    folder inside it."""
    with zipfile.ZipFile(zip_path) as zf:
        total = 0
        for info in zf.infolist():
            norm = os.path.normpath(info.filename)
            if norm == ".." or norm.startswith(".." + os.sep) or os.path.isabs(norm):
                raise InstallError(f"Unsafe path in zip: {info.filename}")
            total += info.file_size
        if total > MAX_UNPACKED:
            raise InstallError("Zip unpacks too large")
        zf.extractall(work_dir)
    addon = os.path.join(work_dir, ADDON_NAME)
    if not os.path.isfile(os.path.join(addon, f"{ADDON_NAME}.toc")):
        raise InstallError("Zip does not contain Boilerdeck/Boilerdeck.toc")
    return addon


def migrate_saved_variables(addons_dir: str) -> list:
    """Copy the old DeckHand folder's saved settings (WTF/.../SavedVariables/
    DeckHand.lua, account-wide and per character) to Boilerdeck.lua, so
    grips and settings carry over. The variables inside keep their names.
    Never overwrites a Boilerdeck file. Returns the files written."""
    flavor = os.path.dirname(os.path.dirname(addons_dir.rstrip(os.sep)))
    account = os.path.join(glob.escape(flavor), "WTF", "Account", "*")
    written = []
    for pattern in (os.path.join(account, "SavedVariables"),
                    os.path.join(account, "*", "*", "SavedVariables")):
        for sv in glob.glob(pattern):
            for ext in (".lua", ".lua.bak"):
                src = os.path.join(sv, LEGACY_NAME + ext)
                dst = os.path.join(sv, ADDON_NAME + ext)
                if os.path.isfile(src) and not os.path.exists(dst):
                    shutil.copyfile(src, dst)
                    written.append(dst)
    return written


def install_into(addon_src: str, addons_dir: str) -> None:
    """Replace AddOns/Boilerdeck with addon_src, keeping the old copy until
    the new one is in place. A turned-off copy is updated where it is and
    stays off. An old DeckHand folder hands over its on/off state and saved
    settings, then is removed."""
    os.makedirs(addons_dir, exist_ok=True)
    legacy = legacy_folder(addons_dir)
    dest = os.path.join(addons_dir, ADDON_NAME)
    if addon_state(addons_dir) == "disabled":
        dest = disabled_path(addons_dir)
    staging = dest + ".boilerdeck-new"
    backup = dest + ".boilerdeck-old"
    for leftover in (staging, backup):
        if os.path.exists(leftover):
            shutil.rmtree(leftover)
    shutil.copytree(addon_src, staging)
    if os.path.exists(dest):
        os.rename(dest, backup)
    try:
        os.rename(staging, dest)
    except OSError:
        if os.path.exists(backup):
            os.rename(backup, dest)
        raise
    if os.path.exists(backup):
        shutil.rmtree(backup)
    if legacy:
        migrate_saved_variables(addons_dir)
        shutil.rmtree(legacy)


def download_and_install(release: dict, addons_dirs: list, tmp_root: str,
                         fetch=_get) -> list:
    results = []
    os.makedirs(tmp_root, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=tmp_root) as work:
        zip_path = os.path.join(work, ASSET_NAME)
        with open(zip_path, "wb") as f:
            f.write(fetch(release["url"], timeout=60))
        addon = extract_addon(zip_path, os.path.join(work, "x"))
        for d in addons_dirs:
            try:
                install_into(addon, d)
                results.append({"path": d, "ok": True, "error": None})
            except OSError as e:
                results.append({"path": d, "ok": False, "error": str(e)})
    return results


# --------------------------------------------------------------------------
# Steam Input template
# --------------------------------------------------------------------------

TEMPLATE_FILE = "boilerdeck_wow_forever_neptune.vdf"
# The same template from before the rename; replaced on install so the
# Templates list doesn't show both. Layouts already applied to a game are
# Steam's own copies and aren't affected.
LEGACY_TEMPLATE_FILE = "deckhand_wow_forever_neptune.vdf"


def steam_template_dirs(home: str) -> list:
    """controller_base/templates in the Steam install(s) we can find."""
    dirs, seen = [], set()
    for steam in (f"{home}/.steam/steam", f"{home}/.local/share/Steam"):
        base = os.path.join(steam, "controller_base")
        if os.path.isdir(base):
            real = os.path.realpath(base)
            if real not in seen:
                seen.add(real)
                dirs.append(os.path.join(base, "templates"))
    return dirs


def template_status(home: str, source: str) -> str:
    """'installed', 'outdated', 'missing' or 'no-steam'."""
    dirs = steam_template_dirs(home)
    if not dirs:
        return "no-steam"
    try:
        with open(source, "rb") as f:
            wanted = f.read()
    except OSError:
        return "missing"
    states = []
    for d in dirs:
        try:
            with open(os.path.join(d, TEMPLATE_FILE), "rb") as f:
                states.append("installed" if f.read() == wanted else "outdated")
        except OSError:
            states.append("missing")
    if all(s == "installed" for s in states):
        return "installed"
    return "outdated" if "outdated" in states else "missing"


def install_template(home: str, source: str) -> list:
    """Copy the template into Steam's template folder(s). Returns paths."""
    written = []
    for d in steam_template_dirs(home):
        os.makedirs(d, exist_ok=True)
        dest = os.path.join(d, TEMPLATE_FILE)
        tmp = dest + ".tmp"
        shutil.copyfile(source, tmp)
        os.replace(tmp, dest)
        written.append(dest)
        old = os.path.join(d, LEGACY_TEMPLATE_FILE)
        if os.path.isfile(old):
            os.remove(old)
    return written
