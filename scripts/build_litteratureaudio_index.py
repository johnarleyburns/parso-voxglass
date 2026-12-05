#!/usr/bin/env python3
"""Build the bundled Litteratureaudio French audiobook index.

Only works with an explicit Creative Commons or public-domain licence term are
included. The site's default for works with no licence term is "prior narrator
permission required", which is not something Voxglass can redistribute.

The output is an app-owned snapshot; it is never fetched from CI. Run this as a
release tool when refreshing the catalogue:

    python3 scripts/build_litteratureaudio_index.py

Endpoints (verified 2026-12-05):
  /wp-json/wp/v2/licence
  /wp-json/wp/v2/posts?categories=1&licence=<id>&per_page=100&page=N
  /wp-json/play/play/<postID>  (resolved live at import time)
"""

from __future__ import annotations

import argparse
import concurrent.futures
import html
import json
import re
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

API = "https://www.litteratureaudio.com/wp-json/wp/v2"
SITE = "https://www.litteratureaudio.com"
USER_AGENT = "Voxglass/1.1 (iOS; Litteratureaudio index)"
OUTPUT = Path("Voxglass/Core/Resources/CuratedLists/litteratureaudio-audiobooks.json")
CACHE = Path("/tmp/opencode/litteratureaudio-index-cache")
PER_PAGE = 100
WORKERS = 3

# Most permissive first. A post should normally carry one term.
LICENCE_PRECEDENCE = [
    "domainepublic",
    "by",
    "by-sa",
    "by-nd",
    "by-nc",
    "by-nc-sa",
    "by-nc-nd",
]


def request_json(url: str, cache_name: str, refresh: bool) -> Any:
    CACHE.mkdir(parents=True, exist_ok=True)
    cache_path = CACHE / cache_name
    if cache_path.exists() and not refresh:
        return json.loads(cache_path.read_text(encoding="utf-8"))

    last_error: Exception | None = None
    for attempt in range(5):
        try:
            request = urllib.request.Request(
                url,
                headers={
                    "Accept": "application/json",
                    "User-Agent": USER_AGENT,
                },
            )
            with urllib.request.urlopen(request, timeout=60) as response:
                payload = response.read()
                parsed = json.loads(payload.decode("utf-8"))
                cache_path.write_bytes(payload)
                return parsed
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as error:
            last_error = error
            time.sleep(1.5 * (attempt + 1))
    raise RuntimeError(f"failed to fetch {url}: {last_error}")


def clean_text(value: str) -> str:
    text = html.unescape(value or "")
    text = re.sub(r"<[^>]+>", " ", text)
    return re.sub(r"\s+", " ", text).strip()


def term_names(post: dict[str, Any], taxonomy: str) -> list[str]:
    names: list[str] = []
    for group in post.get("_embedded", {}).get("wp:term", []):
        for term in group:
            if term.get("taxonomy") != taxonomy:
                continue
            name = clean_text(term.get("name", ""))
            if name and name not in names:
                names.append(name)
    return names


def playable(post: dict[str, Any]) -> bool:
    meta = post.get("meta") or {}
    kind = str(meta.get("type") or "")
    if kind not in {"playlist", "single", "1"}:
        return False
    return bool(meta.get("stream")) or bool(meta.get("items"))


def duration_seconds(post: dict[str, Any]) -> float | None:
    milliseconds = (post.get("meta") or {}).get("duration") or 0
    try:
        seconds = float(milliseconds) / 1000.0
    except (TypeError, ValueError):
        return None
    return seconds if seconds > 0 else None


def track_count(post: dict[str, Any]) -> int:
    meta = post.get("meta") or {}
    items = meta.get("items") or []
    if isinstance(items, list) and items:
        return len(items)
    return 1 if meta.get("stream") else 0


