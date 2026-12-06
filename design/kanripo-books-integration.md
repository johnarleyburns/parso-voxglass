# Kanripo Books (漢籍リポジトリ / Kanseki Repository) — integration plan

**Status:** implementation-ready research and integration plan. I added only this report; I did not modify app source, tests, the docs site, or git state.

**Checked:** 2026-12-06 UTC. I verified the live GitHub organisation, the `KR-Catalog` catalogue at commit `781711923e2ce6f82f6dacfb8576cd80774b7ec0` (2026-10-06), representative work repositories, the Kanripo licence statement, and two independent third-party audits of KR1/KR5 base editions. Counts drift; regenerate the index rather than hard-coding the numbers below.

**Repo contract read first:** `README.md` (direct-library contract, text-only Aozora/PBY exceptions, 16-language UI), `CLAUDE.md` (“Adding a content source — privacy policy is mandatory”, Swift 6, physical-device-first), `design/chinese-text-project-research.md`, `design/aozora-bunko-japanese-research.md`, `design/project-ben-yehuda-hebrew-research.md`, and the shipped implementations (`AozoraBunkoCatalog.swift`, `AozoraTextImporter.swift`, `ProjectBenYehudaCatalog.swift`, `ProjectBenYehudaTextImporter.swift`, `MergedSearchRanker.swift`, `FindSearchLifecycle.swift`, `DiscoverView.swift`, `LiberLiberBookPreview.swift`, `AppServices.swift`, `ReadWithAILanguage.swift`, `ReadWithAIDurationEstimate.swift`, `ReadWithAISpeechAudioEngine.swift`, `LibraryRepository.importReadWithAI`, `scripts/build_aozora_bunko_index.py`, `scripts/build_project_ben_yehuda_index.py`).

---

## Bottom line

**Ship Kanripo Books as Voxglass’s next Chinese text-only direct library, using only the WYG (Wenyuange Siku Quanshu, 1782) Tier A set from KR1–KR5, with the actual chapter `BASEEDITION`/branch validated per work.**

The verified shape of the source is:

- **10,148** catalogue entries in `KR-Catalog`; **5,298** in the core KR1–KR5 divisions; **9,349** KR-coded GitHub repositories (**9,355** public repos including non-KR repos).
- **3,474** catalogue entries carry a WYG edition block: **3,464 in KR1–KR5** and **10 in KR6**. The research’s **3,437** is the count of exact `***** WYG` lines, not the importable work count; 42 WYG lines carry descriptive suffixes, and five entries repeat a WYG block.
- After checking the *actual* repository branch and base edition, and excluding missing/empty repositories, the practical Tier A count is **≈3,300–3,400**; my 200-entry random sample found **194/200 (97%)** resolvable WYG editions, with 4 missing repos and 2 without a WYG branch. The generator’s exact count will be lower than 3,464.
- The WYG text is **traditional Chinese, UTF-8, Mandoku/Org-derived, almost entirely unpunctuated**, with `<pb:…>`/`<md:…>` page markers, line-end `¶`, `# src:`/`# dating:` comments, and inline commentary in parentheses. A parser and a narration warning are mandatory; do not insert punctuation.
- The kanripo transcription is **CC BY-SA 4.0** at the organisation level; the underlying premodern works are public domain. Attribution and share-alike apply to the transcription and to Voxglass’s adapted `.voxtext`.
- **No native audio:** Kanripo has no audiobook catalogue. Add one Books entry, not a fake audiobook stream; LibriVox Chinese (26 items / 82.6 hours) remains the audio source through the existing LibriVox integration.
- **KR6** (CBETA/Taishō Buddhist canon), **ZHDZ** (Zhonghua daozang, 2004), **SJB** (strong evidence: 三家本 / Sanjia ben, the 1988 Zhengtong Daozang reprint), **`tls`** and **`CHANT`** modern punctuated editions, and **SBCK** (1919–1925, Tier B pending counsel) are excluded from v1.
- The biggest product risk is that strict WYG Tier A **excludes the canonical “正文” editions of the Four Books and Five Classics and the Shiji**, because their repositories use `tls` or `CHANT` (for example `KR1a0001` 周易(正文), `KR1h0001` 孟子(正文), `KR1h0004` 論語(正文), and `KR2a0001` 史記). The plan must not silently include those modern editions; the owner needs a separate rights decision if those works are required.

**Recommendation:** ship the full validated Tier A WYG set with a clear “unpunctuated WYG edition” warning, use ZIP-first import (the app already has `ZipReader`) with a raw `Readme.org` + per-chapter fallback, gate on `zho`, use script-aware `zh-Hans`/`zh-Hant` speech at **4.5 characters/second**, and make the same-PR privacy/localization update. Do not claim “public domain” for the Kanripo transcription; label it “Premodern Chinese text; Kanripo transcription CC BY-SA 4.0.”

---

## Verified snapshot

### Organisation and catalogue

| Check | Verified result |
|---|---|
| Organisation | `https://github.com/kanripo` — “Comprehensive collection of premodern Chinese texts. **Licensed as CC BY SA 4.0**.” |
| Public repos | **9,355** (`https://api.github.com/orgs/kanripo`, `public_repos: 9355`) |
| KR-coded repos | **9,349** — KR1 719, KR2 582, KR3 867, KR4 1,348, KR5 1,660, KR6 4,173 |
| Catalogue repository | `https://github.com/kanripo/KR-Catalog`; default branch `master`; commit `781711923e2ce6f82f6dacfb8576cd80774b7ec0`, 2026-10-06 |
| Catalogue files | **85** files under `KR/`: **79** leaf files `KR1a.txt` … `KR6v.txt` plus **6** top-level link files `KR1.txt` … `KR6.txt` |
| Catalogue entries | **10,148** (`*** KR…` headers) |
| Core KR1–KR5 | **5,298** entries, **5,176** repos (research count; generator validates) |
| WYG catalogue entries | **3,474** distinct entries; **3,464** core KR1–KR5, **10** KR6 |
| Exact `***** WYG` lines | **3,437** (the research’s number); 42 more WYG lines have descriptive suffixes; 5 duplicate blocks |
| WYG by division | KR1 **695**, KR2 **567**, KR3 **872**, KR4 **1,283**, KR5 **47**, KR6 **10** |
| Top-level catalogue README | `https://github.com/kanripo/KR-Catalog/blob/master/README.org` (lists KR1a–KR6v leaf files) |

The catalogue is an Org file, not a CSV. A single leaf file (`KR/KR1a.txt`, 60,902 bytes) begins:

```org
# -*- mode: org; -*-

** KR1a ZB1a 易類
*** KR1a0002 子夏易傳-周-卜商
:PROPERTIES:
:KR_ID: KR1a0002
:CUSTOM_ID: ZB1a0001
:SOURCE:   四庫全書 文淵閣版, V7.1, p1
:EXTENT: 11 卷
:BOOK:   4
:END:
**** 人物
***** 卜商
     :PROPERTIES:
     :DYNASTY:  周
     :FUNCTION: 撰
     :DATES:    -507 - -400
     :END:

**** 版本
***** WYG
```

`KR1a.txt` contains **170** entries; the `***` header has exactly two trailing hyphen-separated fields for every KR1–KR5 entry except `KR5i0043` (no hyphens). That makes `title-dynasty-author` parsing reliable for the core, but still split from the right and validate the dynasty token.

### Per-work repository facts

| Check | Verified result |
|---|---|
| Example repo | `https://github.com/kanripo/KR1a0002`; default `master`; branches `master`, `WYG`, `_data` |
| Example ZIP | `https://codeload.github.com/kanripo/KR1a0002/zip/refs/heads/master` → 200, `application/zip`, **105,828 bytes** |
| ZIP contents | 15 entries including directory and `.gitignore`: `Readme.org` (823 B) + 12 chapter `.txt` files; **237,959 bytes** uncompressed |
| Raw Readme | `https://raw.githubusercontent.com/kanripo/KR1a0002/master/Readme.org` → 200, `text/plain; charset=utf-8`, 823 B |
| Raw chapter | `https://raw.githubusercontent.com/kanripo/KR1a0002/master/KR1a0002_001.txt` → 200, **32,470 bytes** |
| SHA-pinned ZIP | `https://codeload.github.com/kanripo/KR1a0002/zip/00dfb84f8e8762b1468561767c25ad72130a03d8` → 200, 106,848 B; top-level directory `KR1a0002-00dfb84…/` |
| SHA-pinned raw | `https://raw.githubusercontent.com/kanripo/KR1a0002/00dfb84f8e8762b1468561767c25ad72130a03d8/KR1a0002_001.txt` → 200; byte-identical to the branch file |
| Large WYG example | `KR2b0007` 資治通鑑, `master` and `WYG` both WYG; `https://codeload.github.com/kanripo/KR2b0007/zip/refs/heads/WYG` → 200, **7,918,480 bytes**; 296 pages/chapters, 295 files |
| Encoding | UTF-8, no BOM, LF line endings; `file` reports “Unicode text, UTF-8 text” |
| Line format | Every body line ends with `¶`; page markers are `<pb:KR…_WYG_001-1a>` or `<md:KR…_SBCK_001-1a>` |
| Comments | `# -*- mode: mandoku-view; -*-`, `#+TITLE:`, `#+DATE:`, `#+PROPERTY: BASEEDITION`, `# src:`, `# dating:` |
| Example punctuation | KR1a0002: 66,606 Han characters, **0** punctuation marks; KR2b0007 chapter 1: 18,665 Han characters, **0** punctuation marks; KR3a0001 chapter 1: 8,573 Han characters, **0** punctuation marks |

### Rights

| Check | Verified result |
|---|---|
| Org description | “Licensed as CC BY SA 4.0.” — `https://github.com/kanripo` |
| Website footer | “(c) Kanseki Repository. All content created by us is licensed under a CC BY SA license.” with a link to `http://creativecommons.org/licenses/by-sa/4.0/` — `https://www.kanripo.org/` (Cloudflare blocks ordinary `curl`; verified via `https://web.archive.org/web/20260102173852/https://www.kanripo.org/`) |
| Licence | CC BY-SA 4.0 International; deed `https://creativecommons.org/licenses/by-sa/4.0/`; legal code `https://creativecommons.org/licenses/by-sa/4.0/legalcode` |
| Per-repo LICENSE | None in the sampled repos; `KR-Catalog` also has no licence file (GitHub API `license: null`). The organisation-level statement is the licence evidence; counsel should confirm it covers the specific transcription. |
| Underlying works | Premodern; WYG is the 1782 Wenyuange Siku Quanshu. The source text is public domain; the Kanripo transcription/structural layer is CC BY-SA 4.0. Do not label the transcription itself “public domain”. |
| Third-party audit evidence | `https://github.com/tokushige-koyasan/kr1-corpus/blob/main/NOTICE_KANRIPO.md` (KR1 master editions WYG 658, SBCK 50, `tls` 9, CHANT 2; 28 catalogue-WYG texts are SBCK on master); `https://github.com/tokushige-koyasan/kr5-corpus/blob/main/README.md` (KR5a–h master is 正統道藏〔三家本、1988〕系; KR5i is CK-KZ) |

---

## 1. Catalogue: `KR-Catalog` structure, parsing, and Tier A selection

### 1.1 Repository structure

`KR-Catalog` is a small Org corpus:

```text
KR-Catalog/
├── README.org                 # division → leaf-file links
├── KR/
│   ├── KR1.txt … KR6.txt      # six link-only index files; skip
│   ├── KR1a.txt … KR1j.txt    # 10 KR1 leaf files
│   ├── KR2a.txt … KR2o.txt    # 15 KR2 leaf files
│   ├── KR3a.txt … KR3l.txt    # 12 KR3 leaf files
│   ├── KR4a.txt … KR4j.txt    # 10 KR4 leaf files
│   ├── KR5a.txt … KR5j.txt    # 10 KR5 leaf files
│   └── KR6a.txt … KR6v.txt    # 22 KR6 leaf files
├── general/
│   ├── skqs1.org … skqs4.org  # WYG volume/page mapping (secondary check)
│   └── sbck.org               # Sibu congkan mapping
├── daoist/
│   ├── ztdz.org, dzjy.org
└── buddhist/
    └── taisho.org
```

Download the **79 leaf files** from `raw.githubusercontent.com`; do **not** use the six top-level `KR1.txt` … `KR6.txt` files, which only contain `[[file:KR1a.txt][…]]` links.

```sh
curl -sS -L -A 'Voxglass/1.1 (iOS; Kanripo index)' \
  https://raw.githubusercontent.com/kanripo/KR-Catalog/master/KR/KR1a.txt \
  -o /tmp/KR1a.txt
```

The full catalogue is also available as one archive:

```sh
curl -sS -L -A 'Voxglass/1.1 (iOS; Kanripo index)' \
  https://codeload.github.com/kanripo/KR-Catalog/zip/refs/heads/master \
  -o /tmp/KR-Catalog.zip
# 2,671,824 bytes; 99 files; 16,461,174 bytes uncompressed (includes general/ and daoist/ files)
```

### 1.2 Org parsing rules

For each leaf file:

