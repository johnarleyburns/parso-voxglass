#!/usr/bin/env python3
"""Build the bundled Perseus / First1KGreek Latin and Ancient Greek index.

Only original-language editions (``grc``/``lat``) from the CC BY-SA 4.0 GitHub
TEI repositories are included. Modern translations and the all-rights-reserved
Perseus 4 website are not sources.

Run as a release tool:

    python3 scripts/build_perseus_index.py --refresh

Offline validation:

    python3 scripts/build_perseus_index.py --check
"""

from __future__ import annotations

import argparse
import json
import re
import urllib.request
import xml.etree.ElementTree as ET
import zipfile
from datetime import datetime, timezone
from pathlib import Path

CACHE = Path("/home/arley/tmp/perseus")
OUTPUT = Path("Voxglass/Core/Resources/CuratedLists/perseus-works.json")
FIRST1K_CATALOG = "https://raw.githubusercontent.com/OpenGreekAndLatin/First1KGreek/master/catalog.json"
REPOS = {
    "grc": ("PerseusDL/canonical-greekLit", "https://codeload.github.com/PerseusDL/canonical-greekLit/zip/refs/heads/master"),
    "lat": ("PerseusDL/canonical-latinLit", "https://codeload.github.com/PerseusDL/canonical-latinLit/zip/refs/heads/master"),
}
XML_LANG = "{http://www.w3.org/XML/1998/namespace}lang"
TI = {"ti": "http://chs.harvard.edu/xmlns/cts"}
USER_AGENT = "Voxglass/1.1 (iOS; Perseus index)"
READER = "https://scaife.perseus.org/reader/"


def download(url: str, path: Path, refresh: bool) -> None:
    if path.exists() and not refresh:
        return
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=180) as response:
        path.write_bytes(response.read())


def extract(archive: Path, refresh: bool) -> Path:
    target = CACHE / archive.stem
    if target.exists() and not refresh:
        return target
    with zipfile.ZipFile(archive) as zipped:
        zipped.extractall(CACHE)
    matches = sorted(CACHE.glob(archive.stem + "-*"))
    if not matches:
        raise SystemExit(f"missing extracted {archive.stem}")
    return matches[0]


def perseus_works(refresh: bool) -> list[dict]:
    works: list[dict] = []
    for language, (repo, url) in REPOS.items():
        archive = CACHE / (repo.split("/")[1] + ".zip")
        download(url, archive, refresh)
        root = extract(archive, refresh) / "data"
        groups: dict[str, str] = {}
        for path in root.glob("*/__cts__.xml"):
            try:
                element = ET.parse(path).getroot()
            except ET.ParseError:
                continue
            group = element.find("ti:groupname", TI)
            groups[element.attrib.get("urn", "")] = (
                group.text.strip() if group is not None and group.text else ""
            )
        for path in root.glob("*/*/__cts__.xml"):
            try:
                element = ET.parse(path).getroot()
            except ET.ParseError:
                continue
            title_node = element.find("ti:title", TI)
            title = title_node.text.strip() if title_node is not None and title_node.text else ""
            work_urn = element.attrib.get("urn", "")
            author = groups.get(element.attrib.get("groupUrn", ""), "")
            for edition in element.findall("ti:edition", TI):
                if edition.attrib.get(XML_LANG) != language:
                    continue
                edition_urn = edition.attrib.get("urn", "")
                if not edition_urn:
                    continue
                label_node = edition.find("ti:label", TI)
                label = label_node.text.strip() if label_node is not None and label_node.text else title
                urn_parts = edition_urn.split(":")
                if len(urn_parts) != 4:
                    continue
                textgroup, work, edition_name = urn_parts[3].split(".", 2)
                xml_url = (
                    f"https://raw.githubusercontent.com/{repo}/master/"
                    f"data/{textgroup}/{work}/{textgroup}.{work}.{edition_name}.xml"
                )
                works.append({
                    "source": "Perseus",
                    "urn": edition_urn,
                    "title": title or label,
                    "author": author or "Unknown author",
                    "language": language,
                    "editionLabel": label,
                    "repo": repo,
                    "xmlURL": xml_url,
                    "scaifeURL": READER + edition_urn,
                    "wordCount": None,
                    "rights": "cc-by-sa-4.0",
                })
    return works


