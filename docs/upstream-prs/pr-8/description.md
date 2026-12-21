# Upstream PR #8: fix: don't crash formatting a huge or non-finite timer value

Author: @santymrk2

Source: https://github.com/Churchfront/churchfront-screens/pull/8

## What

`Live.format(seconds:)` does `Int(abs(seconds).rounded(.down))`, which traps when the value is past `Int.max` (~9.2e18) or is NaN/infinity.

A countdown's duration comes from free input:
- Settings → Timers: `TextField("Minutes", value: …, format: .number)` then `duration = minutes * 60`.
- The assistant's timer tool: `t.duration = m * 60` from any number.

Type `999999999999999999` minutes and the app crashes as soon as anything formats that timer (Clock panel, `Counts down …` label, stage display, web remote `/api/status`, text tokens). The value is saved in show.json, so the crash repeats on every launch.

## Fix

Clamp to 1e12 seconds and show `0:00` for a non-finite value. Normal values format exactly as before.

## Testing

- Added `timerFormat.huge`, `timerFormat.notANumber` and `timerFormat.usual` to the BUGFIX suite.
- Ran the patched function body in a standalone Swift script: `1e20` → `277777777:46:40`, `nan`/`inf` → `0:00`, `3725` → `1:02:05`, `-65` → `-1:05`. The original traps on `1e19` (`Double value cannot be converted to Int because the result would be greater than Int.max`).
- I did not run `swift build` or the self-tests locally; CI runs both on this PR.
- The CHANGELOG line will conflict with the other open fix PRs under Unreleased; trivial to resolve.
