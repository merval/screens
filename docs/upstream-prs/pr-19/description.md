# Upstream PR #19: Add a language file and German translation

Author: @josuabarron

Source: https://github.com/Churchfront/churchfront-screens/pull/19

## What

- User-facing text goes through `L10n.t("English text")`. The English text is the key, and `Resources/Locales/<code>.json` holds the translation. A missing key shows English.
- German translation in `Resources/Locales/de.json` (about 1,250 entries).
- Settings, General: language picker (macOS, English, Deutsch) and date and time options (24 or 12 hours; written out, short or ISO dates) with a live preview.
- The app declares German in `Info.plist`, so the system menus follow the language.
- Times and dates people read follow the new options (`Model/AppFormat.swift`). Stored times and file names keep their fixed formats.
- Control status lines (MIDI, RossTalk, OSC, Playback ...) show translated words. The `"Off"` value is still compared in code and is never changed.
- `CLAUDE.md` and `CHANGELOG.md` describe the rule for new text.

## Not done yet

- Interpolated sentences (`\(…)`), custom helper labels, log and error messages, and the Claude assistant's texts are still English.
- Some labels inside components are still English (e.g. transition names like "Dissolve", "Sunday · today").

## Checks

- `swift build` passes with the Xcode toolchain.
- `Tools/dev/run_selftests.sh BUGFIX`: 215 of 215 passed.
- Checked by hand in a debug build with a throwaway library: German menus, Settings, date and time preview with 12 h and short date.
- No new self-test was added for the localization lookup or `AppFormat`; that is a follow-up.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
