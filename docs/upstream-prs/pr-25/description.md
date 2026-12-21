# Upstream PR #25: Fix dragging and deleting stage layout items

Author: @merval

Source: https://github.com/Churchfront/churchfront-screens/pull/25

## Why

Dragging stage layout items could flicker or land inaccurately. Deleting a selected item could crash if an inspector control still held a binding to its old array index.

## What changed

- Track drags against the fixed canvas and save the final position or size on mouse release.
- Bind inspector controls by item ID so they can safely finish updating after an item is deleted.
- Add regression checks for inspector bindings after reordering and deletion.

## Verification

- Debug and release builds passed.
- All 15 design checks passed, including both new inspector checks.

Fixes #6.

