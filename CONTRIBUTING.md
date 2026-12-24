# Contributing to Screens

Thanks for helping. Screens runs the screens in real church services, so changes are judged first by
whether they are safe to run on a Sunday morning.

## Getting set up

You need Xcode 26 or the matching Command Line Tools (Swift 6.2, macOS 26 SDK) to build. The app itself runs on macOS 14 and
later; features that need macOS 26 (hearing the guide track, timing slides from audio) switch off on older systems.

```sh
swift build                      # debug build, self-tests included
Tools/make_app.sh debug          # makes "Release/Screens.app"
```

Blackmagic DeckLink output needs Blackmagic's Desktop Video SDK headers, which can't be included here. See
`Vendor/DeckLinkSDK/README.md`. Everything else builds without them.

Always run development copies against a throwaway library, so your own library and outputs are never touched:

```sh
CUESCREENS_LIBRARY=/tmp/screens-test "$(swift build --show-bin-path)/CueScreens"
```

In a test library, set every screen's output to None so no display or video device gets taken over.

## Designing with Xcode Canvas

Select the `CueScreens` scheme and `My Mac` in Xcode. Open one of these files, choose
**Editor → Canvas**, and click **Resume** or **Restart**:

| File | Preview |
| --- | --- |
| `UI/Workspace.swift` | Complete window, with Canvas controls to switch Show/Edit |
| `UI/SlideGrid.swift` | A song's slide grid |
| `UI/Editor.swift` | Slide editor |
| `UI/ThemePicker.swift` | Theme chooser and formatting options |
| `UI/DesignWindow.swift` | Theme designer |
| `UI/StageLayoutEditor.swift` | Stage layout editor |
| `Render/SlideRender.swift` | Audience slide |
| `UI/Kit.swift` | Common controls |

Paths are relative to `Sources/CueScreens`. The `#Preview` blocks are at the bottom of each file.
Canvas automatically uses made-up content and an in-memory library; no scheme environment variables are needed.
Edits in focused component previews last until the preview process restarts. The complete-window preview is
visual-only; use its Show/Edit buttons to inspect those layouts. Live cues, outputs, migrations and startup
services are disabled in Canvas. Preview UI preferences use a separate defaults suite.

Wrap additional previews in `ScreensPreview { ... }` so sample state is ready before the view is constructed.
The isolated preview smoke test also captures component images:

```sh
mkdir -p /tmp/screens-preview-test
XCODE_RUNNING_FOR_PREVIEWS=1 CUESCREENS_PREVIEWTEST=/tmp/screens-preview-test/report.json \
  "$(swift build --show-bin-path)/CueScreens"
```

## Tests

The app's self-tests live in `Sources/CueScreens/SelfTests`. They are compiled into debug builds only and each one
runs when its `CUESCREENS_<NAME>TEST` variable is set. The runner opens a debug copy on a throwaway library, collects
the report and prints what failed:

```sh
Tools/dev/run_selftests.sh               # the main regression suite (BUGFIX)
```

The other suites in that folder are older and narrower; each file's header says how it is run.

Add a check for every bug you fix and every behaviour you add, in the suite closest to it. Use public-domain or
made-up text in tests, never real song lyrics.

## Making a change

1. Open an issue first for anything larger than a small fix, so we can agree on the approach.
2. Keep a pull request to one change. Describe what it does and how you tested it.
3. Make sure `swift build` and `swift build -c release` both succeed and the self-tests pass.
4. Add a line to `CHANGELOG.md` under Unreleased.

### Code style

- Follow the code around you: SwiftUI and AppKit, `@MainActor` for anything that touches the library or the UI.
- Comments say what the code does and why, in plain sentences. Leave out names, dates and ticket numbers.
- What users see uses the app's own words (Show, Edit, Stream, Setup; looks, overlays, canvases).
- Anything that listens on the network or sends to another computer is off in a new library, goes through
  `NetAccess`, and can't be switched on by the Claude connector.

### Working with other companies' software

Build only from our own ideas and public information. Integrations use only what another company publishes for that
purpose (documented APIs, file formats a church owns and exports). Never copy code, text, icons or layouts from
another app, read files inside another app's bundle or sandbox, or use private or undocumented interfaces. If a
change seems to need any of that, open an issue and ask first.

## License

By contributing you agree that your contribution is licensed under the Apache License 2.0 (see `LICENSE`).
