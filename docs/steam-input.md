# Setting up the back grips

WoW can't see the Steam Deck's back grips (L4, R4, L5, R5). Steam Input turns
them into keyboard keys, and the Boilerdeck add-on turns those keys into four
extra buttons with trigger layers:

| Grip | Key | Alone | + LT | + RT | + LT + RT |
|------|-----|-------|------|------|-----------|
| L4   | F6 | slot  | slot | slot | slot      |
| R4   | F7 | slot  | slot | slot | slot      |
| L5   | F8 | slot  | slot | slot | slot      |
| R5   | F9 | slot  | slot | slot | slot      |

That's 16 extra slots next to the crossbar. L2/R2 keep working as usual.

## 1. Install the Steam Input template (Decky)

1. Open the Boilerdeck panel in the Decky menu.
2. Under **Back grips**, press **Install template**.
3. Open WoW's controller settings (the controller icon on the Battle.net
   shortcut) → **Edit Layout** → browse layouts → **Templates** →
   **Boilerdeck: WoW Forever**.

The template is a normal gamepad (left trackpad = D-pad, right trackpad =
mouse) with the grips sending F6-F9. You can change anything else in it
afterwards; just keep the grips on F6-F9.

Without Decky (installed by hand or from CurseForge), either set the grips
in your own layout or copy the template file in yourself. Both ways are
step by step in the README:
[Setting up the grips without Decky](../README.md#setting-up-the-grips-without-decky).

## 2. Check the grips reach WoW

Turn on Boilerdeck's **grip tester** (Options → AddOns → Boilerdeck → Show grip
tester, or `/bd show`). It lights up L4, R4, L5 and R5 while
held and shows the last key WoW received. If nothing lights up, the layout
isn't active or the grips aren't sending F6-F9.

## 3. Put spells on the grips

1. Options → AddOns → Boilerdeck → tick **Show grip setup** (or `/bd setup`).
2. Pick a slot in the grid: move with the **D-pad** and press **A**, or tap
   it. Rows are the grips, columns the layers: alone, LT, RT, LT+RT. The
   selected slot gets a highlighted border.
3. On the right, choose **Spells**, **Macros** or **Bag items** in the
   dropdown, then pick one the same way (`<` `>` for more pages). It goes
   on the selected slot, and the slot stays selected so you can change
   it again. **B** closes the panel.
4. **Clear slot** empties the selected slot. **Done** closes the panel.

A bag item stays on its grip when you run out: it shows 0 and dims, like
on the crossbar. Macros are found by name: editing one (e.g. in
Knotwork) keeps it on the grip, but after renaming or deleting it the grip
does nothing until you put the macro on it again.

**Spell ranks.** WoW Forever doesn't move new ranks onto bars for mana
users, but grips do: each grip spell follows the highest rank you know, and
switches when you train a new one (you'll see a chat message).

Spells with several ranks pop out their ranks, highest first (each
rank's tooltip says which it is). The highest follows new ranks; picking
a lower rank pins it there (downranking). **Pin rank** / **Unpin rank**
on the selected slot switches between the two later.

Spells that pop out in the spellbook (flyouts, e.g. portals) are listed one
by one.

The panel uses Forever's own gamepad window navigation, like Blizzard's
windows. Dragging still works for anything that is on the cursor.

With the grip tester on, it shows what each press did, e.g.
`L4 (LT): Fireball (Rank 3)` or `R5: empty`. Turn it off again once
everything works.

Grip spells are saved **per character**; position and size are shared by
all your characters.

## Playing

The four grip buttons are attached to the crossbar (L4/L5 on its left,
R4/R5 on its right) in the same square style as the D-pad buttons, so they show, hide, move and
scale with it, compact mode included. They show the spell for the triggers
you're holding. Press a grip alone, or while holding LT, RT or both,
to use that layer. It works in combat. Grip slots can only be changed out of
combat.

## Settings

Options → AddOns → Boilerdeck: turn the grips on or off, change the space
between them and the crossbar, move them up or down, or resize them. You can also hide the
grip tester (it's off by default).
