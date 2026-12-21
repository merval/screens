# Upstream PR #17: fix: centre the top bar's text and icons on their cap height

Author: @santymrk2

Source: https://github.com/Churchfront/churchfront-screens/pull/17

## Problem
In the top bar, neighbours visibly step up and down by a point or two. Capitals (SHOW EDIT SETUP, LOOK, NEXT, CLEAR ALL, the SCREENS label) sit about 1 pt above the bar's centre, and SF Symbols up to 1 pt below it, so in the Screens button the icon and its word don't line up.

## Cause
SwiftUI centres each piece's line box. A text's box keeps room for descenders, which capitals never use, so they sit high; a symbol's box follows its own baseline metrics and sits low.

## Fix
- `centeredOnCaps(_ size:)` in `Style.swift`: sets the vertical centre guide to the baseline minus half the cap height, so pieces centre on what's drawn.
- Applied to `Caps`, `LabelText`, `ModeSwitch`, Clear all, the SCREENS wordmark, the look name and the bar's icons.
- `HStack` and `Menu` centre their own box and don't pass a child's guide up, so the guide also goes on the stack in `PrimaryButton` and the clear buttons, and on the look `Menu`.

`Caps`, `LabelText` and `PrimaryButton` are shared, so their text is centred the same way everywhere they appear.

## Testing
Rendered the bar in Edit and Show modes before and after, and measured each element's ink against the bar's centre (1x pixels):

| | Before | After |
|---|---|---|
| Capitals: modes, LOOK, NEXT, CLEAR ALL, SCREENS | −1 | 0 |
| Look name, clear labels | −1 | 0 |
| Pane, monitors and Screens icons | +0.5 to +1 | 0 (±0.5) |
| 10 pt clear icons | +0.5 to +2 | unchanged |

The red line is the bar's centre.

**Edit mode**
![Top bar, Edit mode](https://raw.githubusercontent.com/santymrk2/churchfront-screens/pr-screenshots/topbar-edit.png)

**Show mode**
![Top bar, Show mode](https://raw.githubusercontent.com/santymrk2/churchfront-screens/pr-screenshots/topbar-show.png)

## Not changed
- The 10 pt clear icons keep their offset (up to 2 px for `text.alignleft`, whose lines sit low in the glyph). Their box is already centred on the cap height, so the guide doesn't move them; the rest is how each symbol is drawn.
- Figtree, the font `Signal.sans` asks for, isn't bundled, so on a Mac without it the UI falls back to the system font. Separate issue.

