#!/usr/bin/env python3
"""Convert downloaded App Store PNG captures into the website's webp assets.

The App Store workflow keeps the original PNGs. This helper only resizes and
encodes the marketing copies used by docs/index.html and its localized pages,
and only for files the site already has.

Usage:
  scripts/update_website_screenshots.py --source /tmp/voxglass-screenshots --locale en
  scripts/update_website_screenshots.py --source /tmp/voxglass-screenshots --locale de
"""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image

# Website folder names whose captures use a differently cased app language.
CAPTURE_LANGUAGES = {"en-gb": "en-GB", "pt-br": "pt-BR", "zh-hans": "zh-Hans", "zh-hant": "zh-Hant"}
LOCALES = ["en", "de", "fr", "es", "it", "nl", "pl", "fi", "ja", "he", "fa", *CAPTURE_LANGUAGES]

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"

PHONE_SIZE = (900, 1955)
TABLET_SIZE = (1200, 1600)
WATCH_SIZE = (416, 496)

PHONE_NAMES = [
    "listen",
    "now-playing",
    "my-books",
    "find",
    "settings",
    "purchase",
    "add-book",
]
LOCALIZED_PHONE_NAMES = ["now-playing", "my-books", "find", "settings"]


def candidates(source: Path, locale: str, name: str) -> list[Path]:
    language = CAPTURE_LANGUAGES.get(locale, locale)
    paths = [source / language / f"{name}.png"]
    if locale == "en":
        paths.append(source / f"{name}.png")
    return paths


def pick(source: Path, locale: str, name: str) -> Path | None:
    for path in candidates(source, locale, name):
        if path.is_file():
            return path
    return None


def write_webp(source: Path, destination: Path, size: tuple[int, int]) -> bool:
    if not destination.is_file():
        print(f"skip unused {destination.relative_to(DOCS)}")
        return False
    with Image.open(source) as image:
        image = image.convert("RGB")
        image.thumbnail(size, Image.Resampling.LANCZOS)
        destination.parent.mkdir(parents=True, exist_ok=True)
        image.save(destination, "WEBP", quality=82, method=6)
    return True


def update(source: Path, locale: str) -> int:
    asset_dir = DOCS / "assets" if locale == "en" else DOCS / "assets" / locale
    names = PHONE_NAMES if locale == "en" else LOCALIZED_PHONE_NAMES
    written = 0
    for appearance in ("", "dark-"):
        for name in names:
            source_file = pick(source, locale, f"iphone-{appearance}{name}")
            if source_file is None:
                print(f"skip missing iphone-{appearance}{name}.png")
                continue
            written += write_webp(source_file, asset_dir / f"iphone-{appearance}{name}.webp", PHONE_SIZE)
        for name in names:
            source_file = pick(source, locale, f"ipad-{appearance}{name}")
            if source_file is None:
                print(f"skip missing ipad-{appearance}{name}.png")
                continue
            written += write_webp(source_file, asset_dir / f"ipad-{appearance}{name}.webp", TABLET_SIZE)
    # watchOS is always dark; do not ship duplicate light captures.
    for name in ("home", "player"):
        source_file = pick(source, locale, f"watch-dark-{name}")
        if source_file is None:
            print(f"skip missing watch-dark-{name}.png")
            continue
        written += write_webp(source_file, asset_dir / f"watch-dark-{name}.webp", WATCH_SIZE)
    return written


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", required=True, type=Path)
    parser.add_argument("--locale", required=True, choices=LOCALES)
    args = parser.parse_args()
    count = update(args.source, args.locale)
    print(f"wrote {count} webp files for {args.locale}")


if __name__ == "__main__":
    main()