1. Read UTF-8 text. Strip a BOM if present.
2. Track the current division from the filename (`KR1` → 經部, `KR2` → 史部, `KR3` → 子部, `KR4` → 集部, `KR5` → 道部, `KR6` → 佛部).
3. Track the current subcategory from the first `** KR1a …` line (for example `** KR1a ZB1a 易類`; subcategory = `易類`). If absent, leave empty.
4. On a line matching `^\*\*\* (KR[1-6][a-z]\d{4})\s+(.*)$`, start a new entry.
5. Inside the entry:
   - `:KEY: value` lines before the first `****` section are top-level properties (`KR_ID`, `CUSTOM_ID`, `SOURCE`, `EXTENT`, `BOOK`, `BASEEDITION`, `DYNASTY`, `FUNCTION`, `DATES`, `_RESP`, …). Stop at `:END:`.
   - `**** 人物` starts the people block; each `***** NAME` is a person, followed by `:DYNASTY:`, `:FUNCTION:`, `:DATES:`.
   - `**** 版本` starts the editions block; each `***** CODE …` is an edition witness. Take the **first whitespace-delimited token** as the code (`WYG`, `SBCK`, `SJB`, `ZHDZ`, `tls`, `CHANT`, `HFL`, `CK-KZ`, `DZJY`, …). A descriptive suffix such as `WYG 老子道德經` still counts as `WYG`.
   - `**** (附)…` blocks are appendices; ignore them for author parsing, but they may carry `:BOOK:`/`:EXTENT:` values.
   - The next `*** KR…` line ends the entry.
6. De-duplicate edition codes per entry; five entries repeat `WYG` (`KR1b0059`, `KR1d0028`, `KR1d0053`, `KR1e0010`, `KR4h0148`).

A minimal Python parser:

```python
import re

HEADER = re.compile(r"^\*\*\* (KR[1-6][a-z]\d{4})\s+(.*)$")
PROP = re.compile(r"^\s*:([A-Za-z_]+):\s*(.*)$")

def parse_entries(text):
    entries, current = [], None
    section = None
    for raw in text.splitlines():
        line = raw.rstrip("\n")
        match = HEADER.match(line)
        if match:
            if current:
                entries.append(current)
            current = {
                "id": match.group(1),
                "header": match.group(2),
                "properties": {},
                "people": [],
                "editions": [],
            }
            section = None
            continue
        if current is None:
            continue
        if line.startswith("**** "):
            section = line[5:].strip()
            continue
        if line.startswith("***** ") and section == "人物":
            current["people"].append({"name": line[6:].strip(), "properties": {}})
            continue
        if line.startswith("***** ") and section == "版本":
            code = line[6:].strip().split()[0]
            if code not in current["editions"]:
                current["editions"].append(code)
            continue
        prop = PROP.match(line)
        if prop and section is None:
            current["properties"][prop.group(1)] = prop.group(2).strip()
    if current:
        entries.append(current)
    return entries
```

### 1.3 Title, author, and edition metadata

The core KR1–KR5 header is almost perfectly regular: `title-dynasty-author`, with exactly two hyphens for 5,297 of 5,298 entries (`KR5i0043` has no hyphens). Examples:

```text
*** KR1a0002 子夏易傳-周-卜商        → title 子夏易傳, dynasty 周, author 卜商
*** KR1a0001 周易(正文)--            → title 周易(正文), dynasty empty, author empty
*** KR2b0007 資治通鑑-宋-司馬光      → title 資治通鑑, dynasty 宋, author 司馬光
*** KR3a0001 孔子家語-魏-王肅        → title 孔子家語, dynasty 魏, author 王肅
```

Algorithm:

1. Split the header from the right on `-` at most twice. Verify the middle component against a known dynasty allowlist (`周`, `秦`, `漢`, `東漢`, `三國`, `魏`, `吳`, `蜀`, `晉`, `東晉`, `南朝宋`, `劉宋`, `南齊`, `梁`, `陳`, `北魏`, `北齊`, `北周`, `隋`, `唐`, `五代`, `後蜀`, `南唐`, `宋`, `北宋`, `南宋`, `遼`, `金`, `元`, `明`, `清`, `高麗`, `朝鮮`, `日本`, …). If it does not match, keep the whole header as the title and leave dynasty/author empty.
2. Prefer the structured `**** 人物` block for **roles** and dates. The header author is the primary author for display; the people block supplies `撰`/`著`/`注`/`疏`/`編`/`輯`/`校` contributors and `:DATES:`.
3. If the header author is empty, use the first person whose `:FUNCTION:` is `撰` or `著`; if none, the first person; if none, `Unknown author` (localized at display time).
4. Dynasty: header dynasty, then first person `:DYNASTY:`, else empty.
5. Edition label:
   - `WYG` → `WYG — Wenyuange Siku Quanshu (1782)`.
   - `SBCK` → `SBCK — Sibu congkan (1919–1925)`.
   - `SJB` → `SJB — Sanjia ben Zhengtong Daozang (1988)` (strong evidence; confirm with owner/counsel).
   - `ZHDZ` → `ZHDZ — Zhonghua daozang (2004)`.
   - `tls` → modern punctuated digital edition; `CHANT` → modern punctuated edition.
   - `HFL` → 涵芬樓 photolithographic Zhengtong Daozang (Republic-era); `CK-KZ` → 重刊道藏輯要; `DZJY` → 道藏輯要.
6. Do **not** use the catalogue-level `:BASEEDITION:` property as the WYG selector. In this catalogue it is populated mostly for KR6 (`T`, `X`, `HFL`, `CK-KZ`; 5,939 entries total) and only 14 entries say `WYG`. The **chapter file** `#+PROPERTY: BASEEDITION` and the repository branch are authoritative.

### 1.4 How to identify the WYG Tier A set reliably

Use a five-signal hierarchy, and record which signal was used:

| Signal | Reliability | Notes |
|---|---:|---|
| Chapter `#+PROPERTY: BASEEDITION WYG` | High | Present in many older repos (for example `KR1a0002`, all 12 chapters). Trailing spaces occur. |
| `Readme.org` first line `#+TITLE: … / WYG` | Medium-high | Present in most repos; some `master` Readmes omit the suffix while the `WYG` branch has it. |
| `<pb:…_WYG_…>` page markers | Medium | Strong corroboration; some repos have no page markers in the first file. |
| Catalogue `:SOURCE: 四庫全書 文淵閣版, …` | High (catalogue corroboration) | 3,432 of 3,474 WYG entries have it; 32 KR5 entries and 10 KR6 entries lack it. |
| Branch name `WYG` | Low alone | A branch can be stale, empty, or mixed; always inspect the text. |

Accept a work when **any** of these is true:

1. `BASEEDITION == WYG` in the first non-empty chapter, or
2. no `BASEEDITION`, but the `Readme.org` title ends in `/ WYG` **and** the text contains `_WYG_` page markers, or
3. no `BASEEDITION`, the catalogue `SOURCE` contains `四庫全書 文淵閣版`, and `_WYG_` markers are present.

Reject when the only evidence is a `WYG` line in the catalogue but the available text is:

- `BASEEDITION tls` or `CHANT`;
- `SBCK`, `HFL`, `CK-KZ`, `ZHDZ`, `SJB`, `DZJY` only;
- no non-empty `.txt` file;
- a repository that does not exist or a `Readme.org` that 404s.

Some WYG branches mix markers. `KR3a0001` 孔子家語 `WYG` branch has 422 `<pb:…_WYG_…>` and 472 `<md:…_SBCK_…>` markers; its Readme says `/ WYG` and its catalogue `SOURCE` is 文淵閣版. Treat it as WYG with `baseEditionSource = "readme+catalogue"` and a `mixedWitness = true` note, not as an automatic rejection. Page markers are evidence, not a licence.

#### Branch selection order

For each candidate:

1. Fetch `master/Readme.org` and the first non-empty chapter. If it validates as WYG, use `master` and pin its commit.
2. Otherwise fetch `WYG/Readme.org` and the first non-empty chapter. If it validates, use `WYG` and pin its commit.
3. Otherwise exclude. Never use `_data` as text; it is metadata/image data.
4. Record `branch`, `commit`, `baseEditionSource`, `baseEditionConfidence` (`high`/`medium`), and `mixedWitness`.

Confidence mapping: `high` = chapter `BASEEDITION WYG`, or catalogue `SOURCE` 文淵閣版 plus `_WYG_` markers; `medium` = `Readme.org` `/ WYG` plus `_WYG_` markers with no `BASEEDITION`; `mixedWitness` = both `_WYG_` and `_SBCK_` markers in the same text. Exclude anything that cannot reach at least `medium`.

Master-first is deliberate: `master` is the maintained default and is often the same WYG text as the `WYG` branch. The third-party KR1 audit only inspected `master`, so it undercounts WYG availability when a safe `WYG` branch exists. In a 200-entry random sample, 153 `master` Readmes were WYG, 41 more had a WYG branch, 4 repos were missing, and 2 had no WYG branch: **194/200 resolvable**.

#### Tier A count

| Measure | Count |
|---|---:|
| Catalogue WYG entries (distinct) | **3,474** |
| — KR1–KR5 | **3,464** |
| — KR6 (excluded) | **10** |
| — KR1–KR4 | **3,417** |
| — KR5 | **47** |
| Exact `***** WYG` lines | **3,437** |
| WYG lines with descriptive suffix | **42** |
| Duplicate WYG blocks | **5** |
| KR5 WYG entries with a WYG branch | **36/47** (11 404; generator validates text) |
| 200-entry random sample, WYG-resolvable | **194/200 (97%)** |
| Practical Tier A estimate | **≈3,350** (range **3,300–3,400**) |
| Hard upper bound before repo/edition validation | **3,464** |

Do not ship or quote **3,437** as the importable count. It is an Org line count. The generator’s `count` is the only number to put in the README and index header.

The 200-entry sample was drawn with Python `random.seed(42)` from the 3,464 core WYG catalogue entries; for each, I fetched `master/Readme.org` and, when it was not WYG, `WYG/Readme.org`. This is a planning estimate, not a substitute for the full generator run.

### 1.5 Exclusions

| Exclusion | Evidence / count | Reason |
|---|---|---|
| **KR6** Buddhist canon | **4,850** entries, **4,173** repos; sources CBETA, Taishō, Xuzangjing | Modern compilation/transcription and CBETA/Taishō terms; defer. |
| **ZHDZ** Zhonghua daozang | **1,535** entries, almost all KR5 | 2004 modern critical edition; modern editorial layer. |
| **SJB** | **1,536** entries, all KR5 | Strong evidence: 三家本 (Sanjia ben), the 1988 photolithographic Zhengtong Daozang reprint. Modern reprint; Tier C, **not** Tier B. This corrects the research’s “up to +1,673 Tier B” estimate. |
| **SBCK** Sibu congkan | **137** entries (**138** `***** SBCK` blocks; one duplicate) | 1919–1925; editorial layer may be protected in life+70 countries. Tier B only after counsel. |
| **`tls`** | One catalogue edition line, but many branches; KR1 has 9 `tls` master repos | Modern punctuated digital edition; exclude. |
| **`CHANT`** | 2 KR1 works (`忠經`, `論語(正文)`) | Modern punctuated edition; exclude. |
| **HFL** 涵芬樓 | 1,534 `:BASEEDITION:` values; KR5a–h master | Republic-era photolithographic Zhengtong Daozang; modern editorial layer. |
| **CK-KZ** 重刊道藏輯要 | 108 `:BASEEDITION:` values; KR5i | Qing/Republican reprint/compilation; exclude v1. |
| **DZJY** 道藏輯要 | 314 edition lines | Later compilation; exclude v1. |
| **KR5j** Dunhuang Daoist | 58 catalogue entries, no repos | No text repository; exclude. |
| **Missing/empty repos** | ~2% of the 200 sample; exact from generator | No text, or empty `Readme.org`/chapters. |
| **`orig`** | 1,640 edition lines, KR6 | Part of the Buddhist canon set; exclude with KR6. |

**Important correction to the research:** `SJB` is not a plausible Tier B “early-20th-century” edition. The KR5 corpus documentation identifies the KR5a–h master base as 正統道藏（三家本、1988）系 and KR5i as CK-KZ; `SJB` is most plausibly the catalogue code used for those 1,536 KR5 entries. Treat it as a 1988 modern reprint pending owner confirmation, exclude from Tier A/B, and do not plan “up to ~4,900” from SBCK+SJB. Tier B’s core is SBCK’s 137 entries; HFL/CK-KZ might add more only if counsel clears their editorial layers.

Also correct the research’s claim that core KR1–KR5 has no `民國` material: `KR2a0039` is `清史稿-民國-等`, and 25 KR1–KR5 person records carry `:DYNASTY: 民國`. They are not WYG (the WYG set predates 1782), so they fall out of Tier A; do not write a validation rule that asserts “no 民國 anywhere in KR1–KR5”. Assert instead that every included work is WYG and has no `tls`/`CHANT`/modern base edition.

### 1.6 Generator algorithm

Create `scripts/build_kanripo_index.py` (Python 3.11+, standard library plus optional OpenCC for simplified titles).

**Inputs**

```text
https://raw.githubusercontent.com/kanripo/KR-Catalog/{catalog_commit}/KR/KR{1..6}{a..}.txt
https://raw.githubusercontent.com/kanripo/{repo}/{branch}/Readme.org
https://raw.githubusercontent.com/kanripo/{repo}/{branch}/{first_nonempty}.txt
```

**Steps**

1. Download the 79 leaf catalogue files at a pinned `KR-Catalog` commit; cache under `--cache`.
2. Parse entries with the Org rules above; assign `division`, `subcategory`, `title`, `dynasty`, `author`, `people`, `editions`, `extent`, `bookCount`, `catalogueSource`.
3. Keep `KR1`–`KR5` only; drop `KR6` before any network work (saves ~4,850 candidates).
4. Keep entries whose `editions` contains `WYG` (first token match); drop entries whose only editions are `SBCK`, `SJB`, `ZHDZ`, `HFL`, `CK-KZ`, `tls`, `CHANT`, `DZJY`.
5. Resolve `repo = f"kanripo/{work_id}"`. Check existence with a HEAD/GET of the raw `Readme.org` (404 → missing) or `git ls-remote --heads`; cache results. Drop missing/empty repos.
6. Get branch/commit metadata:
   - Preferred: one GitHub GraphQL batch query per 50–100 repos, asking for `refs(refPrefix:"refs/heads/", first:100) { nodes { name target { ... on Commit { oid } } } }`. Use `GITHUB_TOKEN`; 5,000 req/hour.
   - Simpler: `git ls-remote --heads https://github.com/kanripo/{repo}` via `subprocess` with 8 workers; no API quota, but one connection per repo. Cache.
