# DeckHand

Quality-of-life add-on for playing World of Warcraft on the Steam Deck with
the gamepad UI. Built for WoW Forever's crossbar (1.60.1).

## Features (v0.2, experimental)

- **Grip bars.** Forever's crossbar has bars for no trigger, L2, R2 and
  L2+R2. DeckHand adds one more 8-slot bar per back grip (L4, R4, L5, R5).
  Hold a grip and its bar appears; the D-pad and A/B/X/Y then use it, laid
  out like a crossbar bar. Steam Input maps the grips to keyboard modifiers;
  see [docs/steam-input.md](docs/steam-input.md).
- **Settings page.** Everything is under **Options → AddOns → DeckHand**,
  navigable with the gamepad. No typing needed.
- **Modifier indicator.** A small bar showing which of Shift, Ctrl and Alt
  are held, to check the Steam Input mapping.

## Install

### Steam Deck (Decky Loader)

The DeckHand Decky plugin installs the add-on for you and keeps it updated.

1. Install [Decky Loader](https://decky.xyz) if you haven't.
2. Quick Access (`...`) → Decky → gear icon → **General → Developer Mode** on.
3. Open the new **Developer** tab → **Install Plugin From URL** and enter:
   `https://github.com/sajense/deckhand-wow/releases/latest/download/deckhand-decky.zip`
4. Open DeckHand in the Decky menu, check your WoW folder is listed, and
   press **Install**.

**DeckHand enabled in WoW** turns the add-on on or off for every character
without opening WoW (it moves the folder out of AddOns); `/reload` in WoW to
apply. Updates still reach a turned-off copy.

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
| `/dh setup` | Show or hide all grip bars to set them up |
| `/dh status` | Show grip bar setup |
| `/dh show` / `/dh hide` | Toggle the modifier indicator |
| `/dh unlock` / `/dh lock` | Move or lock the indicator |
| `/dh reset` | Reset the indicator position |

`/deckhand` works too.

## Roadmap

- Cooldowns, range and usability on grip bar buttons
- Set up grip bars with the gamepad instead of drag and drop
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
  event DeckHand uses exists in Blizzard's API docs for both Forever and
  retail (from the [wow-ui-source](https://github.com/Gethe/wow-ui-source)
  mirror)
- the Python tests and a full Decky plugin build

The **API watch** workflow also runs the API check daily against the newest
docs, including whether `## Interface` in the TOC still matches the current
game version. If a patch breaks something it opens a GitHub issue.
