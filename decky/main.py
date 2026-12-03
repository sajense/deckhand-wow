import asyncio
import os
import time

import decky  # provided by Decky Loader at runtime

import deckhand_core as core

SETTINGS_FILE = os.path.join(decky.DECKY_PLUGIN_SETTINGS_DIR, "settings.json")
TEMPLATE_SOURCE = os.path.join(decky.DECKY_PLUGIN_DIR, "defaults", core.TEMPLATE_FILE)


class Plugin:
    def __init__(self):
        self.latest = None
        self.last_error = None
        self.extra_latest = {}   # add-on name -> release dict
        self.extra_errors = {}   # add-on name -> error text
        self.just_updated = None
        self._roots = None
        self._roots_at = 0.0

    # ---- helpers ---------------------------------------------------------

    def _settings(self) -> core.Settings:
        return core.Settings.load(SETTINGS_FILE)

    # Searching the disks for WoW (SD card included) is the slow part, so
    # the result is reused for a minute; "check for updates" searches again.
    ROOTS_TTL = 60

    def _targets(self, settings=None, rescan=False):
        settings = settings or self._settings()
        now = time.monotonic()
        if rescan or self._roots is None or now - self._roots_at > self.ROOTS_TTL:
            self._roots = core.find_wow_roots(decky.DECKY_USER_HOME)
            self._roots_at = now
        return core.list_targets(decky.DECKY_USER_HOME, settings, self._roots)

    async def _refresh_latest(self):
        settings = self._settings()
        try:
            self.latest = await asyncio.to_thread(core.fetch_latest_release, settings.repo)
            self.last_error = None if self.latest else (
                f"No release with {core.ASSET_NAME} found in {settings.repo}")
        except Exception as e:  # network errors, rate limits, bad JSON
            decky.logger.warning(f"Release check failed: {e}")
            self.last_error = f"Could not check for updates: {e}"
        await self._refresh_extras()
        return self.latest

    async def _refresh_extras(self):
        for e in core.EXTRAS:
            name = e["name"]
            try:
                rel = await asyncio.to_thread(
                    core.fetch_latest_release, e["repo"], core._get, e["asset"], None)
                self.extra_latest[name] = rel
                self.extra_errors[name] = None if rel else f"No release with {e['asset']} yet"
            except Exception as err:  # network errors, rate limits, bad JSON
                decky.logger.warning(f"Release check for {name} failed: {err}")
                self.extra_errors[name] = f"Could not check for updates: {err}"

    async def _install_extra(self, name, paths):
        e = core.extra(name)
        if not e:
            return {"ok": False, "error": f"Unknown add-on {name}", "results": []}
        if not self.extra_latest.get(name):
            await self._refresh_extras()
        rel = self.extra_latest.get(name)
        if not rel:
            return {"ok": False, "error": self.extra_errors.get(name), "results": []}
        if not paths:
            return {"ok": False, "error": "No WoW folder selected", "results": []}
        try:
            results = await asyncio.to_thread(
                core.download_and_install, rel, paths,
                os.path.join(decky.DECKY_PLUGIN_RUNTIME_DIR, "tmp"), core._get, name)
        except Exception as err:
            decky.logger.error(f"Install of {name} failed: {err}")
            return {"ok": False, "error": str(err), "results": []}
        ok = all(r["ok"] for r in results)
        decky.logger.info(f"Installed {name} {rel['version']}: {results}")
        return {"ok": ok, "error": None if ok else "Some folders failed",
                "results": results, "version": rel["version"]}

    async def _install(self, paths):
        if not self.latest:
            await self._refresh_latest()
        if not self.latest:
            return {"ok": False, "error": self.last_error, "results": []}
        if not paths:
            return {"ok": False, "error": "No WoW folder selected", "results": []}
        try:
            results = await asyncio.to_thread(
                core.download_and_install, self.latest, paths,
                os.path.join(decky.DECKY_PLUGIN_RUNTIME_DIR, "tmp"))
        except Exception as e:
            decky.logger.error(f"Install failed: {e}")
            return {"ok": False, "error": str(e), "results": []}
        ok = all(r["ok"] for r in results)
        decky.logger.info(f"Installed {self.latest['version']}: {results}")
        return {"ok": ok, "error": None if ok else "Some folders failed",
                "results": results, "version": self.latest["version"]}

    # ---- called from the frontend ----------------------------------------

    async def get_status(self, refresh: bool = False):
        if refresh or self.latest is None:
            await self._refresh_latest()
        # Disk work runs off the event loop so other Decky plugins stay snappy.
        return await asyncio.to_thread(self._status, refresh)

    def _status(self, rescan: bool):
        settings = self._settings()
        targets = self._targets(settings, rescan=rescan)
        return {
            "repo": settings.repo,
            "autoUpdate": settings.auto_update,
            "latest": self.latest,
            "error": self.last_error,
            "targets": targets,
            "pluginVersion": decky.DECKY_PLUGIN_VERSION,
            "pluginUpdate": bool(
                self.latest and self.latest.get("pluginUrl")
                and core.is_newer(self.latest["version"], decky.DECKY_PLUGIN_VERSION)),
            "justUpdated": self.just_updated,
            "template": core.template_status(decky.DECKY_USER_HOME, TEMPLATE_SOURCE),
            "addons": self._addons(settings, targets),
            "extras": self._extras(targets),
        }

    def _extras(self, targets):
        """Each extra add-on with the newest version found in the folders
        DeckHand manages."""
        out = []
        for e in core.EXTRAS:
            installed = None
            for t in targets:
                if not t["enabled"]:
                    continue
                v = core.installed_version(t["path"], e["name"])
                if v and (installed is None or core.is_newer(v, installed)):
                    installed = v
            out.append({
                "name": e["name"],
                "title": e["title"],
                "description": e["description"],
                "repo": e["repo"],
                "latest": self.extra_latest.get(e["name"]),
                "error": self.extra_errors.get(e["name"]),
                "installed": installed,
            })
        return out

    def _addons(self, settings=None, targets=None):
        """Add-ons across all WoW folders, merged by name."""
        merged = {}
        for t in (targets if targets is not None else self._targets(settings)):
            for a in core.list_addons(t["path"]):
                entry = merged.setdefault(a["name"], dict(a, enabled=False))
                entry["enabled"] = entry["enabled"] or a["enabled"]
        return sorted(merged.values(), key=lambda a: a["title"].lower())

    async def install_template(self):
        try:
            written = await asyncio.to_thread(
                core.install_template, decky.DECKY_USER_HOME, TEMPLATE_SOURCE)
        except OSError as e:
            decky.logger.error(f"Template install failed: {e}")
            return {"ok": False, "error": str(e)}
        if not written:
            return {"ok": False, "error": "Steam's controller_base folder wasn't found"}
        decky.logger.info(f"Installed Steam Input template: {written}")
        return {"ok": True, "error": None}

    async def set_any_addon_enabled(self, name: str, enabled: bool):
        """Turn any WoW add-on on or off in every folder it's in."""
        ok = True
        for t in await asyncio.to_thread(self._targets):
            if core.addon_state(t["path"], name) == "missing":
                continue
            try:
                await asyncio.to_thread(core.set_addon_enabled, t["path"], bool(enabled), name)
            except (OSError, ValueError) as e:
                decky.logger.error(f"Could not change {name} in {t['path']}: {e}")
                ok = False
        return {"ok": ok}

    async def install(self):
        paths = [t["path"] for t in await asyncio.to_thread(self._targets) if t["enabled"]]
        return await self._install(paths)

    async def install_extra(self, name: str):
        """Install or update another add-on (see core.EXTRAS) in every
        selected WoW folder."""
        paths = [t["path"] for t in await asyncio.to_thread(self._targets) if t["enabled"]]
        return await self._install_extra(name, paths)

    async def set_addon_enabled(self, enabled: bool):
        """Turn the WoW add-on on or off in every folder it's installed in."""
        results = []
        for t in await asyncio.to_thread(self._targets):
            if t["addonState"] == "missing":
                continue
            try:
                state = await asyncio.to_thread(core.set_addon_enabled, t["path"], bool(enabled))
                results.append({"path": t["path"], "ok": True, "state": state})
            except OSError as e:
                decky.logger.error(f"Could not change {t['path']}: {e}")
                results.append({"path": t["path"], "ok": False, "error": str(e)})
        return {"ok": all(r["ok"] for r in results), "results": results}

    async def set_auto_update(self, enabled: bool):
        s = self._settings()
        s.auto_update = bool(enabled)
        s.save(SETTINGS_FILE)
        return s.auto_update

    async def set_target_enabled(self, path: str, enabled: bool):
        s = self._settings()
        if enabled and path in s.disabled_targets:
            s.disabled_targets.remove(path)
        elif not enabled and path not in s.disabled_targets:
            s.disabled_targets.append(path)
        s.save(SETTINGS_FILE)
        return True

    async def add_custom_path(self, path: str):
        found = core.resolve_addons_dir(path)
        if not found:
            return {"ok": False, "error":
                    "No _retail_ or _forever_ folder found there. Point at the "
                    "World of Warcraft folder, a _retail_/_forever_ folder, or AddOns."}
        s = self._settings()
        if path not in s.custom_paths:
            s.custom_paths.append(path)
            s.save(SETTINGS_FILE)
        self._roots = None
        return {"ok": True, "error": None}

    async def remove_custom_path(self, path: str):
        s = self._settings()
        if path in s.custom_paths:
            s.custom_paths.remove(path)
            s.save(SETTINGS_FILE)
        return True

    # ---- lifecycle --------------------------------------------------------

    async def _main(self):
        decky.logger.info("DeckHand installer loaded")
        settings = self._settings()
        if not settings.auto_update:
            return
        # Wi-Fi may not be up yet right after boot, so retry a few times.
        for _ in range(5):
            await self._refresh_latest()
            if self.latest:
                break
            await asyncio.sleep(30)
        if not self.latest:
            return
        targets = await asyncio.to_thread(self._targets, settings)
        # Only update folders that already have the add-on; fresh installs
        # are always the user's choice.
        stale = [t["path"] for t in targets
                 if t["enabled"] and t["installed"]
                 and core.is_newer(self.latest["version"], t["installed"])]
        if stale:
            result = await self._install(stale)
            if result["ok"]:
                self.just_updated = self.latest["version"]
                await decky.emit("deckhand_updated", self.latest["version"])
        for e in core.EXTRAS:
            rel = self.extra_latest.get(e["name"])
            if not rel:
                continue
            stale = []
            for t in targets:
                if not t["enabled"]:
                    continue
                v = await asyncio.to_thread(core.installed_version, t["path"], e["name"])
                if v and core.is_newer(rel["version"], v):
                    stale.append(t["path"])
            if stale:
                result = await self._install_extra(e["name"], stale)
                if result["ok"]:
                    await decky.emit("extra_updated", e["title"], rel["version"])

    async def _unload(self):
        pass

    async def _uninstall(self):
        pass