7. For `master` then `WYG`, fetch `Readme.org`; parse `#+TITLE` suffix and edition table. Fetch the first **non-empty** TOC-linked `.txt` (skip `_000.txt` if it contains only a header/whitespace). Parse `#+PROPERTY: BASEEDITION`, `:SOURCE:`, and `_WYG_`/`_SBCK_` markers.
8. Validate WYG with the five-signal hierarchy; select the first valid branch; pin its commit SHA. Optionally cross-check `general/skqs1.org`–`skqs4.org` for the same `:KR_ID:` and `:SOURCE:` volume/page; these files are a secondary WYG concordance, not a text source.
9. Parse the TOC:
   - `[[file:NAME.txt::ANCHOR][LABEL]]`; keep order.
   - `[[file:NAME.txt][LABEL]]` (no anchor).
   - No TOC: list `.txt` files from the tree/Readme; one chapter per file, or split by headings.
   - `chapterCount` = TOC link count; `fileCount` = unique file count.
10. Fetch the first non-empty chapter (or the first 3) to compute:
    - `hanCharacters` with `[\u3400-\u9FFF\uF900-\uFAFF]`;
    - `punctuationDensity` = Chinese punctuation / Han chars × 1,000;
    - `commentaryRatio` = characters inside `(...)`/`（...）` / Han chars;
    - `lowPunctuation` = density < 2.0 (all WYG samples are 0.0, so this is true for essentially every WYG work).
    - Do **not** fetch every chapter by default. `--measure` may read the whole archive and compute exact `characterCount`; the default stores an optional estimate or omits it.
11. Generate simplified titles/authors:
    - Release host only: `python3 -m pip install --user opencc-python-reimplemented`; `OpenCC("t2s").convert(...)`.
    - If OpenCC is unavailable, copy the traditional value into `titleSimplified`/`authorsSimplified` and convert at runtime in Swift with `StringTransform("Traditional-Simplified")`. Always emit both fields so the Swift model can keep them non-optional; do not make the app depend on OpenCC.
    - Test `論語→论语`, `史記→史记`, `紅樓夢→红楼梦`, and a one-to-many case such as `發/髮`.
12. Sort records by `(sortTitle, workID)`; write minified UTF-8 JSON to `Voxglass/Core/Resources/CuratedLists/kanripo-works.json`.
13. Validate (see below). Print counts, exclusions, output size, and the exact commit SHAs.
14. `--check` re-validates the committed snapshot **offline** and fails on drift; it must not hit GitHub in CI.

**Suggested CLI**

```sh
# release host, one-time or after source changes
GITHUB_TOKEN=... python3 scripts/build_kanripo_index.py \
  --policy tier-a \
  --refresh \
  --cache /tmp/opencode/kanripo \
  --workers 8

# offline validation of the committed snapshot
python3 scripts/build_kanripo_index.py --check

# smoke test on a subset
python3 scripts/build_kanripo_index.py --policy tier-a --limit 50
```

**Validation checks**

- `count == len(works)` and `len({w.workID}) == count`.
- Every ID matches `^KR[1-5][a-z]\d{4}$`; no KR6.
- Every `baseEdition == "WYG"`; every `rights == "cc-by-sa-4.0-premodern"`.
- Every `sourceURL` is `https://github.com/kanripo/{id}`; every `readmeURL`/`textBaseURL` is `https://raw.githubusercontent.com/kanripo/{id}/{40-hex-commit}/…`.
- `commit` is 40 lowercase hex; `branch` ∈ `{"master","WYG"}`.
- `chapterCount > 0`, `fileCount > 0`, `title` non-empty, `punctuationDensity` finite in `[0,100]`.
- `lowPunctuation` matches the density rule.
- No included work has `tls`, `CHANT`, `SBCK`, `SJB`, `ZHDZ`, `HFL`, `CK-KZ`, `DZJY`, `CBETA` in `baseEdition` or `catalogueEditions`.
- No included work's `dynasty` is `民國`, `近`, `現代`; do not assert this for the whole KR1–KR5 catalogue (25 `民國` entries exist, but none are WYG).
- `counts` partition: `coreEntries == included + excludedEdition + excludedMissingRepo + excludedEmpty + excludedNoWYG`; `catalogEntries == coreEntries + excludedKR6`; every exclusion counter is non-negative.
- `generatedAt` is ISO-8601 UTC; `sourceCommit` is the pinned `KR-Catalog` SHA.
- Warn, do not fail, if the count is outside `3,200…3,500`; a large drift means the upstream catalogue or branch policy changed.

---

## 2. Per-work text: repository layout, fetching, and parsing

### 2.1 Layout

A typical work repo is one Git repository per catalogue ID:

```text
KR1a0002/
├── .gitignore
├── Readme.org
├── KR1a0002_000.txt     # 提要 / front matter
├── KR1a0002_001.txt     # 卷一
├── …
└── KR1a0002_011.txt     # 卷十一
```

- `Readme.org` carries `#+TITLE`, an optional version table, and a `目次` list of `[[file:…][…]]` links.
- Chapter files are UTF-8, Mandoku/Org-derived plain text. They are **not** XHTML/EPUB.
- Bodies are hard-wrapped at roughly 30 characters per line; every line ends with `¶`.
- Page boundaries are `<pb:KR1a0002_WYG_001-1a>` (or `<md:…>` for a secondary witness).
- `Readme.org` and chapter files are static; there is no API key.

Branches seen in the sample:

| Branch | Meaning | Use |
|---|---|---|
| `master` | Default; may be WYG, SBCK, `tls`, `CHANT`, or mixed | Try first; validate. |
| `WYG` | Wenyuange Siku Quanshu transcription | Try second; often the only WYG text. |
| `SBCK` | Sibu congkan | Tier B; exclude v1. |
| `tls` | Modern punctuated digital edition | Exclude v1. |
| `_data` | Metadata/images | Never use as text. |
| `ZTDZ`, `HFL`, `CK-KZ` | Daoist editions | Exclude v1. |

For `KR1a0002` the branches are `master`, `WYG`, `_data`; `master` is already WYG. For `KR1h0001` 孟子 the branches are only `master` and `tls`; `master` is `BASEEDITION tls`, so strict Tier A excludes 孟子. For `KR2a0001` 史記 the branches are only `master` and `tls`; `master` is `BASEEDITION tls`, so strict Tier A excludes 史記. For `KR2b0007` 資治通鑑 the branches include `master`, `WYG`, `SBCK`, `_data`; `master` and `WYG` are WYG, so it is included.

### 2.2 `Readme.org` grammar

Examples:

```org
#+TITLE: 子夏易傳 / WYG
#+DATE: 2015-08-24 21:53:12.263870
* 版本
 |       WYG|【四庫全書・文淵閣】|
目次
 - [[file:KR1a0002_000.txt::000-1a][子夏易傳 提要]]
 - [[file:KR1a0002_001.txt::001-1a][子夏易傳 卷一]]
 …
```

```org
#+TITLE: 孟子
#+PROPERTY: ID KR1h0001
* 孟子 目次
[[file:KR1h0001_001.txt][1 〈梁惠王上〉]]
…
```

Parse links with:

```python
LINK = re.compile(r"\[\[file:([^:\]]+)(?:::[^\]]*)?\]\[([^\]]*)\]\]")
```

- The optional `::ANCHOR` is present in about **177/200** sampled WYG works; **19/200** use one link per file with no anchor; **4/200** had no links (mostly missing repos).
- Also accept label-less `[[file:NAME.txt]]`; use the file basename as the chapter title.
- A file can carry several chapters: `KR2a0001` 史記 has **130** TOC links over **14** files, but no anchors; it needs heading-based fallback. `KR2b0007` 資治通鑑 has **296** links over **295** files, with anchors.
- Keep TOC order. Group links by file; preserve each link's label and anchor.
- If labels repeat, keep them distinct later with a `（2）` suffix.

### 2.3 Fetching without a ZIP library

**Yes, it is feasible to avoid ZIP entirely.** The raw path is:

1. `GET https://raw.githubusercontent.com/kanripo/{repo}/{commit}/Readme.org`.
2. Parse the TOC links into an ordered list of `(file, anchor, label)`.
3. `GET` each unique `.txt` file from `https://raw.githubusercontent.com/kanripo/{repo}/{commit}/{file}`.
4. Slice/clean each file; write `.voxtext`.

This needs only `URLSession`, no archive code. Costs:

- 1 Readme request + 1 request per unique chapter file. `KR1a0002` = 1 + 12 = 13 requests; `KR2b0007` = 1 + 295 = 296 requests; `KR2a0001` = 1 + 14 = 15 requests.
- Use bounded concurrency **3–4**, a descriptive User-Agent, exponential backoff on 429/5xx, and per-file progress.
- If a chapter 404s, skip it and record `missingChapter`; fail only if no chapter survives.
- If there is no TOC, use the GitHub tree API once (`/repos/kanripo/{repo}/git/trees/{commit}?recursive=1`) or probe `_000.txt`, `_001.txt`, … until 404. Prefer the tree API; it is one request and avoids many 404s.
- For large works, raw fetching avoids loading a 100+ MB ZIP into memory and gives accurate per-chapter progress; it is slower and creates many requests.

**But the app already has `Voxglass/Core/ReadWithAI/ZIP/ZipReader.swift`.** No new ZIP library is required. `ZipReader` supports stored/deflate entries, 512 MB archive, 16,384 entries, 128 MB per entry, 1 GB total uncompressed, 1000:1 compression guard. Use it with `codeload.github.com`:

```text
https://codeload.github.com/kanripo/KR1a0002/zip/{commit}
https://codeload.github.com/kanripo/KR2b0007/zip/refs/heads/WYG
```

`KR1a0002` is 105,828 bytes / 15 entries; `KR2b0007` WYG is 7,918,480 bytes / 299 entries (296 `.txt`). `codeload` returns `application/zip`.

**Recommended architecture: ZIP-first, raw fallback.**

```swift
protocol KanripoTextSource: Sendable {
    func load(_ work: KanripoWork, progress: @Sendable (Double) -> Void) async throws
        -> KanripoLoadedText
}

struct KanripoZipSource: KanripoTextSource { … }   // codeload + ZipReader
struct KanripoRawSource: KanripoTextSource { … }   // Readme + raw .txt
```

1. Try `KanripoZipSource`:
   - Download to a temporary file with `URLSession.download(from:)` (not `Data(contentsOf:)`) so a 100 MB archive is not held twice.
   - Cap at **256 MB** for Kanripo; reject larger and fall back to raw.
   - Open `ZipReader(contentsOf: tempURL)`; strip the top-level `{repo}-{branch|sha}/` prefix.
   - Read `Readme.org` and every `.txt` entry; ignore images, `.gitignore`, and other files.
2. On `404/410`, timeout, `ZipReaderError.fileTooLarge`, `notAZipFile`, `unsupportedCompression`, or a missing `Readme.org`, fall back to `KanripoRawSource`.
3. If both fail, throw `KanripoError.noReadableText`; delete any partial `ReadWithAI/<UUID>` directory. Never insert a partial book.
4. Generalize `ZipReaderError` strings from “EPUB” to “archive” so a Kanripo ZIP error is not user-visible as an EPUB error.

**Progress UI:** the preview should show real phases:

- “Downloading text archive (7.9 MB)…”
- “Preparing chapters (12/296)…”
- “Saving to My Books…”

Give the sheet a **Cancel** control while downloading/preparing; cancel the task, delete the temp archive/partial `ReadWithAI/<UUID>` directory, and leave the library unchanged. For raw fallback, show “Downloading chapter 12 of 296…”. Per `CLAUDE.md`, do not show a fake spinner or a count that is not advancing; if the import is long enough to leave the sheet, surface the same state in Settings with stop/retry.

### 2.4 Worked example: `KR1a0002` 子夏易傳

**Repo:** `https://github.com/kanripo/KR1a0002`  
**Chosen branch:** `master` (WYG)  
**Commit:** `00dfb84f8e8762b1468561767c25ad72130a03d8` (2016-02-05)  
**ZIP:** `https://codeload.github.com/kanripo/KR1a0002/zip/refs/heads/master` → 105,828 bytes  
**ZIP root:** `KR1a0002-master/`  
**Uncompressed:** 237,959 bytes; 15 entries (directory, `.gitignore`, `Readme.org`, 12 `.txt`)

File list:

```text
KR1a0002-master/.gitignore                 45 B
KR1a0002-master/KR1a0002_000.txt        2,426 B   # 提要
KR1a0002-master/KR1a0002_001.txt       32,470 B   # 卷一
KR1a0002-master/KR1a0002_002.txt       23,768 B   # 卷二
KR1a0002-master/KR1a0002_003.txt       22,910 B   # 卷三
KR1a0002-master/KR1a0002_004.txt       27,664 B   # 卷四
KR1a0002-master/KR1a0002_005.txt       29,193 B   # 卷五
KR1a0002-master/KR1a0002_006.txt       23,101 B   # 卷六
KR1a0002-master/KR1a0002_007.txt       24,948 B   # 卷七
KR1a0002-master/KR1a0002_008.txt       24,208 B   # 卷八
KR1a0002-master/KR1a0002_009.txt       13,434 B   # 卷九
KR1a0002-master/KR1a0002_010.txt        7,839 B   # 卷十
KR1a0002-master/KR1a0002_011.txt        5,130 B   # 卷十一
KR1a0002-master/Readme.org                823 B
```

