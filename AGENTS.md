# Screens

Instructions for coding agents working in this repository. Screens is independently maintained at [merval/screens](https://github.com/merval/screens), based on [Churchfront Screens](https://github.com/Churchfront/churchfront-screens).

## Clean-room rule (read before any work)

Build from original work, public information, and properly licensed source. Preserve upstream attribution and license notices when adapting existing code.

Never:

- Open, unpack, decompile, disassemble, class-dump or read files inside another company's app bundle (strings and localization files, nibs, assets, frameworks, plists), even when the app is installed on this Mac.
- Download, install, update or run a competitor's app to study it, or drive its window with UI scripting.
- Copy a competitor's proprietary code, interface text, icons, images, layouts, sample content or documentation, or use leaked or unauthorized private sources.
- Get around a license check, encryption or DRM, or use content from a service (tracks, lyrics, charts, media) in a way its terms do not allow.
- Use a competitor's private or undocumented APIs.

Allowed:

- Public documentation, published API specs, help articles, product pages and public videos, to learn what a feature does. Describe the behavior in your own words, then design our own version.
- Official, documented integrations and APIs, used as their terms allow.
- Reading files the user created and owns (an exported presentation, a stem folder) to import them. Ask the maintainers before starting new work that figures out an undocumented file format.
- Public-domain or properly licensed starter and test content. Never real song lyrics in tests.

If a task seems to need anything on the Never list, stop and ask the maintainers. Note where outside knowledge came from (a doc URL, a user file) in a code comment or the commit message.

## Build and test

- Build with Xcode 26 or later, or matching Command Line Tools. The package uses Swift 5 language mode and targets macOS 14 or later. Run `swift build` and `swift build -c release`.
- If the selected Command Line Tools cannot load compiler plugins, use the installed Xcode toolchain by setting `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` for build and test commands.
- `Tools/make_app.sh [debug|release]` makes `Release/Screens.app`, signed with an available Apple Development identity or ad hoc otherwise.
- Always test against a throwaway library: `CUESCREENS_LIBRARY=<folder>`. Set every screen's output to none in a test library, so no display gets taken over.
- `CUESCREENS_TOOLTEST=<calls.json>` runs `[[tool, input], ...]` through the assistant's tools without the API, writes `<calls.json>.out`, and quits.
- Self-tests live in `Sources/CueScreens/SelfTests` and compile into debug builds only. `Tools/dev/run_selftests.sh` runs the main regression suite on a throwaway library. Run the suites relevant to each change; add a regression check for behavior changes and bug fixes.
- Comments say what the code does and why. No names, dates or ticket numbers. Record decisions in commit messages and `CHANGELOG.md`.

## Scope

Another company's app is supported only through what it publishes for that purpose:

- Importing a church's own files (`Sources/CueScreens/Import`).
- ProPresenter's published network API (renewedvision.com/propresenter/api, openapi.propresenter.com): following its live slide with GETs (`Sync/ProPresenterFollow.swift`, `Sync/ProPresenterMirror.swift`), and answering the same documented requests on a port of our own so apps built for that API can drive this app (`Control/PresentationAPI.swift`). Build only from the published documentation.
- The MIDI note map's default numbers follow the layout ProPresenter documents in its MIDI settings (`Control/MIDIMapRunner.swift`).

Never read another app's private data or databases (inside its app bundle or sandbox container), and never use undocumented protocols. Any new integration of this kind is off in a new library, reachable from another computer only through `NetAccess`, and never enabled by an assistant or connector (`ObjectTools.operatorOnlyControlKeys`). Ask the maintainers before adding one.

## Secondary window layout

- Use `screensWindowRoot()` for secondary window scenes and design editor sheets. Keep window IDs, default/minimum sizes and restoration behavior in the scene or presentation owner.
- Use `ScreensSidebarLayout` for fixed or draggable sidebar/detail layouts and `ScreensPane` for bounded editor areas. Editors own scrolling; containers must not add another scroll view.
- Keep Settings headers and form spacing in `SettingsPage`; canvas editors retain their own controls and inspectors. Adapt overflowing controls before relying on clipping.
- `screensContentArea()` applies its inset once per presentation. Sheets and popovers reset this boundary so they receive their own inset. Do not add manual copies of that padding.
- Design sidebar selections use `DesignWindow.shared.select` and render `DesignDetail` in the current center pane. Reserve `DesignWindow.open` for explicit commands that open the design window.
- Validate minimum/default window sizes, divider extremes and embedded/sheet entry points using an isolated library with outputs disabled. Main workspace and output window layouts have separate requirements.
