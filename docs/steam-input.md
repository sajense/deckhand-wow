# Setting up the back grips

WoW can't see the Steam Deck's back grips (L4, L5, R4, R5) directly. Steam
Input turns each grip into a keyboard modifier, and DeckHand shows a grip bar
while that modifier is held.

Forever's own crossbar doesn't use Shift, Ctrl or Alt, so these don't clash
with L2/R2.

## Steam Input

1. In Game Mode, open WoW's page in your library (or the Battle.net shortcut
   you launch it from).
2. Press the controller icon → **Edit Layout** → **Back Grip Buttons**.
3. Set each grip to **Keyboard** and the key(s) below. For R5, open its
   settings (gear icon) → **Add extra command** to send both keys.
4. Save the layout, e.g. as "DeckHand".

| Grip | Sends        | Grip bar |
|------|--------------|----------|
| L4   | Left Shift   | L4 bar   |
| R4   | Left Ctrl    | R4 bar   |
| L5   | Left Alt     | L5 bar   |
| R5   | Shift + Ctrl | R5 bar   |

To check it worked: DeckHand's modifier indicator lights up SHIFT, CTRL or
ALT while you hold a grip.

## Filling the bars

1. Open **Options → AddOns → DeckHand** and tick **Show grip bars to set
   them up**. All four bars appear.
2. Open your spellbook and drag spells onto the slots with the touchscreen
   or trackpad. Items and macros work too. Drag a spell off a slot to remove it.
3. Untick **Show grip bars to set them up** to play.

## Playing

Hold a grip: its bar appears, laid out like a crossbar bar. The D-pad uses
the left diamond and A/B/X/Y the right one. Let go and the bar hides again.

## If something's off

- **The indicator doesn't light up:** the Steam Input layout isn't sending
  the key. Check the grip mapping and that the layout is active.
- **The indicator lights up, the bar shows, but buttons still use the
  crossbar:** WoW is giving the crossbar's bindings priority. Please report
  it; that's the first thing to check on a new setup.
- Changes to the grip bars can't be made in combat. They're applied when
  combat ends.
