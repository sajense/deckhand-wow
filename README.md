# DeckHand

Quality-of-life add-on for playing World of Warcraft on the Steam Deck with
the gamepad UI. Built for WoW Forever's gamepad UI on the Steam Deck (Forever only).

## Features

- **Back grip buttons.** L4, R4, L5 and R5 become four extra buttons beside
  the crossbar, each with four layers (alone, LT, RT, LT+RT): 16 more slots
  that work in combat. Put spells (any rank, or always the highest), macros
  or bag items on them with the D-pad. Grips show cooldowns, the cast
  animation, item counts, range and usability like the crossbar.
- **Macro editor.** The Macros tab of the DeckHand window builds and edits
  macros without a keyboard: commands, units, conditions, spells with
  their rank, cast sequences and more are all pickers. Every part also has
  a text box (Steam + X for the on-screen keyboard), and existing macros
  open as editable lines; lines it doesn't understand are kept as they are.
- **Steam Input template.** The Decky plugin installs a ready-made layout
  with the grips sending F6-F9.
- **Grip tester.** Shows which grips WoW receives, to check the setup.
- **Add-on switches in Decky.** Turn any WoW add-on on or off without
  opening WoW.
- **More add-ons in Decky.** Install
  [Stormglass](https://github.com/sajense/stormglass-wow) (damage, healing
  and threat meter) with one button; it updates along with DeckHand.
- **Settings page.** Everything in game is under **Options → AddOns →
  DeckHand**, navigable with the gamepad.

Setup guide: [docs/steam-input.md](docs/steam-input.md).

## Install

### Steam Deck (Decky Loader)

The DeckHand Decky plugin installs the add-on for you and keeps it updated.

1. Install [Decky Loader](https://decky.xyz) if you haven't.
2. Quick Access (`...`) → Decky → gear icon → **General → Developer Mode** on.
3. Open the new **Developer** tab → **Install Plugin From URL** and enter:
   `https://github.com/sajense/deckhand-wow/releases/latest/download/deckhand-decky.zip`
4. Open DeckHand in the Decky menu, check your WoW folder is listed, and
   press **Install**.

**WoW add-ons** lists every add-on with an on/off switch. Turning one off
moves it to `Interface/AddOns.disabled`, so it's off for every character;
`/reload` in WoW to apply. Updates still reach a turned-off DeckHand.

**Back grips** installs DeckHand's Steam Input template into Steam's
template list.

With **Update automatically** on, the plugin updates installed copies of
the add-on whenever the Deck starts and a newer release exists, and offers
to update itself (Decky asks you to confirm). The panel also shows an
**Update DeckHand plugin** button whenever a newer plugin is out, so the
URL install is only needed once.

### Manually

Copy the `addon/DeckHand` folder into WoW's AddOns folder:

- **Steam Deck (Proton):** inside the Wine prefix of your Battle.net
  install, e.g.
  `.../pfx/drive_c/Program Files (x86)/World of Warcraft/_retail_/Interface/AddOns/`
- **macOS:** `/Applications/World of Warcraft/_retail_/Interface/AddOns/`
- **Windows:** `C:\Program Files (x86)\World of Warcraft\_retail_\Interface\AddOns\`

WoW Forever shares the retail AddOns folder.

## Commands

Everything is also on the settings page. `/dh` on its own opens it.

| Command | What it does |
|---|---|
| `/dh` | Open the settings page |
| `/dh setup` | Show or hide the grip setup grid |
| `/dh show` / `/dh hide` | Toggle the grip tester |
| `/dh unlock` / `/dh lock` | Move or lock the grip tester |
| `/dh reset` | Reset the grip tester position |

`/deckhand` works too.

## Roadmap

- Submit the Decky plugin to the Decky Plugin Store

## Releasing

Create a GitHub release with a tag like `v0.2.0`. The Release workflow
stamps that version into the add-on and attaches `DeckHand-addon.zip` and
`deckhand-decky.zip`. Decky installs pick it up on their next check.

## Development

- `addon/DeckHand/` – the WoW add-on
- `addon/tests/` – headless tests with a mocked WoW API (`lua addon/tests/run.lua`, Lua 5.1)
- `decky/` – the Decky Loader plugin (Python backend in `main.py` and
  `py_modules/`, React panel in `src/`; tests: `cd decky && pytest`)
- `docs/` – setup guides

CI runs on every push:

- luacheck and the headless Lua tests
- an API check (`tools/check_api.py`) that every WoW function, method and
  event DeckHand uses exists in Blizzard's API docs and UI code for WoW
  Forever (from the [wow-ui-source](https://github.com/Gethe/wow-ui-source)
  mirror)
- the Python tests and a full Decky plugin build

The **API watch** workflow also runs the API check daily against the newest
docs, including whether `## Interface` in the TOC still matches the current
game version. If a patch breaks something it opens a GitHub issue.
