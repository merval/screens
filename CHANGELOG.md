## Unreleased

### Added
- Optionally attach pad audio by song key when importing Planning Center plans, matching filenames in the media library and reporting missing or ambiguous matches.
- Import attached SongSelect text and ChordPro exports from Planning Center when local songs and arrangement lyrics are unavailable, preserving credits and reporting attachment failures.
- Organize Import by source with file drops, Planning Center browsing, song search, and grouped results.
- Browse and import upcoming Planning Center plans directly from the Service sidebar, with connection setup and import results.
- Trigger one-off and saved lower thirds independently of service slides, with screen-specific clearing and timed exits.
- Drop pictures on the workspace to add media, on a canvas to place artwork, on the service strip to append media, or on a lower-third design preview to set its logo.
- Open Bible from the toolbar and show a passage directly without saving or changing the service order.
- Browse and download public-domain Bible translations for offline use with the FreeUseBibleAPI Swift SDK.
- Import Bible JSON from the Bible picker, validate it before saving, and use the chosen translation for scripture slides.
- Validate bundled Bible translations against a JSON Schema in CI.
- Add Xcode Canvas previews for the workspace, song grid, slide editor, themes, stage layout, slide output and controls, with isolated sample state and no live outputs.
- Add visible theme choosers with lyric previews, create/edit shortcuts, a default song theme control, and explicit choices to keep custom formatting or apply the theme to all lyrics.
- Assign an animated speaker lower third to a slide and an output screen, with manual Take and Clear and optional auto-clear.
### Fixed
- Keep the release signing identity when app packaging refreshes the bundled connector.
- Restore Screens as the app display name, including macOS metadata and the bundled connector.
- Fix lower-third view initialization with the Swift version used by GitHub Actions.
- Fix NDI naming regression checks and use the existing macOS build and self-test workflow.
- Keep the network allow-list regression check independent of the Mac's LAN address.
- Prevent a crash when deleting an item from the stage layout editor.
### Changed
- Edit song arrangements above the slides in a collapsible row. Expand to drag available sections into the order; new arrangements open empty and ready to build.
- Share the application name across the operator window, remote, connector and output labels.
