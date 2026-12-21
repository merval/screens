# Upstream PR #18: feat: bundle the Figtree typeface

Author: @santymrk2

Source: https://github.com/Churchfront/churchfront-screens/pull/18

## Problem
The UI (`Signal.sans`), the slide themes (default family `"Figtree"`) and the graphics designer all ask for Figtree, but the font was neither bundled nor registered. On a Mac without Figtree installed, everything fell back to the system font: the interface and the lyrics on the screens. SwiftUI logs "Unable to update Font Descriptor's weight" for each weight it can't find.

## Fix
- `Resources/Fonts/`: the six static faces the app uses (Regular, Medium, SemiBold, Bold for the UI; ExtraBold, Black for the designer), from the official repo [erikdkennedy/figtree](https://github.com/erikdkennedy/figtree), with its `OFL.txt`.
- `BundledFonts.register()` (`Style.swift`): registers them for this process with `CTFontManagerRegisterFontsForURL(.process)`, without installing anything system-wide. It reads `Fonts` from the app bundle; debug builds fall back to the project's `Resources/Fonts`, as `Bible` does.
- Called at the top of `Launch.main()`, before the `--screens-engine` and `--screens-guard` branches: the engine draws the slides in its own process and needs the font too.
- `Tools/make_app.sh` copies `Resources/Fonts` into the app, next to the Bibles.
- `NOTICE` credits Figtree and its license.

## License
Figtree is under the SIL Open Font License 1.1, which allows bundling it with software as long as the license goes with it (`Resources/Fonts/OFL.txt`, copied into the app with the fonts).

## Testing
- New BUGFIX check `bundledFonts`: each of the six faces resolves by PostScript name, and the `Figtree` family resolves as `Font.custom` asks for it. With the fix: 222 of 222. Without the `register()` call: 215 of 222, failing exactly the 7 font checks (this Mac has no Figtree installed).
- `APP=<tmp> Tools/make_app.sh debug`: the app has `Contents/Resources/Fonts` with the six faces and `OFL.txt`.
- Rendered the top bar with the system font and with Figtree:

![Top bar, system font vs Figtree](https://raw.githubusercontent.com/santymrk2/churchfront-screens/pr-screenshots/figtree-topbar.png)

## Heads up
Slide text changes too: themes that ask for Figtree (the default) now render in Figtree on the screens instead of the system font, as the themes were designed. Line widths change slightly, so a long lyric line may wrap differently.

Conflicts with #17 in `Style.swift` (both add a block before `Caps`): keep both.

