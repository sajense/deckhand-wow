# Boilerdeck

<img src="docs/boilerdeck-logo.png" alt="Boilerdeck logo" width="160">

Quality-of-life add-on for playing World of Warcraft on the Steam Deck with
the gamepad UI. Built for WoW Forever's gamepad UI on the Steam Deck (Forever only).

Boilerdeck was called **DeckHand** until v0.4.18. See
[Coming from DeckHand](#coming-from-deckhand).

## Features

- **Back grip buttons.** L4, R4, L5 and R5 become four extra buttons beside
  the crossbar, each with four layers (alone, LT, RT, LT+RT): 16 more slots
  that work in combat. Put spells (any rank, or always the highest), macros
  or bag items on them with the D-pad. Grips show cooldowns, the cast
  animation, item counts, range and usability like the crossbar.
- **Macros on grips.** Any macro can go on a grip. To build macros with
  the gamepad, see [Knotwork](https://github.com/sajense/knotwork-wow),
  Boilerdeck's sister add-on (installed separately).
- **Steam Input template.** A ready-made layout with the grips sending
  F6-F9. The Decky plugin installs it, or you can set it up by hand (see
  [Setting up the grips without Decky](#setting-up-the-grips-without-decky)).
- **Grip tester.** Shows which grips WoW receives, to check the setup.
- **Add-on switches in Decky.** Turn any WoW add-on on or off without
  opening WoW.
- **Settings page.** Everything in game is under **Options → AddOns →
  Boilerdeck**, navigable with the gamepad.

Setup guide: [docs/steam-input.md](docs/steam-input.md).

## Install

### Steam Deck (Decky Loader)

The Boilerdeck Decky plugin installs the add-on for you and keeps it updated.

1. Install [Decky Loader](https://decky.xyz) if you haven't.
2. Quick Access (`...`) → Decky → gear icon → **General → Developer Mode** on.
3. Open the new **Developer** tab → **Install Plugin From URL** and enter:
   `https://github.com/sajense/boilerdeck-wow/releases/latest/download/boilerdeck-decky.zip`
4. Open Boilerdeck in the Decky menu, check your WoW folder is listed, and
   press **Install**.

**WoW add-ons** lists every add-on with an on/off switch. Turning one off
moves it to `Interface/AddOns.disabled`, so it's off for every character;
`/reload` in WoW to apply. Updates still reach a turned-off Boilerdeck.

**Back grips** installs Boilerdeck's Steam Input template into Steam's
template list.

With **Update automatically** on, the plugin updates installed copies of
the add-on whenever the Deck starts and a newer release exists, and offers
to update itself (Decky asks you to confirm). The panel also shows an
**Update Boilerdeck plugin** button whenever a newer plugin is out, so the
URL install is only needed once.

### Coming from DeckHand

Boilerdeck is DeckHand under a new name (another WoW Forever add-on is
called Deckhand). Your grips and settings come along:

- **Decky:** the DeckHand plugin can't update itself into a plugin with a
  new name, so install the **Boilerdeck** plugin from the URL above, then
  uninstall the DeckHand plugin (Decky → gear icon → Plugins). In the
  Boilerdeck panel, press **Install**: it replaces the DeckHand add-on
  folder, moves your grips and settings over for every character, and
  keeps it on or off as it was. Install the Steam Input template again
  from **Back grips**; it replaces DeckHand's in the Templates list (a
  layout you already applied keeps working).
- **By hand or from CurseForge:** install Boilerdeck next to DeckHand and
  log in. Boilerdeck sits out that session, turns DeckHand off for that
  character and asks you to `/reload`; your grips come along. Do this
  once on each character, then delete `Interface/AddOns/DeckHand`.
- The command is now `/bd` (or `/boilerdeck`) instead of `/dh`.

### Manually

Copy the `addon/Boilerdeck` folder into WoW's AddOns folder:

- **Steam Deck (Proton):** inside the Wine prefix of your Battle.net
  install, e.g.
  `.../pfx/drive_c/Program Files (x86)/World of Warcraft/_retail_/Interface/AddOns/`
- **macOS:** `/Applications/World of Warcraft/_retail_/Interface/AddOns/`
- **Windows:** `C:\Program Files (x86)\World of Warcraft\_retail_\Interface\AddOns\`

WoW Forever shares the retail AddOns folder.

### Setting up the grips without Decky

If you installed Boilerdeck by hand or from CurseForge, Steam still needs to
send F6-F9 from the back grips. Pick one:

**A. Set the grips in your own layout (Gaming Mode, no files).**

1. Open WoW's page in your Steam library (the Battle.net shortcut you
   start WoW from) and press the controller icon → **Edit Layout**.
2. Go to **Back Grips**.
3. Select **L4**, choose the **Keyboard** tab and press **F6**. Do the
   same for **R4 → F7**, **L5 → F8** and **R5 → F9**.
4. Back out to save.

**B. Install Boilerdeck's template (Desktop Mode).** This is the same file
the Decky plugin installs: a normal gamepad layout (left trackpad = D-pad,
right trackpad = mouse) with the grips on F6-F9.

1. Switch to Desktop Mode and open **Konsole**.
2. Run:

   ```sh
   mkdir -p ~/.local/share/Steam/controller_base/templates
   curl -L -o ~/.local/share/Steam/controller_base/templates/boilerdeck_wow_forever_neptune.vdf \
     https://github.com/sajense/boilerdeck-wow/releases/latest/download/boilerdeck_wow_forever_neptune.vdf
   ```

   Or download the file from the latest
   [release](https://github.com/sajense/boilerdeck-wow/releases/latest) and
   copy it into that folder (`.local` is hidden: press Ctrl+H in Dolphin).
3. Go back to Gaming Mode. On WoW's page, press the controller icon →
   **Edit Layout** → browse layouts → **Templates** → **Boilerdeck: WoW
   Forever (back grips F6-F9)**. If it isn't listed yet, restart Steam.

Either way, turn on the grip tester (`/bd show`) to check that WoW gets
the keys. More in [docs/steam-input.md](docs/steam-input.md).

## Commands

Everything is also on the settings page. `/bd` on its own opens it.

| Command | What it does |
|---|---|
| `/bd` | Open the settings page |
| `/bd setup` | Show or hide the grip setup grid |
| `/bd show` / `/bd hide` | Toggle the grip tester |
| `/bd unlock` / `/bd lock` | Move or lock the grip tester |
| `/bd reset` | Reset the grip tester position |

`/boilerdeck` works too.

## Roadmap

- Submit the Decky plugin to the Decky Plugin Store

## Releasing

Create a GitHub release with a tag like `v0.2.0`. The Release workflow
stamps that version into the add-on and attaches `Boilerdeck-addon.zip` and
`boilerdeck-decky.zip`. Decky installs pick it up on their next check.

Once CurseForge is set up, the same release is also uploaded there as a
WoW Forever file. See [docs/curseforge.md](docs/curseforge.md).

### Stable and preview releases

- **Stable:** a plain tag like `v0.6.0`. Everyone gets it.
- **Preview:** a tag with `beta` (or `alpha`) in it, like `v0.6.0-beta1`,
  and tick **Set as a pre-release** on GitHub.
  - Decky: only players who turned on **Preview releases** in the
    Boilerdeck panel get it (the plugin updates itself on that channel
    too). When `v0.6.0` comes out, they move to it, since a stable
    release is newer than its betas.
  - CurseForge: uploaded as a **Beta** (or **Alpha**) file, which players
    only get if they chose that release type in the CurseForge app.

Number previews so they sort: `-beta1`, `-beta2`, ... then the stable tag.

## Development

- `addon/Boilerdeck/` – the WoW add-on
- `addon/tests/` – headless tests with a mocked WoW API (`lua addon/tests/run.lua`, Lua 5.1)
- `decky/` – the Decky Loader plugin (Python backend in `main.py` and
  `py_modules/`, React panel in `src/`; tests: `cd decky && pytest`)
- `docs/` – setup guides

CI runs on every push:

- luacheck and the headless Lua tests
- an API check (`tools/check_api.py`) that every WoW function, method and
  event Boilerdeck uses exists in Blizzard's API docs and UI code for WoW
  Forever (from the [wow-ui-source](https://github.com/Gethe/wow-ui-source)
  mirror)
- the Python tests and a full Decky plugin build

The **API watch** workflow also runs the API check daily against the newest
docs, including whether `## Interface` in the TOC still matches the current
game version. If a patch breaks something it opens a GitHub issue.
