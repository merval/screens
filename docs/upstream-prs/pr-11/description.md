# Upstream PR #11: fix: stop stage layout items jittering while dragged

Author: @santymrk2

Source: https://github.com/Churchfront/churchfront-screens/pull/11

## What

In the stage layout editor, dragging an item (current slide text, a screen, a clock…) or its resize corner makes the box vibrate, jump between spots and flicker.

`StageLayoutEditor.itemView` attaches `DragGesture(minimumDistance: 1)` with the default `.local` coordinate space, and then places the item with `.offset(x: box.x * s, y: box.y * s)`. The item's local space moves with that offset, so every `onChanged` that moves the box also shifts the frame the next `translation` is measured in. The translation feeds back on itself, and snapping to edges/centre amplifies it into jumps between snap targets. The resize handle has the same problem.

## Fix

Name a coordinate space on the canvas (`.coordinateSpace(name: "stageCanvas")`) and measure both drags in it, the same approach `CanvasEditor` uses with `slideCanvas`. No change to the move/resize/snap math.

## Testing

- Reported by a user editing a stage layout: dragging any item flickered.
- UI change: no self-test covers gestures. I did not build or try it locally; please check by dragging and resizing an item in Setup → stage layouts, with and without Option.
- `DesignWindow`'s theme text box uses a similar unnamed-space drag; not reported, so left alone here.
