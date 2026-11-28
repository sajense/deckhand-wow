#!/usr/bin/env python3
"""Check that every WoW API DeckHand uses exists in a given game client.

Reads Blizzard's generated API documentation (Blizzard_APIDocumentationGenerated,
mirrored per game flavor in github.com/Gethe/wow-ui-source) and checks:

  * globals listed in .luacheckrc's read_globals for the add-on. luacheck
    already fails if the code uses a global that isn't listed, so together
    the two guarantee every global call exists in the client.
  * namespaced calls in the code, e.g. C_CVar.GetCVar
  * method calls, e.g. frame:SetPoint
  * event names passed to RegisterEvent / DH:On

Some globals (e.g. InCombatLockdown) are documented only under a namespace
(C_RestrictedActions.InCombatLockdown) but are also exposed as plain globals.
Pass --ui-dir to accept a global that Blizzard's own UI code calls bare.

Usage:
  python3 tools/check_api.py <api-docs-dir> [--ui-dir <Interface/AddOns>] [--flavor NAME]
"""

import argparse
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON_DIR = os.path.join(ROOT, "addon", "DeckHand")
LUACHECKRC = os.path.join(ROOT, ".luacheckrc")

# Engine and FrameXML globals that exist in every client but aren't part of
# the generated C API docs.
CORE_GLOBALS = {"CreateFrame", "UIParent", "SlashCmdList"}

# Methods that come from Lua mixins/templates rather than the C widget API.
MIXIN_METHODS = {
    "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor",  # BackdropTemplate
}

# Method calls on DeckHand's own tables, not WoW widgets.
OWN_METHOD_RECEIVERS = {"DH", "M", "I", "module", "self"}

# Lua string methods ("abc"):lower() etc.
STRING_METHODS = {"byte", "find", "format", "gmatch", "gsub", "len", "lower",
                  "match", "rep", "reverse", "sub", "upper"}


def used_bare_in_ui(ui_dir, names):
    """Return the subset of names that Blizzard's UI code calls as globals."""
    if not ui_dir:
        return set()
    pattern = re.compile(r"(?<![\w.:])(" + "|".join(map(re.escape, names)) + r")\s*\(")
    found = set()
    for dirpath, _, files in os.walk(ui_dir):
        if "APIDocumentation" in dirpath:
            continue
        for fname in files:
            if fname.endswith(".lua"):
                with open(os.path.join(dirpath, fname), encoding="utf-8", errors="replace") as f:
                    found.update(pattern.findall(f.read()))
        if found >= set(names):
            break
    return found


def parse_docs(docs_dir):
    globals_, namespaced, methods, events = set(), set(), set(), set()
    for name in os.listdir(docs_dir):
        if not name.endswith(".lua"):
            continue
        with open(os.path.join(docs_dir, name), encoding="utf-8", errors="replace") as f:
            text = f.read()
        ns = re.search(r'^\s*Namespace\s*=\s*"([\w.]+)"', text, re.M)
        is_object = re.search(r'^\s*Type\s*=\s*"ScriptObject"', text, re.M)
        for fn in re.findall(r'Name\s*=\s*"(\w+)",\s*Type\s*=\s*"Function"', text):
            if ns:
                namespaced.add(f"{ns.group(1)}.{fn}")
            elif is_object:
                methods.add(fn)
            else:
                globals_.add(fn)
        events.update(re.findall(r'Type\s*=\s*"Event",\s*LiteralName\s*=\s*"(\w+)"', text))
    namespaces = {n.split(".")[0] for n in namespaced}
    return globals_, namespaced, namespaces, methods, events


def read_globals_from_luacheckrc():
    with open(LUACHECKRC, encoding="utf-8") as f:
        text = f.read()
    block = re.search(r'files\["addon/DeckHand"\]\s*=\s*\{(.*?)\n\}', text, re.S)
    if not block:
        sys.exit("Could not find the addon/DeckHand section in .luacheckrc")
    rg = re.search(r"read_globals\s*=\s*\{(.*?)\}", block.group(1), re.S)
    return re.findall(r'"(\w+)"', rg.group(1)) if rg else []


def strip_lua(src):
    """Remove comments and string contents so they can't cause false hits,
    but keep string literals intact for event-name extraction separately."""
    src = re.sub(r"--\[\[.*?\]\]", "", src, flags=re.S)
    src = re.sub(r"--[^\n]*", "", src)
    return src


