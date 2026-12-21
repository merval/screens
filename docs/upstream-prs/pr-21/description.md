# Upstream PR #21: Library speed and selection, app name stays untranslated

Author: @josuabarron

Source: https://github.com/Churchfront/churchfront-screens/pull/21

Builds on #20 (integration of the open fixes and German translation) and adds three changes:

- **Library performance:** presentations are looked up by id through an index that is rebuilt when the list changes, instead of scanning the whole library on every row update. Large libraries (1,500 songs tested) no longer stall while browsing.
- **Library selection:** a single click on a song's name selects it; a double-click renames it. A gesture on the name text was swallowing single clicks.
- **App name:** "Churchfront Screens" and the "SCREENS" wordmark are never translated, whatever a language file says. A self-test guards both.

`Tools/dev/run_selftests.sh BUGFIX` passes 232 of 232.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

