# Upstream PR #10: fix: send 403 Forbidden as the status line reason

Author: @santymrk2

Source: https://github.com/Churchfront/churchfront-screens/pull/10

## What

`RemoteAPI.browserRefusal` answers with 403 (unexpected host, cross-site request), but `HTTPResponse.reason` has no 403 case, so the status line is `HTTP/1.1 403 Error`.

## Fix

Add `case 403: "Forbidden"`.

## Testing

- Added `5.forbiddenStatusLine` to the BUGFIX suite (in `httpQuery`).
- I did not run `swift build` or the self-tests locally; CI runs both on this PR.
- The CHANGELOG line will conflict with the other open fix PRs under Unreleased; trivial to resolve.