TOC (12 links, all one file per chapter, anchors `000-1a` … `011-1a`):

```org
- [[file:KR1a0002_000.txt::000-1a][子夏易傳 提要]]
- [[file:KR1a0002_001.txt::001-1a][子夏易傳 卷一]]
…
- [[file:KR1a0002_011.txt::011-1a][子夏易傳 卷十一]]
```

Source sample (`KR1a0002_001.txt`, first lines):

```text
# -*- mode: mandoku-view; -*-
#+TITLE: 子夏易傳
#+DATE: 2015-08-24 21:53:12.070875
#+PROPERTY: ID KR1a0002
#+PROPERTY: BASEEDITION WYG    
#+PROPERTY: JUAN 卷一
<pb:KR1a0002_WYG_001-1a>¶
欽定四庫全書¶
　子夏易傳卷一¶
　　周易¶
　　　上經乾傳苐一¶
䷀(乾下/乾上)¶
乾元亨利貞彖曰大哉乾元萬物資始乃綂天雲行雨¶
施品物流形大明終始六位時成時乘六龍以御天乾¶
道變化各正性命保合太和乃利貞首出庶物萬國咸¶
<pb:KR1a0002_WYG_001-1b>¶
寧¶
　乾始降氣者也始而通終而濟保其正也故綂萬物¶
　而無外夫天者位也質也乾者人也精神也有其人¶
```

Cleaned output (main text only; page markers, `¶`, and `(乾下/乾上)` commentary removed; no punctuation inserted):

```text
欽定四庫全書
子夏易傳卷一
周易
上經乾傳苐一
乾元亨利貞彖曰大哉乾元萬物資始乃綂天雲行雨施品物流形大明終始六位時成時乘六龍以御天乾道變化各正性命保合太和乃利貞首出庶物萬國咸寧
乾始降氣者也始而通終而濟保其正也故綂萬物而無外夫天者位也質也乾者人也精神也有其人然後定其位精神通明然後綂其質故能雲行雨施生𩔖繼續大明終始而分其六位乘其隱見而得其變化故得生成而性命正矣…
```

Measured: 12 chapters, 92,980 bytes of text, **66,606 Han characters**, **0** Chinese punctuation marks (`punctuationDensity = 0.0`). Chapter 1 alone has **10** parenthetical blocks (mostly `(乾下/乾上)` trigram notation). The 提要 (`_000.txt`) is also unpunctuated and should be kept as a `提要` chapter or explicitly skipped; do not leave it in the middle of the reading order.

### 2.5 Worked example: `KR2b0007` 資治通鑑 (WYG branch)

- `https://github.com/kanripo/KR2b0007`; branches `master`, `WYG`, `SBCK`, `_data`.
- `https://raw.githubusercontent.com/kanripo/KR2b0007/WYG/Readme.org` → 19,925 B, **296** TOC links over **295** files.
- `https://raw.githubusercontent.com/kanripo/KR2b0007/WYG/KR2b0007_001.txt` → 62,711 B; 720 lines; 80 `<pb:…>` markers; 0 punctuation.
- ZIP `https://codeload.github.com/kanripo/KR2b0007/zip/refs/heads/WYG` → 7,918,480 B.
- First chapter has **18,665 Han characters**, **565** parenthetical blocks, **all 565 contain `/`**, and **14,237** Han characters inside parentheses: **76.3%** of the chapter is commentary. Dropping commentary is necessary for narration, but it removes most of the WYG text; disclose “main text only; interlinear commentary omitted” and record `commentaryRatio`.

### 2.6 Text cleaning rules

Input is Mandoku, not HTML. A robust pipeline:

1. Decode UTF-8; strip BOM; normalize CRLF/CR to LF.
2. Drop metadata/comment lines:
   - `# -*- …`, `#+TITLE:`, `#+DATE:`, `#+PROPERTY:`, `#+LINK:`, `# src:`, `# dating:`, any line starting with `#` (the Chinese body never uses a leading `#`).
   - `:JUAN:` fragments and `@fw`/`@` layout lines.
3. Remove page markers: `<pb:…>` and `<md:…>` (global regex; markers can be inline or line-leading). Record `pageCount`.
4. Remove line-end `¶` (and only line-end; every body line has one).
5. Remove other tags (`<折 t="33"/>`, `<…>`), image links, and the `︵字位過密　無法显示︶` note.
6. Normalize spaces: NBSP, ideographic space; trim trailing spaces.
7. Join hard-wrapped lines:
   - If a line ends with `。！？；：` or the next line is blank, start a new paragraph.
   - Otherwise join with the next line.
   - For unpunctuated WYG text, use page boundaries as paragraph boundaries (one paragraph per page) rather than one 30,000-character paragraph. This keeps TTS progress and reading view usable without inserting punctuation.
8. Drop inline commentary:
   - Remove `(...)`/`（...）` blocks that contain `/` (interlinear commentary/annotation). Count them.
   - Remove blocks longer than ~20 characters that look like commentary; keep short authorial parentheses without `/` (for example `(附)`), but do not treat this as a licence to rewrite the text.
   - If `commentaryRatio > 0.5`, warn; if the remaining main text is under ~1,000 Han characters, either keep the commentary (with a warning) or exclude the work. Never silently produce a near-empty book.
9. Preserve Chinese punctuation that exists (`，。；：！？、「」『』（）——……`); do not add punctuation.
10. Collapse 3+ blank lines to 2; trim.
11. Split chapters over **45,000 characters** at paragraph boundaries into `Part 1`, `Part 2`, … (the PBY importer uses 45,000; use the same bound).
12. Write one UTF-8 `.voxtext` per chapter under `Application Support/ReadWithAI/<UUID>/chapter-00000.voxtext`, following the Aozora/PBY durable-file pattern.

**Punctuation density:** count Han characters with `[\u3400-\u9FFF\uF900-\uFAFF]`; count Chinese punctuation marks; `density = marks / Han × 1000`. The sample results are 0.0 for every WYG text. Therefore:

- The research’s proposed **2.0 marks/1,000 Han** “low punctuation” gate would classify **every measured WYG sample** as low and, if used as an exclusion, would ship zero Tier A works.
- Treat it as a **warning**, not an exclusion: `lowPunctuation = true`, preview copy “This is an unpunctuated WYG edition; Read with AI may pause less naturally.”
- If the owner insists on a narration-quality gate, use a different metric (manual curation, chapter size, commentary ratio, rare-glyph rate), not punctuation density. Do not insert punctuation; that would create a new edition and a new rights/attribution question.

### 2.7 Chapter title uniqueness

`LibraryRepository.readWithAIChapters` reuses chapters by title; duplicate titles can collide or silently merge positions. Therefore:

- Clean labels: strip the work-title prefix, trailing `¶`, leading list markers, surrounding whitespace.
- If the label is generic (`卷一`, `卷之二`), keep it; if a file has multiple labels, prefix the parent (`卷一 · 篇名`).
- If the label is only the work title plus a number (`唐孫樵集 0`), render `卷0` or the file basename; avoid 12 identical “唐孫樵集” chapters.
- On collision within the work, append `（2）`, `（3）` (full-width parentheses, matching the Aozora/PBY convention).
- After Simplified conversion, recompute uniqueness; conversion can merge titles that were distinct in traditional characters.
- Test with `KR2a0001`-style 130 links/14 files, `KR2b0007` 296 links, and a single-file work.

---

## 3. Rights: CC BY-SA 4.0 and the premodern public domain

This section is provider research and licence interpretation, **not legal advice**. Counsel must confirm the CC BY-SA/GPL interaction and the exclusion list before release.

### 3.1 What is licensed

- The **underlying premodern works** (including the 1782 Wenyuange Siku Quanshu text) are public domain worldwide.
- The **Kanripo transcription, collation, structural markup, and catalogue metadata** are published by the Kanseki Repository under **CC BY-SA 4.0**. The organisation description says “Licensed as CC BY SA 4.0”; the website footer says “All content created by us is licensed under a CC BY SA license” and links to `http://creativecommons.org/licenses/by-sa/4.0/`.
- There is **no per-repository LICENSE file** in the sampled repos and no `LICENSE` in `KR-Catalog`. The organisation-level statement is the evidence; counsel should confirm it covers the exact transcription Voxglass ships.
- Do not describe the Kanripo transcription as “public domain.” Describe it as “Premodern Chinese text; Kanripo transcription CC BY-SA 4.0.”

### 3.2 Obligations

CC BY-SA 4.0 requires:

1. **Attribution** — give appropriate credit, provide a link to the licence, and indicate if changes were made. In practice, display:
   - “Kanseki Repository (Kanripo)” and the work ID (`KR1a0002`);
   - the source URL (`https://github.com/kanripo/KR1a0002`);
   - the licence name and URL (`CC BY-SA 4.0`, `https://creativecommons.org/licenses/by-sa/4.0/`);
   - a modification note: “Adapted to plain text; page markers removed; line-end ¶ removed; commentary omitted where noted; converted to Simplified Chinese where selected.”
2. **Share-alike** — if Voxglass remixes, transforms, or builds upon the transcription, the adapted text must be distributed under CC BY-SA 4.0 (or a compatible licence). The `.voxtext` adaptation is a derivative. Keep the text files under CC BY-SA 4.0, keep the licence notice with them, and do not add DRM or terms that restrict the text beyond the licence. The app code remains GPLv3+; keep the text as separate data with its own notice.
3. **No endorsement** — do not imply Kanripo endorses Voxglass. Use the name descriptively.
4. **No additional restrictions** — do not impose legal terms or technological measures on the licensed text that restrict users from exercising the CC rights.

**GPLv3 interaction:** CC BY-SA 4.0 is generally treated as one-way compatible with GPLv3 for adaptations, but the app’s GPLv3 does not automatically relicense the text. The safe architecture is: app code under GPLv3+, bundled/imported Kanripo text under CC BY-SA 4.0 with a separate notice; counsel confirm. Do not merge the text into GPL-only source files or strip the CC notice.

### 3.3 Exact exclusions and territory caveats

| Category | Why excluded | Territory caveat |
|---|---|---|
| **KR6** Buddhist canon (CBETA/Taishō/Xuzangjing) | Modern compilation/transcription; CBETA/Taishō terms are separate from Kanripo’s CC BY-SA. | Do not rely on “premodern text” for the compilation layer; CBETA’s terms may be non-commercial or otherwise restrictive. |
| **ZHDZ** Zhonghua daozang (2004) | Modern critical edition with modern editorial work. | Editorial rights may subsist in life+70 countries. |
| **SJB** (三家本, 1988) | Modern photolithographic reprint of the Zhengtong Daozang; strong evidence from the KR5 corpus documentation. | Modern editorial layer; not Tier A/B. |
| **SBCK** Sibu congkan (1919–1925) | Early-20th-century editorial layer; may be protected in life+70 countries. | Tier B only after counsel; not v1. |
| **`tls`** | Modern punctuated digital edition; includes modern punctuation/headings. | Editorial rights may subsist; do not treat punctuation as public domain. |
| **`CHANT`** | Modern punctuated edition. | Same. |
| **HFL** 涵芬樓 | Republic-era photolithographic Zhengtong Daozang. | Modern editorial layer; exclude v1. |
| **CK-KZ / DZJY** | Later Daoist compilations/reprints. | Exclude v1. |
| **Missing/empty repos** | No text or no usable transcription. | No rights issue; simply not importable. |
| **Translations** | Kanripo has none in the WYG set; do not add third-party translations. | If a translation is ever added, translator rights are separate. |

**Territory:** CC BY-SA 4.0 is a worldwide licence; the WYG source text is public domain worldwide. There is no Japan-only or US-only limitation for Tier A. The territory caveats apply to the **excluded modern editions** (SBCK, ZHDZ, SJB, HFL, `tls`, `CHANT`, KR6), whose editorial layers may be protected for life+70 in some countries. The app should not claim “public domain worldwide” for the Kanripo transcription; it can say “Premodern source text in the public domain; Kanripo transcription CC BY-SA 4.0.”

### 3.4 What to display in the app

**Preview sheet:**

```text
Kanseki Repository (Kanripo) · Chinese text
Work KR1a0002 · 子夏易傳
Author: 卜商 (周)
Source edition: WYG — Wenyuange Siku Quanshu (1782)
Text: CC BY-SA 4.0 — https://creativecommons.org/licenses/by-sa/4.0/
Source: https://github.com/kanripo/KR1a0002
Adapted to plain text; page markers removed; commentary omitted where noted.
[Converted to Simplified Chinese.]
```

**Book summary** (persisted by `ReadWithAIImport.summary`, shown in book details): the same block, plus the exact chapter count, `chapterCount`, and “Kanripo is a text library; this is a Books-only source with no native audio.”

**About/privacy:** name Kanseki Repository (Kanripo) and GitHub as the host; explain that catalogue search is on-device and text is downloaded only on preview/import.

**Takings-down/contact:** Kanripo GitHub issues (`https://github.com/kanripo`) or the contact published at `https://www.kanripo.org/contact` (the research records `krp2015gg@gmail.com`). Do not invent an email if it cannot be verified at release time.

---

## 4. Index design

### 4.1 Schema

`Voxglass/Core/Resources/CuratedLists/kanripo-works.json`:

