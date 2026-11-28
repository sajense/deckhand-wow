# Setting up the back grips

WoW can't see the Steam Deck's back grips (L4, R4, L5, R5). Steam Input turns
them into keyboard keys, and the DeckHand add-on turns those keys into four
extra buttons with trigger layers:

| Grip | Key | Alone | + LT | + RT | + LT + RT |
|------|-----|-------|------|------|-----------|
| L4   | F13 | slot  | slot | slot | slot      |
| R4   | F14 | slot  | slot | slot | slot      |
| L5   | F15 | slot  | slot | slot | slot      |
| R5   | F16 | slot  | slot | slot | slot      |

That's 16 extra slots next to the crossbar. L2/R2 keep working as usual.

## 1. Install the Steam Input template (Decky)

1. Open the DeckHand panel in the Decky menu.
2. Under **Back grips**, press **Install template**.
3. Open WoW's controller settings (the controller icon on the Battle.net
   shortcut) → **Edit Layout** → browse layouts → **Templates** →
   **DeckHand: WoW Forever**.

The template is a normal gamepad (left trackpad = D-pad, right trackpad =
mouse) with the grips sending F13-F16. You can change anything else in it
afterwards; just keep the grips on F13-F16.

Without Decky: in your existing layout, set each grip to **Keyboard** and the
key from the table above.

## 2. Check the grips reach WoW

DeckHand's **grip tester** (on by default) lights up L4, R4, L5 and R5 while
held and shows the last key WoW received. If nothing lights up, the layout
isn't active or the grips aren't sending F13-F16.

## 3. Put spells on the grips

1. Options → AddOns → DeckHand → tick **Show grip setup** (or `/dh setup`).
2. Open your spellbook and drag spells, items or macros onto the grid with
   the touchscreen or trackpad. Columns are the layers: alone, LT, RT, LT+RT.
3. Drag a spell off a slot to clear it.
4. Untick **Show grip setup**.

## Playing

The four grip buttons are attached to the crossbar (L4/L5 on its left,
R4/R5 on its right) in the same round style, so they show, hide, move and
scale with it, compact mode included. They show the spell for the triggers
you're holding. Press a grip alone, or while holding LT, RT or both,
to use that layer. It works in combat. Grip slots can only be changed out of
combat.

## Settings

Options → AddOns → DeckHand: turn the grips on or off, change the space
between them and the crossbar, move them up or down, or resize them. You can also hide the
grip tester once everything works.
