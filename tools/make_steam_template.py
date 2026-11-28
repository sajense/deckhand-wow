#!/usr/bin/env python3
"""Generate DeckHand's Steam Input template for the Steam Deck.

A plain gamepad layout (what WoW Forever's gamepad UI expects) with the four
back grips sending keyboard keys DeckHand binds:

    L4 -> F13    R4 -> F14    L5 -> F15    R5 -> F16

Left trackpad = D-pad, right trackpad = mouse (handy for menus and drag and
drop). Written in Valve's KeyValues format, using the same structure as
Steam's own templates.

Usage: python3 tools/make_steam_template.py [output.vdf]
"""

import sys

TITLE = "DeckHand: WoW Forever (back grips F13-F16)"
DESCRIPTION = ("Gamepad for WoW Forever's gamepad UI. Back grips send F13-F16 "
               "(L4, R4, L5, R5) for the DeckHand add-on.")

GRIP_KEYS = {
    "button_back_left_upper": "F13",   # L4
    "button_back_right_upper": "F14",  # R4
    "button_back_left": "F15",         # L5
    "button_back_right": "F16",        # R5
}


def press(binding, activator="Full_Press"):
    return {
        "activators": {activator: {"bindings": {"binding": binding}}},
        "disabled_activators": {},
    }


def xinput(button):
    return press(f"xinput_button {button}, , ")


def key(name, label):
    return press(f"key_press {name}, {label}, , ")


GROUPS = [
    # id, source, mode, inputs, settings
    ("0", "button_diamond", "four_buttons", {
        "button_a": xinput("A"), "button_b": xinput("B"),
        "button_x": xinput("X"), "button_y": xinput("Y"),
    }, None),
    ("1", "dpad", "dpad", {
        "dpad_north": xinput("DPAD_UP"), "dpad_south": xinput("DPAD_DOWN"),
        "dpad_east": xinput("DPAD_RIGHT"), "dpad_west": xinput("DPAD_LEFT"),
    }, None),
    ("2", "joystick", "joystick_move", {"click": xinput("JOYSTICK_LEFT")}, None),
    ("3", "right_joystick", "joystick_move", {"click": xinput("JOYSTICK_RIGHT")}, None),
    ("4", "left_trigger", "trigger", {"click": xinput("TRIGGER_LEFT")}, {"output_trigger": "1"}),
    ("5", "right_trigger", "trigger", {"click": xinput("TRIGGER_RIGHT")}, {"output_trigger": "2"}),
    ("6", "left_trackpad", "dpad", {
        "dpad_north": xinput("DPAD_UP"), "dpad_south": xinput("DPAD_DOWN"),
        "dpad_east": xinput("DPAD_RIGHT"), "dpad_west": xinput("DPAD_LEFT"),
    }, None),
    ("7", "right_trackpad", "absolute_mouse", {
        "click": press("mouse_button LEFT, , ", "Soft_Press"),
    }, None),
    ("8", "switch", "switches", {
        "button_escape": xinput("start"),
        "button_menu": xinput("select"),
        "left_bumper": xinput("shoulder_left"),
        "right_bumper": xinput("shoulder_right"),
        **{src: key(k, f"DeckHand {k}") for src, k in GRIP_KEYS.items()},
    }, None),
]


def build():
    groups = []
    for gid, _, mode, inputs, settings in GROUPS:
        g = {"id": gid, "mode": mode, "name": "", "description": "", "inputs": inputs}
        if settings:
            g["settings"] = settings
        groups.append(("group", g))
    preset = {
        "id": "0",
        "name": "Default",
        "group_source_bindings": {gid: f"{src} active" for gid, src, *_ in GROUPS},
    }
    return [("controller_mappings", [
        ("version", "3"),
        ("revision", "1"),
        ("title", TITLE),
        ("description", DESCRIPTION),
        ("creator", ""),
        ("progenitor", ""),
        ("url", ""),
        ("export_type", ""),
        ("controller_type", "controller_neptune"),
        ("major_revision", "0"),
        ("minor_revision", "3"),
        ("actions", {"Default": {"title": "Default", "legacy_set": "1"}}),
        ("action_layers", {}),
        ("localization", {"english": {"title": TITLE, "description": DESCRIPTION}}),
        *groups,
        ("preset", preset),
        ("settings", {"left_trackpad_mode": "0", "right_trackpad_mode": "0"}),
    ])]


def to_vdf(items, depth=0):
    """KeyValues text. items: list of (key, value) or dict; value str|dict|list."""
    if isinstance(items, dict):
        items = list(items.items())
    tab = "\t" * depth
    out = []
    for k, v in items:
        if isinstance(v, (dict, list)):
            out.append(f'{tab}"{k}"\n{tab}{{\n{to_vdf(v, depth + 1)}{tab}}}\n')
        else:
            out.append(f'{tab}"{k}"\t\t"{v}"\n')
    return "".join(out)


def main():
    text = to_vdf(build())
    if len(sys.argv) > 1:
        with open(sys.argv[1], "w", encoding="utf-8") as f:
            f.write(text)
    else:
        sys.stdout.write(text)


if __name__ == "__main__":
    main()
