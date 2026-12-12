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
   *Miscellaneous*) and a license (the Decky plugin is BSD-3-Clause), and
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

> Boilerdeck turns the Steam Deck's four back grips into extra buttons
> beside WoW Forever's gamepad crossbar.
>
> **16 more slots.** L4, R4, L5 and R5 each have four layers: alone, with
> LT, with RT, and with LT+RT. They work in combat like the crossbar's
> own buttons.
>
> **Spells, macros and bag items.** Put any spell on a grip, either a
> fixed rank or always your highest, as well as macros and usable bag
> items. Set them up with the D-pad in the Boilerdeck window: pick a slot,
> then a spell. No keyboard needed.
>
> **Looks and acts like the crossbar.** Grips use the crossbar's own
> art, button press look, cooldown swipe, cast animation, item counts,
> range and usability colours, proc glow and tooltips. They follow spell
> overrides, and a stealth spell cancels stealth when pressed again.
>
> **Made for the Steam Deck.** Steam Input sends F6–F9 from the grips.
> Set that up in your own controller layout, or use Boilerdeck's ready-made
> template: the companion Decky plugin installs it (and keeps the add-on
> updated), or you can copy it in by hand. The steps are in the README on
> GitHub. There's also a grip tester for checking the setup.
>
> **Settings** are under Options → AddOns → Boilerdeck and work with the
> gamepad. `/bd` opens them.
>
> Boilerdeck was called DeckHand until v0.4.18. Your grips and settings
> carry over (see "Coming from DeckHand" on GitHub).
>
> Want to build macros with the gamepad too? See Boilerdeck's sister add-on
> **Knotwork**.
>
> WoW Forever only. Source and the Decky plugin:
> <https://github.com/sajense/boilerdeck-wow>
