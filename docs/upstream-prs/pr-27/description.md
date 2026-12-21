# Upstream PR #27: fix: keep the operator's display free when outputs would cover every display

Author: @santymrk2

Source: https://github.com/Churchfront/churchfront-screens/pull/27

## What happens

A screen can be sent to the Mac's own display (Screen Setup warns: "Use the screen you're working on?"). A common setup: Front Screens on a projector, Stage on the laptop's built-in display, and the operator on a third monitor.

When the app is opened with only the laptop (at home, before plugging in), Stage still finds its display and takes it over. The output window sits above the menu bar and the Dock and hides the pointer, so the operator's only display is covered and they can't use the app. The warning is only shown when the display is assigned, never at launch.

## Fix

`OutputWindows.sync` now leaves one display for the operator. When the outputs would cover **every** connected display, the one the operator works on stays free.

- With enough displays, nothing changes.
- The operator can still cover it on purpose:
  - Screens > Reopen Output Windows
  - "Use this display" in Screen Setup
- That choice lasts until the displays change, so unplugging the other monitors protects the operator again.
- Screen Setup marks the held screen "(waiting)" and says how to show it anyway.

## Tests

`operatorDisplaySpared` checks the rule in the BUGFIX suite:

- a laptop alone
- every display covered
- a display left free
- the operator asked to cover it
- no outputs

BUGFIX: 220 of 220 passed.

Not tested with real displays plugged and unplugged.