```json
{
  "schema": 1,
  "generatedAt": "2026-12-06T00:00:00Z",
  "source": "https://github.com/kanripo/KR-Catalog",
  "sourceCommit": "781711923e2ce6f82f6dacfb8576cd80774b7ec0",
  "sourceModified": "2026-10-06T09:12:09Z",
  "provider": "Kanseki Repository (Kanripo)",
  "rightsPolicy": "cc-by-sa-4.0-premodern",
  "licenseURL": "https://creativecommons.org/licenses/by-sa/4.0/",
  "count": 0,
  "counts": {
    "catalogFiles": 79,
    "catalogEntries": 10148,
    "coreEntries": 5298,
    "wygCatalogEntries": 3474,
    "wygCoreEntries": 3464,
    "wygKr1": 695,
    "wygKr2": 567,
    "wygKr3": 872,
    "wygKr4": 1283,
    "wygKr5": 47,
    "wygKr6Excluded": 10,
    "excludedKr6": 4850,
    "excludedEdition": 0,
    "excludedMissingRepo": 0,
    "excludedEmptyRepo": 0,
    "excludedNoWyg": 0,
    "included": 0,
    "lowPunctuation": 0,
    "kr5WygBranch": 36,
    "sampleResolvable": "194/200"
  },
  "works": []
}
```

`counts` is diagnostic; `count == len(works)` and `counts.included == count` are the only hard invariants. Do not hard-code `sampleResolvable` from a random sample in the shipped header; it is shown here to record the verification. The generator should write `included` and the exclusion counters from the actual run.

### 4.2 One example record

Real data from `KR1a0002` (measured 2026-12-06):

```json
{
  "workID": "KR1a0002",
  "title": "子夏易傳",
  "titleSimplified": "子夏易传",
  "sortTitle": "子夏易傳",
  "authors": ["卜商"],
  "authorsSimplified": ["卜商"],
  "contributors": [
    {"name": "卜商", "role": "撰", "dynasty": "周", "dates": "-507 - -400"}
  ],
  "dynasty": "周",
  "category": "經部",
  "subcategory": "易類",
  "baseEdition": "WYG",
  "baseEditionLabel": "Wenyuange Siku Quanshu (1782)",
  "baseEditionSource": "baseedition",
  "baseEditionConfidence": "high",
  "mixedWitness": false,
  "branch": "master",
  "commit": "00dfb84f8e8762b1468561767c25ad72130a03d8",
  "repo": "kanripo/KR1a0002",
  "sourceURL": "https://github.com/kanripo/KR1a0002",
  "readmeURL": "https://raw.githubusercontent.com/kanripo/KR1a0002/00dfb84f8e8762b1468561767c25ad72130a03d8/Readme.org",
  "textBaseURL": "https://raw.githubusercontent.com/kanripo/KR1a0002/00dfb84f8e8762b1468561767c25ad72130a03d8/",
  "extent": "11 卷",
  "bookCount": 4,
  "chapterCount": 12,
  "fileCount": 12,
  "characterCount": 66606,
  "punctuationDensity": 0.0,
  "commentaryRatio": 0.008,
  "lowPunctuation": true,
  "rights": "cc-by-sa-4.0-premodern"
}
```

`characterCount` is optional if the generator does not measure every chapter; `chapterCount`/`fileCount` must be present. `mixedWitness` is true for mixed-marker WYG branches such as `KR3a0001`.

### 4.3 Size, keys, and sort

- **Expected file size:** 3,350 records × ~0.9 KB ≈ **3 MB** minified JSON; budget **2.5–4 MB**. The Aozora index is 8.4 MB for 17,345 works; PBY is 10.2 MB for 22,993. No gzip needed for v1; if App Store size becomes an issue, `gzip`/inflate at load, but keep the same schema.
- **Unique work key:** `workID` (`KR1a0002`) is the source key; `id` = `kanripo:KR1a0002`; content key = `read-with-ai:kanripo-KR1a0002`. Do not title-dedupe. Editions/commentaries and same-title works in different divisions are distinct. `MergedSearchRanker.workKey` should special-case Kanripo to `kanripo:\(workID)` so it never merges with a LibriVox/Gutenberg row by a Latinized title or author.
- **Sort keys:**
  - `sortTitle`: NFKC, strip surrounding punctuation and full-width parentheses, collapse whitespace; keep the traditional title.
  - `titleSimplified`: for search/display in Simplified mode; always emitted (copy the traditional title if OpenCC is unavailable).
  - Primary sort `sortTitle` with `localizedStandardCompare` using `Locale(identifier: "zh-Hant")`; tie-break `workID`.
  - Optional `sortPinyin` generated with `pypinyin` at build time for Latin-keyboard sorting; do not add a runtime dependency. Leave pinyin out of v1 unless the owner asks.

### 4.4 Chinese search folding

The source is Traditional (`Hant`). Search must make `论语` find `論語`, `史记` find `史記`, and `红楼梦` find `紅樓夢`.

Recommended fold:

```swift
enum KanripoSearch {
    static let punctuation = CharacterSet(charactersIn: "，。；：！？、「」『』（）〈〉《》…—·,.;:!?()[]{}<>\"'“”‘’")

    static func fold(_ value: String) -> String {
        value.precomposedStringWithCompatibilityMapping
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                     locale: Locale(identifier: "zh"))
            .unicodeScalars
            .filter { !punctuation.contains($0) && !CharacterSet.whitespacesAndNewlines.contains($0) }
            .reduce(into: "") { $0.unicodeScalars.append($1) }
    }

    static func traditional(_ value: String) -> String {
        value.applyingTransform(StringTransform("Traditional-Simplified"), reverse: true) ?? value
    }

    static func simplified(_ value: String) -> String {
        value.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? value
    }

    static func rank(_ query: String, in works: [KanripoWork], limit: Int = 50) -> [KanripoWork] {
        // match fold(query), fold(simplified(query)), and fold(traditional(query))
        // against title, titleSimplified, authors, authorsSimplified,
        // dynasty, category, subcategory, baseEdition, workID.
    }
}
```

Build-time `titleSimplified`/`authorsSimplified` are preferred; runtime ICU conversion is the fallback. Test one-to-many/variant characters (`發/髮`, `裡/裏`, `祕/秘`, `為/爲`). ICU’s character mapping is not a phrase-aware OpenCC conversion; do not claim the Simplified conversion is authoritative. Keep the source title and a “converted from Traditional” note.

Punctuation and whitespace are stripped from the search key, so `論語` matches `論語` and `论语` matches the simplified field. Full-width/half-width is handled by NFKC + `.widthInsensitive`.

### 4.5 Chapter count and huge works

- `chapterCount` from TOC links; `fileCount` from unique files. `KR2b0007` is 296 chapters / 295 files; `KR2a0001` is 130 links / 14 files; `KR1a0002` is 12 / 12.
- Do not bundle chapter titles or text in the index; 3,350 works × ~100 chapters would be far too large. The index stores counts and source metadata only.
- On import, write chapters incrementally and split any chapter over **45,000 characters** at paragraph boundaries. Never split mid-sentence.
- Cap a single ZIP at **256 MB** for Kanripo and fall back to raw if larger. The existing `ZipReader` absolute limit is 512 MB; a lower Kanripo cap protects memory and handles huge collectanea gracefully.
- If a work has >500 chapters, still support it; show per-chapter progress and make cancel/retry visible. Do not silently truncate.

---

## 5. Swift integration

### 5.1 New files

```text
Voxglass/Core/Catalog/KanripoCatalog.swift
Voxglass/Core/ReadWithAI/KanripoTextImporter.swift
Voxglass/Core/Resources/CuratedLists/kanripo-works.json
Voxglass/Features/Discover/KanripoBookPreview.swift
VoxglassTests/KanripoCatalogTests.swift
VoxglassTests/KanripoParserTests.swift
VoxglassTests/KanripoImporterTests.swift
VoxglassTests/Fixtures/Kanripo/…
scripts/build_kanripo_index.py
scripts/tests/test-build-kanripo-index.py
```

`Voxglass/Core/Resources/CuratedLists` is already processed by SwiftPM (`Package.swift`), so adding the JSON requires no `project.yml` change. The test target must add `.copy("Fixtures/Kanripo")` to its `resources` list in `Package.swift` (alongside ReplayGain/InternetArchive/EPUB/PDF). `KanripoBookPreview.swift` can live in `Voxglass/Features/Discover` next to `LiberLiberBookPreview.swift`, which already contains Aozora and PBY previews; appending there is acceptable if the file is kept readable.

### 5.2 Models and source gate

```swift
public struct KanripoWork: Codable, Identifiable, Equatable, Sendable {
    public var workID: String                 // "KR1a0002"
    public var title: String                  // traditional
    public var titleSimplified: String
    public var sortTitle: String
    public var authors: [String]
    public var authorsSimplified: [String]
    public var contributors: [KanripoContributor]
    public var dynasty: String?
    public var category: String               // 經部/史部/子部/集部/道部
    public var subcategory: String?
    public var baseEdition: String            // "WYG"
    public var baseEditionLabel: String       // "Wenyuange Siku Quanshu (1782)"
    public var baseEditionSource: String
    public var baseEditionConfidence: String
    public var mixedWitness: Bool
    public var branch: String                 // "master" / "WYG"
    public var commit: String                 // 40-hex
    public var repo: String                   // "kanripo/KR1a0002"
    public var sourceURL: URL
    public var readmeURL: URL
    public var textBaseURL: URL
    public var extent: String?
    public var bookCount: Int?
    public var chapterCount: Int
    public var fileCount: Int
    public var characterCount: Int?
    public var punctuationDensity: Double
    public var commentaryRatio: Double?
    public var lowPunctuation: Bool
    public var rights: KanripoRights

    public var id: String { "kanripo:\(workID)" }
    public var languages: [String] { ["zho"] }
    public var hasAudio: Bool { false }
    public var contentKey: String { "kanripo-\(workID)" }
    public var displayTitle: String { title }
    public var authorLine: String { … }        // localized "Unknown author" fallback
    public var searchTitle: String { … }       // title + simplified + authors + category
    public var searchAuthorLine: String { … }
}

public struct KanripoContributor: Codable, Equatable, Sendable {
    public var name: String
    public var role: String                    // 撰/著/注/疏/編/輯/校
    public var dynasty: String?
    public var dates: String?
}

public enum KanripoRights: String, Codable, Sendable {
    case ccBySa4Premodern = "cc-by-sa-4.0-premodern"
}

public enum KanripoSource {
    public static let languageID = "zho"       // existing LibriVox picker id
    public static func isEnabled(for selectedLanguages: Set<String>) -> Bool {
        selectedLanguages.isEmpty || selectedLanguages.contains(languageID)
    }
}
```

`languages = ["zho"]` makes `GutenbergLanguagePreference.codes(for:)` include `zho`, `zh`, `chi`, and `Chinese`; the ranker’s existing language filter then includes Kanripo for a `zho` selection and excludes it for `eng`/`jpn`.

### 5.3 Index loader, store, and client

```swift
public struct KanripoIndex: Codable, Equatable, Sendable {
    public struct Counts: Codable, Equatable, Sendable { … }
    public var schema: Int
    public var generatedAt: String
    public var source: String
    public var sourceCommit: String
    public var sourceModified: String
    public var provider: String
    public var rightsPolicy: String
    public var licenseURL: String
    public var count: Int
    public var counts: Counts
    public var works: [KanripoWork]
}

public enum KanripoError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse
    case noReadableText
    case indexUnavailable
    case archiveTooLarge
    case noTableOfContents
}

@MainActor @Observable
public final class KanripoStore {
    public private(set) var works: [KanripoWork]
    public private(set) var isLoaded: Bool
    public private(set) var isLoading: Bool
    public private(set) var error: String?
    public private(set) var generatedAt: String?
    public private(set) var counts: KanripoIndex.Counts?

    public func loadIfNeeded() async
    public func search(_ query: String, limit: Int = 50) -> [KanripoWork]
}

public struct KanripoClient: @unchecked Sendable {
    public static let indexName = "kanripo-works"
    public static func loadIndex(bundle: Bundle? = nil) -> KanripoIndex?
    public func fetchReadme(for work: KanripoWork) async throws -> Data
    public func fetchChapter(for work: KanripoWork, file: String) async throws -> Data
    public func downloadArchive(for work: KanripoWork) async throws -> URL
}
```

`loadIndex` must validate `schema == 1`, `rightsPolicy == "cc-by-sa-4.0-premodern"`, `count == works.count`, unique IDs, every `baseEdition == "WYG"`, every commit 40-hex, and no KR6. A malformed index yields `indexUnavailable`, not a partial catalogue.

`KanripoStore.loadIfNeeded` should use the PBY pattern: every waiter applies the shared load result, so a concurrent Discover/`ScreenshotAutomation` load cannot leave `prepared` nil. Keep the prepared search index off the main actor.

`KanripoClient` details:

- Ephemeral `URLSession`; request timeout 30 s, resource timeout 300 s; `waitsForConnectivity = false`.
- User-Agent `Voxglass/1.1 (iOS; Kanripo)`.
- `fetchReadme` uses `work.readmeURL`; `fetchChapter` builds `work.textBaseURL.appendingPathComponent(file)`, rejecting paths with `/`, `..`, or non-`.txt`.
- `downloadArchive` uses `https://codeload.github.com/kanripo/\(work.workID)/zip/\(work.commit)`; download to a temp file; enforce 256 MB; delete on failure.
- Do not use GitHub code search or an API key in the app. Search is local.

### 5.4 Text importer API

