# Upstream PR #31: Connector: open Churchfront Screens only when a tool is used

Author: @mattwoltjer

Source: https://github.com/Churchfront/churchfront-screens/pull/31

## Problem

Churchfront Screens kept opening on its own. Claude starts the connector for every new chat and immediately calls `initialize` and `tools/list`. Both went through `live()`, which opens the app when it is closed, so every new Claude chat (desktop or Code tab) launched Screens.

## Fix

- `initialize` and `tools/list` now use `Catalog.current()`: the instructions and tool list come from the running app when it is open, otherwise from a copy saved the last time it answered (`~/Library/Application Support/CueScreens/connector-cache.json`, beside `bridge.json`).
- Only `tools/call` opens the app, which is when it is actually needed.
- On a Mac with no saved copy yet, the first list still opens the app once to make one.
- Connector version 0.2.1 (manifest and `serverInfo`, which was still 0.1.0).

## Testing

Release build of `cuescreens-mcp`, driven over stdio:

1. No saved copy, app closed: opens the app once, lists 54 tools, saves the copy.
2. Saved copy, app closed (a new chat): lists 54 tools plus instructions, **app stays closed**.
3. `tools/call get_now` with app closed: opens the app and returns live status.

Test 2 was re-run on this branch's build after rebasing onto `main`. `Connector/CueScreens.mcpb` is not rebuilt here. `Tools/make_mcpb.sh` rebuilds it at release.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

