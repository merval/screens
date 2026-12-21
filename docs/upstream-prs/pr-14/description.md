# Upstream PR #14: fix: give every icon-only button a tooltip

Author: @santymrk2

Source: https://github.com/Churchfront/churchfront-screens/pull/14

## What

Twelve buttons are only an icon and have no `.help(...)`, so hovering them says nothing. Some of them delete things (a canvas, a mapping, a cue), which is where a tooltip matters most. Every other icon-only button in the app already has one.

| Where | Button | Tooltip |
|---|---|---|
| `ActionEditor` | ▲ / ▼ / ⊖ | Move this step up / down, Remove this step |
| `ControlSettingsView` | 🗑 on a mapping | Delete this mapping |
| `MediaEditor` | ▶ / ⏸ | Play / Pause the preview |
| `ScreenSetup` | 🗑 on a canvas | Delete this canvas; its screens go back to their own picture |
| `Settings` → `MasterDetail` | + / − | Add a timer (message, prop, …), Remove the selected one |
| `Settings` → timer cues, service times | ⊖ | Remove this cue / service time |
| `TimingEditor` | 🔍− / 🔍+ | Zoom out / Zoom in |

Found by scanning `Sources/CueScreens/UI` for buttons whose label is only `Image(systemName:)` and that have no `.help` (one-line and multi-line labels).

## Testing

- `swift build` succeeds locally (macOS 27.2, Swift 6.4).
- Text-only change to tooltips; no behaviour change.