```swift
public enum KanripoScript: String, Codable, Sendable {
    case hans = "Hans"
    case hant = "Hant"
    public var languageTag: String { self == .hans ? "zh-Hans" : "zh-Hant" }

    public static func preferred(locale: Locale = .current) -> KanripoScript {
        let id = locale.identifier.lowercased().replacingOccurrences(of: "_", with: "-")
        if id.contains("hans") || id.hasSuffix("-cn") || id.hasSuffix("-sg") { return .hans }
        if id.contains("hant") || id.hasSuffix("-tw") || id.hasSuffix("-hk") || id.hasSuffix("-mo") {
            return .hant
        }
        return .hant // source script; the preview can still offer a toggle
    }
}

public struct KanripoParsedText: Equatable, Sendable {
    public struct Section: Equatable, Sendable { public var title: String; public var text: String }
    public var sections: [Section]
    public var commentaryOmitted: Int
    public var pageCount: Int
    public var punctuationDensity: Double
    public var lowPunctuation: Bool
    public var mixedWitness: Bool
}

public enum KanripoTextImporter {
    public static func downloadAndPrepare(
        work: KanripoWork,
        script: KanripoScript = .preferred(),
        session: URLSession = .shared
    ) async throws -> ReadWithAIImport

    static func prepare(work: KanripoWork, archiveURL: URL, script: KanripoScript) throws -> ReadWithAIImport
    static func prepare(work: KanripoWork, readme: Data, chapters: [String: Data], script: KanripoScript) throws -> ReadWithAIImport
}
```

Import result:

```swift
ReadWithAIImport(
    title: script == .hans ? work.titleSimplified : work.title,
    authors: script == .hans ? work.authorsSimplified : work.authors,
    summary: attribution(work: work, parsed: parsed, script: script),
    sourceTitle: "Kanripo",
    sourceURL: work.sourceURL,
    stableIdentifier: "kanripo-\(work.workID)",
    language: script.languageTag,          // "zh-Hans" / "zh-Hant"
    isPending: true,
    chapters: chapters
)
```

- Content key: `read-with-ai:kanripo-KR1a0002`; ASCII-safe and reimport-stable. Do not apply `ContentKey.normalize` to Chinese titles.
- Apply the selected script conversion consistently to the title, author names, chapter titles, and body. Keep the traditional source title/work ID in the summary so the attribution remains traceable.
- `Book.authors` = primary author(s), not commentators; put commentators/editors in the summary. `translators = []`; `narrators = []`; `coverURL = nil`; use `CoverPlate`.
- If a book with the same content key exists, return it. If the chapter-title list changed, replace chapters; document that text-only updates without heading changes are not refreshed (add a source revision/hash later if needed).
- Script choice is fixed at first import in practice. Reimporting with a different script changes every title and replaces chapters, so warn before changing script or lock the toggle after first import. Do not create two books for the same work.

### 5.5 Speech language and voices

`ReadWithAILanguage` currently collapses `zho`/`chi`/`cmn`/`zh-Hans`/`zh-Hant` to `zh` and compares only the primary subtag. That can select a mainland Mandarin voice for a traditional text or vice versa. Extend it (the existing `canonicalCode("zho") == "zh"` mapping stays):

```swift
public enum ChineseScript: String, Sendable {
    case hans = "Hans"
    case hant = "Hant"
}

public static func chineseScript(for raw: String?) -> ChineseScript? {
    guard let value = raw?.lowercased().replacingOccurrences(of: "_", with: "-") else { return nil }
    if value.contains("hant") || value.hasSuffix("-tw") || value.hasSuffix("-hk") || value.hasSuffix("-mo") {
        return .hant
    }
    if value.contains("hans") || value.hasSuffix("-cn") || value.hasSuffix("-sg") {
        return .hans
    }
    return nil
}

public static func matches(bookLanguage: String?, voiceLanguage: String) -> Bool {
    guard let book = canonicalCode(bookLanguage) else { return true }
    guard canonicalCode(voiceLanguage) == book else { return false }
    if book == "zh",
       let bookScript = chineseScript(for: bookLanguage),
       let voiceScript = chineseScript(for: voiceLanguage) {
        return bookScript == voiceScript
    }
    return true
}
```

- Apple exposes `zh-CN`, `zh-TW`, `zh-HK` (and sometimes `zh-SG`) voice tags, not `zh-Hans`/`zh-Hant`. Store the script tag on the book and map it to the installed voice tag at selection.
- `ReadWithAIVoiceCatalog.voices(for:)` then filters to `zh-CN`/`zh-SG` for Hans and `zh-TW`/`zh-HK` for Hant.
- `ranked` should prefer the script tag before the current-locale tie-break: Hans prefers `zh-CN`, then `zh-SG`; Hant prefers `zh-TW`, then `zh-HK`; quality still wins within the script.
- If no script-matched voice is installed, do **not** silently pick the other script. Show the existing missing-language UI with instructions to add a Chinese voice in Settings. An explicit “use any Chinese voice” fallback may be added later with a visible warning; it is not the default.
- A generic `zh` voice tag (no region/script) is accepted only as a last-resort candidate; `ranked` places it after `zh-CN`/`zh-SG` or `zh-TW`/`zh-HK`. If it is the only installed voice, show a one-time “voice script could not be verified” warning rather than pretending it is the exact script.
- `ReadWithAILanguage.displayName(for:)` should return “Chinese (Simplified)” / “Chinese (Traditional)” for script-tagged values; use `Locale.localizedString(forLanguageCode:)` or new localized keys.
- `ReadWithAIImport.language` is `zh-Hans`/`zh-Hant`; `LibraryRepository.importReadWithAI` persists it through `ReadWithAIVoicePreferences.setLanguage`.

### 5.6 Duration clock

`ReadWithAIDurationEstimate` currently uses 14 cps globally, 7.0 for Japanese, and 12.0 for Hebrew. Chinese is slower per character and has no spaces:

```swift
public static let chineseCharactersPerSecondAtNormalRate = 4.5

public static func charactersPerSecond(rate: Float = 1, language: String? = nil) -> Double {
    let base: Double
    if isChinese(language) {
        base = chineseCharactersPerSecondAtNormalRate
    } else if isJapanese(language) {
        base = japaneseCharactersPerSecondAtNormalRate
    } else if isHebrew(language) {
        base = hebrewCharactersPerSecondAtNormalRate
    } else {
        base = charactersPerSecondAtNormalRate
    }
    return base * Double(min(max(rate, 0.5), 2.0))
}

public static func isChinese(_ language: String?) -> Bool {
    let code = language?.lowercased() ?? ""
    // VoxglassPortable cannot import VoxglassCore's ReadWithAILanguage.
    return code.hasPrefix("zh") || code.hasPrefix("zho")
        || code.hasPrefix("chi") || code.hasPrefix("cmn")
}
```

Use the same function in the importer, `ReadWithAISpeechAudioEngine.load`, `characterOffset`/`time(forCharacterOffset:)`, and `LibraryRepository.readWithAIChapters` (which already passes `request.language`). Calibrate 4.5 on a 1–2 minute sample with the installed `zh-CN`/`zh-TW` voice; acceptable range 4.0–5.0. Document that classical Chinese prosody and punctuation-free text make the estimate approximate. There is no remote audio duration to probe.

### 5.7 Find / All / menu / preview

`FindSearchLifecycle`:

```swift
public enum FindSourceFilter: CaseIterable, Hashable, Sendable {
    case all
    case librivox, collections, gutenberg
    case wolneAudiobooks, wolneText
    case liberLiberAudiobooks, liberLiberText
    case litteratureAudioAudiobooks
    case aozoraBunkoBooks
    case projectBenYehudaBooks
    case kanripoBooks

    public enum SearchDestination: Equatable, Sendable {
        case combined, librivox, collection, gutenberg, wolneAudiobooks, wolneText,
             liberLiberAudiobooks, liberLiberText, litteratureAudioAudiobooks,
             aozoraBunkoBooks, projectBenYehudaBooks, kanripoBooks, none
    }
}
```

`DiscoverView`:

- Environment: `@Environment(KanripoStore.self) private var kanripo`.
- State: `kanripoResults`, `isSearchingKanripo`, `kanripoSearchID`, `kanripoTask`, `selectedKanripoWork`.
- Sheet: `KanripoBookPreview(work:showingNowPlaying:)` with `libraryStore`, `kanripo`, `playback`.
- Menu: `if kanripoEnabled { Text("Kanripo Books").tag(FindSourceFilter.kanripoBooks) }`; keep “Kanripo” untranslated, localize “Books” (`Kanripo 古籍` / `Kanripo 書籍` / `Kanripo の書籍`). Do **not** add “Kanripo Audiobooks.”
- `.task`: `if kanripoEnabled { Task { await kanripo.loadIfNeeded() } }`.
- `.onChange(of: selectedLanguagesRaw)`: load when enabled; clear results and reset `sourceFilter` if it is `.kanripoBooks` when disabled.
- `catalogResults`: branch for `.kanripoBooks` with `combinedResultSection`, loading, `kanripoUnavailablePanel(error)` (accessibility id `discover.kanripo.unavailable`), and an empty state (“No Kanripo Books”; “Try a Chinese title or author, like 論語 (论语) or 司馬遷 (司马迁).”).
- `isSearchingCurrentSource`: `.all` includes `isSearchingKanripo`; `.kanripoBooks` returns it.
- `hasActiveCatalogResultsSurface`: `.kanripoBooks` uses `!combinedResults.isEmpty`.
- `runSearch`:
  - `.combined`: create `kanripoTask` alongside the other direct-library tasks; refresh combined after it.
  - `.kanripoBooks`: exclusive branch; clear `combinedResults`/`kanripoResults`; `searchKanripo` then `refreshKanripoOnlyResults`.
  - await/cancel group includes `kanripoTask`.
- `cancelSearchRequests`: cancel, reset ID, clear results/flag.
- `refreshCombinedResults`: pass `kanripo: kanripoResults`.
- `refreshKanripoOnlyResults`: rank with only Kanripo.
- `searchKanripo`: guard ID/gate; `await kanripo.loadIfNeeded()`; `kanripo.search(term)`; assign.
- `searchProgressLabel`: “Searching Kanripo books”.
- `combinedResultCard`: `.kanripo` case; metadata `"KANRIPO · READ WITH AI"`; no audio. Use `work.title` (source traditional) for the stable row; the preview renders the selected script. If a Hans interface should show Simplified rows, add a UI-only `displayTitle(script:)` and do not use it for work keys or dedupe.
- `combinedAlternateLabel`: `"Kanripo"`.
- `openCombinedCandidate`: `selectedKanripoWork = work`.
- `kanripoEnabled`: `KanripoSource.isEnabled(for: selectedLanguages)`.

`MergedSearchRanker`:

- `MergedSearchCandidate` add `.kanripo(KanripoWork)`.
- `id`, `title`, `authorLine`, `languages`, `isHumanNarrated = false`, `downloads = 0`, `isKanripo`.
- `rank(... kanripo: [KanripoWork] = [], …)`; loop with `languageAllowed(work.languages, preferredCodes:)`, dedupe `work.id`.
- Relevance: use both `work.title` and `work.titleSimplified` (and authors) so a Simplified query matches. Add a small internal `relevance` overload taking `titleAliases: [String]`; do not globally rewrite `authorKey` or `titleCore` without tests.
- `workKey(for:)`: return `"kanripo:\(work.workID)"` for Kanripo; this prevents accidental title/author merging with other sources. Accept separate rows in v1.
- `displayAlternates` and `isBetter` need no change; Kanripo is non-human, so a human LibriVox recording can win when relevant, and a Kanripo row remains as an alternate. `displayAlternates` shows at most one non-human alternate, so a Gutenberg and Kanripo pair may not both show; that is acceptable for v1.

`AppServices` / `VoxglassApp`:

```swift
let kanripoStore: KanripoStore
…
self.kanripoStore = KanripoStore()
…
.environment(services.kanripoStore)
```

`LibraryRepository`:

- No new import path; `importReadWithAI` already handles `.voxtext`.
- Update the `.readWithAI` doc comment from “EPUB-derived text book” to “local text book.”
- Do not change `ContentKey` for Chinese titles.

`ScreenshotAutomation`:

- `libraryLanguageID` already maps `zh-Hans`/`zh-Hant` to `zho`.
- Optional: add a debug-only Kanripo seed for Chinese marketing screenshots (for example import `KR1h0001` if its WYG branch exists; in this snapshot it does not, so use `KR1a0002` 子夏易傳). If the Find screenshot shows the expanded catalogue menu, regenerate `zh-Hans`/`zh-Hant`; do not add a fake Audiobooks label.

### 5.8 Books-only exception and no native audio

- Kanripo adds **one** `Books` menu entry, not an audiobook stream.
- `KanripoWork.hasAudio == false`; `MergedSearchCandidate.isHumanNarrated == false`; no `importKanripoAudio`.
- README and `CLAUDE.md` direct-library wording must name Kanripo as the third text-only exception (after Aozora and PBY). Keep LibriVox Chinese separate; `LibriVoxLanguage` already has `LibriVoxLanguage(id: "zho", languageCode: "zh", tokens: ["zho", "chi", "Chinese"])`, and `LibriVoxLanguageCounts["zho"] == 26` (26 items / 82.6 hours). Do not duplicate it.
- No new `SourceKind`; `Source(kind: .readWithAI, title: "Kanripo", url: work.sourceURL)`.

---

## 6. Parser and chaptering details

### 6.1 Heading detection

Use this order:

