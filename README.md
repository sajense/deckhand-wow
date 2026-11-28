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

On first install DeckHand adopts your current modifier settings, so
nothing changes until you pick a preset.

## Install

Copy the `addon/DeckHand` folder into WoW's AddOns folder:

- **Steam Deck (Proton):** inside the Wine prefix of your Battle.net
  install, e.g.
  `.../pfx/drive_c/Program Files (x86)/World of Warcraft/_retail_/Interface/AddOns/`
- **macOS:** `/Applications/World of Warcraft/_retail_/Interface/AddOns/`
- **Windows:** `C:\Program Files (x86)\World of Warcraft\_retail_\Interface\AddOns\`

WoW Forever shares the retail AddOns folder.

## Commands

| Command | What it does |
|---|---|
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

- Decky Loader plugin that installs and updates the add-on on the Deck
- Show the current modifier layer's spells on the gamepad action bar
- In-game settings panel

## Repo layout

- `addon/DeckHand/` – the WoW add-on
- `docs/` – setup guides
- `decky/` – Decky Loader plugin (planned)
