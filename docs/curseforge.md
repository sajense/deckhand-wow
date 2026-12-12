# Publishing Boilerdeck on CurseForge

Once this is set up, every GitHub release also uploads Boilerdeck to
CurseForge as a **WoW Forever** file. The Release workflow's
"Upload to CurseForge" job uses
[BigWigsMods/packager](https://github.com/BigWigsMods/packager):

- `.pkgmeta` turns `addon/Boilerdeck` into the zip's `Boilerdeck` folder and
  leaves the Decky plugin, tests, tools and docs out.
- `## Interface: 16001` in the TOC makes it a Forever file. The packager
  maps 16xxx to Forever.
- `## Version: @project-version@` is filled in with the release tag.
- The changelog on CurseForge is the GitHub release's notes, so write
  them for players.
- A tag with `beta` or `alpha` in it (like `v0.6.0-beta1`) is uploaded as
  a Beta or Alpha file; anything else as a Release. See "Stable and
  preview releases" in the README.

Until the project ID and token below are set, the job just skips, so
GitHub releases and the Decky plugin work as before.

## One-time setup

1. **Create the project.** Sign up as a mod author at
   <https://authors.curseforge.com/> if you haven't, then create a new
   World of Warcraft add-on project called **Boilerdeck**. Use the summary
   and description below, pick a category (e.g. *Action Bars* or
   *Miscellaneous*) and the license **All Rights Reserved** (see `LICENSE`), and
   upload the logo (`docs/boilerdeck-logo-400.png`, or the full-size
   `docs/boilerdeck-logo.png`).
2. **Note the project ID.** It's in the *About Project* box on the
   project's page.
3. **Make an API token.** In your CurseForge account settings, open
   *API tokens* and create one, e.g. "Boilerdeck GitHub".
4. **Give both to GitHub.** In the repo on GitHub, go to Settings → Secrets
   and variables → Actions:
   - **Secrets** tab: new secret `CF_API_TOKEN` with the token.
   - **Variables** tab: new variable `CURSEFORGE_PROJECT_ID` with the
     project ID.
5. **Publish a release** as usual. The "Upload to CurseForge" job uploads
   the add-on. To upload an existing release, run the Release workflow by
   hand with its tag (Actions → Release → Run workflow).

## Project page text

**Summary** (one line):

> Steam Deck back grips (L4/R4/L5/R5) as extra buttons with LT/RT layers, for WoW Forever's gamepad UI.

**Description:**

> # Boilerdeck
>
> **Four more buttons for WoW Forever on the Steam Deck.**
>
> The Steam Deck has four back grips, L4, R4, L5 and R5, that the game
> never uses. Boilerdeck turns them into real action buttons that sit
> right beside the gamepad crossbar and look and behave just like it.
>
> ## 16 extra slots
>
> Each grip has four layers: on its own, with LT, with RT, and with
> LT + RT. That's 16 more spells, macros or items within reach of your
> fingers, and they work in combat like any other button.
>
> ## Feels like part of the game
>
> - The crossbar's own button art, press-down look and cast animation
> - Cooldown swipes, charges and item counts (a potion you run out of
>   stays on its grip and shows 0)
> - Out of range and not usable colours, just like the crossbar
> - Proc glows, active and equipped highlights, and tooltips
> - Spells that change while something is active follow along, and
>   pressing Stealth again cancels it
>
> ## Set up with the D-pad
>
> Open the Boilerdeck window, pick a slot, then pick a spell, macro or
> bag item. No keyboard needed. Spells with ranks let you choose: always
> your highest rank, or pin a lower one for downranking. Your grips are
> saved per character.
>
> ## Getting the grips to WoW
>
> Steam Input sends F6 to F9 from the back grips, and Boilerdeck listens
> for those keys. Set it up in a minute:
>
> - **Easiest:** the free Boilerdeck Decky plugin installs a ready-made
>   Steam Input template and keeps the add-on up to date.
> - **By hand:** in your controller layout, set L4, R4, L5 and R5 to
>   F6, F7, F8 and F9. The README on GitHub walks you through it.
>
> A built-in grip tester shows each grip light up as you press it, so
> you can check that everything is connected.
>
> ## Settings
>
> Everything is under **Options → AddOns → Boilerdeck** and works with
> the gamepad. You can also type `/bd`.
>
> ## Requirements
>
> - World of Warcraft: Forever, with the gamepad UI
> - A Steam Deck, or any controller whose extra buttons Steam Input can
>   send as F6 to F9
>
> Source, the Decky plugin and setup guides:
> <https://github.com/sajense/boilerdeck-wow>
