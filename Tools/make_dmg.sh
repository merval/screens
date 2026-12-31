#!/bin/zsh
# Package a fresh local beta without replacing the app the operator is running.
set -eu
cd "${0:A:h}/.."
# Prefer full Xcode for SwiftUI macros and universal builds without changing system settings.
if [[ -z ${DEVELOPER_DIR:-} && $(xcode-select -p) == */CommandLineTools && -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
version=$(python3 Tools/check_version.py)
name=$(/usr/libexec/PlistBuddy -c "Print :CFBundleDisplayName" Resources/Info.plist)
mkdir -p Release
work=$(mktemp -d Release/dmg.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
mkdir "$work/volume"
app="$work/volume/$name.app"
APP="$app" Tools/make_app.sh release
codesign --verify --deep --strict "$app"
archs=$(lipo -archs "$app/Contents/MacOS/CueScreens")
case "$archs" in
  "arm64 x86_64"|"x86_64 arm64") arch=universal ;;
  arm64|x86_64) arch=$archs ;;
  *) print -u2 "Unexpected app architectures: $archs"; exit 1 ;;
esac
ln -s /Applications "$work/volume/Applications"
out="Release/$name-$version-$arch.dmg"
hdiutil create -volname "$name $version" -srcfolder "$work/volume" \
  -fs HFS+ -format UDZO "$work/beta.dmg"
hdiutil verify "$work/beta.dmg"
mv -f "$work/beta.dmg" "$out"
print "Built $out (local signing, no notarization)"
shasum -a 256 "$out"