1. **TOC anchors** (primary): if a link has `::ANCHOR`, find `<pb:…ANCHOR>` or `<md:…ANCHOR>` in the file. Slice from the marker start to the next anchor marker (or file end). This handles the 177/200 works with anchors, including `KR2b0007` and `KR1a0002`. If an anchor is not found, fall back to the heading rules below; if those fail, use one file-level chapter and merge the labels into its title.
2. **One link per file** (19/200): the whole file is the chapter; title = label.
3. **Multiple links per file, no anchors** (rare; `KR2a0001` is the important example, but it is `tls` and excluded): split by headings:
   - Org headings `^\*{2,6}\s+` (strip stars; level 2 is a volume, level 3+ a section);
   - numbered headings `^[0-9]+(?:\.[0-9]+)+[ 、.．]` (Shiji `1.1《五帝本紀》`);
   - `^第[0-9〇一二三四五六七八九十百千]+[卷回章节篇]`;
   - `^卷[0-9〇一二三四五六七八九十百千]+`;
   - standalone `^〈.+〉$`.
   Map TOC labels to heading chunks by leading number or normalized label. If counts do not match, keep one chapter per file and merge the labels into a descriptive title; never drop text.
4. **No TOC**: list `.txt` files sorted naturally; one chapter per file; if one file, split by headings; if no headings, one chapter.

### 6.2 Title/author/edition metadata

- Title from the catalogue header; strip trailing `--`; keep `(正文)` in display but strip it in `searchTitle`/`sortTitle`.
- Author/dynasty from the header right fields; fall back to `人物`.
- `contributors` from all `人物` entries with role/dynasty/dates; `authors` only the primary.
- `baseEdition` from the selected branch/text, not the catalogue list.
- `sourceEdition` string in the summary: `WYG — Wenyuange Siku Quanshu (1782)`.
- `extent`/`bookCount` from catalogue `:EXTENT:`/`:BOOK:`; display only.
- Do not copy catalogue editorial prose; use factual fields plus a generated attribution block.

### 6.3 Splitting and footnote/commentary rules

- Split chapters over 45,000 characters at blank-line/paragraph boundaries; title suffix `（1/3）`.
- Drop parenthetical commentary blocks containing `/`; count `commentaryOmitted`. Preserve short authorial parentheses without `/`.
- Drop `# src:` and `# dating:` comment lines; drop `:JUAN:` fragments and `<折 …>` tags.
- Page markers are removed, but page boundaries may become paragraph boundaries for unpunctuated text.
- Do not add punctuation, do not rewrite characters, do not “correct” variant glyphs. Preserve `𠀀`-style extensions and rare characters in UTF-8.
- **RTL is irrelevant:** Chinese is left-to-right; do not reuse the PBY RTL/niqqud logic. The `.voxtext` files are ordinary LTR text; no `layoutDirection` override.
- If a work has no usable main text after commentary removal (<1,000 Han chars), keep the commentary with a warning or exclude; do not silently ship an empty book.
- Unique chapter titles after all splitting/conversion; append `（2）` on collision.

### 6.4 Punctuation quality

- Store `punctuationDensity`, `commentaryRatio`, `lowPunctuation`.
- Show the warning in the preview and in the book summary: “This is an unpunctuated WYG edition; Read with AI may pause less naturally.”
- Do not use the 2.0 gate as an exclusion; all WYG samples are 0.0.
- If a future punctuation-restoration pipeline is added, it creates a new adapted edition; label it and keep the source text/attribution. Do not silently replace the source.

---

## 7. Tests and rollout sequence

### 7.1 Test fixtures

```text
VoxglassTests/Fixtures/Kanripo/
├── catalogue/KR1a.txt                 # 3–5 Org entries: WYG, SBCK, ZHDZ, KR6, missing repo
├── KR1a0002/Readme.org
├── KR1a0002/KR1a0002_001.txt
├── KR2b0007/Readme.org                # 296 links / anchors
├── KR2b0007/KR2b0007_001.txt          # commentary-heavy sample
├── KR3a0001/Readme.org                # mixed WYG/SBCK markers
├── KR3a0001/KR3a0001_001.txt
└── KR1a0002.zip                        # small archive with kanripo-KR1a0002-<sha>/ prefix
```

Do not hit GitHub in tests. Use `URLProtocol` stubs like `AozoraBunkoTests`/`WolneLekturyTests`. Keep fixtures small (a few KB) and deterministic.

### 7.2 Swift tests

`KanripoCatalogTests.swift`:

1. `sourceOnlyEnablesForChineseOrAllLanguages`: `["zho"]` and `[]` true; `["eng"]`, `["jpn"]`, `["ita"]` false.
2. `catalogueWorkCarriesChineseMetadata`: `languages == ["zho"]`, `hasAudio == false`, `id == "kanripo:KR1a0002"`, content key `read-with-ai:kanripo-KR1a0002`.
3. `bundledIndexContainsOnlyVettedWygWorks`: policy `cc-by-sa-4.0-premodern`; `count == works.count`; `counts.wygCoreEntries == 3_464`; no KR6; every `baseEdition == "WYG"`; no `ZHDZ`/`SBCK`/`tls`/`CHANT`; all source URLs `https://github.com/kanripo/…`; unique IDs; commits 40-hex.
4. `bundledIndexCountMatchesSnapshot`: exact `index.count` from the committed generator output (update this test with every regeneration; it is a drift alarm, not a planning number).
5. `searchFoldsTraditionalSimplifiedAndWidth`: `论语` finds `論語`; `史记` finds `史記`; `红楼梦`/`紅樓夢`; full-width/half-width; punctuation in query.
6. `searchFindsAuthorDynastyCategory`: `孔子`, `司馬遷`/`司马迁`, `清`, `經部`, `易類`.
7. `rankerIncludesKanripoInAllAndFiltersByChinese`: preferred `zho` includes; `eng`/`jpn` exclude; `isHumanNarrated == false`; `isKanripo`; exclusive Kanripo primary.
8. `kanripoIndexFailureDoesNotAffectOtherSources`: empty/error Kanripo; All still returns LibriVox/Gutenberg; reverse.
9. `privacyPolicyNamesKanripoAndGitHub`: grep `README.md`, `docs/privacy.html`, every generated locale privacy page, `SettingsView`, and `Localizable.xcstrings`.
10. `findMenuContainsKanripoBooksOnly`: menu contains `Kanripo Books`; does not contain `Kanripo Audiobooks`; All remains first; existing sources remain.

`KanripoParserTests.swift`:

1. `parserStripsMandokuHeadersPageMarkersAndComments`: no `#+`, `<pb:`, `<md:`, `¶`, `# src:`, `:JUAN:` in output.
2. `parserKeepsChinesePunctuation`: `，。！？；：、「」` preserved when present.
3. `parserSplitsAnchoredTocIntoChapters`: `KR1a0002` 12 chapters; titles in TOC order.
4. `parserSplitsLargeAnchoredWork`: `KR2b0007` 296 chapters; first/last titles; no duplicate titles.
5. `parserSplitsUnanchoredShijiStyleToc`: a small `130 links / 14 files` fixture; numbered headings; unique titles. (Even though real Shiji is `tls` and excluded, the fallback must work for any future WYG work with this shape.)
6. `parserHandlesSingleFileWork`: one chapter; title from label/fallback.
7. `parserDropsInlineCommentaryWithWarning`: `KR3a0001`/`KR2b0007` fixture; `commentaryOmitted > 0`; no `/`-separated commentary read; main text remains.
8. `parserFlagsLowPunctuation`: unpunctuated sample → `lowPunctuation == true`; no punctuation inserted.
9. `parserMarksMixedWitness`: `KR3a0001` → `mixedWitness == true`; still accepted as WYG.
10. `parserConvertsTraditionalToSimplified`: `論語` → `论语`; original retained when off.
11. `chapterTitlesRemainUniqueAfterConversion`: colliding converted titles get `（2）`.

`KanripoImporterTests.swift`:

1. `importerWritesVoxtextChaptersAndPersistsScript`: `.voxtext` files; `language == "zh-Hans"`/`"zh-Hant"`; `Book.summary` contains “Kanseki Repository”, work ID, CC BY-SA URL; `coverURL == nil`; `isPending == true`.
2. `reimportReturnsSameBookWithoutDuplicate`: same stable ID; stable chapter list.
3. `importerExtractsZipAndIgnoresPrefix`: small archive with `kanripo-KR1a0002-<sha>/`; finds `Readme.org` and chapters; strips prefix.
4. `importerFallsBackToRawWhenZipFails`: URLProtocol 404/too-large; raw succeeds; no partial book.
5. `importerRejectsCorruptOrOversizedArchive`: `ZipReaderError` propagates; temp directory cleaned.
6. `chineseSpeechEstimateUsesSlowerClock`: 700 characters = 155.56 s at 4.5 cps; Japanese 7.0 and English 14.0 unchanged.
7. `voiceSelectionRejectsCrossScript`: `matches(bookLanguage: "zh-Hant", voiceLanguage: "zh-CN") == false`; `zh-TW` true; `zh-Hans`/`zh-CN` true.

Python generator tests (`scripts/tests/test-build-kanripo-index.py`):

- Parse a small `KR1a.txt` fixture; assert title/dynasty/author, people, edition codes, WYG prefix matching (`WYG 老子道德經`), duplicate WYG blocks.
- Assert Tier A includes WYG + KR1–5, excludes KR6, SBCK, SJB, ZHDZ, `tls`, `CHANT`, HFL, missing repo, empty repo.
- Assert `--check` catches count/ID/URL/policy drift.
- Assert simplified title output if OpenCC is available; otherwise skip with a clear message.
- Add to `scripts/ci-validate.sh` under a new “Kanripo index tooling” step, or the existing “Gutenberg mirror tooling” step. It must not hit the network.

### 7.3 Commands

```sh
# host logic tests
swift test

# wrapper used by CI
scripts/test.sh

# focused Kanripo tests (macOS host)
swift test --filter Kanripo

# generator regression tests (offline)
python3 scripts/tests/test-build-kanripo-index.py

# committed snapshot validation (offline)
python3 scripts/build_kanripo_index.py --check

# guards/release audit
scripts/guard_wiring.sh
scripts/check-swift6.sh
scripts/audit_app_store_release.sh

# iPhone build (sequential; do not background; no -sdk override)
xcodebuild \
  -project Voxglass.xcodeproj \
  -scheme Voxglass \
  -destination 'platform=iOS Simulator,name=iPhone 16,OS=latest' \
  -derivedDataPath /tmp/voxglass-derived \
  build CODE_SIGNING_ALLOWED=NO
```

Per `CLAUDE.md`, use the physical iPhone for QA, not a simulator. The simulator build command above is only the repository’s documented compile check; device QA is separate.

### 7.4 Rollout sequence

1. **Rights decision (blocking).** Owner/counsel approve CC BY-SA 4.0 + attribution/share-alike and the GPLv3 interaction; confirm Tier A WYG only; confirm the exclusion of KR6, ZHDZ, SJB (1988 三家本), `tls`, `CHANT`, HFL, CK-KZ, SBCK; confirm the punctuation warning/commentary policy. Decide whether the missing canonical `tls` works (Analects, Mencius, Shiji, etc.) are acceptable for v1 or require a separate rights track.
2. **Generator + snapshot.** Implement `scripts/build_kanripo_index.py`; generate `kanripo-works.json`; validate counts/URLs/commits; add fixtures and `--check`. No UI yet.
3. **Parser/importer + tests.** ZIP prefix, raw fallback, Mandoku cleaning, anchor/heading chaptering, commentary/punctuation handling, `.voxtext` writer, script/duration persistence.
4. **Core model/store/search + tests.** Index decode, `zho` gate, local search, ranker integration.
5. **Find/All/preview/AppServices.** `FindSourceFilter`, menu, preview, All task, error/retry, source badge, language-change handling.
6. **Privacy + localization + docs (same PR).** `docs/privacy.html`, all generated `docs/*/privacy.html` (root + 13 locale pages), `marketing/site-i18n/*.json`, `SettingsView`, `Localizable.xcstrings` (16 locales; run `scripts/sync_localization_catalogs.sh` after adding literals and populate every locale as `translated`), `docs/CONTENT_RIGHTS_EVIDENCE.md`, `CLAUDE.md` App Review notes, `README.md`.
7. **Physical-device QA.** Search `论语`/`論語`; import a short work (`KR1a0002`) and a long work (`KR2b0007`, 296 chapters); Hans/Hant voice selection; commentary/punctuation warning; resume/relaunch/background; offline after import; index-unavailable and work-404 states; ZIP and raw fallback.
8. **TestFlight/release.** Run `scripts/audit_app_store_release.sh`; label the build accurately; only the owner closes QA. Update README counts only from the generator’s exact `count`.

One PR per the repo’s “one task, one PR” rule: index, parser, tests, UI, privacy, localization, and docs land together. Do not land a menu entry or a GitHub network request before the privacy disclosure.

### 7.5 Privacy-policy update (same PR, release blocker)

**English `docs/privacy.html` proposed sentence:**

> Direct libraries: When Polish is enabled, Voxglass also contacts Wolne Lektury; when Italian is enabled, it also contacts Liber Liber for native Italian audio and EPUB text; when French is enabled, it also contacts Litteratureaudio for native French audio; when Japanese is enabled, it also contacts Aozora Bunko for public-domain Japanese text; when Hebrew is enabled, it also contacts Project Ben-Yehuda for rights-vetted Hebrew text; when Chinese is enabled, Voxglass uses premodern Chinese texts from Kanseki Repository (Kanripo, github.com/kanripo), licensed CC BY-SA 4.0. Kanripo catalogue search runs on-device. When you preview or import a work, Voxglass downloads its text from GitHub (raw.githubusercontent.com or codeload.github.com), which receives the ordinary network information described above, such as your IP address and request details, under GitHub’s privacy policy. These providers receive the ordinary network information necessary to answer your request.

**In-app `SettingsView` sentence:**

