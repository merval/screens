# Upstream PR #12: fix: keep display tiles inside their place in Devices

Author: @santymrk2

Source: https://github.com/Churchfront/churchfront-screens/pull/12

## What

Setup → Video outputs → Devices → Displays: with three displays (two side by side, one below), the tiles overlap each other and badges/text are covered.

`arrangement` sizes each tile to its display drawn to scale inside a 150 pt tall area (`.frame(width: r.width - 6, height: r.height - 6)`), which with a stacked arrangement is roughly 140 × 75 pt. The tile's contents (28 pt number, name, resolution, screen badges, padding) need about 110 pt. The `Menu` label is drawn at its ideal size regardless of that frame, so tiles spill out of their spot and cover the neighbouring display. All tiles end up the same size whatever the display's real size.

## Fix

- Pass the tile size into `displayTile` and apply the frame to the label, so its contents get the real size.
- `ViewThatFits`: full details → number + screen badges → number only.
- Clip to the tile's rounded rect, and put name and resolution in a tooltip so nothing is lost.

## Testing

- Reported by a user with three displays (two 1920 × 1080 + built-in Retina): tiles overlapped as described.
- UI change, no self-test. I did not build or try it locally; please check with 1, 2 and 3 displays, including one under the others.
