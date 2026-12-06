#!/usr/bin/env python3
"""Fetch the Wikidata death-year snapshot used to vet Project Ben-Yehuda works.

The dump's `pseudocatalogue.csv` links contributors to Wikidata QIDs but has no
life dates. Project Ben-Yehuda's Hebrew public-domain dump is not a clean rights
set: it still contains permission-only and unverified works. This release-time
snapshot lets the index generator keep only works whose every credited author
and translator has a known death year at or before 1955 (Israel's life+70 rule
for works published before 2004).

Run only as a release tool. The app and CI read the checked-in snapshot:

    python3 scripts/fetch_pby_contributor_deaths.py

Output:
    scripts/data/pby-contributor-deaths.json
"""

from __future__ import annotations

import argparse
import csv
import json
import re
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import date, datetime, timezone
from pathlib import Path

CATALOGUE_URL = (
    "https://github.com/projectbenyehuda/public_domain_dump/"
    "releases/download/2026-03/pseudocatalogue.csv"
)
SPARQL_URL = "https://query.wikidata.org/sparql"
USER_AGENT = "Voxglass/1.1 (iOS; Project Ben-Yehuda contributor snapshot)"
CACHE = Path("/home/arley/tmp/pby")
OUTPUT = Path("scripts/data/pby-contributor-deaths.json")
BATCH_SIZE = 250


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
        return list(csv.DictReader(handle))


def contributor_qids(rows: list[dict[str, str]]) -> list[str]:
    qids: set[str] = set()
    for row in rows:
        for column in ("author_uris", "translator_uris"):
            for value in (row.get(column) or "").split(";"):
                match = re.search(r"/(Q\d+)$", value.strip())
                if match and match.group(1) != "Q0":
                    qids.add(match.group(1))
    return sorted(qids, key=lambda qid: int(qid[1:]))


def query_batch(qids: list[str]) -> dict[str, dict[str, object]]:
    values = " ".join(f"wd:{qid}" for qid in qids)
    query = f"""
SELECT ?item ?itemLabel (MIN(?death) AS ?deathDate) WHERE {{
  VALUES ?item {{ {values} }}
  OPTIONAL {{ ?item wdt:P570 ?death. }}
  SERVICE wikibase:label {{ bd:serviceParam wikibase:language "en,he". }}
}}
GROUP BY ?item ?itemLabel
"""
    body = urllib.parse.urlencode({"query": query}).encode("utf-8")
    request = urllib.request.Request(
        SPARQL_URL,
        data=body,
        headers={
            "Accept": "application/sparql-results+json",
            "Content-Type": "application/x-www-form-urlencoded; charset=utf-8",
            "User-Agent": USER_AGENT,
        },
        method="POST",
    )
    for attempt in range(6):
        try:
            with urllib.request.urlopen(request, timeout=120) as response:
                payload = json.loads(response.read().decode("utf-8"))
            break
        except (urllib.error.URLError, TimeoutError) as error:
            if attempt == 5:
                raise
            print(f"  retry {attempt + 1}: {error}", flush=True)
            time.sleep(3 * (attempt + 1))
    result: dict[str, dict[str, object]] = {}
    for binding in payload["results"]["bindings"]:
        qid = binding["item"]["value"].rsplit("/", 1)[-1]
        death = binding.get("deathDate", {}).get("value", "")
        year = None
        if death:
            match = re.match(r"[+-]?(\d{1,4})-", death)
            if match:
                year = int(match.group(1))
        result[qid] = {
            "qid": qid,
            "label": binding.get("itemLabel", {}).get("value", ""),
            "deathYear": year,
        }
    return result


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--refresh", action="store_true", help="re-download the CSV")
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()

    rows = fetch_catalogue(args.refresh)
    if len(rows) != 26_455:
        raise SystemExit(f"unexpected pseudocatalogue row count: {len(rows)}")
    qids = contributor_qids(rows)
    print(f"catalogue rows: {len(rows)}, unique contributor QIDs: {len(qids)}")

    contributors: dict[str, dict[str, object]] = {}
    for start in range(0, len(qids), BATCH_SIZE):
        batch = qids[start : start + BATCH_SIZE]
        print(f"querying Wikidata {start + 1}-{start + len(batch)}", flush=True)
        contributors.update(query_batch(batch))
        time.sleep(1.0)

    missing = [qid for qid in qids if qid not in contributors]
    if missing:
        raise SystemExit(f"Wikidata omitted {len(missing)} QIDs: {missing[:5]}")
    known_deaths = sum(
        1 for value in contributors.values() if value["deathYear"] is not None
    )
    output = {
        "schema": 1,
        "fetchedAt": datetime.now(timezone.utc)
        .replace(microsecond=0)
        .isoformat()
        .replace("+00:00", "Z"),
        "source": "https://query.wikidata.org/",
        "catalogue": CATALOGUE_URL,
        "snapshotDate": date.today().isoformat(),
        "count": len(contributors),
        "knownDeathYears": known_deaths,
        "contributors": [
            contributors[qid] for qid in sorted(contributors, key=lambda q: int(q[1:]))
        ],
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps(output, ensure_ascii=False, indent=1) + "\n", encoding="utf-8"
    )
    print(f"wrote {len(contributors)} contributors to {args.output}")
    print(f"known death years: {known_deaths}, missing: {len(contributors) - known_deaths}")
    print(f"size: {args.output.stat().st_size} bytes")


if __name__ == "__main__":
    main()
