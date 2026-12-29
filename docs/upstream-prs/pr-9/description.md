# Upstream PR #9: fix: accept a lower case id for a new object in set_object

Author: @santymrk2

Source: https://github.com/Churchfront/churchfront-screens/pull/9

## What

`set_object` lets the caller give a new object its own id. `ObjectTools.set` kept that id as written, but the library stores ids upper case (`JSONEncoder`'s UUID form). After saving, `commit()` looks the object up by the given id in the re-encoded show (`ObjectTools.swift`, `check.id`), doesn't find a lower case id, and refuses:

> Not saved: it doesn't fit the stored shape.

So:
- a **new** macro/overlay/etc. with a valid lower case UUID is always refused, with a message that has nothing to do with the problem;
- an id that's **already taken**, in lower case, gets the same misleading message instead of "A macro with that id exists".

## Fix

Store the given id in canonical form: `UUID(uuidString:)?.uuidString`. A new lower case id is then added, and a taken one hits the existing "with that id exists" check.

> **Correction:** the first version of this PR said a duplicate id could reach the library and crash `/api/catalog`. That was wrong: `commit()` already refused it (for the wrong reason, as above). The catalog change was dropped and the test rewritten; see the second commit.

## Testing

- `objects.lowercaseIdAdded` and `objects.takenIdRefused` in the BUGFIX suite.
- Ran the suite locally (macOS 27.2, Swift 6.4):
  - with the fix: **217 of 217 passed**
  - with `ObjectTools.swift` reverted to `main`: **215 of 217**, failing exactly `objects.lowercaseIdAdded` and `objects.takenIdRefused`.
