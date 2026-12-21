# Upstream PR #20: Integrate all open fixes and resolve merge errors

Author: @josuabarron

Source: https://github.com/Churchfront/churchfront-screens/pull/20

All fixes integrated, merge errors fixed.

This branch contains the German translation (#19) and the open upstream pull requests #5 and #7–#18, merged one by one on top of it.

- Conflicts were resolved by taking the upstream change and re-applying the localization wrappers (`L10n.t`) where the new code shows text.
- `Resources/Locales/de.json` has entries for the strings added by the merged PRs.
- The app builds, and `Tools/dev/run_selftests.sh BUGFIX` passes 230 of 230.
- Sidebar tabs fit German labels; the sidebar date follows the chosen date style.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

