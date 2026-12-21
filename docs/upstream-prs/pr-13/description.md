# Upstream PR #13: fix: tidy the message and text style editor layout

Author: @santymrk2

Source: https://github.com/Churchfront/churchfront-screens/pull/13

## What

Edit → Messages, editing a message's style:

1. **"Across" and "Down" break one letter per line.** In `TextStyleEditor` each segmented `Picker` has `.frame(width: 220)`. On macOS that width holds the label *and* the three segments, so the label is squeezed to one character wide and wraps letter by letter.
2. **W shows "1.920".** `BoxEditor` formats X/Y/W/H with `.number`, which uses the locale's grouping separator. In Spanish (and German, Portuguese, …) that's a dot, so 1920 reads like a decimal. `Programmer.swift` and `ScreenSetup.swift` already use `.grouping(.never)` for pixel sizes.

## Fix

1. `.fixedSize()` instead of the fixed 220 pt width on both pickers, so label and segments take their natural size.
2. `.grouping(.never)` on `BoxEditor`'s fields. This also affects the other places that use `BoxEditor`, which is intended.

## Testing

- Reported by a user with a Spanish macOS locale, with a screenshot of both problems.
- UI change, no self-test. I did not build or try it locally; please check Messages and the other `TextStyleEditor` and `BoxEditor` users at a narrow window width.
