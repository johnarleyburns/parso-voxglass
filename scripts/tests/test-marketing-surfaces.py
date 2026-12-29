#!/usr/bin/env python3
"""Checks App Store text limits and the website's discovery metadata."""

from __future__ import annotations

import json
import re
import struct
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DOCS = ROOT / "docs"
BASE_URL = "https://johnarleyburns.github.io/parso-voxglass"
LIMITS = {"name": 30, "subtitle": 30, "keywords": 100, "promotionalText": 170, "description": 4000, "whatsNew": 4000}


def store_metadata() -> dict[str, dict]:
    return {
        path.stem: json.loads(path.read_text(encoding="utf-8"))
        for path in sorted((ROOT / "marketing").glob("*.json"))
        if path.stem != "catalog-counts"
    }


class StoreTextTests(unittest.TestCase):
    def test_fields_fit_app_store_limits(self) -> None:
        for locale, metadata in store_metadata().items():
            for field, limit in LIMITS.items():
                self.assertLessEqual(len(metadata.get(field, "")), limit, f"{locale} {field}")

    def test_english_keywords_do_not_repeat_the_name_or_subtitle(self) -> None:
        for locale in ("en-US", "en-GB"):
            metadata = store_metadata()[locale]
            visible = set(re.findall(r"\w+", f"{metadata['name']} {metadata['subtitle']}".lower()))
            keywords = set(re.findall(r"\w+", metadata["keywords"].lower()))
            self.assertEqual(visible & keywords, set(), locale)


class WebsiteTests(unittest.TestCase):
    def home_pages(self) -> list[Path]:
        return sorted(DOCS.glob("index.html")) + sorted(
            path for path in DOCS.glob("*/index.html") if (path.parent / "privacy.html").is_file()
        )

    def test_every_home_page_has_the_app_banner_and_share_image(self) -> None:
        pages = self.home_pages()
        self.assertEqual(len(pages), 15)
        for page in pages:
            source = page.read_text(encoding="utf-8")
            tags = re.findall(r"<meta [^>]+>", source)
            self.assertTrue(any("apple-itunes-app" in t and "app-id=6788798079" in t for t in tags), page)
            self.assertTrue(any("og:image" in t and f"{BASE_URL}/assets/og-image.png" in t for t in tags), page)

    def test_share_image_is_the_large_card_size(self) -> None:
        header = (DOCS / "assets" / "og-image.png").read_bytes()[:24]
        self.assertEqual(struct.unpack(">II", header[16:24]), (1200, 630))

    def test_sitemap_lists_every_page_that_exists(self) -> None:
        root = ET.parse(DOCS / "sitemap.xml").getroot()
        urls = {node.text for node in root.iter("{http://www.sitemaps.org/schemas/sitemap/0.9}loc")}
        expected = set()
        for page in self.home_pages():
            folder = page.parent.relative_to(DOCS).as_posix()
            prefix = f"{BASE_URL}/" if folder == "." else f"{BASE_URL}/{folder}/"
            expected |= {prefix, f"{prefix}privacy.html", f"{prefix}terms.html"}
        self.assertEqual(urls, expected)


if __name__ == "__main__":
    unittest.main()
