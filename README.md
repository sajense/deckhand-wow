# DeckHand

Quality-of-life add-on for playing World of Warcraft on the Steam Deck with
the gamepad UI. Works with WoW Forever (1.60.1) and retail.

## Features (v0.1)

- **Back-grip modifiers.** Use the Deck's L4/L5/R4/R5 grips as Shift, Ctrl
  and Alt alongside (or instead of) L2/R2, for many more bindable combos.
  See [docs/steam-input.md](docs/steam-input.md) for the Steam Input setup.
- **Modifier presets.** DeckHand keeps WoW's gamepad modifier settings the
  way you set them, and re-applies them at every login.
- **Modifier indicator.** A small on-screen bar showing which of Shift,
  Ctrl and Alt are held.
- **Settings page.** Everything is under **Options → AddOns → DeckHand**,
  navigable with the gamepad. No typing needed.

On first install DeckHand adopts your current modifier settings, so
nothing changes until you pick a preset.

## Install

### Steam Deck (Decky Loader)

The DeckHand Decky plugin installs the add-on for you and keeps it updated.

1. Install [Decky Loader](https://decky.xyz) if you haven't.
2. Quick Access (`...`) → Decky → gear icon → **General → Developer Mode** on.
3. Open the new **Developer** tab → **Install Plugin From URL** and enter:
   `https://github.com/sajense/deckhand-wow/releases/latest/download/deckhand-decky.zip`
4. Open DeckHand in the Decky menu, check your WoW folder is listed, and
   press **Install**.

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

Everything below is also on the settings page. `/dh` on its own opens it.

| Command | What it does |
|---|---|
| `/dh` | Open the settings page |
| `/dh status` | Show current modifier setup |
| `/dh preset triggers` | L2 = Shift, R2 = Ctrl, grips add Alt and combos |
| `/dh preset grips` | Grips only, L2/R2 freed for normal bindings |
| `/dh preset blizzard` | WoW defaults (LT = Shift, LB = Ctrl) |
| `/dh set <shift\|ctrl\|alt> <button\|none>` | Set one modifier, e.g. `/dh set alt PADRSHOULDER` |
| `/dh manage on\|off` | Turn re-applying at login on or off |
| `/dh show` / `/dh hide` | Toggle the indicator |
| `/dh unlock` / `/dh lock` | Move or lock the indicator |
| `/dh scale <0.5-2>` | Indicator size |
| `/dh reset` | Reset the indicator position |

`/deckhand` works too.

## Roadmap

- Show the current modifier layer's spells on the gamepad action bar
- In-game settings panel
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
