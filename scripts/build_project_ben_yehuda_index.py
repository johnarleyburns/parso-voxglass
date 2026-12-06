#!/usr/bin/env python3
"""Build the bundled Project Ben-Yehuda Hebrew text index.

The official public-domain dump is a blanket public-domain statement, not a
per-work rights record. It still contains works that Project Ben-Yehuda now
serves only by permission and works whose contributors cannot be verified. The
owner-approved v1 policy is conservative:

  * every credited author/translator with a Wikidata entity must have a known
    death year at or before 1955 (Israel's life+70 rule for pre-2004 works);
  * works with no Wikidata-linked contributor are excluded;
  * works whose author has no Wikidata link are included only when a linked
    translator is verified;
  * the 11 known permission-only works and all 15 unverified/unopenable works
    are excluded.

This produces 22,993 importable work records from the `2026-03` dump. The
research estimate was 22,970; the 23-record difference is the small set of
anonymous-author translations whose linked translator is verified but whose
author cannot be independently checked. Keeping the explicit rule here makes
the result reproducible.

Run as a release tool, never from CI against the live site:

    python3 scripts/build_project_ben_yehuda_index.py
"""

from __future__ import annotations

import argparse
import csv
import json
import re
import urllib.request
from collections import Counter
from datetime import date, datetime, timezone
from pathlib import Path
from typing import Any

RELEASE = "2026-03"
CATALOGUE_URL = (
    "https://github.com/projectbenyehuda/public_domain_dump/"
    f"releases/download/{RELEASE}/pseudocatalogue.csv"
)
RAW_PREFIX = (
    "https://raw.githubusercontent.com/projectbenyehuda/public_domain_dump/"
    f"{RELEASE}/html"
)
SOURCE_URL = f"https://github.com/projectbenyehuda/public_domain_dump/releases/tag/{RELEASE}"
LICENSE_URL = "https://github.com/projectbenyehuda/public_domain_dump/blob/master/LICENSE"
USER_AGENT = "Voxglass/1.1 (iOS; Project Ben-Yehuda index)"
CACHE = Path("/home/arley/tmp/pby")
DEATHS = Path("scripts/data/pby-contributor-deaths.json")
OUTPUT = Path("Voxglass/Core/Resources/CuratedLists/project-ben-yehuda-works.json")

RIGHTS_POLICY = "pd-israel-life70-vetted"
DEATH_CUTOFF = 1955
PERMISSION_ONLY = {
    "3826", "4145", "4469", "4793", "5169", "5489", "5811", "6133",
    "6525", "61319", "61511",
}
UNVERIFIED = {
    "466", "4823", "4913", "23747", "23748", "23749", "23750", "23751",
    "23752", "41704", "42097", "58780", "58781", "58782", "59338",
}
GENRES = {
    "poetry", "prose", "article", "reference", "memoir", "letters",
    "fables", "drama", "lexicon",
}


def fetch_catalogue(refresh: bool) -> list[dict[str, str]]:
    CACHE.mkdir(parents=True, exist_ok=True)
    path = CACHE / "pseudocatalogue.csv"
    if refresh or not path.exists():
        request = urllib.request.Request(
            CATALOGUE_URL, headers={"User-Agent": USER_AGENT}
        )
        with urllib.request.urlopen(request, timeout=180) as response:
            path.write_bytes(response.read())
    with path.open(encoding="utf-8-sig", newline="") as handle:
        rows = list(csv.DictReader(handle))
    if len(rows) != 26_455:
        raise SystemExit(f"unexpected dump row count: {len(rows)}")
    return rows


def split(value: str | None) -> list[str]:
    return [item.strip() for item in (value or "").split(";") if item.strip()]


def qid(uri: str) -> str | None:
    match = re.search(r"/(Q\d+)$", uri.strip())
    return match.group(1) if match else None


def contributor_status(
    uris: list[str], contributors: dict[str, dict[str, Any]]
) -> tuple[bool | None, int | None]:
    if not uris:
        return None, None
    death_years: list[int] = []
    for uri in uris:
        contributor = contributors.get(qid(uri) or "")
        if contributor is None or contributor.get("deathYear") is None:
            return False, None
        year = int(contributor["deathYear"])
        if year > DEATH_CUTOFF:
            return False, None
        death_years.append(year)
    return True, max(death_years) if death_years else None


