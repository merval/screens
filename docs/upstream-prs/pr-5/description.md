# Upstream PR #5: Centralize the application display name

Author: @merval

Source: https://github.com/Churchfront/churchfront-screens/pull/5

## Why

The application name was hard-coded throughout the codebase. A shared `AppIdentity.name` constant removes duplicate strings and simplifies maintenance.

## What changed

The app UI, web remote, MCP connector, API responses, and NDI labels now use the shared name. The displayed name is still **Churchfront Screens**, and existing library and recording paths are preserved.

## Verification

- Debug and release builds passed.
- Operator window, web remote title, and NDI naming checks passed.
- Packaging scripts passed shell syntax checks.

