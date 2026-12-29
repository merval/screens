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

Open `Screens.xcodeproj` (rather than `Package.swift`), then select the `Screens` scheme and `My Mac`.
The native macOS app target enables `ENABLE_DEBUG_DYLIB` for Debug builds so executable-target previews work.
Sources are shared with SwiftPM; adding a Swift file under `Sources/CueScreens` includes it in both builds.
The package exposes `ScreensSupport` for the app target’s existing bridge and identity modules.

Open one of these files, choose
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
| `UI/PlanningCenterImport.swift` | Planning Center import: Connected, Not connected, and Credentials unavailable |

Paths are relative to `Sources/CueScreens`. The `#Preview` blocks are at the bottom of each file.
Canvas automatically uses made-up content and an in-memory library; no scheme environment variables are needed.
Edits in focused component previews last until the preview process restarts. The complete-window preview is
visual-only; use its Show/Edit buttons to inspect those layouts. Live cues, outputs, migrations and startup
services are disabled in Canvas. Preview UI preferences use a separate defaults suite.

The shared scheme’s Run action sets `CUESCREENS_LIBRARY` to `$(PROJECT_TEMP_DIR)/Screens-Test-Library`,
a disposable library under DerivedData. New libraries start with all screen outputs set to None.
Keep those outputs at None when testing. Canvas uses its separate in-memory library regardless of this setting.
Build settings are available by selecting the blue Screens project, then **Targets → Screens → Build Settings**.
This project is for development; continue using `Tools/make_app.sh` for distributable bundles and connector packaging.
If a connector archive already exists, the Xcode build copies it into the app; it does not regenerate the archive.

Select one of the three named previews in `PlanningCenterImport.swift` to inspect connection states.
These debug fixtures use the same warning text as the real importer and never read saved credentials
or load services; credential setup stays in Settings, and service-loading actions are disabled in Canvas.

Wrap additional previews in `ScreensPreview { ... }` so sample state is ready before the view is constructed.
Window roots use `.screensContentArea()` to keep controls within the host's safe area.
Present app sheets and popovers with `.screensSheet(...)` and `.screensPopover(...)`;
these apply the same boundary automatically. Native split views also need
`.screensContentArea()` so they cannot extend controls underneath a title bar.
The boundary is a one-point separator, not a fixed title-bar height or page margin.
Keep page padding inside that boundary, and scroll overflowing content there.
Canvas uses the same boundary through `ScreensPreview`; native alerts and menus retain macOS layout.
`UI/SettingsPage.swift` defines the base Settings template and `SettingsPageLayout`
values for margins, width and spacing. Its fixed header owns the category, title and
optional trailing actions. Start a new page with sections directly in the template:

```swift
SettingsPage(page: .general) {
    SettingsCard(title: "Service") {
        Toggle("Enabled", isOn: $enabled)
    }
}
```

The default layout owns vertical scrolling and the section column. Use
`SettingsPage(page: .macros, layout: .contained) { ... }` for forms or editors that
already manage scrolling and need the remaining content area. Do not put another
scroll view inside the default layout. Supply optional header controls with the
`actions:` closure. Reusable content checks `settingsPageHosted` before drawing a
standalone header. A nested `SettingsPage` also honors this environment value: the
outer page owns the header while the inner page supplies its content layout. General,
Connections, and Library and Backups use the default scrolling layout and shared
`SettingsCard` sections. General’s `ScrollViewReader` wraps the page template so Settings
links can scroll to a card without introducing another scroll view. Other Settings
pages still use the contained layout until their sections are migrated.
The **Base Settings page** Canvas preview provides an isolated starting point.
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
