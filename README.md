# DeckHand

Quality-of-life add-on for playing World of Warcraft on the Steam Deck with
the gamepad UI. Built for WoW Forever's gamepad UI on the Steam Deck (Forever only).

## Features

- **Back grip buttons.** L4, R4, L5 and R5 become four extra buttons beside
  the crossbar, each with four layers (alone, LT, RT, LT+RT): 16 more slots
  that work in combat. Put spells (any rank, or always the highest), macros
  or bag items on them with the D-pad. Grips show cooldowns, the cast
  animation, item counts, range and usability like the crossbar.
- **Macros on grips.** Any macro can go on a grip. To build macros with
  the gamepad, see [Knotwork](https://github.com/sajense/knotwork-wow),
  DeckHand's sister add-on (installed separately).
- **Steam Input template.** A ready-made layout with the grips sending
  F6-F9. The Decky plugin installs it, or you can set it up by hand (see
  [Setting up the grips without Decky](#setting-up-the-grips-without-decky)).
- **Grip tester.** Shows which grips WoW receives, to check the setup.
- **Add-on switches in Decky.** Turn any WoW add-on on or off without
  opening WoW.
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

Copy the `addon/DeckHandSteam` folder into WoW's AddOns folder:

- **Steam Deck (Proton):** inside the Wine prefix of your Battle.net
  install, e.g.
  `.../pfx/drive_c/Program Files (x86)/World of Warcraft/_retail_/Interface/AddOns/`
- **macOS:** `/Applications/World of Warcraft/_retail_/Interface/AddOns/`
- **Windows:** `C:\Program Files (x86)\World of Warcraft\_retail_\Interface\AddOns\`

WoW Forever shares the retail AddOns folder.

**About the folder name.** In game it's called DeckHand, but its folder is
`DeckHandSteam`: another WoW Forever add-on uses the folder `Deckhand`, and
Windows sees the two as the same folder. Until v0.4.18 the folder was
`DeckHand`. Updating carries your grips and settings over: the Decky
plugin moves them for every character and removes the old folder. A
hand-installed copy hands them over in game instead: each character asks
you to `/reload` once at its first login. When all your characters have
done that, you can delete the old `Interface/AddOns/DeckHand` folder.

### Setting up the grips without Decky

If you installed DeckHand by hand or from CurseForge, Steam still needs to
send F6-F9 from the back grips. Pick one:

**A. Set the grips in your own layout (Gaming Mode, no files).**

1. Open WoW's page in your Steam library (the Battle.net shortcut you
   start WoW from) and press the controller icon → **Edit Layout**.
2. Go to **Back Grips**.
3. Select **L4**, choose the **Keyboard** tab and press **F6**. Do the
   same for **R4 → F7**, **L5 → F8** and **R5 → F9**.
4. Back out to save.

**B. Install DeckHand's template (Desktop Mode).** This is the same file
the Decky plugin installs: a normal gamepad layout (left trackpad = D-pad,
right trackpad = mouse) with the grips on F6-F9.

1. Switch to Desktop Mode and open **Konsole**.
2. Run:

   ```sh
   mkdir -p ~/.local/share/Steam/controller_base/templates
   curl -L -o ~/.local/share/Steam/controller_base/templates/deckhand_wow_forever_neptune.vdf \
     https://github.com/sajense/deckhand-wow/releases/latest/download/deckhand_wow_forever_neptune.vdf
   ```

   Or download the file from the latest
   [release](https://github.com/sajense/deckhand-wow/releases/latest) and
   copy it into that folder (`.local` is hidden: press Ctrl+H in Dolphin).
3. Go back to Gaming Mode. On WoW's page, press the controller icon →
   **Edit Layout** → browse layouts → **Templates** → **DeckHand: WoW
   Forever (back grips F6-F9)**. If it isn't listed yet, restart Steam.

Either way, turn on the grip tester (`/dh show`) to check that WoW gets
the keys. More in [docs/steam-input.md](docs/steam-input.md).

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

Once CurseForge is set up, the same release is also uploaded there as a
WoW Forever file. See [docs/curseforge.md](docs/curseforge.md).

## Development

- `addon/DeckHandSteam/` – the WoW add-on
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
