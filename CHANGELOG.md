## Unreleased

### Added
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
- Share the application name across the operator window, remote, connector and output labels.
