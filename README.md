# Screens

> **Beta — under active development.** Features and behavior may change, and bugs remain.
> Test your setup before using Screens in a live service.

> Independently maintained at [merval/screens](https://github.com/merval/screens), based on
> [Churchfront Screens](https://github.com/Churchfront/churchfront-screens).
> This project is not affiliated with or endorsed by Churchfront.

[![Build](https://github.com/merval/screens/actions/workflows/build.yml/badge.svg)](https://github.com/merval/screens/actions/workflows/build.yml)

A native Mac presentation app for churches: lyrics, scripture, sermon slides, media and announcements across every
screen in the room, the stage and the stream. It can be set up and run by talking to it through Claude.

Originally developed by [Churchfront](https://churchfront.com). This repository is independently maintained by
[merval](https://github.com/merval). Original copyright and attribution notices are preserved in
[LICENSE](LICENSE) and [NOTICE](NOTICE).

## Download

This independently maintained project does not publish signed, notarized releases yet. Build from source using
the instructions below. It runs on Macs with Apple silicon (M1 or later), macOS 14 or later.

Churchfront distributes its own builds separately at [churchfront.com/churchfront-screens](https://churchfront.com/churchfront-screens/);
those builds do not include changes specific to this repository.

## Versioning and beta releases

The full release version is recorded in `ScreensReleaseVersion` in
[`Resources/Info.plist`](Resources/Info.plist), starting with `0.2.0-beta.1`.
Beta tags use `v<version>`, for example `v0.2.0-beta.1`, `v0.2.0-beta.2`, and so on.
The numeric `CFBundleShortVersionString` stays at the corresponding base version (`0.2.0`)
to follow [Apple's version format](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleshortversionstring).

For each beta, update the full version in the plist, update the base version if needed, and
record the changes in `CHANGELOG.md`. Commit and push those changes to `main`, then tag that
commit using the version read from the plist:

```sh
version=$(python3 Tools/check_version.py)
git tag -a "v$version" -m "Screens $version"
git push origin "v$version"
```

Pushing a matching beta tag runs the build and regression checks. After they pass, CI creates
a GitHub release marked **Pre-release**, without marking it as the latest stable release.
Each beta includes a locally signed, unnotarized universal DMG and its SHA-256 checksum.
Download both assets and run `shasum -a 256 -c Screens-<version>-universal.dmg.sha256`
in their folder, replacing `<version>` with the release version. See the installation steps below.
The workflow checks that the tag and plist versions agree. Use a new beta number for each release;
published tags should stay on their original commits.
See [GitHub's release documentation](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository).

## What it does

- **Services:** songs, sermons, scripture and announcements in a service order, with arrangements, chord charts and
  notes. The KJV Bible is built in.
- **Song themes:** use the visible Theme button beside a song's slides or in its editor to preview, create, edit
  and apply reusable themes. Choose Keep custom formatting or Apply theme to all lyrics before applying.
  Default Song Theme updates songs following the library default; individual theme choices stay intact.
- **Screens and looks:** any number of screens, each showing its own layers (media, slide, announcements, overlays,
  messages). A look decides what each screen shows, so the stream can get lower thirds while the room gets full
  screen lyrics. Canvases spread one picture across several LED walls.
- **Stage displays:** current and next slide, notes, clock and timers for the band and the pastor.
- **Outputs:** displays, Blackmagic DeckLink and UltraStudio devices (fill and key included), and NDI.
- **Show, Edit, Stream and Setup modes:** a simple panel of macros for volunteers on Sunday, a full editor during the
  week, a stream encoder, and one patch bay for video, audio, MIDI and network.
- **Following the band:** slides can follow a playback app, MIDI section markers, the guide track or the lead vocal.
- **Claude:** a connector lets Claude build a Sunday (songs, sermon slides from the pastor's notes, the service order,
  themes and graphics) and run the screens when asked. Every change can be undone.

## Requirements

- macOS 14 or later.
- To build: Xcode 26 or the matching Command Line Tools (Swift 6.2, macOS 26 SDK).
- Optional: Blackmagic Desktop Video for DeckLink output, and the NDI runtime from [ndi.video](https://ndi.video) (it comes with the free NDI SDK for Apple) for NDI. NDI® is a registered trademark of Vizrt NDI AB.

## Building

Click **Bible** in the toolbar or press **⇧⌘B**. Type a reference or choose a book, chapter,
and verse. **Show live** sends an individual preview slide to the screens. **⌘Return** starts
at the first slide. Next and Previous step through the temporary passage. Closing the picker
keeps it live. **Clear scripture** clears it. Only **Make slides** and **Add to service** save it.

In the Bible picker, choose **Download…** to search the [Free Use Bible API](https://bible.helloao.org/)
by translation name, language or ID. Screens lists editions the API marks as public domain.
Downloads need an internet connection once and stay in the current library for offline use.
The [Swift SDK](https://github.com/HelloAOLab/bible-api-swift) provides the catalog and complete editions.

Choose **Import Bible…** to select a local JSON file. Screens validates it against
[Bible.schema.json](Resources/Bible.schema.json), saves a copy in the library's `Bibles` folder,
and selects it for preview and slides. Use a unique abbreviation for each translation.

Bundled translations in `Resources/Bibles/*.json` use the same schema.
Chapter and verse numbers start at 1 and follow array order. Use JSON `null` for a verse
omitted from the main text, including one printed only in a footnote. For example, if Acts 8:37
is omitted, entries 36–38 look like `["Verse 36", null, "Verse 38"]`. Slides skip the gap and
keep verse 38 numbered 38. Check numbering against the source because the schema cannot detect
a deleted slot. To validate locally, install
`jsonschema` in a Python 3 virtual environment and run `python3 Tools/dev/validate_bibles.py`.
For editor validation, add `"$schema": "../Bible.schema.json"` to the translation object.

```sh
swift build                      # debug build, self-tests included
Tools/make_app.sh release        # makes "Release/Screens.app"
Tools/make_dmg.sh                # builds a fresh app and a compressed disk image
```

For a local beta, run `Tools/make_dmg.sh` and share the DMG in `Release/`
alongside the SHA-256 checksum printed by the script. The filename includes
the version and architecture. Choose `arm64` for Apple silicon, `x86_64` for
Intel, or `universal` for both. Rebuilding replaces the same version and
architecture. The script leaves an existing `Release/Screens.app` alone.

Open the DMG, drag Screens onto Applications, eject the image, then launch
Screens from Applications. This local build is not notarized. macOS may block
the first launch. See [Apple’s guidance](https://support.apple.com/en-us/102445)
before opening a downloaded beta.

Blackmagic DeckLink output needs Blackmagic's Desktop Video SDK headers, which are not included. See
[`Vendor/DeckLinkSDK/README.md`](Vendor/DeckLinkSDK/README.md). Without them the app builds and runs, and DeckLink
screens report that output is not built in. NDI is loaded at run time from the shared NDI runtime when it is installed ([ndi.video](https://ndi.video)).

When developing, point the app at a throwaway library so it never touches a real one:

```sh
CUESCREENS_LIBRARY=/tmp/screens-test "$(swift build --show-bin-path)/CueScreens"
```

Run the regression self-tests with `Tools/dev/run_selftests.sh`. See [CONTRIBUTING.md](CONTRIBUTING.md) for more.

## Connecting Claude

The connector (`cuescreens-mcp`) is a small local server that forwards Claude's requests to the running app on the
same Mac. It never talks to other computers.

- **Claude desktop:** `Tools/make_mcpb.sh` builds `Connector/CueScreens.mcpb`. Open it to install the extension.
- **Claude Code or another MCP client:** build it with `swift build -c release --product cuescreens-mcp` and add the
  binary as a stdio server named `churchfront-screens`.

Deleting, starting a stream, and anything that would make a macro or slide send to a new device or web address ask
the operator in the app first.

## Working beside other apps

All of these are off until the operator turns them on in Setup.

- **Bringing songs over:** imports a church's own files: ProPresenter 7 and 6 presentations and libraries, Keynote,
  plain text, SongSelect lyrics, ChordPro and OpenLyrics. Planning Center Services plans can be imported too.
- **MIDI note map:** notes on one channel select playlists and items, fire slides, clear layers and run macros, with
  the velocity as the number. The default numbers follow the layout in ProPresenter's published MIDI settings.
- **Presentation API:** answers the documented requests of ProPresenter's published network API on a port of its own,
  so playback and show apps built for that API can drive Screens. It has no password, as that API has
  none: other computers reach it only when Setup > Network allows them.
- **Follow ProPresenter:** reads ProPresenter's live slide through its published API (read only) and shows the same
  slide here, for a stream or stage output beside ProPresenter.
- **Network control:** RossTalk, TCP, UDP, OSC and HTTP commands, and a web remote for phones.

## Project layout

| Folder | What |
|---|---|
| `Sources/CueScreens` | The app (SwiftUI and AppKit): Model, Engine, Render, Output, Control, Sync, Import, Assistant, UI. |
| `Sources/CueScreens/SelfTests` | Development self-tests, compiled into debug builds only. |
| `Sources/CueScreensMCP` | The Claude connector, a stdio MCP server that forwards to the app. |
| `Sources/NDIBridge` | NDI in and out, loaded at run time. |
| `Sources/DeckLinkBridge` | Blackmagic output, built when the SDK headers are present. |
| `Tools` | Build and packaging scripts, with developer helpers in `Tools/dev`. See [Tools/README.md](Tools/README.md). |

The module and executable are still named `CueScreens`, the app's working name during development.

## Contributing and security

Contributions are welcome: see [CONTRIBUTING.md](CONTRIBUTING.md). Please report security problems privately, as
described in [SECURITY.md](SECURITY.md). Changes are listed in [CHANGELOG.md](CHANGELOG.md).

## License

Apache 2.0. See [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE). ProPresenter is a registered trademark of Renewed Vision,
LLC; Screens is an independent project and is not affiliated with Renewed Vision. Other product names
are trademarks of their owners and are used only to describe compatibility.

## Upstream changes and preserved PRs

See [the maintenance guide](docs/MAINTENANCE.md) for selective imports from Churchfront and
[the preserved upstream PR index](docs/upstream-prs/README.md) for the code snapshots and review context
of all 20 upstream PRs open at the initial migration snapshot. These archives are separate from `main`.