def scan_addon():
    calls_ns, calls_methods, events = [], [], []
    for name in sorted(os.listdir(ADDON_DIR)):
        if not name.endswith(".lua"):
            continue
        path = os.path.join(ADDON_DIR, name)
        with open(path, encoding="utf-8") as f:
            code = strip_lua(f.read())
        no_strings = re.sub(r'"(?:\\.|[^"\\])*"', '""', code)
        for lineno, line in enumerate(no_strings.splitlines(), 1):
            for ns, fn in re.findall(r"\b(C_\w+)\.(\w+)\s*\(", line):
                calls_ns.append((f"{ns}.{fn}", name, lineno))
            for recv, meth in re.findall(r"([\w.\[\]]+)\s*:\s*(\w+)\s*\(", line):
                base = recv.split(".")[0].split("[")[0]
                if base in OWN_METHOD_RECEIVERS and recv == base:
                    continue
                calls_methods.append((meth, recv, name, lineno))
        for lineno, line in enumerate(code.splitlines(), 1):
            for ev in re.findall(r'(?:RegisterEvent|:On)\(\s*"([A-Z0-9_]+)"', line):
                events.append((ev, name, lineno))
    return calls_ns, calls_methods, events


def interface_number(version):
    """1.60.1 -> 16001, 12.1.7 -> 120107 (WoW's TOC numbering)."""
    m = re.search(r"(\d+)\.(\d+)\.(\d+)", version)
    if not m:
        return None
    major, minor, patch = map(int, m.groups())
    return major * 10000 + minor * 100 + patch


def check_toc_interface(version, flavor):
    wanted = interface_number(version)
    if wanted is None:
        print(f"warning: could not read a version from '{version}', skipping TOC check")
        return None
    with open(os.path.join(ADDON_DIR, "DeckHand.toc"), encoding="utf-8") as f:
        m = re.search(r"^## Interface:\s*(.+)$", f.read(), re.M)
    listed = {int(x) for x in re.findall(r"\d+", m.group(1))} if m else set()
    if wanted not in listed:
        return (f"DeckHand.toc ## Interface lists {sorted(listed)}, but {flavor} is now "
                f"{version} ({wanted}). Add {wanted} or WoW will mark DeckHand out of date.")
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("docs_dir")
    ap.add_argument("--ui-dir")
    ap.add_argument("--flavor", default="client")
    ap.add_argument("--client-version",
                    help="Game version like 1.60.1; checks the TOC lists its interface number")
    args = ap.parse_args()

    globals_, namespaced, namespaces, methods, events = parse_docs(args.docs_dir)
    if not namespaced:
        sys.exit(f"No API docs found in {args.docs_dir}")

    problems = []

    wanted = [g for g in read_globals_from_luacheckrc()
              if g not in CORE_GLOBALS and g not in globals_ and g not in namespaces]
    in_ui = used_bare_in_ui(args.ui_dir, wanted) if wanted else set()
    for g in wanted:
        if g not in in_ui:
            problems.append(f".luacheckrc read_global '{g}' not found in {args.flavor} API")

    calls_ns, calls_methods, used_events = scan_addon()
    for full, file, line in calls_ns:
        if full not in namespaced:
            problems.append(f"{file}:{line}: {full} not found in {args.flavor} API")

    # Methods on our own module tables are filtered out above; anything left
    # is called on a widget and must exist as a widget method or mixin method.
    own_methods = set()
    for name in os.listdir(ADDON_DIR):
        if name.endswith(".lua"):
            with open(os.path.join(ADDON_DIR, name), encoding="utf-8") as f:
                own_methods.update(re.findall(r"function\s+[\w.]+:(\w+)", f.read()))
    for meth, recv, file, line in calls_methods:
        if (meth in methods or meth in MIXIN_METHODS or meth in own_methods
                or meth in STRING_METHODS):
            continue
        problems.append(f"{file}:{line}: method {recv}:{meth}() not found in {args.flavor} widget API")

    for ev, file, line in used_events:
        if ev not in events:
            problems.append(f"{file}:{line}: event {ev} not found in {args.flavor} API")

    if args.client_version:
        problem = check_toc_interface(args.client_version, args.flavor)
        if problem:
            problems.append(problem)

    checked = (len(read_globals_from_luacheckrc()) + len(calls_ns)
               + len(calls_methods) + len(used_events))
    if problems:
        print(f"{args.flavor}: {len(problems)} problem(s)")
        for p in problems:
            print("  " + p)
        sys.exit(1)
    print(f"{args.flavor}: all {checked} API uses found "
          f"({len(globals_)} globals, {len(namespaced)} namespaced, "
          f"{len(methods)} methods, {len(events)} events in docs)")


if __name__ == "__main__":
    main()
