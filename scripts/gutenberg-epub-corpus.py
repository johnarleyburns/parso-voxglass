#!/usr/bin/env python3
"""Download a deterministic random corpus of readable Project Gutenberg EPUBs.

Used by the one-off EPUB corpus audit, not by the normal test path. The
selection is a seeded shuffle of the mirror catalog, filtered to EPUBs that
are small enough for a test corpus and contain substantial readable text.
"""

import argparse
import concurrent.futures
import hashlib
import html
import io
import json
import random
import re
import sys
import urllib.request
import zipfile
import zlib
from pathlib import Path

MIRROR = "https://gutenberg.parso.guru/gutenberg"
HEADERS = {"User-Agent": "Voxglass/1.1 (iOS; Read with AI)"}


def get(url: str) -> bytes:
    request = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(request, timeout=60) as response:
        return response.read()


def readable_text_length(data: bytes) -> int:
    if not data.startswith(b"PK"):
        return 0
    try:
        archive = zipfile.ZipFile(io.BytesIO(data))
        if "META-INF/container.xml" not in archive.namelist():
            return 0
        chunks = []
        for name in archive.namelist():
            if not name.lower().endswith((".xhtml", ".html", ".htm")):
                continue
            markup = archive.read(name).decode("utf-8", "replace")
            markup = re.sub(r"<head[^>]*>.*?</head>", "", markup, flags=re.S | re.I)
            markup = re.sub(r"<[^>]+>", " ", markup)
            chunks.append(html.unescape(markup))
        return len(re.sub(r"\s+", " ", " ".join(chunks)).strip())
    except Exception:
        return 0


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--count", type=int, default=400)
    parser.add_argument("--seed", type=int, default=20261129)
    parser.add_argument("--max-bytes", type=int, default=1_500_000)
    parser.add_argument("--min-characters", type=int, default=5_000)
    parser.add_argument("--workers", type=int, default=8)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    output: Path = args.output
    output.mkdir(parents=True, exist_ok=True)
    for stale in output.glob("book-*.epub"):
        stale.unlink()
    (output / "manifest.json").unlink(missing_ok=True)

    catalog = json.loads(get(f"{MIRROR}/catalog/manifest.json"))
    index = json.loads(zlib.decompress(
        get(f"{MIRROR}/catalog/{catalog['index']}")
    ))
    books = [book for book in index["books"] if book.get("epub")]
    random.Random(args.seed).shuffle(books)
    print(
        f"catalog {catalog['version']} books={catalog['bookCount']} "
        f"with EPUB={len(books)} target={args.count} seed={args.seed}",
        flush=True,
    )

    def try_book(book: dict) -> tuple[dict, bytes] | None:
        url = f"{MIRROR}/{book['epub']}"
        try:
            data = get(url)
        except Exception as error:
            print(f"skip {book['id']}: download {error}", flush=True)
            return None
        if len(data) > args.max_bytes:
            return None
        if readable_text_length(data) < args.min_characters:
            print(f"skip {book['id']}: little readable text", flush=True)
            return None
        name = f"book-{book['id']}.epub"
        return ({
            "id": book["id"],
            "title": book["title"],
            "authors": book.get("authors", []),
            "epub": book["epub"],
            "bytes": len(data),
            "sha256": hashlib.sha256(data).hexdigest(),
            "fixture": name,
        }, data)

    picked: list[dict] = []
    chunk_size = max(args.workers * 4, 16)
    for start in range(0, len(books), chunk_size):
        if len(picked) >= args.count:
            break
        chunk = books[start:start + chunk_size]
        with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as pool:
            for result in pool.map(try_book, chunk):
                if result is not None and len(picked) < args.count:
                    metadata, data = result
                    (output / metadata["fixture"]).write_bytes(data)
                    picked.append(metadata)
                    if len(picked) % 25 == 0 or len(picked) == args.count:
                        print(f"picked {len(picked)}/{args.count}", flush=True)
        if len(picked) < args.count:
            print(f"scanned {min(start + chunk_size, len(books))}/{len(books)} candidates", flush=True)

    manifest = {
        "seed": args.seed,
        "catalogVersion": catalog["version"],
        "catalogBookCount": catalog["bookCount"],
        "maxBytes": args.max_bytes,
        "minCharacters": args.min_characters,
        "books": picked,
    }
    (output / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n"
    )
    total = sum(item["bytes"] for item in picked)
    print(f"wrote {len(picked)} EPUBs, {total / 1_000_000:.1f} MB to {output}", flush=True)
    return 0 if len(picked) == args.count else 1


if __name__ == "__main__":
    sys.exit(main())
