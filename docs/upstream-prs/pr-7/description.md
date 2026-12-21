# Upstream PR #7: fix: don't crash on stage screens that share a name

Author: @santymrk2

Source: https://github.com/Churchfront/churchfront-screens/pull/7

## What

`AssistantTools.liveState()` builds the `stage_layouts` summary with `Dictionary(uniqueKeysWithValues:)` keyed by **screen name**. Swift traps on a duplicate key, and screen names aren't unique:

- `Programmer.addScreen()` names every new screen "New screen".
- Screen Setup names stage screens "Stage \(count + 1)", so deleting "Stage 1" and adding another gives two "Stage 2".

With two stage screens that share a name and have a stage layout, any call that reads `liveState()` (`get_now`, the `live` tool, the connector status) crashes the app, possibly mid-service.

## Fix

Use `Dictionary(_:uniquingKeysWith:)` keeping the first, the same pattern the rest of the codebase uses (`Store.swift`, `SlideMove.swift`, `ChangeLog.swift`).

## Testing

- Added `stageNames.summaryKept` to the BUGFIX suite: two stage screens named the same, then `liveState()`; before the fix the suite run traps here.
- Confirmed the trap in isolation: `Dictionary(uniqueKeysWithValues: [("New screen", 1), ("New screen", 2)])` → `Fatal error: Duplicate values for key`.
- I did not run `swift build` or the self-tests locally; CI runs both on this PR.
