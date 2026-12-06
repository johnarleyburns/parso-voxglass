#!/usr/bin/env python3
"""Build the bundled Ganjoor Persian recitation index.

Only published recitations from the Ganjoor audio API are included. Ganjoor's
reciter terms allow free reuse, including commercial use, with attribution to
the reciter and the original source. Ganjoor's *text* editions have a separate,
unresolved rights caveat; this v1 library is audio-only and does not ship poem
text or AI translations.

Run as a release tool:

    python3 scripts/build_ganjoor_index.py --refresh

Offline validation:

    python3 scripts/build_ganjoor_index.py --check
"""

from __future__ import annotations

import argparse
import json
import time
import urllib.request
from collections import defaultdict
from datetime import datetime, timezone
from pathlib import Path

API = "https://api.ganjoor.net/api/audio/published"
SOURCE = "https://api.ganjoor.net/api/audio/published"
LICENSE = "https://ava.ganjoor.net/about"
USER_AGENT = "Voxglass/1.1 (iOS; Ganjoor index)"
CACHE = Path("/home/arley/tmp/ganjoor/recitations.json")
OUTPUT = Path("Voxglass/Core/Resources/CuratedLists/ganjoor-audio.json")


def fetch_all() -> list[dict]:
    records: list[dict] = []
    page = 1
    while True:
        url = f"{API}?PageNumber={page}&PageSize=1000"
        request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(request, timeout=120) as response:
            batch = json.load(response)
        if not batch:
            break
        records.extend(batch)
        if len(batch) < 1000:
            break
        page += 1
        time.sleep(0.4)
    return records


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=OUTPUT)
    parser.add_argument("--refresh", action="store_true")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()

    if args.check:
        data = json.loads(args.output.read_text(encoding="utf-8"))
        if data.get("schema") != 1:
            raise SystemExit("bad schema")
        if data.get("rightsPolicy") != "ganjoor-recitation-free-commercial-attribution":
            raise SystemExit("bad rights policy")
        if data.get("count") != len(data.get("poems", [])):
            raise SystemExit("count mismatch")
        recitations = sum(len(poem["recitations"]) for poem in data["poems"])
        if recitations != data["counts"]["recitations"]:
            raise SystemExit("recitation count mismatch")
        print(f"check ok: {data['count']} poems, {recitations} recitations")
        return

    CACHE.parent.mkdir(parents=True, exist_ok=True)
    if args.refresh or not CACHE.exists():
        records = fetch_all()
        CACHE.write_text(json.dumps(records, ensure_ascii=False), encoding="utf-8")
    else:
        records = json.loads(CACHE.read_text(encoding="utf-8"))

    grouped: dict[int, list[dict]] = defaultdict(list)
    for record in records:
        if not record.get("mp3Url") or not record.get("audioArtist"):
            continue
        grouped[int(record["poemId"])].append(record)

    poems: list[dict] = []
    total_bytes = 0
    for poem_id, recitations in grouped.items():
        first = recitations[0]
        full_title = (first.get("poemFullTitle") or "").strip()
        parts = [part.strip() for part in full_title.split("»") if part.strip()]
        poet = parts[0] if parts else ""
        title = parts[-1] if parts else full_title
        path = (first.get("poemFullUrl") or "").strip()
        poet_slug = path.split("/")[1] if path.startswith("/") and path.count("/") > 1 else ""
        tracks = []
        for item in sorted(recitations, key=lambda value: (value.get("audioOrder", 0), value["id"])):
            size = int(item.get("mp3SizeInBytes") or 0)
            total_bytes += size
            tracks.append({
                "recitationID": int(item["id"]),
                "title": (item.get("audioTitle") or title).strip(),
                "artist": (item.get("audioArtist") or "").strip(),
                "artistURL": item.get("audioArtistUrl") or None,
                "mp3URL": item["mp3Url"],
                "xmlURL": item.get("xmlUrl") or None,
                "sizeBytes": size,
                "inSyncWithText": bool(item.get("inSyncWithText")),
            })
        duration = sum(track["sizeBytes"] for track in tracks) / 16_000.0
        poems.append({
            "poemID": poem_id,
            "title": title,
            "fullTitle": full_title,
            "poet": poet,
            "poetSlug": poet_slug,
            "sourceURL": f"https://ganjoor.net{path}",
            "recitations": tracks,
            "recitationCount": len(tracks),
            "durationSeconds": round(duration, 1),
        })

    poems.sort(key=lambda poem: (poem["poet"], poem["title"], poem["poemID"]))
    recitation_count = sum(poem["recitationCount"] for poem in poems)
    if len(poems) != 13_758 or recitation_count != 31_296:
        raise SystemExit(f"unexpected snapshot: {len(poems)} poems, {recitation_count} recitations")
    if any(not poem["recitations"] for poem in poems):
        raise SystemExit("poem with no recitations")
    if any(not track["mp3URL"].startswith("https://i.ganjoor.net/") for poem in poems for track in poem["recitations"]):
        raise SystemExit("unexpected MP3 host")

    output = {
        "schema": 1,
        "generatedAt": datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        "source": SOURCE,
        "provider": "Ganjoor",
        "rightsPolicy": "ganjoor-recitation-free-commercial-attribution",
        "licenceURL": LICENSE,
        "language": "fas",
        "count": len(poems),
        "counts": {
            "poems": len(poems),
            "recitations": recitation_count,
            "poets": len({poem["poet"] for poem in poems}),
            "audioBytes": total_bytes,
        },
        "poems": poems,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps(output, ensure_ascii=False, separators=(",", ":")) + "\n",
        encoding="utf-8",
    )
    print(f"wrote {len(poems)} poems / {recitation_count} recitations to {args.output}")
    print("counts:", json.dumps(output["counts"], ensure_ascii=False))
    print("size:", args.output.stat().st_size)


if __name__ == "__main__":
    main()