> Direct libraries: Voxglass contacts Wolne Lektury when Polish is enabled, Liber Liber when Italian is enabled, Litteratureaudio when French is enabled, Aozora Bunko when Japanese is enabled, Project Ben-Yehuda when Hebrew is enabled, and Kanseki Repository (Kanripo) when Chinese is enabled, only when you search or choose something to read, play, or download. Kanripo search runs on-device; its text is downloaded from GitHub only when you preview or import a work. Those providers receive the ordinary network information needed to answer your request.

Update `docs/privacy.html`, all generated `docs/*/privacy.html` (root + `de`, `en-gb`, `es`, `fi`, `fr`, `he`, `it`, `ja`, `nl`, `pl`, `pt-br`, `zh-hans`, `zh-hant`), `marketing/site-i18n/*.json`, and bump the “Last updated” date. `scripts/build_localized_site.py` currently has `AVAILABLE = {"en", "de"}` and deletes locale directories not in `AVAILABLE`; do not run it blindly. Either extend `AVAILABLE` to every locale or edit the generated pages and verify each one contains the new sentence. The current `SettingsView` already names Litteratureaudio, but `Localizable.xcstrings` may lag; do not copy that mismatch. Inspect `PrivacyInfo.xcprivacy`; no new required-reason API is expected.

### 7.6 Screenshot/site localization implications

- Chinese is already an interface language (`zh-Hans`, `zh-Hant`); no `knownRegions`/`project.yml` change.
- New menu/preview/error/privacy strings need all 16 app locales; “Kanripo” stays untranslated; the Chinese name `漢籍リポジトリ` may appear in the preview/attribution. Add localized “Chinese (Simplified)”/“Chinese (Traditional)” labels for the voice picker and missing-voice alerts.
- If the Find screenshot shows the expanded catalogue menu, regenerate `zh-Hans`/`zh-Hant` with `scripts/generate-app-store-screenshots.sh`; do not add a fake “Audiobooks” label.
- Website feature/roadmap copy should say “Kanripo Books” only, text-only; do not claim native audio. No new website locale is needed.

---

## 8. Risks, open questions, and recommendation

### 8.1 Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Strict WYG excludes canonical Four Books/Five Classics/Shiji (`tls`/`CHANT` only) | Users may not find 論語, 孟子, 史記, 周易(正文), etc. | Document the scope; do not silently include `tls`; plan a separate counsel-approved track or a punctuated PD edition. |
| WYG text is unpunctuated | TTS may pause poorly; users may think the app is broken | Warning in preview/summary; do not insert punctuation; optionally a future punctuation-restoration edition. |
| Commentary removal | Some works lose most text (資治通鑑 76% commentary) or meaning (注疏) | `commentaryRatio` warning; keep commentary if main text <1,000 chars; disclose “main text only.” |
| Mixed WYG/SBCK markers (`KR3a0001`) | Base-edition mislabel | `baseEditionSource`, `confidence`, `mixedWitness`; manual review list. |
| `SJB` misidentified as Tier B in the research | Would add 1,536 modern reprints | Treat SJB as 1988 三家本, Tier C; do not plan +1,673. |
| SBCK editorial layer | Life+70 protection possible | Tier B only after counsel; v1 excludes. |
| ZIP size/memory/codeload timeout | Failed imports on huge works | 256 MB cap; `download(from:)`; raw fallback; visible progress/retry. |
| Raw fallback makes 296 requests | Slow/rate-limit risk | Bounded concurrency 3–4; backoff; cache; prefer ZIP. |
| GitHub dependency/privacy | New host; IP disclosure; rate limits | Pin commit; one ZIP/import; disclose GitHub; optional R2 mirror later. |
| Simplified conversion ambiguity | Rare/variant characters; one-to-many | OpenCC/ICU; keep source; test; do not claim authoritative. |
| No script-matched Chinese voice | Playback blocked or wrong script | Script-aware matching; missing-voice guidance; no silent cross-script fallback. |
| Duration 4.5 cps | Remaining time may be off | Shared clock; calibrate; document approximation. |
| Index count drift | README/test mismatch | Generator `--check`; count test updated per snapshot; don't hard-code research numbers. |
| `MergedSearchRanker.authorKey` Latin-centric | Chinese works may not merge with transliterations | Accept separate rows in v1; no global rewrite without tests. |
| Privacy/localization 14 site pages + 16 locales | Release blocker if missed | Same-PR checklist; grep test; verify generated pages. |
| CC BY-SA/GPL interaction | Legal uncertainty | Counsel; keep text separate with CC notice; no DRM/additional restrictions. |
| App Store public-domain claim | “All Chinese texts are public domain” is false for modern editions and for the transcription | Say “Premodern source texts public domain; Kanripo transcription CC BY-SA 4.0”; counsel. |

### 8.2 Open questions for the owner

1. Do you accept **CC BY-SA 4.0** (attribution + share-alike) for the Kanripo transcription, including the GPLv3 interaction? Counsel must confirm.
2. Is **Tier A WYG only** the v1, accepting that the canonical `tls`/`CHANT` “正文” editions (Analects, Mencius, Shiji, I Ching main text) are absent? Or should counsel clear `tls`/CHANT, or should Voxglass use a different punctuated public-domain edition for those works?
3. Do you confirm **SJB = 三家本 (1988)** and its exclusion, rather than the research’s “Tier B +1,673”?
4. Should **SBCK** (137 entries, 1919–1925) be Tier B after counsel, or excluded entirely?
5. What is the punctuation policy: ship all WYG with the warning, ship a manually curated subset, or build a punctuation-restoration pipeline? (A 2.0 density gate would ship zero.)
6. Should commentary be dropped, kept, or shown only in a reading view (not narrated)? What is the minimum main-text threshold?
7. Should speech be strictly script-aware (`zh-Hans`/`zh-Hant`) or allow a generic Chinese voice fallback with a warning?
8. GitHub raw/codeload for v1, or an R2 mirror like Gutenberg (adds Cloudflare disclosure/infrastructure)?
9. Is **4.5 cps** acceptable, or should it ship at 14.0 with a documented approximation until device calibration?
10. Do you want a pinyin search/sort index (build-time `pypinyin`) for Latin-keyboard users, or is Chinese-character search enough?
11. Should the catalogue include a curated popular subset first (for example 300–500 works) to keep QA manageable, then expand to the full Tier A?
12. Is Chinese Wikisource the planned phase-2 source for modern Chinese literature, and who owns the work-level extraction/dedupe pipeline?
13. Should `KR5`’s 36 WYG-branch Daoist works be included in v1, or deferred because of overlap with KR1–KR4 and mixed witnesses?
14. What is the exact provider label: “Kanripo Books,” “Kanseki Repository Books,” or `漢籍リポジトリ`?
15. Should the app expose a Simplified/Traditional toggle before first import, or default from the interface language and lock the choice after import?

### 8.3 Recommendation

**Ship Kanripo Books as a text-only Chinese direct library, Tier A WYG, KR1–KR5, validated per work.**

- Bundle the exact generator output (expected **≈3,350**, range **3,300–3,400**, upper bound **3,464** core WYG entries); never quote 3,437 or 9,349 as the shipped count.
- Use `zho` as the gate; script-aware `zh-Hans`/`zh-Hant` speech; **4.5 cps**; `.voxtext`; `read-with-ai:kanripo-KR…` content keys; no native audio.
- Use ZIP-first (`codeload` + existing `ZipReader`) with raw `Readme.org` + per-chapter fallback; 256 MB cap; per-chapter progress; no partial books.
- Warn on unpunctuated WYG text; drop interlinear commentary with disclosure; do not insert punctuation.
- Exclude KR6, ZHDZ, SJB (1988 三家本), `tls`, `CHANT`, HFL, CK-KZ, DZJY, SBCK (until counsel), missing/empty repos.
- Add one `Kanripo Books` menu entry, include it in All, keep independent failure isolation, and make the same-PR privacy/localization/docs update.
- If the canonical Four Books/Five Classics/Shiji are a product requirement, treat that as a **separate rights decision** (`tls`/CHANT or a different punctuated PD edition), not as an invisible extension of Tier A.

---

## Appendix A: reproduction commands

```sh
mkdir -p /tmp/opencode/kanripo
cd /tmp/opencode/kanripo

# Catalogue
curl -sS -L -A 'Voxglass/1.1 (iOS; Kanripo research)' \
  https://raw.githubusercontent.com/kanripo/KR-Catalog/master/KR/KR1a.txt -o KR1a.txt
grep -c '^\*\*\* KR' KR1a.txt                     # 170
curl -sS -L -A 'Voxglass/1.1 (iOS; Kanripo research)' \
  https://codeload.github.com/kanripo/KR-Catalog/zip/refs/heads/master -o KR-Catalog.zip
unzip -l KR-Catalog.zip | tail -3                 # 99 files, 16,461,174 bytes uncompressed

# Worked example
curl -sS -L -A 'Voxglass/1.1 (iOS; Kanripo research)' \
  https://raw.githubusercontent.com/kanripo/KR1a0002/master/Readme.org -o KR1a0002-Readme.org
curl -sS -L -A 'Voxglass/1.1 (iOS; Kanripo research)' \
  https://codeload.github.com/kanripo/KR1a0002/zip/refs/heads/master -o KR1a0002.zip
unzip -l KR1a0002.zip | head -20
unzip -p KR1a0002.zip '*/KR1a0002_001.txt' | sed -n '1,25p'
unzip -p KR1a0002.zip '*/KR1a0002_001.txt' | grep -c '¶'      # 630
unzip -p KR1a0002.zip '*/KR1a0002_001.txt' | grep -c '<pb:'   # 70

# Large WYG work
curl -sS -L -A 'Voxglass/1.1 (iOS; Kanripo research)' \
  https://raw.githubusercontent.com/kanripo/KR2b0007/WYG/Readme.org -o KR2b0007-WYG-Readme.org
grep -c '\[\[file:' KR2b0007-WYG-Readme.org                    # 296
curl -sS -L -A 'Voxglass/1.1 (iOS; Kanripo research)' \
  https://codeload.github.com/kanripo/KR2b0007/zip/refs/heads/WYG -o KR2b0007-WYG.zip
ls -l KR2b0007-WYG.zip                                          # 7,918,480

# Excluded canonical example
git ls-remote --heads https://github.com/kanripo/KR1h0001.git    # master, tls
curl -sS -L -A 'Voxglass/1.1 (iOS; Kanripo research)' \
  https://raw.githubusercontent.com/kanripo/KR1h0001/master/KR1h0001_001.txt \
  | grep -m1 'BASEEDITION'                                       # tls

# Git SHA for a branch
curl -sS -L -A 'Voxglass/1.1 (iOS; Kanripo research)' \
  https://api.github.com/repos/kanripo/KR1a0002/commits/master \
  | python3 -c 'import json,sys; print(json.load(sys.stdin)["sha"])'
```

## Appendix B: source URLs

### Kanripo

- Organisation: `https://github.com/kanripo`
- Catalogue: `https://github.com/kanripo/KR-Catalog`
- Catalogue README: `https://github.com/kanripo/KR-Catalog/blob/master/README.org`
- Catalogue tree: `https://github.com/kanripo/KR-Catalog/tree/master/KR`
- Catalogue commit: `https://github.com/kanripo/KR-Catalog/commit/781711923e2ce6f82f6dacfb8576cd80774b7ec0`
- Example work: `https://github.com/kanripo/KR1a0002`
- Example ZIP: `https://codeload.github.com/kanripo/KR1a0002/zip/refs/heads/master`
- Example raw chapter: `https://raw.githubusercontent.com/kanripo/KR1a0002/master/KR1a0002_001.txt`
- Large WYG work: `https://github.com/kanripo/KR2b0007`
- Kanripo website: `https://www.kanripo.org/` (Cloudflare; footer verified via `https://web.archive.org/web/20260102173852/https://www.kanripo.org/`)
- KR1 audit: `https://github.com/tokushige-koyasan/kr1-corpus/blob/main/NOTICE_KANRIPO.md`
- KR5 audit: `https://github.com/tokushige-koyasan/kr5-corpus/blob/main/README.md`

### Licence

- CC BY-SA 4.0 deed: `https://creativecommons.org/licenses/by-sa/4.0/`
- CC BY-SA 4.0 legal code: `https://creativecommons.org/licenses/by-sa/4.0/legalcode`
- GitHub organisation description: `https://github.com/kanripo` (“Licensed as CC BY SA 4.0.”)

### Existing app references

- `Voxglass/Core/Catalog/AozoraBunkoCatalog.swift`
- `Voxglass/Core/ReadWithAI/AozoraTextImporter.swift`
- `Voxglass/Core/Catalog/ProjectBenYehudaCatalog.swift`
- `Voxglass/Core/ReadWithAI/ProjectBenYehudaTextImporter.swift`
- `Voxglass/Core/Catalog/MergedSearchRanker.swift`
- `VoxglassPortable/Catalog/FindSearchLifecycle.swift`
- `Voxglass/Features/Discover/DiscoverView.swift`
- `Voxglass/Features/Discover/LiberLiberBookPreview.swift` (contains Aozora/PBY previews)
- `Voxglass/Core/ReadWithAI/ZIP/ZipReader.swift`
- `Voxglass/Core/ReadWithAI/ReadWithAILanguage.swift`
- `VoxglassPortable/ReadWithAI/ReadWithAIDurationEstimate.swift`
- `Voxglass/App/ReadWithAISpeechAudioEngine.swift`
- `Voxglass/App/AppServices.swift`, `Voxglass/App/VoxglassApp.swift`
- `scripts/build_aozora_bunko_index.py`, `scripts/build_project_ben_yehuda_index.py`
- `docs/privacy.html`, `docs/CONTENT_RIGHTS_EVIDENCE.md`, `Voxglass/Features/Settings/SettingsView.swift`