def first1k_works(refresh: bool) -> list[dict]:
    cache = CACHE / "first1k-catalog.json"
    download(FIRST1K_CATALOG, cache, refresh)
    catalog = json.loads(cache.read_text(encoding="utf-8"))["catalog"]
    works: list[dict] = []
    for item in catalog:
        urn = item.get("urn", "")
        if not re.search(r"-(grc|lat)\d*$", urn):
            continue
        language = "grc" if re.search(r"-grc\d*$", urn) else "lat"
        parts = urn.split(":")
        if len(parts) != 4:
            continue
        textgroup, work, edition = parts[3].split(".", 2)
        xml_url = (
            "https://raw.githubusercontent.com/OpenGreekAndLatin/First1KGreek/master/"
            f"data/{textgroup}/{work}/{textgroup}.{work}.{edition}.xml"
        )
        works.append({
            "source": "First1KGreek",
            "urn": urn,
            "title": item.get("work_name") or item.get("group_name") or "Untitled",
            "author": item.get("group_name") or "Unknown author",
            "language": language,
            "editionLabel": item.get("work_name") or "",
            "repo": "OpenGreekAndLatin/First1KGreek",
            "xmlURL": xml_url,
            "scaifeURL": item.get("scaife") or READER + urn,
            "wordCount": item.get("wordcount"),
            "rights": "cc-by-sa-4.0",
        })
    return works


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=OUTPUT)
    parser.add_argument("--refresh", action="store_true")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if args.check:
        data = json.loads(args.output.read_text(encoding="utf-8"))
        if data.get("schema") != 1 or data.get("rightsPolicy") != "cc-by-sa-4.0":
            raise SystemExit("bad index header")
        if data.get("count") != len(data.get("works", [])):
            raise SystemExit("count mismatch")
        if any(work["language"] not in {"grc", "lat"} for work in data["works"]):
            raise SystemExit("non-original language")
        if len({work["urn"] for work in data["works"]}) != data["count"]:
            raise SystemExit("duplicate URN")
        print(f"check ok: {data['count']} works")
        return

    CACHE.mkdir(parents=True, exist_ok=True)
    works = perseus_works(args.refresh) + first1k_works(args.refresh)
    works = [work for work in works if work["title"] and work["author"]]
    works.sort(key=lambda work: (work["author"], work["title"], work["urn"]))
    if len({work["urn"] for work in works}) != len(works):
        raise SystemExit("duplicate URN")
    counts = {
        "total": len(works),
        "greek": sum(1 for work in works if work["language"] == "grc"),
        "latin": sum(1 for work in works if work["language"] == "lat"),
        "perseus": sum(1 for work in works if work["source"] == "Perseus"),
        "first1k": sum(1 for work in works if work["source"] == "First1KGreek"),
        "authors": len({work["author"] for work in works}),
    }
    output = {
        "schema": 1,
        "generatedAt": datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        "source": "https://github.com/PerseusDL and https://github.com/OpenGreekAndLatin/First1KGreek",
        "provider": "Perseus Digital Library and First1KGreek",
        "rightsPolicy": "cc-by-sa-4.0",
        "licenceURL": "https://creativecommons.org/licenses/by-sa/4.0/",
        "count": len(works),
        "counts": counts,
        "works": works,
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps(output, ensure_ascii=False, separators=(",", ":")) + "\n",
        encoding="utf-8",
    )
    print(f"wrote {len(works)} works to {args.output}")
    print(json.dumps(counts, ensure_ascii=False))
    print("size", args.output.stat().st_size)


if __name__ == "__main__":
    main()
