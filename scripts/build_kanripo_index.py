#!/usr/bin/env python3
"""Build the bundled Kanripo (Kanseki Repository) Chinese text index.

The shipped catalogue is the Tier A Wenyuange Siku Quanshu (WYG, 1782) set from
KR1-KR5. Each work's actual repository branch and base edition are validated;
the catalogue's WYG label alone is not trusted. KR6, ZHDZ, SJB (1988 Sanjia ben),
SBCK, HFL, CK-KZ, DZJY, tls, and CHANT editions are excluded.

Run as a release tool, never from CI against GitHub:

    GITHUB_TOKEN=... python3 scripts/build_kanripo_index.py --refresh

Offline validation of the committed snapshot:

    python3 scripts/build_kanripo_index.py --check
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from collections import Counter
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

CATALOG_COMMIT = "781711923e2ce6f82f6dacfb8576cd80774b7ec0"
CATALOG_SOURCE = "https://github.com/kanripo/KR-Catalog"
CATALOG_MODIFIED = "2026-10-06T09:12:09Z"
PROVIDER = "Kanseki Repository (Kanripo)"
RIGHTS_POLICY = "cc-by-sa-4.0-premodern"
LICENSE_URL = "https://creativecommons.org/licenses/by-sa/4.0/"
USER_AGENT = "Voxglass/1.1 (iOS; Kanripo index)"
CACHE = Path("/home/arley/tmp/kanripo")
OUTPUT = Path("Voxglass/Core/Resources/CuratedLists/kanripo-works.json")
LEAF_FILES = 79
WYG_DIVISIONS = {"KR1", "KR2", "KR3", "KR4", "KR5"}
EXCLUDED_EDITIONS = {
    "SBCK", "SJB", "ZHDZ", "HFL", "CK-KZ", "DZJY", "tls", "CHANT",
    "CBETA", "T", "X", "orig",
}
DYNASTIES = {
    "周", "秦", "漢", "東漢", "三國", "魏", "吳", "蜀", "晉", "東晉",
    "南朝宋", "劉宋", "南齊", "梁", "陳", "北魏", "北齊", "北周", "隋",
    "唐", "五代", "後蜀", "南唐", "宋", "北宋", "南宋", "遼", "金", "元",
    "明", "清", "高麗", "朝鮮", "日本", "民國", "近", "現代",
}
DIVISION_NAMES = {
    "KR1": "經部", "KR2": "史部", "KR3": "子部", "KR4": "集部",
    "KR5": "道部", "KR6": "佛部",
}
HEADER = re.compile(r"^\*\*\* (KR[1-6][a-z]\d{4})\s+(.*)$")
PROP = re.compile(r"^\s*:([A-Za-z_]+):\s*(.*)$")
LINK = re.compile(r"\[\[file:([^:\]]+)(?:::[^\]]*)?\]\[([^\]]*)\]\]")
NAMED_LINK = re.compile(r"\[\[file:([^:\]]+)\]\]")
HAN = re.compile(r"[\u3400-\u9FFF\uF900-\uFAFF]")
PUNCTUATION = set("，。；：！？、「」『』（）〈〉《》…—·")
PAREN = re.compile(r"[(（][^()（）]*[)）]")


def gh_token() -> str:
    token = os.environ.get("GITHUB_TOKEN", "").strip()
    if token:
        return token
    try:
        return subprocess.check_output(["gh", "auth", "token"], text=True).strip()
    except Exception:
        raise SystemExit("GITHUB_TOKEN or an authenticated gh CLI is required")


def fetch_bytes(url: str, timeout: int = 45) -> bytes | None:
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    for attempt in range(6):
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            if error.code in (404, 410):
                return None
            if error.code == 429 or 500 <= error.code < 600:
                time.sleep(1.5 * (attempt + 1))
                continue
            raise
        except (urllib.error.URLError, TimeoutError):
            if attempt == 5:
                raise
            time.sleep(1.5 * (attempt + 1))
    return None


def cache_path(kind: str, key: str, suffix: str = ".txt") -> Path:
    digest = hashlib.sha256(key.encode()).hexdigest()[:24]
    directory = CACHE / kind
    directory.mkdir(parents=True, exist_ok=True)
    return directory / f"{digest}{suffix}"


def cached_text(kind: str, key: str, url: str) -> str | None:
    path = cache_path(kind, key)
    if path.exists():
        return path.read_text(encoding="utf-8")
    data = fetch_bytes(url)
    if data is None:
        return None
    text = data.decode("utf-8-sig", errors="replace")
    path.write_text(text, encoding="utf-8")
    return text


def download_catalog(refresh: bool) -> Path:
    CACHE.mkdir(parents=True, exist_ok=True)
    directory = CACHE / f"KR-Catalog-{CATALOG_COMMIT}"
    if refresh and directory.exists():
        import shutil
        shutil.rmtree(directory)
    if not directory.exists():
        archive = CACHE / "KR-Catalog.zip"
        if refresh or not archive.exists():
            data = fetch_bytes(f"https://codeload.github.com/kanripo/KR-Catalog/zip/{CATALOG_COMMIT}", timeout=120)
            if data is None:
                raise SystemExit("could not download KR-Catalog")
            archive.write_bytes(data)
        import zipfile
        with zipfile.ZipFile(archive) as zipped:
            zipped.extractall(CACHE)
    matches = sorted(CACHE.glob(f"KR-Catalog-{CATALOG_COMMIT}"))
    if not matches:
        raise SystemExit("KR-Catalog extraction directory missing")
    return matches[0]


def parse_person_properties(lines: list[str]) -> dict[str, str]:
    properties: dict[str, str] = {}
    for line in lines:
        match = PROP.match(line)
        if match:
            properties[match.group(1)] = match.group(2).strip()
    return properties


def parse_catalog(directory: Path) -> list[dict[str, Any]]:
    files = sorted((directory / "KR").glob("KR[1-6][a-z].txt"))
    if len(files) != LEAF_FILES:
        raise SystemExit(f"expected {LEAF_FILES} leaf files, found {len(files)}")
    entries: list[dict[str, Any]] = []
    for path in files:
        text = path.read_text(encoding="utf-8-sig")
        current: dict[str, Any] | None = None
        section: str | None = None
        person_lines: list[str] = []
        subcategory = path.stem.removeprefix("KR")

        def finish_person() -> None:
            nonlocal person_lines
            if current is not None and person_lines and current["people"]:
                current["people"][-1]["properties"] = parse_person_properties(person_lines)
            person_lines = []

        for raw in text.splitlines():
            if raw.startswith("** ") and not raw.startswith("***"):
                parts = raw[3:].strip().split()
                if len(parts) >= 3:
                    subcategory = parts[-1]
                continue
            match = HEADER.match(raw)
            if match:
                finish_person()
                if current:
                    entries.append(current)
                current = {
                    "id": match.group(1),
                    "header": match.group(2).strip(),
                    "properties": {},
                    "people": [],
                    "editions": [],
                    "file": path.name,
                    "subcategory": subcategory,
                }
                section = None
                continue
            if current is None:
                continue
            if raw.startswith("**** "):
                finish_person()
                section = raw[5:].strip()
                continue
            if raw.startswith("***** ") and section == "人物":
                finish_person()
                current["people"].append({"name": raw[6:].strip(), "properties": {}})
                person_lines = []
                continue
            if raw.startswith("***** ") and section == "版本":
                finish_person()
                parts = raw[6:].strip().split()
                if parts:
                    code = parts[0]
                    if code not in current["editions"]:
                        current["editions"].append(code)
                continue
            if section == "人物" and current["people"]:
                person_lines.append(raw)
                continue
            prop = PROP.match(raw)
            if prop and section is None:
                current["properties"][prop.group(1)] = prop.group(2).strip()
        finish_person()
        if current:
            entries.append(current)
    if len(entries) != 10_148:
        raise SystemExit(f"expected 10148 catalogue entries, found {len(entries)}")
    return entries


def split_header(header: str) -> tuple[str, str, str]:
    header = header.strip()
    if header.endswith("--"):
        header = header[:-2]
    parts = header.rsplit("-", 2)
    if len(parts) == 3:
        title, dynasty, author = parts
        if dynasty in DYNASTIES or dynasty == "":
            return title.strip(), dynasty.strip(), author.strip()
    if len(parts) == 2:
        title, dynasty = parts
        if dynasty in DYNASTIES:
            return title.strip(), dynasty.strip(), ""
    return header, "", ""


def primary_author(header_author: str, people: list[dict[str, Any]]) -> str:
    if header_author:
        return header_author
    for person in people:
        if person["properties"].get("FUNCTION", "") in {"撰", "著"}:
            return person["name"]
    return people[0]["name"] if people else ""


def primary_dynasty(header_dynasty: str, people: list[dict[str, Any]]) -> str:
    if header_dynasty:
        return header_dynasty
    for person in people:
        value = person["properties"].get("DYNASTY", "")
        if value:
            return value
    return ""


def fetch_refs(work_ids: list[str], token: str) -> dict[str, dict[str, Any]]:
    result: dict[str, dict[str, Any]] = {}
    endpoint = "https://api.github.com/graphql"
    for start in range(0, len(work_ids), 50):
        batch = work_ids[start : start + 50]
        fields = []
        for index, work_id in enumerate(batch):
            fields.append(
                f'r{index}: repository(owner:"kanripo", name:"{work_id}") '
                "{ nameWithOwner refs(refPrefix:\"refs/heads/\", first:20) "
                "{ nodes { name target { ... on Commit { oid } } } } }"
            )
        query = "query {" + " ".join(fields) + "}"
        body = json.dumps({"query": query}).encode()
        request = urllib.request.Request(
            endpoint,
            data=body,
            headers={
                "Authorization": f"bearer {token}",
                "Content-Type": "application/json",
                "User-Agent": USER_AGENT,
            },
        )
        data: dict[str, Any] | None = None
        for attempt in range(4):
            try:
                with urllib.request.urlopen(request, timeout=60) as response:
                    data = json.loads(response.read().decode())
                break
            except urllib.error.HTTPError as error:
                if error.code in (502, 503, 504) and attempt < 3:
                    time.sleep(3 * (attempt + 1))
                    continue
                raise
        if not data or "data" not in data:
            raise SystemExit(f"GraphQL failure: {data}")
        for index, work_id in enumerate(batch):
            repository = data["data"].get(f"r{index}")
            if not repository:
                result[work_id] = {"exists": False, "refs": {}}
                continue
            refs = {
                node["name"]: node["target"]["oid"]
                for node in repository["refs"]["nodes"]
                if node.get("target") and node["target"].get("oid")
            }
            result[work_id] = {"exists": True, "refs": refs}
        print(f"  refs {min(start + 50, len(work_ids))}/{len(work_ids)}", flush=True)
        time.sleep(0.3)
    return result


def parse_readme(text: str) -> dict[str, Any]:
    title = ""
    for line in text.splitlines():
        if line.upper().startswith("#+TITLE:"):
            title = line.split(":", 1)[1].strip()
            break
    links: list[dict[str, str]] = []
    for match in LINK.finditer(text):
        links.append({"file": match.group(1), "label": match.group(2).strip()})
    if not links:
        for match in NAMED_LINK.finditer(text):
            filename = match.group(1)
            links.append({"file": filename, "label": Path(filename).stem})
    return {
        "title": title,
        "links": links,
        "says_wyg": bool(re.search(r"(?:/|\\)\s*WYG\s*$", title, re.IGNORECASE)),
    }


def first_nonempty_chapter(
    work_id: str,
    branch: str,
    commit: str,
    links: list[dict[str, str]],
) -> tuple[str, str] | None:
    candidates = []
    for link in links:
        filename = link["file"]
        if filename.endswith(".txt") and filename not in candidates:
            candidates.append(filename)
    if not candidates:
        candidates = [f"{work_id}_001.txt"]
    for filename in candidates[:3]:
        url = f"https://raw.githubusercontent.com/kanripo/{work_id}/{commit}/{filename}"
        text = cached_text("chapters", f"{work_id}|{commit}|{filename}", url)
        if text is None:
            continue
        body = "\n".join(
            line for line in text.splitlines()
            if not line.startswith("#") and line.strip()
        )
        if body.strip():
            return filename, text
    return None


def base_edition_of(text: str) -> str:
    for line in text.splitlines()[:40]:
        match = re.match(r"^#\+PROPERTY:\s*BASEEDITION\s+(.+)$", line, re.IGNORECASE)
        if match:
            return match.group(1).strip()
    return ""


def choose_valid_branch(
    work: dict[str, Any],
    refs: dict[str, str],
) -> dict[str, Any] | None:
    catalog_source = work["properties"].get("SOURCE", "")
    catalog_says_wyg = "文淵閣版" in catalog_source
    candidates = []
    for branch in ("master", "WYG"):
        commit = refs.get(branch)
        if not commit:
            continue
        url = f"https://raw.githubusercontent.com/kanripo/{work['id']}/{commit}/Readme.org"
        readme_text = cached_text("readmes", f"{work['id']}|{commit}", url)
        if readme_text is None:
            continue
        readme = parse_readme(readme_text)
        chapter = first_nonempty_chapter(work["id"], branch, commit, readme["links"])
        if chapter is None:
            continue
        filename, chapter_text = chapter
        base_edition = base_edition_of(chapter_text)
        has_wyg_marker = "_WYG_" in chapter_text
        has_sbck_marker = "_SBCK_" in chapter_text
        if base_edition and base_edition.upper() != "WYG":
            continue
        if base_edition.upper() == "WYG":
            confidence = "high"
            source = "baseedition"
        elif readme["says_wyg"] and has_wyg_marker:
            confidence = "medium"
            source = "readme+marker"
        elif catalog_says_wyg and has_wyg_marker:
            confidence = "high"
            source = "catalogue+marker"
        elif readme["says_wyg"]:
            confidence = "medium"
            source = "readme"
        else:
            continue
        candidates.append({
            "branch": branch,
            "commit": commit,
            "readme": readme,
            "chapterFile": filename,
            "chapterText": chapter_text,
            "baseEdition": base_edition or "WYG",
            "baseEditionSource": source,
            "baseEditionConfidence": confidence,
            "mixedWitness": has_wyg_marker and has_sbck_marker,
        })
        if branch == "master":
            break
    return candidates[0] if candidates else None


def chapter_stats(text: str) -> tuple[int, int, float, float]:
    clean = re.sub(r"<[^>]+>", "", text).replace("¶", "")
    clean = "\n".join(
        line for line in clean.splitlines() if not line.startswith("#")
    )
    han = len(HAN.findall(clean))
    punctuation = sum(1 for char in clean if char in PUNCTUATION)
    density = (punctuation / han * 1000) if han else 0.0
    commentary_han = sum(len(HAN.findall(block)) for block in PAREN.findall(clean))
    ratio = (commentary_han / han) if han else 0.0
    return han, punctuation, density, ratio


_OPENCC = None


def simplified(text: str) -> str:
    global _OPENCC
    try:
        if _OPENCC is None:
            import opencc  # type: ignore
            _OPENCC = opencc.OpenCC("t2s")
        return _OPENCC.convert(text)
    except Exception:
        return text


def clean_sort_title(title: str) -> str:
    import unicodedata
    value = unicodedata.normalize("NFKC", title)
    value = value.strip(" \t\r\n，。；：！？、「」『』（）〈〉《》…—·,.;:!?()[]{}<>\"'“”‘’")
    return re.sub(r"\s+", " ", value)


def build_index(entries: list[dict[str, Any]], token: str, limit: int | None) -> dict[str, Any]:
    core = [entry for entry in entries if entry["id"][:3] in WYG_DIVISIONS]
    wyg = [entry for entry in core if "WYG" in entry["editions"]]
    print(f"core={len(core)} WYG candidates={len(wyg)}")
    if limit:
        wyg = wyg[:limit]
    work_ids = [entry["id"] for entry in wyg]
    refs_path = CACHE / "refs.json"
    if refs_path.exists():
        refs = json.loads(refs_path.read_text())
    else:
        refs = fetch_refs(work_ids, token)
        refs_path.write_text(json.dumps(refs, ensure_ascii=False))
    missing = [wid for wid in work_ids if wid not in refs]
    if missing:
        refs.update(fetch_refs(missing, token))
        refs_path.write_text(json.dumps(refs, ensure_ascii=False))

    works: list[dict[str, Any]] = []
    excluded_edition = 0
    excluded_missing = 0
    excluded_empty = 0
    excluded_no_wyg = 0
    low_punctuation = 0

    def resolve(entry: dict[str, Any]) -> dict[str, Any] | None:
        info = refs.get(entry["id"], {})
        if not info.get("exists"):
            return {"error": "missing"}
        refs_map = info.get("refs", {})
        if not refs_map:
            return {"error": "empty"}
        chosen = choose_valid_branch(entry, refs_map)
        if not chosen:
            return {"error": "no_wyg"}
        title, dynasty, author = split_header(entry["header"])
        if not title:
            return {"error": "empty"}
        people = entry["people"]
        author = primary_author(author, people)
        dynasty = primary_dynasty(dynasty, people)
        chapter_text = chosen["chapterText"]
        han, punctuation, density, commentary = chapter_stats(chapter_text)
        if han == 0:
            return {"error": "empty"}
        work = {
            "workID": entry["id"],
            "title": title,
            "titleSimplified": simplified(title),
            "sortTitle": clean_sort_title(title),
            "authors": [author] if author else [],
            "authorsSimplified": [simplified(author)] if author else [],
            "contributors": [
                {
                    "name": person["name"],
                    "role": person["properties"].get("FUNCTION", ""),
                    "dynasty": person["properties"].get("DYNASTY"),
                    "dates": person["properties"].get("DATES"),
                }
                for person in people
            ],
            "dynasty": dynasty or None,
            "category": DIVISION_NAMES[entry["id"][:3]],
            "subcategory": entry["subcategory"],
            "baseEdition": "WYG",
            "baseEditionLabel": "Wenyuange Siku Quanshu (1782)",
            "baseEditionSource": chosen["baseEditionSource"],
            "baseEditionConfidence": chosen["baseEditionConfidence"],
            "mixedWitness": chosen["mixedWitness"],
            "branch": chosen["branch"],
            "commit": chosen["commit"],
            "repo": f"kanripo/{entry['id']}",
            "sourceURL": f"https://github.com/kanripo/{entry['id']}",
            "readmeURL": f"https://raw.githubusercontent.com/kanripo/{entry['id']}/{chosen['commit']}/Readme.org",
            "textBaseURL": f"https://raw.githubusercontent.com/kanripo/{entry['id']}/{chosen['commit']}/",
            "extent": entry["properties"].get("EXTENT") or None,
            "bookCount": int(entry["properties"]["BOOK"]) if entry["properties"].get("BOOK", "").isdigit() else None,
            "chapterCount": max(1, len(chosen["readme"]["links"])),
            "fileCount": max(1, len({link["file"] for link in chosen["readme"]["links"]})),
            "characterCount": han,
            "punctuationDensity": round(density, 3),
            "commentaryRatio": round(commentary, 3),
            "lowPunctuation": density < 2.0,
            "rights": RIGHTS_POLICY,
        }
        return work

    with ThreadPoolExecutor(max_workers=16) as executor:
        futures = {executor.submit(resolve, entry): entry for entry in wyg}
        for index, future in enumerate(as_completed(futures), 1):
            result = future.result()
            if result is None:
                continue
            error = result.get("error")
            if error == "missing":
                excluded_missing += 1
            elif error == "empty":
                excluded_empty += 1
            elif error == "no_wyg":
                excluded_no_wyg += 1
            else:
                works.append(result)
                if result["lowPunctuation"]:
                    low_punctuation += 1
            if index % 100 == 0:
                print(f"  resolved {index}/{len(wyg)} included={len(works)}", flush=True)

    works.sort(key=lambda work: (work["sortTitle"], work["workID"]))
    if len({work["workID"] for work in works}) != len(works):
        raise SystemExit("duplicate work IDs")
    for work in works:
        if not re.fullmatch(r"KR[1-5][a-z]\d{4}", work["workID"]):
            raise SystemExit(f"bad work ID {work['workID']}")
        if not re.fullmatch(r"[0-9a-f]{40}", work["commit"]):
            raise SystemExit(f"bad commit {work['workID']} {work['commit']}")
        if work["baseEdition"] != "WYG":
            raise SystemExit(f"non-WYG work {work['workID']}")
        if work["dynasty"] in {"民國", "近", "現代"}:
            raise SystemExit(f"modern work {work['workID']}")
        if any(edition in work["baseEdition"] for edition in EXCLUDED_EDITIONS):
            raise SystemExit(f"excluded edition {work['workID']}")

    counts = {
        "catalogFiles": LEAF_FILES,
        "catalogEntries": len(entries),
        "coreEntries": len(core),
        "wygCatalogEntries": 3_474,
        "wygCoreEntries": 3_464,
        "wygKr1": 695,
        "wygKr2": 567,
        "wygKr3": 872,
        "wygKr4": 1_283,
        "wygKr5": 47,
        "wygKr6Excluded": 10,
        "excludedKr6": len(entries) - len(core),
        "excludedEdition": excluded_edition,
        "excludedMissingRepo": excluded_missing,
        "excludedEmptyRepo": excluded_empty,
        "excludedNoWyg": excluded_no_wyg,
        "included": len(works),
        "lowPunctuation": low_punctuation,
    }
    return {
        "schema": 1,
        "generatedAt": datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        "source": CATALOG_SOURCE,
        "sourceCommit": CATALOG_COMMIT,
        "sourceModified": CATALOG_MODIFIED,
        "provider": PROVIDER,
        "rightsPolicy": RIGHTS_POLICY,
        "licenseURL": LICENSE_URL,
        "count": len(works),
        "counts": counts,
        "works": works,
    }


def check_index(path: Path) -> None:
    data = json.loads(path.read_text(encoding="utf-8"))
    if data.get("schema") != 1:
        raise SystemExit("bad schema")
    if data.get("rightsPolicy") != RIGHTS_POLICY:
        raise SystemExit("bad rights policy")
    if data.get("count") != len(data.get("works", [])):
        raise SystemExit("count mismatch")
    ids = set()
    for work in data["works"]:
        if work["workID"] in ids:
            raise SystemExit(f"duplicate {work['workID']}")
        ids.add(work["workID"])
        if not re.fullmatch(r"KR[1-5][a-z]\d{4}", work["workID"]):
            raise SystemExit(f"bad id {work['workID']}")
        if work["baseEdition"] != "WYG":
            raise SystemExit(f"non-WYG {work['workID']}")
        if not work["sourceURL"].startswith("https://github.com/kanripo/"):
            raise SystemExit(f"bad source URL {work['workID']}")
        if not work["readmeURL"].startswith("https://raw.githubusercontent.com/kanripo/"):
            raise SystemExit(f"bad readme URL {work['workID']}")
    print(f"check ok: {data['count']} works, {len(data['works'])} records")


def main() -> None:
    global CACHE
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=OUTPUT)
    parser.add_argument("--cache", type=Path, default=CACHE)
    parser.add_argument("--refresh", action="store_true")
    parser.add_argument("--limit", type=int)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    CACHE = args.cache
    if args.check:
        check_index(args.output)
        return
    token = gh_token()
    directory = download_catalog(args.refresh)
    entries = parse_catalog(directory)
    index = build_index(entries, token, args.limit)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps(index, ensure_ascii=False, separators=(",", ":")) + "\n",
        encoding="utf-8",
    )
    print(f"wrote {index['count']} works to {args.output}")
    print(json.dumps(index["counts"], ensure_ascii=False, indent=2))
    print("size", args.output.stat().st_size)


if __name__ == "__main__":
    main()
