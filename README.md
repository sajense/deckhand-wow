# Boilerdeck

<img src="docs/boilerdeck-logo.png" alt="Boilerdeck logo" width="160">

Quality-of-life add-on for playing World of Warcraft on the Steam Deck with
the gamepad UI. Built for WoW Forever's gamepad UI on the Steam Deck (Forever only).

## Features

- **Back grip buttons.** L4, R4, L5 and R5 become four extra buttons beside
  the crossbar, each with four layers (alone, LT, RT, LT+RT): 16 more slots
  that work in combat. Put spells (any rank, or always the highest), macros
  or bag items on them with the D-pad. Grips show cooldowns, the cast
  animation, item counts, range and usability like the crossbar.
- **Macros on grips.** Any macro can go on a grip.
- **Steam Input template.** A ready-made layout with the grips sending
  F6-F9. The Decky plugin installs it, or you can set it up by hand (see
  [Setting up the grips without Decky](#setting-up-the-grips-without-decky)).
- **Grip tester.** Shows which grips WoW receives, to check the setup.
- **Add-on switches in Decky.** Turn any WoW add-on on or off without
  opening WoW.
- **Settings page.** Everything in game is under **Options → AddOns →
  Boilerdeck**, navigable with the gamepad.

Setup guide: [docs/steam-input.md](docs/steam-input.md).

## Screenshots

| | |
|---|---|
| <a href="docs/screenshots/shot-01-options.jpg"><img src="docs/screenshots/shot-01-options.jpg" alt="Settings page under Options → AddOns" width="400"></a><br>Settings page under Options → AddOns | <a href="docs/screenshots/shot-02-grip-setup.jpg"><img src="docs/screenshots/shot-02-grip-setup.jpg" alt="Grip setup: pick a slot, then a spell" width="400"></a><br>Grip setup: pick a slot, then a spell |
| <a href="docs/screenshots/shot-03-grip-setup-picker.jpg"><img src="docs/screenshots/shot-03-grip-setup-picker.jpg" alt="Spells, macros or bag items" width="400"></a><br>Spells, macros or bag items | <a href="docs/screenshots/shot-04-back-grips.jpg"><img src="docs/screenshots/shot-04-back-grips.jpg" alt="Back grips beside the crossbar" width="400"></a><br>Back grips beside the crossbar |
| <a href="docs/screenshots/shot-05-rt-layer.jpg"><img src="docs/screenshots/shot-05-rt-layer.jpg" alt="Hold RT for another layer" width="400"></a><br>Hold RT for another layer | <a href="docs/screenshots/shot-06-in-combat.jpg"><img src="docs/screenshots/shot-06-in-combat.jpg" alt="Cooldowns, range and counts in combat" width="400"></a><br>Cooldowns, range and counts in combat |
| <a href="docs/screenshots/shot-07-questing.jpg"><img src="docs/screenshots/shot-07-questing.jpg" alt="Out in the world" width="400"></a><br>Out in the world |   |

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

## License

Copyright (c) 2026 sajense. All rights reserved. You may install and use
Boilerdeck for personal use; anything else needs permission. See
[LICENSE](LICENSE).
