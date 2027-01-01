## Unreleased

## 0.2.0-beta.2
- Attach a verified universal DMG and SHA-256 checksum to each new GitHub beta pre-release.
- Open the plan browser directly in File → Import → Planning Center and remove the duplicate playlist sidebar button.
- Restore the Looks grid with per-screen previews, Take Live controls and the selected screen inspector.
- Update the Settings sidebar and detail immediately when switching pages, even if the saved preference update is delayed.
- Keep Settings responsive while Connections checks for saved keys. Refresh OpenAI model choices on request.
- Edit looks, themes, stage layouts and lower thirds in the current center column when selected from the design sidebar. Share the editor with the dedicated design window instead of opening another window for theme and stage selections.
- Share secondary-window appearance, bounded sidebar/detail panes and presentation insets across Settings, Screen Setup, Looks/Themes/Stage and design editor sheets. Preserve editor scrolling and prevent duplicate insets; let the media preview fit beside its inspector.

## 0.2.0-beta.1
- Package a local beta as a versioned DMG with an Applications shortcut and SHA-256 checksum using `Tools/make_dmg.sh`.
- Share animated text rendering across matching video outputs on the same screen.
- Reset the Show-mode slide press guard when a gesture is interrupted so the next click fires immediately.
- Declare Screens beta in the README and app metadata, validate release versions, and publish matching beta tags as GitHub pre-releases after build and regression checks pass.
- Migrate Library and Backups to the scrolling Settings page template and shared Library, Backups and Media cards, preserving library, backup and media actions.
- Let the outer Settings page own the header when page templates are nested, preventing duplicate General and Connections titles while retaining standalone preview headers.
- Migrate Connections to the scrolling Settings page template and shared section cards, with a Canvas preview that avoids credential reads and model requests.
- Keep the Settings sidebar highlight synchronized with each selected page by passing the current selection explicitly into its stable rows.
- Migrate General settings to the scrolling page template and shared section cards, retaining Planning Center section navigation and highlighting the whole card.
- Add a reusable Settings page template with shared header, width, margins, background and scrolling rules, plus a contained layout for existing forms and split editors.
- Give every Settings page a shared category and title header, including General, Connections, Library and the Show pages, while retaining Video's header actions and standalone setup headers.
- Share content boundaries across app windows, sheets, popovers and Canvas previews; keep the Macros split view below the title bar so its search and name fields remain visible.
- Briefly highlight the requested Settings section after scrolling to it. Repeat visits restart the highlight, and stale timeouts cannot clear a newer request.
- Keep Planning Center credentials exclusively in Settings. Missing, inaccessible, or rejected credentials in the import window link to General’s Planning Center section instead of showing token fields.
- Add named Planning Center import previews for connected, not connected, and unavailable credentials, with shared production warning text and no Keychain or service access in Canvas.
- Add a native Screens Xcode project and shared development scheme with Debug Dylib Support for SwiftUI Canvas, shared package support modules, and a separate test library. Preview the Planning Center import layout without reading credentials or loading services.
- Add an optional Planning Center import checkbox to create a presentation for each non-song item with one slide per attached image, fitted to the canvas in filename order. Reuse cached downloads and update the same presentation on reimport; leave existing media-cue behavior when unchecked.
- Show Planning Center item titles, such as Announcements, for attached media cues throughout playlist views. Preserve attachment filenames in tooltips and the media library. Existing imported cue titles appear without reimporting.
- Display playlist headers as compact, lightly tinted bars with a narrow color accent in the service list and slide area. Run header bars edge to edge while keeping service items inset. Keep text neutral and readable, with light blue as the default accent. Existing Planning Center headers update without reimporting.
- Planning Center imports suppress macOS keychain dialogs, including file-based keychains; only Settings’ explicit Test action retries interactive access.

### Added
- Browse, search, and bulk import the Planning Center song library without a service plan. Reuse stored lyrics, chords and SongSelect text attachments, retain credits and arrangement order, skip existing songs, and report PDF-only or unavailable content.
- Optionally download Planning Center image and video attachments into the library for offline use. Add selected or sole attachments as non-song playlist cues, play videos once, reuse unchanged files, and report unavailable or ambiguous media.
- Import ProPresenter .protheme exports and Theme folders as editable multi-object layouts, retaining original layout data, text slots, vector artwork, gradients, media and object builds. Copy included assets into the library, play animated Lottie artwork on displays and video outputs, and report missing media for relinking. Keep linked text layers synchronized and flag approximated build timing and entrance direction.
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
- Resolve Xcode compiler warnings in playback, capture, controls and self-tests. Keep the existing color kernel and file-based Keychain support behind a small compatibility bridge.
- Drag audio by its filename with a native filename-only preview that stays at the pickup point and excludes the track duration. Use native previews for media and slide commands to avoid pointer offsets.
- Cancel outdated playlist scroll retries when navigating, interacting with the playlist, or leaving the view.
- Stop repeated Planning Center keychain prompts during view updates and paginated imports. Check saved-credential presence without prompting, reuse credentials in memory for the app session, and retry denied access only from Settings' Test action.
- Keep the release signing identity when app packaging refreshes the bundled connector.
- Restore Screens as the app display name, including macOS metadata and the bundled connector.
- Fix lower-third view initialization with the Swift version used by GitHub Actions.
- Fix NDI naming regression checks and use the existing macOS build and self-test workflow.
- Keep the network allow-list regression check independent of the Mac's LAN address.
- Prevent a crash when deleting an item from the stage layout editor.
### Changed
- Edit song arrangements above the slides in a collapsible row. Expand to drag available sections into the order; new arrangements open empty and ready to build.
- Share the application name across the operator window, remote, connector and output labels.
