# Upstream PR #16: fix: let long Settings sidebar titles wrap instead of cutting off

Author: @santymrk2

Source: https://github.com/Churchfront/churchfront-screens/pull/16

## What

Settings' sidebar rows use `.lineLimit(1)` and `.frame(height: 30)` in a 220 pt column, so the longest title is cut off: **"Timers, Messages, Ov…"**.

## Fix

`.lineLimit(2)` with `.fixedSize(horizontal: false, vertical: true)`, and the row's fixed height becomes `minHeight: 30` with a little vertical padding. Short titles look exactly as before; a long one takes a second line.

## Screenshots

Rendered from a debug build on a throwaway library (same view, same size, before and after):

| Before | After |
|---|---|
| ![before](https://raw.githubusercontent.com/santymrk2/churchfront-screens/pr-screenshots/sidebar-before.png) | ![after](https://raw.githubusercontent.com/santymrk2/churchfront-screens/pr-screenshots/sidebar-after.png) |

## Testing

- `swift build` succeeds locally (macOS 27.2, Swift 6.4).
- Screenshots above.
