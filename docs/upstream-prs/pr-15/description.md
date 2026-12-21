# Upstream PR #15: fix: cap how wide the Screen Setup window can grow

Author: @santymrk2

Source: https://github.com/Churchfront/churchfront-screens/pull/15

## Problem
The Screen Setup window could be stretched as wide as the screen. The page inside is capped at 980 pt (`ScreenSetupView`), so everything past that was empty dark space.

## Fix
`App.swift`, Screen Setup window:
- `.frame(maxWidth: .infinity, maxHeight: .infinity)` so the page fills the window. Without it, `.windowResizability(.contentSize)` lays the ScrollView out at its ideal width, centred, with empty bands on both sides (that was the first version of this PR).
- `.frame(minWidth: 860, maxWidth: 980, minHeight: 640)` + `.windowResizability(.contentSize)`: the window stops at 980 pt, the same cap as the page (at 1000 pt the page sat centred with a 10 pt band on each side). Height stays free, so more screens fit without scrolling.
- `.defaultSize(width: 980, height: 820)`.

## Testing
Manual: open Screen Setup, drag the right edge. It stops at 980 pt and the content goes edge to edge at every width between 860 and 980.