def normalized_genre(raw: str) -> str:
    value = (raw or "").replace("Translation missing: he.", "").strip().lower()
    return value if value in GENRES else "other"


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=OUTPUT)
    parser.add_argument("--refresh", action="store_true")
    args = parser.parse_args()

    snapshot = json.loads(DEATHS.read_text(encoding="utf-8"))
    if snapshot.get("schema") != 1:
        raise SystemExit("unexpected contributor snapshot schema")
    contributors = {item["qid"]: item for item in snapshot["contributors"]}
    rows = fetch_catalogue(args.refresh)

    eligible: list[dict[str, Any]] = []
    no_verified_contributor = 0
    unsafe_contributor = 0
    excluded_permission = 0
    excluded_unverified = 0
    translations = 0

    for row in rows:
        work_id = (row.get("ID") or "").strip()
        if not work_id:
            raise SystemExit("empty work ID")
        if work_id in PERMISSION_ONLY:
            excluded_permission += 1
            continue
        if work_id in UNVERIFIED:
            excluded_unverified += 1
            continue

        authors = split(row.get("authors"))
        translators = split(row.get("translators"))
        if not authors:
            # A handful of dump rows have only a translator. They cannot be
            # attributed or vetted and are not importable.
            unsafe_contributor += 1
            continue
        author_status, author_death = contributor_status(
            split(row.get("author_uris")), contributors
        )
        translator_status, translator_death = contributor_status(
            split(row.get("translator_uris")), contributors
        )

        if author_status is None and translator_status is None:
            no_verified_contributor += 1
            continue
        if author_status is False or translator_status is False:
            unsafe_contributor += 1
            continue
        if author_status is None and translator_status is not True:
            unsafe_contributor += 1
            continue

        title = (row.get("title") or "").strip()
        if not title:
            raise SystemExit(f"work {work_id} has no title")
        path = (row.get("path") or "").strip()
        if not re.fullmatch(r"/p\d+/m\d+", path):
            raise SystemExit(f"work {work_id} has invalid path {path!r}")
        html_path = f"{path}.html"
        death_year = max(
            year
            for year in (author_death, translator_death)
            if year is not None
        )
        if translators:
            translations += 1

        eligible.append({
            "workID": work_id,
            "title": title,
            "authors": authors,
            "translators": translators,
            "originalLanguage": (row.get("original_language") or "").strip(),
            "genre": normalized_genre(row.get("genre", "")),
            "sourceEdition": (row.get("source_edition") or "").strip(),
            "htmlPath": html_path,
            "sourceURL": f"https://benyehuda.org/read/{work_id}",
            "textURL": f"{RAW_PREFIX}{html_path}",
            "maxContributorDeathYear": death_year,
        })

    eligible.sort(key=lambda work: (work["title"], int(work["workID"])))
    counts = {
        "dumpWorks": len(rows),
        "sitePublicDomain": 26_766,
        "noVerifiedContributor": no_verified_contributor,
        "unsafeContributor": unsafe_contributor,
        "permissionOnlyExcluded": excluded_permission,
        "unverifiedExcluded": excluded_unverified,
        "eligible": len(eligible),
        "translations": translations,
        "pre1930DeathCore": sum(
            1 for work in eligible if work["maxContributorDeathYear"] <= 1929
        ),
    }
    if len(eligible) + no_verified_contributor + unsafe_contributor + excluded_permission + excluded_unverified != len(rows):
        raise SystemExit(f"work count mismatch: {counts}")
    if len({work["workID"] for work in eligible}) != len(eligible):
        raise SystemExit("duplicate work IDs")
    if any(work["maxContributorDeathYear"] > DEATH_CUTOFF for work in eligible):
        raise SystemExit("a work exceeds the death-year cutoff")
    if any(work["workID"] in PERMISSION_ONLY | UNVERIFIED for work in eligible):
        raise SystemExit("an excluded work survived")
    if any(not work["authors"] for work in eligible):
        raise SystemExit("an included work has no credited author")

    genre_counts = Counter(work["genre"] for work in eligible)
    output = {
        "schema": 1,
        "generatedAt": datetime.now(timezone.utc)
        .replace(microsecond=0)
        .isoformat()
        .replace("+00:00", "Z"),
        "snapshotDate": date.today().isoformat(),
        "source": SOURCE_URL,
        "sourceRelease": RELEASE,
        "sourceModified": "2026-03-07",
        "provider": "Project Ben-Yehuda (פרויקט בן־יהודה)",
        "rightsPolicy": RIGHTS_POLICY,
        "rightsSource": LICENSE_URL,
        "contributorSnapshot": str(DEATHS),
        "count": len(eligible),
        "counts": counts,
        "genres": dict(sorted(genre_counts.items())),
        "works": eligible,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps(output, ensure_ascii=False, separators=(",", ":")) + "\n",
        encoding="utf-8",
    )
    print(f"wrote {len(eligible)} works to {args.output}")
    print("counts:", json.dumps(counts, ensure_ascii=False, sort_keys=True))
    print("genres:", json.dumps(dict(sorted(genre_counts.items())), ensure_ascii=False))
    print("size:", args.output.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
