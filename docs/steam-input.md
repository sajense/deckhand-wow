# Mapping the Steam Deck back grips

WoW can't see the back grips (L4, L5, R4, R5) directly. Steam Input has to
turn them into keyboard keys. WoW then treats those as real modifier keys,
and they work on gamepad buttons too, so pressing a grip together with A
triggers e.g. `ALT-PAD1`.

## Steps

1. In Game Mode, open WoW's page in your library (or the Battle.net shortcut
   you launch it from).
2. Press the controller icon → **Edit Layout** → **Back Grip Buttons**.
3. For each grip, pick **Keyboard** and choose the modifier key(s) below.
   To send more than one key from a single grip, open that grip's settings
   (gear icon) → **Add extra command**.
4. Save the layout, ideally under a name like "DeckHand".

## Suggested mapping (keep L2/R2 as modifiers)

Use DeckHand's `triggers` preset (`/dh preset triggers`): L2 = Shift,
R2 = Ctrl. The grips then add the modifiers L2/R2 can't reach:

| Grip | Sends        | Layer       |
|------|--------------|-------------|
| L4   | Alt          | ALT         |
| R4   | Alt + Shift  | ALT-SHIFT   |
| L5   | Alt + Ctrl   | CTRL-ALT    |
| R5   | Shift + Ctrl | CTRL-SHIFT  |

Together with L2/R2 that covers every layer: none, Shift, Ctrl, Alt, and
all their combinations (8 in total). Holding a grip together with L2 or R2
stacks too.

## Grips only (free up L2/R2)

Use `/dh preset grips`. Now no gamepad button emulates a modifier, and L2/R2
can be bound like any other button. Map the grips to:

| Grip | Sends        |
|------|--------------|
| L4   | Shift        |
| R4   | Ctrl         |
| L5   | Alt          |
| R5   | Shift + Ctrl |

## Binding spells

Open the normal key bindings menu and press the combo, e.g. hold L4 and
press A. WoW records it as `ALT-PAD1`. DeckHand's on-screen indicator
shows which modifiers WoW thinks you're holding, which is the quickest way
to check a grip is mapped right.

## Notes

- Alt is a common self-cast modifier. If you use Alt for self-cast, keep
  that in mind when picking which grip sends Alt.
- If a grip does nothing, check the indicator first. If it doesn't light
  up, the problem is in the Steam Input layout, not in WoW.
