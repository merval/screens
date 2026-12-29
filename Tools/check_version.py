#!/usr/bin/env python3
"""Validate app release metadata and an optional GitHub release tag."""

import argparse
import plistlib
import re
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", help="Require this tag to match the full release version")
    args = parser.parse_args()
    root = Path(__file__).resolve().parent.parent
    with (root / "Resources/Info.plist").open("rb") as source:
        info = plistlib.load(source)

    number = r"(?:0|[1-9][0-9]*)"
    version = info.get("ScreensReleaseVersion", "")
    match = re.fullmatch(rf"({number}\.{number}\.{number})(?:-beta\.[1-9][0-9]*)?", version)
    if not match:
        parser.error("ScreensReleaseVersion must be X.Y.Z or X.Y.Z-beta.N (N starts at 1)")
    if info.get("CFBundleShortVersionString") != match[1]:
        parser.error("CFBundleShortVersionString must match the numeric base of ScreensReleaseVersion")
    if args.tag is not None and args.tag != f"v{version}":
        parser.error(f"tag must be v{version}, got {args.tag}")
    print(version)


if __name__ == "__main__":
    main()
