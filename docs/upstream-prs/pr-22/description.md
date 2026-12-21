# Upstream PR #22: Websites in slide boxes and stage layouts

Author: @josuabarron

Source: https://github.com/Churchfront/churchfront-screens/pull/22

Adds websites as a feature: a web page can fill a box on a slide and be a stage layout item.

- **Slides:** Add > Website puts a box on the slide. Its address is typed in the shape bar (top) or in the inspector's Fill with > Website. The page is rendered in a hidden browser and its picture is refreshed about once a second, so screens and stage show it like a camera or window.
- **Stage layouts:** a new Website entry with an address field in the layout editor.
- Addresses without a scheme get https; only http and https are accepted.
- Websites stay out of the media bin.
- Self-test: a web box delivers a picture (`Tools/dev/run_selftests.sh BUGFIX`, 237 of 237 passing).

This branch is stacked on #20 and #21, so the diff also contains those commits. Merging those first makes this one smaller.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