def sanitize_book(post: dict[str, Any], licence: str) -> dict[str, Any] | None:
    if not playable(post):
        return None
    title = clean_text((post.get("title") or {}).get("rendered", ""))
    link = (post.get("link") or "").strip()
    if not title or not link:
        return None
    parsed = urllib.parse.urlparse(link)
    host = (parsed.hostname or "").lower()
    if parsed.scheme != "https" or not (
        host == "litteratureaudio.com" or host.endswith(".litteratureaudio.com")
    ):
        return None

    authors = term_names(post, "auteur")
    narrators = term_names(post, "voix")
    count = track_count(post)
    if count <= 0:
        return None

    return {
        "postID": int(post["id"]),
        "slug": post.get("slug") or "",
        "title": title,
        "authors": authors,
        "narrators": narrators,
        "detailsURL": link,
        "durationSeconds": duration_seconds(post),
        "trackCount": count,
        "licence": licence,
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=OUTPUT)
    parser.add_argument("--refresh", action="store_true")
    args = parser.parse_args()

    licences = request_json(
        f"{API}/licence?per_page=100", "licences.json", args.refresh
    )
    licence_by_slug = {term["slug"]: term for term in licences}
    missing = [
        slug for slug in LICENCE_PRECEDENCE if slug not in licence_by_slug
    ]
    if missing:
        raise SystemExit(f"missing expected licence terms: {missing}")

    requests: list[tuple[str, str, int]] = []
    for slug in LICENCE_PRECEDENCE:
        term = licence_by_slug[slug]
        first_url = (
            f"{API}/posts?categories=1&licence={term['id']}&per_page={PER_PAGE}"
            "&page=1&_embed=wp:term&_fields=id,slug,link,title,modified,meta,"
            "licence,auteur,voix,_links,_embedded"
        )
        first_name = f"licence-{slug}-page-1.json"
        first = request_json(first_url, first_name, args.refresh)
        requests.append((slug, first_name, 1))
        if len(first) == PER_PAGE:
            # WordPress paginates via the X-WP-TotalPages header, which
            # urllib does not expose in request_json; conservatively probe
            # until a short page is returned.
            page = 2
            while True:
                page_url = (
                    f"{API}/posts?categories=1&licence={term['id']}&per_page={PER_PAGE}"
                    f"&page={page}&_embed=wp:term&_fields=id,slug,link,title,modified,meta,"
                    "licence,auteur,voix,_links,_embedded"
                )
                page_name = f"licence-{slug}-page-{page}.json"
                page_items = request_json(page_url, page_name, args.refresh)
                requests.append((slug, page_name, page))
                if len(page_items) < PER_PAGE:
                    break
                page += 1

    def load(item: tuple[str, str, int]) -> tuple[str, list[dict[str, Any]]]:
        slug, cache_name, _ = item
        return slug, json.loads((CACHE / cache_name).read_text(encoding="utf-8"))

    by_post: dict[int, dict[str, Any]] = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=WORKERS) as pool:
        for slug, posts in pool.map(load, requests):
            for post in posts:
                book = sanitize_book(post, slug)
                if not book:
                    continue
                existing = by_post.get(book["postID"])
                if existing is None:
                    by_post[book["postID"]] = book
                else:
                    current_rank = LICENCE_PRECEDENCE.index(existing["licence"])
                    new_rank = LICENCE_PRECEDENCE.index(slug)
                    if new_rank < current_rank:
                        by_post[book["postID"]] = book

    books = sorted(by_post.values(), key=lambda item: (item["title"].lower(), item["postID"]))
    counts: dict[str, int] = {}
    for book in books:
        counts[book["licence"]] = counts.get(book["licence"], 0) + 1

    output = {
        "schema": 1,
        "generatedAt": datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        "source": SITE,
        "provider": "Litteratureaudio.com — Des Livres à Lire et à Entendre",
        "licencePolicy": "explicit-cc-or-public-domain-only",
        "count": len(books),
        "licenceCounts": counts,
        "books": books,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps(output, ensure_ascii=False, indent=1) + "\n",
        encoding="utf-8",
    )
    print(f"wrote {len(books)} licensed works to {args.output}")
    print("licence counts:", json.dumps(counts, ensure_ascii=False, sort_keys=True))


if __name__ == "__main__":
    main()
