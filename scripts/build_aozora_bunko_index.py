#!/usr/bin/env python3
"""Build the bundled Aozora Bunko Japanese text index.

The owner has approved using every work that Aozora itself marks as public
domain in Japan ("作品著作権フラグ" == "なし"), including the Japan-only
life+50 cohort and translations. Works still marked copyright/permission-only
are excluded. Only works with an Aozora-hosted XHTML/HTML file are importable;
the handful of external-link-only works and works with no file are omitted.

Run as a release tool, never from CI against the live site:

    python3 scripts/build_aozora_bunko_index.py

Official source:
  https://www.aozora.gr.jp/index_pages/list_person_all_extended_utf8.zip
"""

from __future__ import annotations

import argparse
import csv
import io
import json
import unicodedata
import urllib.request
import zipfile
from collections import defaultdict
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

SOURCE_URL = "https://www.aozora.gr.jp/index_pages/list_person_all_extended_utf8.zip"
USER_AGENT = "Voxglass/1.1 (iOS; Aozora Bunko index)"
CACHE = Path("/tmp/opencode/aozora-index-cache")
OUTPUT = Path("Voxglass/Core/Resources/CuratedLists/aozora-bunko-works.json")

RIGHTS_POLICY = "japan-public-domain"
ROLE_AUTHOR = "著者"
ROLE_TRANSLATOR = "翻訳者"
ROLE_EDITOR = "校訂者"
ROLE_COMPILER = "編者"
ROLE_OTHER = "その他"


def fetch_zip(refresh: bool) -> tuple[bytes, str]:
    CACHE.mkdir(parents=True, exist_ok=True)
    path = CACHE / "list_person_all_extended_utf8.zip"
    if not path.exists() or refresh:
        request = urllib.request.Request(
            SOURCE_URL,
            headers={"Accept": "application/zip", "User-Agent": USER_AGENT},
        )
        with urllib.request.urlopen(request, timeout=120) as response:
            path.write_bytes(response.read())
    with zipfile.ZipFile(path) as archive:
        csv_name = next(
            name for name in archive.namelist() if name.endswith(".csv")
        )
        info = archive.getinfo(csv_name)
        source_modified = "%04d-%02d-%02d" % info.date_time[:3]
        return archive.read(csv_name), source_modified


def clean(value: str) -> str:
    return unicodedata.normalize("NFKC", value or "").strip()


def contributor(row: dict[str, str]) -> dict[str, str] | None:
    name = clean(f"{row.get('姓', '')}{row.get('名', '')}")
    if not name:
        return None
    reading = clean(f"{row.get('姓読み', '')}{row.get('名読み', '')}")
    romanized = clean(
        f"{row.get('姓ローマ字', '')} {row.get('名ローマ字', '')}"
    )
    return {
        "name": name,
        "reading": reading,
        "romanized": romanized,
        "role": clean(row.get("役割フラグ", "")),
    }


def first_nonempty(rows: list[dict[str, str]], key: str) -> str:
    for row in rows:
        value = clean(row.get(key, ""))
        if value:
            return value
    return ""


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=OUTPUT)
    parser.add_argument("--refresh", action="store_true")
    args = parser.parse_args()

    payload, source_modified = fetch_zip(args.refresh)
    text = payload.decode("utf-8-sig")
    reader = csv.DictReader(io.StringIO(text), strict=True)
    rows = list(reader)
    if not rows:
        raise SystemExit("Aozora CSV is empty")

    works: dict[str, list[dict[str, str]]] = defaultdict(list)
    for row in rows:
        works[clean(row.get("作品ID", ""))].append(row)
    works.pop("", None)

    copyright_flagged = 0
    no_file = 0
    external_link = 0
    eligible: list[dict[str, Any]] = []
    translations = 0

    for work_id, work_rows in works.items():
        first = work_rows[0]
        if clean(first.get("作品著作権フラグ", "")) != "なし":
            copyright_flagged += 1
            continue
        html_url = first_nonempty(work_rows, "XHTML/HTMLファイルURL")
        if not html_url:
            no_file += 1
            continue
        if not (
            html_url.startswith("https://www.aozora.gr.jp/")
            and (html_url.endswith(".html") or html_url.endswith(".htm"))
        ):
            external_link += 1
            continue

        title = clean(first.get("作品名", ""))
        if not title:
            raise SystemExit(f"work {work_id} has no title")

        people: list[dict[str, str]] = []
        for row in work_rows:
            person = contributor(row)
            if person and person not in people:
                people.append(person)
        has_translation = any(
            person["role"] == ROLE_TRANSLATOR for person in people
        )
        if has_translation:
            translations += 1

        eligible.append({
            "workID": work_id,
            "title": title,
            "titleReading": clean(first.get("作品名読み", "")),
            "sortReading": clean(first.get("ソート用読み", "")),
            "subtitle": clean(first.get("副題", "")),
            "subtitleReading": clean(first.get("副題読み", "")),
            "writingStyle": clean(first.get("文字遣い種別", "")),
            "cardURL": first_nonempty(work_rows, "図書カードURL"),
            "htmlURL": html_url,
            "contributors": people,
        })

    eligible.sort(key=lambda work: (work["sortReading"] or work["titleReading"] or work["title"], work["workID"]))
    counts = {
        "totalWorks": len(works),
        "japanPublicDomain": sum(
            1
            for work_rows in works.values()
            if clean(work_rows[0].get("作品著作権フラグ", "")) == "なし"
        ),
        "copyrightFlagged": copyright_flagged,
        "eligible": len(eligible),
        "translations": translations,
        "externalLink": external_link,
        "noFile": no_file,
    }
    if len(eligible) + copyright_flagged + external_link + no_file != len(works):
        raise SystemExit(f"work count mismatch: {counts}")
    if len({work["workID"] for work in eligible}) != len(eligible):
        raise SystemExit("duplicate work IDs")
    for work in eligible:
        if not work["cardURL"].startswith("https://www.aozora.gr.jp/"):
            raise SystemExit(f"invalid card URL for {work['workID']}")
        if not work["htmlURL"].startswith("https://www.aozora.gr.jp/"):
            raise SystemExit(f"invalid HTML URL for {work['workID']}")

    output = {
        "schema": 1,
        "generatedAt": datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        "source": SOURCE_URL,
        "sourceModified": source_modified,
        "provider": "Aozora Bunko (青空文庫)",
        "rightsPolicy": RIGHTS_POLICY,
        "count": len(eligible),
        "counts": counts,
        "works": eligible,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps(output, ensure_ascii=False, separators=(",", ":")) + "\n",
        encoding="utf-8",
    )
    print(f"wrote {len(eligible)} works to {args.output}")
    print("counts:", json.dumps(counts, ensure_ascii=False, sort_keys=True))
    print("size:", args.output.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
