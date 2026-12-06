# Chinese Text Project (ctext.org) — direct-library research and recommendation

**Status:** research only. I added only this report; I did not modify app source, tests, the docs site, or git state.

**Checked:** 2026-12-05 UTC (live API, GitHub, Internet Archive, Gutendex, Wikimedia API/statistics; ctext FAQ terms via the 2023-12-08 Wayback snapshot because the live site is behind a Cloudflare Turnstile challenge). Counts drift; regenerate rather than hard-code.

**Repo contract read first:** `README.md` (direct-library contract, priority order, 16-language UI, text-only Aozora precedent), `CLAUDE.md` (“Adding a content source — privacy policy is mandatory”, Swift 6, physical-device-first), `design/aozora-bunko-japanese-research.md`, `design/project-ben-yehuda-hebrew-research.md`, `design/litteratureaudio-french-research.md`, and the existing direct-library implementations (`AozoraBunkoCatalog.swift`, `AozoraTextImporter.swift`, `WolneLekturyCatalog.swift`, `LiberLiberCatalog.swift`, `LitteratureAudioCatalog.swift`, `MergedSearchRanker.swift`, `FindSearchLifecycle.swift`, `DiscoverView.swift`, `LibraryRepository.importReadWithAI`).

---

## Bottom line

**Chinese Text Project is not viable as a Voxglass direct library in its current form.** The site is explicitly all-rights-reserved for anything not separately public domain; it prohibits automated downloading of large numbers of pages; it now sits behind a Cloudflare Turnstile challenge that says scrapers will be served intentionally corrupted data; and full-text API access requires a registered IP/API key tied to an institutional subscription. The 46,000+ “texts” in the README are almost entirely **Wiki OCR items**, not curated editions: the live API exposes **139 curated text-database books** and **46,085 Wiki items** (49,839 `ctp:wb` catalogue records). Shipping ctext would require a written commercial licence plus a server-side key or mirror, and the app’s optional tip/future monetization conflicts with the site’s non-commercial/academic-only allowances.

**Recommendation: ship Kanripo Books (Kanseki Repository / 漢籍リポジトリ) as the next Chinese text-only direct library.** Kanripo is a static GitHub corpus of **9,349 text repositories** (9,355 public repos incl. docs), **10,148 catalogue entries**, and **5,176 repositories in the core 經/史/子/集/道 divisions** (KR1–KR5), with **5,242 unique titles**. It is licensed **CC BY-SA 4.0** at the organisation level, needs no API key, and serves one work as a small ZIP of `Readme.org` + chapter `.txt` files. It fits the existing `Aozora Bunko Books` text-only pattern almost exactly.

The honest v1 is a **rights-vetted, narration-quality subset**, not all 9,349:

- **Tier A (ship first):** KR1–KR5 works whose actual repository base edition is the **Wenyuange Siku Quanshu (WYG, 1782)**. The catalogue lists WYG for **3,437 entries**, but that is not the same as 3,437 master texts: a third-party audit of KR1 found 28 texts catalogued as WYG whose master branch is actually SBCK, plus 9 `tls` and 2 `CHANT` texts, and KR5 master branches are mostly HFL/Zhengtong Daozang/CK-KZ rather than WYG. After verifying the actual `BASEEDITION` and excluding missing/empty repos, the **upper planning bound is ~3,300–3,400**; the exact count is lower and comes from the generator. Underlying texts are premodern and public domain worldwide; the Kanripo transcription is CC BY-SA 4.0. Store punctuation density and warn on low-punctuation works; use the optional narration-quality gate if device QA requires it.
- **Tier B (counsel):** add **SBCK** (Sibu congkan, 1919–1925) and **SJB** (Kanripo edition code; identify precisely before relying on it) editions: up to +1,673 catalogue entries. SBCK is pre-1930; identify `SJB`’s publication date/edition, then have counsel review the early-20th-century editorial layer.
- **Tier C (defer):** **ZHDZ** (Zhonghua daozang, 2004), **KR6** Buddhist canon (CBETA/Taishō), and **`tls`** modern digital editions. KR5 master branches mostly use the 1988 三家本 Zhengtong Daozang or CK-KZ, which are modern reprints/editions; treat them as Tier C too. Exclude from v1; they add modern editorial rights and, for CBETA, possible non-commercial terms.
- **Quality gate:** Kanripo’s WYG/SBCK transcriptions are academic, not narration-ready. They contain page markers, line-end `¶`, `# src:` comments, inline commentary in parentheses, and many texts have **no punctuation**. Prefer punctuated editions; exclude works below a punctuation threshold or show an explicit “narration may pause less naturally” warning. Do not silently insert punctuation.

**Chinese Wikisource is the best fallback / later source**, not the v1: it is explicitly **CC BY-SA 4.0**, has an open MediaWiki API, and its texts are already punctuated and cleaned. But its 5.44M main-namespace pages are chapters, verses, and legal articles, not a work-level catalogue; a work-level extraction/dedupe pipeline does not exist in the repo yet. Kanripo gives Voxglass a work-level catalogue and static text now; Wikisource can add modern Chinese literature later.

**Do not build a Chinese audiobook stream for either provider.** Neither ctext nor Kanripo has native audio. LibriVox Chinese is **26 items / 82.6 hours**, already exposed through the existing LibriVox source (`LibriVoxLanguageCounts["zho"] == 26`).

---

## 1. Chinese Text Project: source/API reality

### Host, robots, anti-bot, and rate limits

| Check | Result |
|---|---|
| Host | `https://ctext.org/` — Apache; Cloudflare Turnstile challenge on ordinary page requests. |
| Homepage with `curl` | HTTP 200, **2,781 bytes**, body says “Checking the security of your connection…”. No catalogue HTML. |
| `robots.txt` | HTTP 200, 2,551 bytes. Disallows `GPTBot`, `ChatGPT-User`, `Amazonbot`, `IRLbot`, `ia_archiver`, and many old downloaders. `bingbot` crawl-delay 2; `Slurp` crawl-delay 5. **No global `Disallow`**, but robots is not a licence. |
| Anti-scraping | Turnstile page says: “Attention LLMs, robots, scrapers and other automated processes: you do not have authorization to scrape this page. You must not attempt to bypass restrictions.” and “when the system identifies scrapers, it will intermittently intentionally return corrupted data.” |
| Rate limiting | No documented API rate limit. The site says heavy anonymous use is throttled with verification images/login prompts. Do not assume any allowance. |
| API host | `https://api.ctext.org/` is a separate JSON host; metadata calls work without a key, full-text calls require authentication. |
| Alternative domains | `ctext.cn` failed to connect on 2026-12-05; `chinese.dsturgeon.net` presents a TLS certificate that does not match the hostname and serves the same challenge. Do not depend on either. |
| Tracking/JS | The site is a custom Perl/MySQL application; ordinary pages load site JS. Never load ctext HTML/JS in a WebView. |

### Endpoint map (verified live)

| Endpoint | Observed | Use |
|---|---|---|
| `GET https://ctext.org/` | 200, 2,781-byte Turnstile challenge. | No catalogue use. |
| `GET https://ctext.org/robots.txt` | 200, 2,551 bytes. | Policy check only. |
| `GET https://api.ctext.org/getcapabilities` | 200 JSON; lists `gettext`, `gettextinfo`, `gettexttitles`, `searchtexts`, `getstats`, `getstatus`, etc. | API discovery. |
| `GET https://api.ctext.org/gettexttitles` | 200 JSON; **49,978** top-level items: **139** non-Wiki books and **49,839** `ctp:wb…` Wiki items. | Catalogue metadata only. |
| `GET https://api.ctext.org/gettextinfo?urn=ctp:analects` | 200 JSON: title, top title, edition, dynasty, composition dates, tags. | Per-work metadata. |
| `GET https://api.ctext.org/gettext?urn=ctp:analects/xue-er` | **401** `ERR_REQUIRES_AUTHENTICATION` without a key; with a real key/registered IP returns `{ "title": …, "fulltext": [paragraphs…] }`. | Full text; subscription/auth required. |
| `GET https://api.ctext.org/gettext?urn=…&apikey=test` | **200 with full text** for any non-empty `apikey` value tested (`test`, `foo`, `demo`). | **Authentication defect. Do not use.** See below. |
| `GET https://api.ctext.org/getstats` | 200 JSON. | Counts. |
| `GET https://api.ctext.org/getstatus` | 200 JSON `{ "loggedin": "false", "subscriber": "false" }`. | Access-state check. |
| `GET https://ctext.org/tools/subscribe` | Subscription page (live behind Turnstile; cached text available). | Institutional API keys / whole-text download. |
| `GET https://ctext.org/tools/linked-open-data` | Data Wiki RDF bulk downloads; **CC BY-NC-SA 3.0**. | Metadata only, not texts. |
| `GET https://ctext.org/faq` | Live page behind Turnstile; 2023-12-08 Wayback snapshot has the copyright/download terms. | Rights source. |

**Authentication defect, stated plainly:** during testing, `gettext` returned full text whenever any non-empty `apikey` parameter was supplied, while omitting the parameter returned `ERR_REQUIRES_AUTHENTICATION`. This is almost certainly a bug, not a public licence. It is unstable, unauthorised, and inconsistent with the site’s terms. Voxglass must not build on it, and the report records it only so nobody mistakes “technically reachable” for “licensed.” If the owner contacts CTP, report the defect.

### Is full text downloadable, or API-key/HTML-scrape only?

- **No public bulk full-text dump.** The only bulk download is the Data Wiki RDF (`ctext_datawiki-YYYY-MM-DD.ttl.zip`), which contains entity metadata, not the text corpus.
- **Website:** a free account plus the “Plain text” plugin lets a logged-in user copy/download **one chapter** as plain text. Downloading **entire texts with one click** requires access from a **subscribing institution**.
- **API:** full text requires a valid API key or a registered IP. API keys are issued for research/teaching under the institutional subscription. There is no documented free tier for an app.
- **HTML scraping:** explicitly prohibited; Turnstile and intentional corruption make it unreliable as well as unauthorised.
- **GitHub mirrors:** no official ctext.org corpus dump or GitHub mirror was found. Third-party packages such as `Jjohn987/ctextclassics` (R client for the API) and `3D3Q3/chtext` (a quote tool) call the API or republish derived text under their own terms; they are not authoritative and do not grant rights. Do not use them as a source.
- **EPUB/PDF:** no official bulk EPUB/PDF text export. The Library’s 36.36M pages are page scans, not a text download.

### Catalogue size: the important correction

The README’s “46,000+ texts and editions” is technically the Wiki OCR count, not a curated edition count. Live `getstats` (last updated 2023-04-06) reports:

| Measure | Count |
|---|---:|
| Curated text database: pre-Qin/Han characters | **5,687,102** |
| Curated text database: post-Han characters | **20,385,859** |
| Curated text database: total characters | **26,072,961** |
| Wiki resources: items | **46,085** |
| Wiki resources: chapters | **524,934** |
| Wiki resources: characters | **7,076,266,392** |
| Library resources: scan pages | **36,361,785** |
| `gettexttitles` top-level records | **49,978** |
| — non-Wiki curated books | **139** |
| — `ctp:wb…` Wiki records | **49,839** |

The **139 curated books** are the reliable, editorially structured corpus (Analects, Mencius, Zhuangzi, Shiji, Han Shu, Hongloumeng, Xiyouji, Jinpingmei, Quan Tang Shi, etc.). The **46,085 Wiki items** are OCR/crowd transcriptions of Library scans; the site says they are not editorially reviewed and that accuracy is the reader’s responsibility. The 139-book curated set is smaller than Kanripo’s 5,176-repository core, and the 46k Wiki set is not a clean work-level catalogue.

`gettexttitles`’ 49,839 `ctp:wb…` records versus `getstats`’ 46,085 Wiki items are different accounting (top-level records vs items/chapters), not a claim of 49k unique works. Treat both as catalogue records, not a deduped title count. The homepage’s “over thirty thousand titles and more than five billion characters” is consistent with the Wiki/Library totals, not with the 139-book curated corpus.

### Translations, annotations, and audio

- **Translations:** the FAQ says translations remain under the copyright of their original authors. Some are public-domain (Legge, Duyvendak); recent translations are by permission; the site added AI-generated English translations in March 2026 and warns they contain mistakes. **Exclude all translations from any Voxglass use**; do not rely on CTP’s translation rights.
- **Annotations/commentary:** commentary is part of the edited text and may carry separate editorial rights. The site does not expose a per-work rights field. Do not copy commentary as Voxglass prose.
- **Audio:** none. The only Chinese public-domain audio in the app is LibriVox: 26 items / 82.6 hours (`language:zho` 25 + `language:chi` 1), already in the LibriVox source. Do not duplicate it inside a CTP stream.

### Licensing: exact terms and why they block Voxglass

From the 2023-12-08 snapshot of `https://ctext.org/faq/ens`:

> **Copyright**
>
> This website and its content are protected under international copyright law and may not be republished without express written permission. However, reasonable use of the material is encouraged, specifically:
>
> - You may download, save, and print any pages of the site you wish for your own private use.*
> - You may print, photocopy, and distribute any number of copies of any pages of the site you wish for non-profit academic use only. Please include the copyright notice and URL with all copies.*
> - You may quote reasonable amounts of text from the site (for example a few paragraphs of a text) for illustrative purposes.
>
> * Please note that you must not use automated download software to download large numbers of pages automatically.
>
> …
>
> Translations of texts included in the Chinese Text Project remain under the copyright of their original authors; please respect their legal and moral rights and do not copy without permission.
>
> Some site content is in the public domain and may legally be reproduced without requiring permission. Please note that it is your responsibility to correctly determine the copyright status of any material from this site which you wish to reproduce.

Library/Wiki terms:

- Library uploaders affirm the resource is public domain, they own it, or they have the rights holder’s approval, and grant CTP a perpetual irrevocable licence to publish and make derivatives.
- Wiki contributors affirm their contribution is public domain or that they are the sole author and **irrevocably transfer copyright to CTP**.
- CTP does not editorially review user-submitted resources; use is at the user’s risk.
- **There is no public-domain/permission/CC filter or per-work licence field.** The FAQ says some site content is public domain and that determining status is the user’s responsibility; Wiki contributions transfer copyright to CTP; Library uploads grant CTP a licence. Consequently there is no reliable “PD vs permission” count and no CC-only subset that can be bulk-exported without item-by-item review.

Data Wiki bulk RDF:

- `https://ctext.org/tools/linked-open-data` licenses the RDF bulk data under **CC BY-NC-SA 3.0**: attribution to CTP, **non-commercial only**, share-alike; a commercial licence is required for commercial use.
- The licence applies only to the bulk data, **not to the text corpus**.

**Implication:** there is no licence that lets Voxglass redistribute ctext’s curated text, Wiki OCR, or translations in an app. The private-use and non-profit-academic allowances do not cover an app that ships text to users, and the optional tip/future monetization makes “non-commercial” unsafe. The API subscription is institutional and cannot be embedded in an iOS app without a server-side proxy; the app has no such proxy, and adding one would change the privacy model and cost structure.

**Territory:** CTP is an internationally accessible site with a worldwide copyright claim; it does not offer a territory-limited public-domain feed. Even where an individual ancient text is public domain, the site’s transcription/compilation terms are not territory-specific. Do not rely on a “PD in one country” argument to redistribute the site’s files.

**What must be excluded if ctext is ever licensed:** all translations (unless a specific public-domain translation is separately proven), all Wiki OCR without per-item rights confirmation, all commentary/annotation prose, Library scans, and the CTP name/logo in any endorsing way. A future deal would need a written commercial redistribution licence covering offline `.voxtext` copies, simplified conversion, and TTS narration.

---

## 2. Alternatives

### 2.1 Kanripo / Kanseki Repository (recommended)

**What it is:** a Kyoto-based project (Christian Wittern) that publishes premodern Chinese texts as one GitHub repository per work, in Mandoku/Org-derived format, organised by the traditional 經/史/子/集/道/佛 divisions. The website is `https://www.kanripo.org/` (Cloudflare-protected); GitHub is the practical access path.

| Check | Result |
|---|---|
| GitHub organisation | `https://github.com/kanripo` — 9,355 public repos; org description: “Comprehensive collection of premodern Chinese texts. **Licensed as CC BY SA 4.0**.” |
| KR-coded repos | **9,349** (`KR1` 719, `KR2` 582, `KR3` 867, `KR4` 1,348, `KR5` 1,660, `KR6` 4,173). |
| Catalogue | `https://github.com/kanripo/KR-Catalog` — Org files under `KR/KR1a.txt` … `KR6v.txt`; **10,148 entries**, **10,026 unique titles**. |
| Core KR1–KR5 | **5,298 catalogue entries**, **5,176 repositories**, **5,242 unique titles**. |
| KR6 (Buddhist canon) | **4,850 entries**, **4,173 repositories**; mostly CBETA/Taishō — defer. |
| Per-work files | `Readme.org` table of contents + one or more `.txt` files per chapter/volume, UTF-8, Mandoku markers. |
| Raw work URL | `https://raw.githubusercontent.com/kanripo/{repo}/master/{file}.txt` |
| ZIP URL | `https://codeload.github.com/kanripo/{repo}/zip/refs/heads/master` (tested: KR1a0001 = 78,035 bytes, 72 files, 160,163 bytes uncompressed). |
| Branches | `master` plus edition branches such as `WYG`, `SBCK`, `tls`, `_data` (e.g. KR2b0007 has `SBCK`, `WYG`, `_data`, `master`; KR2a0001 has `master`, `tls`). |
| Licence | CC BY-SA 4.0 at org level; website footer: “All content created by us is licensed under a CC BY SA license.” No per-repo LICENSE file in the samples; attribution/share-alike must be carried by Voxglass. |
| Rate limits | GitHub API 60 requests/hour unauthenticated, 5,000/hour with a token; raw/codeload are static and fair-use. Use a release-time token for the catalogue; the app needs one request per imported work. |
| Audio | None. |
| Translations | None; original-language texts only. |

**Size by division (KR-Catalog entries):**

| Division | Entries | Repos | Notes |
|---|---:|---:|---|
| KR1 經部 | 733 | 719 | Classics, commentaries, philology. |
| KR2 史部 | 581 | 582 | Histories, gazetteers, institutions. |
| KR3 子部 | 888 | 867 | Masters, medicine, astronomy, divination. |
| KR4 集部 | 1,374 | 1,348 | Belles-lettres, collections, criticism. |
| KR5 道部 | 1,722 | 1,660 | Daoist canon and Qing Daoist works. |
| **Core** | **5,298** | **5,176** | Recommended v1 division. |
| KR6 佛部 | 4,850 | 4,173 | CBETA/Taishō; defer. |
| **All** | **10,148** | **9,349** | Includes works without repos. |

**Base editions (catalogue entries, multiple editions can overlap):**

| Edition | Entries | Rights reading |
|---|---:|---|
| `WYG` — Wenyuange Siku Quanshu (1782) | **3,437** | Safest: Qing imperial edition, public domain. |
| `SJB` — Kanripo edition code (identity to verify) | **1,536** | Identify precisely; editorial layer needs counsel. |
| `ZHDZ` — Zhonghua daozang (2004) | **1,535** | Modern edition; defer. |
| `SBCK` — Sibu congkan (1919–1925) | **137** | Pre-1930; editorial layer needs counsel. |
| `CBETA` / `【大】` / Taishō variants | ~4,270+ | Modern compilation/transcription; defer with KR6. |
| `tls` | handful | Modern digital edition (e.g. Shiji, Chuci); defer unless counsel clears. |

**Quality reality (important):**

- Mandoku text includes `# -*- mode: mandoku-view; -*-`, `#+TITLE:`, `#+PROPERTY: BASEEDITION …`, `<pb:…>` / `<md:…>` page markers, line-end `¶`, `# src:` / `# dating:` comments, and `*`/`**` headings. A parser is required; a naive strip will leave page markers and commentary.
- Many WYG/SBCK prose texts have **no punctuation** and include inline commentary in parentheses (e.g. 子夏易傳, 孔子家語, 資治通鑑). A sample of 20 core first files found punctuation only in 4 (孟子, 詩經, 尚書, 楚辭); the rest had **0 punctuation marks per 1,000 Han characters**. This is the main narration risk.
- Some texts are clean and punctuated (孟子, 詩經, 尚書, 楚辭 via `tls`), and some have modern `# src:` references that must be removed (史記, 楚辭).
- **Actual master editions differ from the catalogue.** A third-party audit of KR1 (`https://github.com/tokushige-koyasan/kr1-corpus/blob/main/NOTICE_KANRIPO.md`, checked 2026-10-05) found master base editions of WYG 658, SBCK 50, `tls` 9, and `CHANT` 2 across 719 repos; 28 texts the catalogue calls WYG are actually SBCK on `master`. The generator must read the file's `BASEEDITION`, not trust the catalogue's edition list.
- Some repositories are missing or empty; **~122** of 5,298 core catalogue entries had no matching repo in the GitHub org counts. The generator must validate.

**Rights tiers:**

1. **Tier A — WYG, KR1–KR5:** the catalogue lists WYG in 3,437 entries; after verifying the actual repository base edition and repo existence, the upper planning bound is ~3,300–3,400, with the exact count lower. Underlying works are premodern; core KR1–KR5 has no `近`/`民國` entries (`KR4g 別集類-近` is empty), and the catalogue's dated authors max out ≤1900 (the generator asserts this). Wenyuange Siku Quanshu was published in 1782; public domain worldwide. Kanripo transcription CC BY-SA 4.0. KR5 master branches are mostly HFL/Zhengtong Daozang/CK-KZ, so Tier A will be concentrated in KR1–KR4.
2. **Tier B — SBCK/SJB, KR1–KR5:** up to +1,673 entries; SBCK is pre-1930, `SJB` must be identified. Early-20th-century editors/compilers may have a protected editorial layer in life+70 countries. Counsel review; do not ship by default.
3. **Tier C — ZHDZ, KR6, `tls`, KR5 reprints:** modern editions/compilations; exclude. KR5 master branches mostly use the 1988 三家本 Zhengtong Daozang or CK-KZ; KR6 carries CBETA/Taishō licensing complexity and possible non-commercial terms.
4. **Quality tier — punctuation/commentary gate:** exact count from the generator. If a work has no punctuation and no usable paragraph breaks, exclude it from v1 or label it “narration may pause less naturally.” Do not insert punctuation silently.

**Why Kanripo fits Voxglass:** it is the only alternative with a **work-level catalogue**, **static full text**, **no API key**, and a **clear reuse licence**. It maps directly onto the Aozora pattern: bundled index, live per-work fetch, `.voxtext` chapters, `zho` gate, text-only menu exception.

### 2.2 Chinese Wikisource (best later source)

| Check | Result |
|---|---|
| Site | `https://zh.wikisource.org/` |
| Licence | `action=query&meta=siteinfo&siprop=rightsinfo` returns **CC BY-SA 4.0** (`https://creativecommons.org/licenses/by-sa/4.0/deed.zh`); contributions also GFDL. Individual works may be PD; translations may be copyrighted. |
| Content pages | **5,441,175** main-namespace pages (Special:Statistics, 2026-12-05); 11,445,114 all pages; 228 files. |
| Work-level counts | No authoritative work count. `deepcat:"作品类型"` returns **115,533** main-namespace pages (works and chapters, not deduped); `deepcat:"四庫全書"` 1,061; `deepcat:"十三經"` 205; `deepcat:"正史"` 330; `deepcat:"全唐詩"` 642. |
| API | Open MediaWiki API: `action=parse&page=…&prop=text`, `action=query&prop=revisions`, `action=export`; no key. Observed HTTP 429 after rapid calls; use a descriptive UA, `maxlag=5`, ~1 request/second, backoff. |
| Dump | `https://dumps.wikimedia.org/zhwikisource/latest/zhwikisource-latest-pages-articles.xml.bz2` — **12,754,816,815 bytes (12.75 GB)** compressed; last modified 2026-12-03. Do not ship; release-time index building only. |
| Structure | Work root pages use `{{header}}` with title/author/section/previous/next/notes; chapters are subpages (`/第001回`, `/卷001`). HTML is clean and often already punctuated. Redirects, disambiguation pages, and multiple editions exist. |
| Index pages | `Index:` namespace is a proofreading workspace, not a finished-book catalogue. The README’s deferral is correct for Index pages. |
| Audio | No native audiobook catalogue; some spoken-word files, not a stream. LibriVox Chinese remains separate. |

**Why not v1:** the work-level extraction/dedupe pipeline does not exist. A production index would need to seed from `Portal:典籍`, `Portal:史書`, `Portal:小说`, `Portal:诗歌`, `Portal:散文`, `Category:四庫全書`, `Category:十三經`, `Category:正史`, resolve redirects/disambiguation, follow TOC subpages, strip `{{header}}`/footnotes/navboxes, and dedupe editions. That is a separate project; it is the right phase-2 source for modern Chinese literature and broader coverage.

### 2.3 Internet Archive Chinese texts

- `mediatype:texts AND (language:Chinese OR language:zho OR language:chi)` returns **766,127** items; **31,499** have an explicit public-domain/CC `licenseurl`. The rest are mixed/unmarked.
- OCR text is available per item (`_djvu.txt`), but quality, duplicates, language tagging, and rights vary wildly; many are modern scans. There is no work-level catalogue. **Not recommended** for a direct library; it is an aggregator/scan archive, not a curated text source.

### 2.4 Project Gutenberg Chinese

- Gutendex `https://gutendex.com/books?languages=zh` returns **444** works. These are already available through the existing Gutenberg source (the README’s 443 EPUB planning number is one snapshot behind). **No new catalogue**; not a direct-library candidate.

### 2.5 Comparison

| Source | Rights | Scale | Text access | Narration quality | Verdict |
|---|---|---|---:|---|---|
| **ctext.org** | All rights reserved; translations copyrighted; Data Wiki RDF CC BY-NC-SA 3.0 | 139 curated books / 46,085 Wiki OCR items | API key/subscription; no bulk dump; scraping prohibited | Curated texts punctuated; Wiki OCR variable | **No** — licence/proxy blocker |
| **Kanripo** | CC BY-SA 4.0; premodern source texts PD | 5,176 core repos / 5,242 unique titles; 9,349 all | Static GitHub raw/ZIP; no key | Mixed; punctuation/commentary gate needed | **Yes — v1** |
| **Chinese Wikisource** | CC BY-SA 4.0; per-work PD/translation caveats | 5.44M pages; 115k in works tree; no work count | Open MediaWiki API; 12.75 GB dump | Clean, punctuated HTML | **Later** — extraction/dedupe pipeline |
| **Internet Archive** | Mixed; 31k explicitly licensed of 766k | 766k Chinese-language texts | OCR text per item | Variable | No |
| **Project Gutenberg** | PD | 444 Chinese works | Already integrated | Good | No new source |

---

## 3. Recommendation

**Ship Kanripo Books as a text-only Chinese direct library.** Do not ship Chinese Text Project.

- **Provider label:** “Kanripo Books” (or “Kanseki Repository Books”); provider name “Kanseki Repository (Kanripo)” untranslated. Keep the Chinese/Japanese name `漢籍リポジトリ` in the preview/attribution if useful.
- **Scope:** KR1–KR5, Tier A WYG first; Tier B SBCK/SJB only after counsel; exclude KR6, ZHDZ, `tls` modern editions.
- **Catalogue:** bundled index of the vetted set; exact count from the generator; upper planning bound **~3,300–3,400** for Tier A, **~4,900** with Tier B (before any optional narration-quality gate). The final Tier A count will be lower after actual-base-edition verification. Do not quote 9,349 or 46,000 as the shipped count.
- **Text:** live GitHub ZIP → Mandoku parser → `.voxtext`; no native audio.
- **Gate:** `zho` (existing picker id). **Speech:** `zh-Hans` / `zh-Hant` with script-aware voice matching.
- **Contract:** Books-only exception, like Aozora (and PBY when it lands); amend the README/`CLAUDE.md` direct-library wording to name Kanripo as a text-only provider and keep LibriVox Chinese separate. No fake audiobook stream.
- **All:** included by default; independent failure isolation.
- **Privacy:** same-PR disclosure naming Kanripo and GitHub.
- **Duration:** Chinese ~4.5 characters/second, shared by import and playback.
- **v1 scope:** start with the highest-confidence punctuated works (Four Books, Five Classics, Shiji, Zizhi Tongjian, Tang poetry, etc.) and expand to the full Tier A after device QA; the index can carry the full set with a `lowPunctuation`/`commentary` flag.
- **Do not** use ctext’s API dummy-key behaviour, scrape the site, bundle ctext Wiki OCR, or treat the 46k Wiki count as a curated catalogue.

If the owner wants **modern Chinese literature** or a broader popular catalogue, plan **Chinese Wikisource** as a separate phase-2 source with a proper work-level extraction/dedupe pipeline. Do not block Kanripo on it.

---

## 4. Integration design — Kanripo Books

### 4.1 Scope and files

Follow the Aozora/PBY pattern; do **not** add a new `SourceKind`.

Add:

- `Voxglass/Core/Catalog/KanripoCatalog.swift` — models, index loader, client, store, search, source gate, errors.
- `Voxglass/Core/ReadWithAI/KanripoTextImporter.swift` — Mandoku parser, chapter splitter, `.voxtext` writer; returns `ReadWithAIImport`.
- `Voxglass/Core/Resources/CuratedLists/kanripo-works.json` — bundled index.
- `scripts/build_kanripo_index.py` — release-time generator (Python, matching `build_aozora_bunko_index.py` / `build_litteratureaudio_index.py`).
- `Voxglass/Features/Discover/KanripoBookPreview.swift` — preview/import sheet (or append to `AozoraBunkoBookPreview.swift` if the UI is shared).
- `VoxglassTests/KanripoTests.swift` + `VoxglassTests/Fixtures/Kanripo/` — index, search, parser, importer, ranker, privacy fixtures.
- `VoxglassTests/KanripoParserTests.swift` — Mandoku/Readme fixtures (or one combined suite).

Update:

- `VoxglassPortable/Catalog/FindSearchLifecycle.swift` — `FindSourceFilter.kanripoBooks`, `SearchDestination.kanripoBooks`.
- `Voxglass/Core/Catalog/MergedSearchRanker.swift` — candidate case, parameter, loop, `isKanripo`.
- `Voxglass/Features/Discover/DiscoverView.swift` — menu, task, state, panels, All wiring, language-change handling.
- `Voxglass/App/AppServices.swift` / `VoxglassApp` — inject `KanripoStore`.
- `Voxglass/Core/ReadWithAI/ReadWithAILanguage.swift` — script-aware Chinese.
- `VoxglassPortable/ReadWithAI/ReadWithAIDurationEstimate.swift` — Chinese cps.
- `Voxglass/App/ReadWithAISpeechAudioEngine.swift` — script-aware voice ranking/fallback.
- `Voxglass/Core/Library/LibraryRepository.swift` — no new path; existing `importReadWithAI` handles it. Update the `.readWithAI` doc comment from “EPUB-derived text book” to “local text book.”
- `README.md`, `CLAUDE.md` App Review notes, `docs/privacy.html`, localized privacy pages, `marketing/site-i18n/*.json`, `SettingsView`, `Localizable.xcstrings`, `docs/CONTENT_RIGHTS_EVIDENCE.md`.

### 4.2 Model and source gate

```swift
public struct KanripoWork: Codable, Identifiable, Equatable, Sendable {
    public var id: String                 // "KR1a0002"
    public var title: String              // traditional
    public var titleSimplified: String
    public var authors: [String]           // primary author(s)
    public var contributors: [String]      // commentators/editors; summary only
    public var dynasty: String?
    public var category: String           // 經/史/子/集/道
    public var subcategory: String?
    public var baseEdition: String?       // WYG/SBCK/SJB/ZHDZ/tls…
    public var branch: String             // master / WYG / SBCK…
    public var commit: String?            // pinned SHA
    public var repo: String               // kanripo/KR1a0002
    public var sourceURL: URL             // https://github.com/kanripo/KR1a0002
    public var chapterCount: Int?
    public var characterCount: Int?
    public var punctuationDensity: Double? // marks per 1,000 Han chars
    public var rights: KanripoRights

    public var workID: String { "kanripo:\(id)" }
    public var languages: [String] { ["zho"] }
    public var hasAudio: Bool { false }
    public var displayTitle: String { ... }
    public var authorLine: String { ... } // localized Unknown author fallback
}

public enum KanripoRights: String, Codable, Sendable {
    case ccBySa4 = "cc-by-sa-4.0-premodern"
}

public enum KanripoSource {
    public static let languageID = "zho" // existing LibriVox picker id
    public static func isEnabled(for selectedLanguages: Set<String>) -> Bool {
        selectedLanguages.isEmpty || selectedLanguages.contains(languageID)
    }
}
```

- `languages = ["zho"]` so `GutenbergLanguagePreference.codes(for:)` matches `zho`, `chi`, `zh`, `Chinese`.
- The gate must use `zho`, not the interface locale `zh-Hans`/`zh-Hant` and not `chi` alone.
- `ReadWithAILanguage.canonicalCode("zho") == "zh"` already; set `ReadWithAIImport.language` to `"zh-Hans"` or `"zh-Hant"` (not `zho`).
- `LibriVoxLanguage(id: "zho", languageCode: "zh", tokens: ["zho", "chi", "Chinese"])` already exists; `LibriVoxLanguageCounts["zho"] == 26`.

### 4.3 Bundled index vs live search

Use a **bundled index; no live search**. Kanripo has no search API; GitHub search is code search, not catalogue search.

| Stream | Strategy |
|---|---|
| Search | Bundled `kanripo-works.json`; instant/offline. |
| Per-work text | Live `GET https://codeload.github.com/kanripo/{repo}/zip/{commit-or-branch}` on import. |
| Refresh | Release-time generator; commit a new snapshot with `generatedAt`, counts, and per-work commit SHAs. |
| Offline | Imported `.voxtext` chapters are local; search works offline. Only first import needs network. |
| Failure | Per-work 404/timeout → retry alert; Kanripo failure must not empty LibriVox/Gutenberg/other sources. |

**Index size:** 5,176 records with the fields above ≈ 3–5 MB raw JSON; the Aozora index is 8.0 MB, so this is consistent. Gzip/inflate at load if app-size review objects. Do not bundle chapter text or 100k chapter titles.

### 4.4 Index generator

`scripts/build_kanripo_index.py`:

1. Download the 85 KR-Catalog Org files from `https://raw.githubusercontent.com/kanripo/KR-Catalog/master/KR/KR1a.txt` … `KR6v.txt` (skip the six top-level `KR1.txt` … `KR6.txt` index files).
2. Parse `*** KRxxxxxx title` entries; capture `:PROPERTIES:` (`KR_ID`, `BASEEDITION`, `DYNASTY`, `DATES`, `EXTENT`, `SOURCE`, `CJ`), `**** 人物` names, and `**** 版本` editions.
3. Parse the title suffix `Title-Dynasty-Author` conservatively: use the structured `人物` block first; otherwise split from the right only when the last two components match known dynasty names/person patterns. Do not split titles on every hyphen.
4. Fetch the GitHub org repository list with a release-time `GITHUB_TOKEN` (94 pages at 100/page; 5,000 req/hour) or HEAD each `Readme.org`. Match repo IDs; drop missing repos (~122 core entries) and empty repos.
5. Filter to **KR1–KR5**; exclude **KR6** entirely for v1.
6. Determine the actual base edition from the selected branch’s `Readme.org` / first chapter `#+PROPERTY: BASEEDITION …`, not just the catalogue. If the default branch is unsafe but a safe edition branch exists (`WYG`, `SBCK`, `SJB`), select that branch; otherwise exclude.
7. Apply the rights tier:
   - `--policy tier-a` (default): WYG only.
   - `--policy tier-b`: WYG + SBCK + SJB (counsel approval required).
   - `--policy all-premodern`: also ZHDZ/tls (not shipped; research only).
8. Fetch `Readme.org`; count TOC links and file names. Fetch the first chapter file to compute Han-character count, punctuation density, and the presence of `# src:`/commentary. Exclude empty/no-text works.
9. Apply the narration-quality warning/gate:
   - Default: include every Tier A/B work, store `punctuationDensity`, and mark works below **2.0 marks/1,000 Han characters** as `lowPunctuation`. The preview shows “This edition has little punctuation; narration may pause less naturally.” Do not insert punctuation.
   - Optional `--policy narration-quality`: emit a smaller snapshot that excludes `lowPunctuation` works for device QA. Do not make this the default until the owner decides the trade-off.
   - Keep the flag in the index so a later “show all” or “curated” mode can switch without regenerating.
10. Convert titles to simplified with ICU (`Traditional-Simplified`) or OpenCC at build time; store both `title` and `titleSimplified`. Test one-to-many/variant characters.
11. Validate:
    - `count == len(works)`, unique IDs, no empty titles, no duplicate IDs.
    - All `sourceURL`s are `https://github.com/kanripo/...`.
    - No KR6 IDs; no `ZHDZ`/`CBETA`/`tls` in Tier A/B.
    - No included entry has a dynasty outside the premodern allowlist (`周`…`清`; exclude `近`/`民國`/`現代`).
    - No included entry has `maxAuthorDate > 1900` (core KR1–5 has none; assert it).
    - `chapterCount` and `punctuationDensity` present for included works.
12. Write `Voxglass/Core/Resources/CuratedLists/kanripo-works.json` with a header:

```json
{
  "schema": 1,
  "generatedAt": "2026-12-05",
  "source": "https://github.com/kanripo/KR-Catalog",
  "sourceRepo": "https://github.com/kanripo",
  "provider": "Kanseki Repository (Kanripo)",
  "rightsPolicy": "cc-by-sa-4.0-premodern",
  "licenseURL": "https://creativecommons.org/licenses/by-sa/4.0/",
  "count": 0,
  "counts": {
    "catalogEntries": 10148,
    "coreEntries": 5298,
    "coreRepos": 5176,
    "uniqueTitles": 5242,
    "included": 0,
    "excludedBuddhist": 4850,
    "excludedEdition": 0,
    "excludedMissingRepo": 122,
    "excludedLowPunctuation": 0,
    "catalogWYGEntries": 3437,
    "catalogSBCKEntries": 137,
    "catalogSJBEntries": 1536,
    "catalogZHDZEntries": 1535
  },
  "works": [ ... ]
}
```

13. `--check` validates the committed snapshot without network and fails on drift; release tool only, never CI against live sites.

**Do not** include ctext metadata, Wiki OCR, translations, or any third-party mirror in this index.

### 4.5 Text fetching and Mandoku parsing

`KanripoTextImporter.downloadAndPrepare(work:session:script:)`:

1. Fetch the ZIP:
   `https://codeload.github.com/kanripo/{repo}/zip/{commit}` (preferred, pinned) or `/zip/refs/heads/{branch}`. Tested `https://codeload.github.com/kanripo/KR1a0001/zip/refs/heads/master` → 200 `application/zip`.
2. Decode with the existing `ZipReader` (generic ZIP; the error strings say “EPUB” and should be generalized to “archive”). ZIP entries are nested under `kanripo-{repo}-{sha}/`; strip that prefix before matching `Readme.org` and chapter files. Enforce the existing size/entry/zip-bomb limits. If the ZIP is >512 MB or fails, fall back to `Readme.org` + raw chapter `.txt` fetches with bounded concurrency (4) and per-chapter progress.
3. Parse `Readme.org`:
   - TOC links: `[[file:NAME.txt::ANCHOR][LABEL]]` (optional `::ANCHOR`; some links are nested under `**`).
   - Keep TOC order; group links by file; a file can contain several chapters (e.g. 史記 has 130 links over 14 files).
   - Chapter title = cleaned `LABEL`; if empty, use the file basename; strip trailing `¶`.
4. Slice text:
   - If multiple links point to one file, slice from the link’s anchor marker (`<pb:…ANCHOR>`, `<md:…ANCHOR>`) to the next link’s anchor; if the anchor is not found, use the file start/end.
   - If one link per file, use the whole file.
   - If no TOC, split by `^\*\* ` headings or `卷`/`回`/`章` lines; fallback one chapter.
5. Clean Mandoku:
   - Drop `# -*-`, `#+TITLE`, `#+DATE`, `#+PROPERTY`, `# src:`, `# dating:`, and other `#` comment lines.
   - Remove `<pb:…>` and `<md:…>` markers and line-end `¶`.
   - Convert `*`/`**` heading lines to plain heading text; do not read the asterisks.
   - Join physical lines into paragraphs at blank lines; preserve intentional verse line breaks when the chapter is labelled as poetry/verse or lines are short.
   - Trim leading full-width spaces; collapse 3+ blank lines to 2.
   - Keep Chinese punctuation (`，。；：！？、「」『』（）——……`).
   - **Commentary:** drop parenthesised blocks that look like inline commentary (contain `/` or are long and follow a phrase); preserve short authorial parentheses. Record `commentaryOmitted` and surface a warning. QA on 孔子家語, 資治通鑑, 子夏易傳.
   - Record `lowPunctuation` if density <2/1,000; show a warning in preview; do not add punctuation.
6. Chapter titles must be unique; prefix parent volume (`卷一 / …`) or append `（2）` on collision. `LibraryRepository.readWithAIChapters` reuses by title, so duplicates break reuse.
7. Split huge chapters (>50,000 Han chars) at blank-line/paragraph boundaries into `Part 1`, `Part 2`, …; never split mid-sentence.
8. Write one UTF-8 `.voxtext` per chapter under `Application Support/ReadWithAI/<UUID>/chapter-00000.voxtext`, following the Aozora durable-file pattern.

**Do not generate EPUB.** Direct ZIP → `.voxtext` matches the playback unit and avoids an OPF round-trip.

### 4.6 Simplified/Traditional handling

- Kanripo source is **traditional** (`Hant`).
- Convert with ICU `String.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false)` or a vetted OpenCC mapping. Test `論語→论语`, `史記→史记`, `紅樓夢→红楼梦`, and rare/variant characters.
- Default choice:
  - Interface `zh-Hans` → convert, set speech `zh-Hans`.
  - Interface `zh-Hant` → keep, set speech `zh-Hant`.
  - Other interfaces → keep traditional by default.
- Preview shows a “Simplified Chinese” / “Traditional Chinese” toggle; the user can override. Do not create two books for the same work.
- Store the conversion choice in the imported `.voxtext`/language; the summary records “Converted to Simplified Chinese” or “Traditional Chinese source.”
- Search indexes both `title` and `titleSimplified` and folds full-width/half-width, so `论语` finds `論語` and vice versa.
- Do not claim the simplified conversion is authoritative; rare characters and one-to-many mappings can differ. Keep the source link.

### 4.7 Import and attribution

```swift
ReadWithAIImport(
    title: work.displayTitle,
    authors: work.authors.isEmpty ? [String(localized: "Unknown author", bundle: .module)] : work.authors,
    summary: attribution(work: work, parsed: parsed),
    sourceTitle: "Kanripo",
    sourceURL: work.sourceURL,
    stableIdentifier: "kanripo-\(work.id)",
    language: script == .hans ? "zh-Hans" : "zh-Hant",
    isPending: true,
    chapters: chapters
)
```

- Content key: `read-with-ai:kanripo-KR1a0002`; reimport-stable and ASCII-safe. Do not use `ContentKey.normalize` on Chinese titles.
- If a book with the same content key exists, return it; replace chapters only when the chapter-title list changes. Document that text updates without heading changes are not refreshed; add a source revision/hash later.
- `Book`: authors from the catalogue’s **primary author(s)** (the title-suffix author or first `人物` entry); list commentators/editors in the summary, not as `Book.authors`; translators `[]`; narrators `[]`; `coverURL = nil`; `isPending = true`; summary attribution. Use generated `CoverPlate` covers; do not use source images.
- Attribution block:

```text
Kanseki Repository (Kanripo) — work KR1a0002
Author: 卜商 (周)
Source edition: WYG — Wenyuange Siku Quanshu (1782)
Text: CC BY-SA 4.0 — https://creativecommons.org/licenses/by-sa/4.0/
Source: https://github.com/kanripo/KR1a0002
Adapted to plain text; page markers removed; commentary omitted where noted.
[Converted to Simplified Chinese.]
```

- Keep the provider name, work ID, edition, licence URL, and source URL verbatim. Localize labels only.
- Do not copy KR-Catalog editorial prose; use factual metadata plus a generated attribution block.
- Add a takedown/contact line: Kanripo GitHub issues / the contact published at `https://www.kanripo.org/contact` (the project lists `krp2015gg@gmail.com`).

### 4.8 Read with AI language, script, and voice

`ReadWithAILanguage` currently collapses `zho`/`chi`/`cmn`/`zh-Hans`/`zh-Hant` to `zh` and `matches` compares only the primary subtag. That is enough to find *a* Chinese voice, but it can pick a Mandarin mainland voice for a traditional text or vice versa. Extend it:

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

- `ReadWithAIVoiceCatalog.voices(for:)` will then filter to `zh-CN`/`zh-SG` for Hans and `zh-TW`/`zh-HK`/`zh-MO` for Hant. Apple exposes voice language tags such as `zh-CN`, `zh-TW`, and `zh-HK`, not `zh-Hans`/`zh-Hant`; store the script tag on the book and map it to the installed voice tag at selection.
- Add a script preference in `ranked`: Hans prefers `zh-CN`, then `zh-SG`; Hant prefers `zh-TW`, then `zh-HK`; quality still wins within the script.
- If no script-matched voice is installed, fall back to any Chinese voice **with an explicit warning** (“No Traditional Chinese voice is installed; using …”). Do not silently pick the wrong script.
- `ReadWithAILanguage.displayName(for:)` should return “Chinese (Simplified)” / “Chinese (Traditional)” for script-tagged values.
- `ReadWithAIImport.language` is `zh-Hans`/`zh-Hant`; `LibraryRepository.importReadWithAI` persists it via `ReadWithAIVoicePreferences.setLanguage`.
- If no Chinese voice is installed, the existing missing-language UI should explain how to add one in Settings; do not fall back to the interface-language voice.

### 4.9 Duration handling

`ReadWithAIDurationEstimate` currently uses 14 cps globally and 7.0 cps for Japanese. Chinese is slower per character and has no spaces:

```swift
public static let chineseCharactersPerSecondAtNormalRate = 4.5

public static func charactersPerSecond(rate: Float = 1, language: String? = nil) -> Double {
    let base: Double
    if isChinese(language) {
        base = chineseCharactersPerSecondAtNormalRate
    } else if isJapanese(language) {
        base = japaneseCharactersPerSecondAtNormalRate
    } else {
        base = charactersPerSecondAtNormalRate
    }
    return base * Double(min(max(rate, 0.5), 2.0))
}

public static func isChinese(_ language: String?) -> Bool {
    guard let code = language?.lowercased() else { return false }
    // Keep this module dependency-free: VoxglassPortable cannot import
    // VoxglassCore's ReadWithAILanguage.
    return code.hasPrefix("zh") || code.hasPrefix("zho")
        || code.hasPrefix("chi") || code.hasPrefix("cmn")
}
```

- Use the same function in `KanripoTextImporter`, `ReadWithAISpeechAudioEngine.load`, `ReadWithAISpeechAudioEngine.characterOffset`/`time(forCharacterOffset:)`, and `LibraryRepository.readWithAIChapters` (it already passes `request.language`).
- Calibrate 4.5 cps on a 1–2 minute sample with the installed `zh-CN`/`zh-TW` voice; adjust to 4.0–5.0. Document that classical Chinese prosody is approximate.
- Do not probe a remote audio duration; there is no audio.

### 4.10 Find menu, All, and UI

- `FindSourceFilter`: add `case kanripoBooks`; `SearchDestination`: add `.kanripoBooks`.
- Menu entry in `DiscoverView.discoverCatalogMenu`:

```swift
if kanripoEnabled {
    Text("Kanripo Books").tag(FindSourceFilter.kanripoBooks)
}
```

Keep “Kanripo” untranslated; localize “Books” (Simplified Chinese: `Kanripo 书籍`; Traditional: `Kanripo 書籍`; Japanese: `Kanripo の書籍`). **Do not add “Kanripo Audiobooks.”**

- `kanripoEnabled = KanripoSource.isEnabled(for: selectedLanguages)`.
- `All` starts a Kanripo task with all other enabled direct-library tasks (LibriVox, Gutenberg, Wolne, Liber, Litteratureaudio, Aozora, and Project Ben-Yehuda when it lands); add `kanripo` to `refreshCombinedResults`, `isSearchingCurrentSource(.all)`, `hasActiveCatalogResultsSurface`, `cancelSearchRequests`, `searchProgressLabel`, and the await/cancel group.
- Exclusive `.kanripoBooks`: search the local index; refresh only Kanripo so its row is primary.
- `MergedSearchCandidate`: add `.kanripo(KanripoWork)`; `id = work.workID`; `isHumanNarrated = false`; `downloads = 0`; `languages = ["zho"]`; UI metadata `KANRIPO · READ WITH AI`.
- Language-change handler: if `!kanripoEnabled`, clear `kanripoResults` and reset `sourceFilter` if it is `.kanripoBooks`.
- Error/empty panels: index decode failure → “Kanripo catalogue unavailable” + Retry; per-work fetch/parse failure → preview alert + Retry. A failed Kanripo fetch must not empty LibriVox/Gutenberg/other sources.
- Preview sheet: title (traditional/simplified), author, dynasty, category, base edition, chapter count, punctuation warning, rights line (“Text: Kanseki Repository, CC BY-SA 4.0; underlying work public domain”), source link, “Preview with Read with AI”; progress (“Downloading text archive…”, “Preparing chapters…”). No audio action.
- Library badge: `.readWithAI` → `READ WITH AI`; source detail line “Kanripo”; summary shows attribution.
- Search result row: “KANRIPO · READ WITH AI”; do not show `hasAudio`.
- `MergedSearchRanker.titleCore`/`authorKey` are Latin-centric. Chinese titles fold but author keys won’t match LibriVox/Gutenberg transliterations; accept separate rows in v1. Do not globally rewrite `authorKey` without tests.

### 4.11 Tests

Add `VoxglassTests/KanripoTests.swift` (fixture-based, no live network) and `KanripoParserTests.swift`:

1. `sourceOnlyEnablesForChineseOrAllLanguages`: `["zho"]` and `[]` true; `["eng"]`, `["jpn"]`, `["ita"]` false.
2. `catalogueWorkCarriesChineseMetadata`: `languages == ["zho"]`, `hasAudio == false`, `id == "kanripo:KR1a0002"`, content key `read-with-ai:kanripo-KR1a0002`.
3. `bundledIndexContainsOnlyVettedWorks`: policy `cc-by-sa-4.0-premodern`; `count` matches; no KR6; no ZHDZ/CBETA/tls; all URLs `https://github.com/kanripo/…`; no duplicate IDs; all dynasties in the premodern allowlist.
4. `searchFoldsTraditionalSimplifiedAndWidth`: `论语` finds `論語`; `史记` finds `史記`; `紅樓夢`/`红楼梦`; full-width/half-width.
5. `searchFindsAuthorDynastyCategory`: `孔子`, `司馬遷`, `清`, `經部`.
6. `parserStripsMandokuHeadersPageMarkersAndComments`: no `#+`, `<pb:`, `<md:`, `¶`, `# src:` in output.
7. `parserKeepsChinesePunctuation`: `，。！？；：、「」` preserved.
8. `parserSplitsShijiTOCIntoChapters`: fixture with 130 links/14 files; unique titles; parent prefixes.
9. `parserSplitsZizhiTongjianInto296Chapters`: fixture with anchors; correct order.
10. `parserHandlesSingleFileWork`: one chapter, title from fallback.
11. `parserDropsInlineCommentaryWithWarning`: 孔子家語 fixture; `commentaryOmitted > 0`; no `/`-separated commentary read.
12. `parserFlagsLowPunctuation`: unpunctuated 子夏易傳 excerpt → `lowPunctuation == true`; no punctuation inserted.
13. `parserConvertsTraditionalToSimplified`: `論語` → `论语`; original retained when off.
14. `importerWritesVoxtextChaptersAndPersistsScript`: `.voxtext` files; `ReadWithAIVoicePreferences.language == "zh-Hans"`/`"zh-Hant"`; `Book.summary` contains “Kanseki Repository”, work ID, CC BY-SA URL; `coverURL == nil`; `isPending == true`.
15. `reimportReturnsSameBookWithoutDuplicate`: same stable ID; chapter list stable.
16. `kanripoIndexFailureDoesNotAffectOtherSources`: Kanripo empty/error; All still returns LibriVox/Gutenberg; reverse.
17. `rankerIncludesKanripoInAllAndFiltersByChinese`: preferred `zho` includes; `eng` excludes; `isHumanNarrated == false`; exclusive Kanripo primary.
18. `FindTabContractTests`: menu contains `Kanripo Books`; does **not** contain `Kanripo Audiobooks`; All remains first; existing sources remain.
19. `privacyPolicyNamesKanripoAndGitHub`: grep `docs/privacy.html`, every generated locale privacy page, `SettingsView`, and `Localizable.xcstrings`; fail if missing.
20. `ReadWithAILanguageTests`: `zho`/`chi`/`cmn`/`zh` → `zh`; `zh-Hans`/`zh-Hant` script mapping; `matches` rejects cross-script.
21. `ReadWithAIDurationEstimateTests`: Chinese 4.5 cps; Japanese 7.0 unchanged; English 14.0 unchanged.
22. `indexGeneratorRejectsKR6AndUnsafeEditions`: golden counts; no KR6/ZHDZ/tls in Tier A; missing repo rejected.
23. `voiceCatalogPrefersScript`: with both `zh-CN` and `zh-TW` installed, Hant book picks `zh-TW`, Hans picks `zh-CN`; no matching voice falls back with warning.

Add a ZIP fixture test (`importerExtractsZIPAndIgnoresPrefix`) with a small `kanripo-{repo}-{sha}/` archive: assert `Readme.org` and chapter entries are found, the prefix is stripped, and a corrupt/oversized archive is rejected without a partial book.

Run `swift test` on macOS (Core tests are not in the Linux portable target). Use `URLProtocol` stubs like `AozoraBunkoTests`/`WolneLekturyTests`; never hit GitHub or ctext in tests. Add fixtures under `VoxglassTests/Fixtures/Kanripo/` and include them in `project.yml`/SwiftPM resources if needed.

### 4.12 Privacy-policy update (same PR, release blocker)

Kanripo receives ordinary network information (IP address, request details) when Chinese is enabled and the user opens/imports a work. Search runs on the bundled index, so a search alone does not contact GitHub. GitHub (`codeload.github.com`/`raw.githubusercontent.com`) also receives the request.

Proposed English `docs/privacy.html`:

> Direct libraries: When Polish is enabled, Voxglass contacts Wolne Lektury; when Italian is enabled, Liber Liber; when French is enabled, Litteratureaudio; when Japanese is enabled, Aozora Bunko; when Hebrew is enabled, Project Ben-Yehuda; when Chinese is enabled, Voxglass uses public-domain Chinese texts from Kanseki Repository (Kanripo). Kanripo catalogue search runs on-device. When you open or import a work, Voxglass downloads its text from GitHub (github.com/kanripo), which receives the same ordinary network information described above. These providers receive the ordinary network information necessary to answer your request, such as your IP address and request details, under their own privacy policies.

Proposed in-app `SettingsView` sentence:

> Direct libraries: Voxglass contacts Wolne Lektury when Polish is enabled, Liber Liber when Italian is enabled, Litteratureaudio when French is enabled, Aozora Bunko when Japanese is enabled, and Project Ben-Yehuda when Hebrew is enabled. When Chinese is enabled, Voxglass uses Kanseki Repository (Kanripo) texts; Kanripo search runs on-device, and its text is downloaded from GitHub only when you preview or import a work. Those providers receive the ordinary network information needed to answer your request.

Name only providers that have actually shipped in the same release. If Project Ben-Yehuda has not landed yet, omit that clause; if another direct library is missing from the current copy, fix the whole sentence rather than adding Kanripo out of context.

Files to update in the same change:

- `docs/privacy.html` and every generated `docs/<locale>/privacy.html`.
- `marketing/site-i18n/*.json` and `scripts/build_localized_site.py`. **Do not run the script blindly:** `AVAILABLE` currently contains only `en` and `de`, and `main()` deletes locale directories not in `AVAILABLE`. Update the source strings/translations and verify the generated `docs/<locale>/privacy.html` actually contains the new sentence, not just the JSON.
- `Voxglass/Features/Settings/SettingsView.swift` privacy copy.
- `Voxglass/Resources/Localizable.xcstrings` for all 16 app locales; run `scripts/sync_localization_catalogs.sh` after adding the SwiftUI literals. Per `CLAUDE.md`, new catalog entries must be populated as `translated`.
- Bump the privacy “Last updated” date.
- `docs/CONTENT_RIGHTS_EVIDENCE.md`: add the Kanripo licence statement, the KR-Catalog counts, the Tier A/B/C policy, the punctuation/commentary policy, and the GitHub host disclosure.
- `CLAUDE.md` App Review external-services notes: add Kanseki Repository/Kanripo (text; CC BY-SA 4.0 transcription; premodern source texts PD; GitHub host).
- `README.md` direct-libraries/roadmap: replace the ctext planning entry with the shipped Kanripo count and the text-only exception. Do not claim 46,000.
- Inspect `PrivacyInfo.xcprivacy`; no new required-reason API is expected.

**Current-tree warning:** `SettingsView` already names Litteratureaudio, but the `Localizable.xcstrings` direct-libraries key may still list only Wolne/Liber. Do not copy that mismatch into Kanripo; run the sync and verify all 16 locales contain the new sentence.

### 4.13 Website / screenshot localization

- Chinese is already an interface language (`zh-Hans`, `zh-Hant`); no `knownRegions`/`project.yml` change.
- New menu/preview/error/privacy strings need all 16 app locales; provider name “Kanripo” stays untranslated; the Chinese name `漢籍リポジトリ` may appear in the preview/attribution. Also add localized “Chinese (Simplified)”/“Chinese (Traditional)” labels for the voice picker and missing-voice alerts.
- Website: 12 privacy pages exist; update all generated pages. No new locale needed.
- App Store screenshots: the screenshot script already has Chinese locales; verify the exact `zh-Hans`/`zh-Hant` arguments. If the Find screenshot shows the expanded catalogue menu, regenerate those two; keep the provider name untranslated; do not add a fake “Audiobooks” label.
- Website feature list/roadmap and App Store listing should say “Kanripo Books” only, text-only; do not claim native audio.

### 4.14 Rollout sequence

1. **Rights decision (blocking):** owner/counsel approve CC BY-SA 4.0 + attribution/share-alike; confirm the GPLv3 app can bundle CC BY-SA text; approve Tier A WYG (and optionally Tier B SBCK/SJB); confirm KR6/ZHDZ/tls exclusion; confirm the punctuation/commentary policy.
2. **Index generator + snapshot:** implement the filter, repo validation, edition detection, punctuation gate, simplified titles; generate JSON; validate counts/URLs/rights; commit a fixture. No UI yet.
3. **Parser/importer + tests:** ZIP extraction, Mandoku cleaning, TOC/anchor chapter splitting, commentary/punctuation handling, `.voxtext` writer, script/duration persistence.
4. **Core model/store/search + tests:** index decode, `zho` gate, local search, ranker.
5. **Find/All/UI:** `FindSourceFilter`, menu, preview, All task, error/retry, source badge, language-change handling.
6. **Privacy + localization + docs:** same PR; verify generated localized pages, String Catalog, and the in-app sentence.
7. **Physical-device QA:** search simplified/traditional (`论语`/`論語`), import a short work (`論語`) and a long work (`資治通鑑`, `史記`), Hans/Hant voice selection, commentary/punctuation quality, resume/relaunch, background, offline after import, index-unavailable and work-404 states. Per `CLAUDE.md`, use the physical iPhone, not a simulator.
8. **TestFlight/release:** label the build accurately; only the owner closes QA.

One PR per the repo’s “one task, one PR” rule; privacy, index, parser, tests, and docs are one change. Do not land a menu entry or network request before the privacy disclosure.

---

## 5. Risks, open questions, and recommendation

| Risk / question | Impact | Mitigation / decision |
|---|---|---|
| ctext all-rights-reserved + anti-scraping | No lawful bulk text; API key/subscription; NC terms conflict with future monetization | Do not ship; pursue a written commercial licence only if the owner wants it. |
| ctext 46k is Wiki OCR, not curated | README planning number is misleading; quality/rights vary | Correct the README; do not treat Wiki items as a catalogue. |
| ctext API dummy-key defect | Tempting but unauthorised/unstable | Do not use; report to CTP; keep the auth requirement. |
| Kanripo punctuation/commentary | Apple TTS may read unpunctuated prose poorly; commentary may be read as text | Punctuation/commentary gate; prefer punctuated works; QA; warn; do not silently edit. |
| Kanripo base-edition rights | ZHDZ 2004, CBETA/Taishō, `tls` modern editions may carry modern editorial rights | Tier A WYG only; Tier B after counsel; exclude C. |
| Kanripo repo coverage/completeness | ~122 core catalogue entries have no repo; some repos may be empty/incomplete | Generator validates; exclude missing/empty; show source link/retry. |
| GitHub dependency/privacy | New host; rate limits; repo changes; must disclose GitHub | Pin commit; cache; one ZIP per import; disclose GitHub; R2 mirror only if needed. |
| Traditional→Simplified conversion | Rare/variant characters, one-to-many mappings | ICU/OpenCC; test; keep source; show toggle; do not claim authoritative conversion. |
| Chinese voice availability | No Hant voice installed; wrong-script voice | Script-aware matching; explicit fallback warning; Settings guidance. |
| Duration 4.5 cps | Remaining time may be off | Calibrate on device; shared function; document approximation. |
| No native audio | Fake stream would duplicate LibriVox | Books-only exception; LibriVox Chinese 26 items / 82.6 h stays separate. |
| Classical-only scope | Users may expect modern Chinese | Label “classical/premodern”; plan Wikisource phase 2; do not claim modern literature. |
| CC BY-SA share-alike | Adapted `.voxtext` must remain CC BY-SA; GPL interaction | Counsel; keep text files separate; include licence/attribution; no DRM/restriction. |
| Index size | 3–5 MB | Acceptable (Aozora 8 MB); gzip if needed. |
| Dedupe/editions | 50 Dunhuang manuscripts share a title; editions are distinct | Keep work IDs; label editions; no title-only dedupe. |
| Author metadata gaps | 1,112 core entries lack people; 1,721 lack dynasty | Show “Unknown author”; do not guess; keep catalogue ID. |
| Product expectation | Many short/anonymous/Daoist works; “Books” label | Preview shows character count/estimated duration; README says works. |
| Privacy/localization | Missing provider disclosure is a release blocker | Same-PR English + 16 locales + generated site pages; grep test. |
| App Store public-domain claim | “All Chinese texts PD” is false for modern editions | Say “premodern source texts PD; Kanripo transcription CC BY-SA 4.0”; counsel. |
| Concurrent Aozora/PBY work | Shared `.readWithAI`/privacy/menu code | Rebase on landed patterns; do not overwrite. |

### Open questions for the owner

1. Do you accept **CC BY-SA 4.0** (attribution + share-alike) for the Kanripo transcription, including the GPLv3 interaction? Counsel must confirm.
2. Is **Tier A WYG only** the v1 (upper bound ~3,300–3,400 works before an optional narration-quality gate; exact count lower), or should counsel clear **Tier B SBCK/SJB** first (up to ~4,900)?
3. Do you accept excluding **KR6 Buddhist canon**, **ZHDZ 2004**, and **`tls`** modern editions from v1?
4. What is the punctuation policy: ship only works above the density gate, ship all with a warning, or add a build-time punctuation-restoration pipeline?
5. Should commentary in parentheses be dropped, kept, or shown only in a reading view (not narrated)?
6. Is **4.5 cps** acceptable for Chinese, or should it ship at 14.0 with a documented approximation until device calibration?
7. Should the speech language be script-aware (`zh-Hans`/`zh-Hant`) or just `zh` with a manual voice picker?
8. Is “Kanripo Books” the right label, or “Kanseki Repository Books” / `漢籍リポジトリ`?
9. GitHub raw/codeload for v1, or an R2 mirror like Gutenberg (adds Cloudflare disclosure/infrastructure)?
10. Do you want a **pinyin search index** (build-time `pypinyin`) for Latin-keyboard users, or is Chinese-character search enough?
11. Should the catalogue include a curated popular subset first (e.g. 500 canonical works) to keep QA manageable, then expand?
12. Is **Chinese Wikisource** the planned phase-2 source for modern literature, and who owns the extraction/dedupe pipeline?
13. Do you want to ask CTP for a written commercial licence, or close the ctext door for this release?

### Recommendation

**Ship Kanripo Books as the next Chinese text-only direct library. Do not ship Chinese Text Project.**

Use a bundled, rights-vetted index of **KR1–KR5 Tier A WYG** works (upper planning bound ~3,300–3,400 after repository and actual-base-edition checks, before an optional narration-quality gate; exact count from the generator, likely lower), live ZIP fetch from pinned GitHub commits, Mandoku → `.voxtext` conversion, the existing `zho` gate, script-aware `zh-Hans`/`zh-Hant` speech, and the same-PR privacy update. Add Tier B SBCK/SJB only after counsel clears the early-20th-century editorial layer and `SJB` is identified. Exclude KR6, ZHDZ 2004, and `tls` modern editions.

The honest headline is **“up to ~3,300–3,400 public-domain classical Chinese works”** (or up to ~4,900 with Tier B; exact count from the generator), not “46,000.” That is still roughly 7–11× the 444 Chinese Gutenberg works at the upper bound, with a clean work-level catalogue and a licence that permits redistribution. If the owner needs modern Chinese literature, plan **Chinese Wikisource** as a separate phase-2 source; its CC BY-SA 4.0 licence and open API are good, but the work-level extraction/dedupe pipeline does not exist yet.

Do not build a Chinese audiobook stream for Kanripo or ctext. LibriVox Chinese (26 items / 82.6 hours) is already in the app and remains the audio source.

---

## Appendix: reproduction / verification notes

- ctext `getstats` 2026-12-05: chartotal 5,687,102; chartotal_posthan 20,385,859; contribitems 46,085; contribchapters 524,934; contribchars 7,076,266,392; docrespages 36,361,785; statupdate 2023-04-06. `https://api.ctext.org/getstats`
- ctext `gettexttitles`: 49,978 books; 139 non-`ctp:wb`; 49,839 `ctp:wb…`. `https://api.ctext.org/gettexttitles`
- ctext `gettextinfo`: `ctp:analects` edition `武英殿十三經注疏`; `ctp:shiji` edition `武英殿二十四史`; `ctp:hongloumeng` Qing, 1780–1792. `https://api.ctext.org/gettextinfo?urn=…`
- ctext `gettext` without key → 401 `ERR_REQUIRES_AUTHENTICATION`; with `apikey=test`/`foo`/`demo` → 200 full text (auth defect). `https://api.ctext.org/gettext?urn=ctp:analects/xue-er`
- ctext `robots.txt`: 2,551 bytes; GPTBot/ChatGPT-User/Amazonbot/etc. disallowed; bingbot crawl-delay 2; Slurp 5. `https://ctext.org/robots.txt`
- ctext homepage: 2,781-byte Turnstile challenge. `https://ctext.org/`
- ctext FAQ copyright/download terms: Wayback snapshot **2023-12-08 15:13:36 GMT** of `https://ctext.org/faq/ens`; live page behind Turnstile. Exact quotes stored in §1.
- ctext Data Wiki RDF: CC BY-NC-SA 3.0; commercial licence required; metadata only. `https://ctext.org/tools/linked-open-data`
- ctext subscription: institutional API keys, whole-text download, early features. `https://ctext.org/tools/subscribe`
- Kanripo org: 9,355 public repos; “Licensed as CC BY SA 4.0.” `https://github.com/kanripo`
- Kanripo category repo counts (GitHub search API): KR1 719, KR2 582, KR3 867, KR4 1,348, KR5 1,660, KR6 4,173; total 9,349. `https://api.github.com/search/repositories?q=org:kanripo+KR1`
- Kanripo KR-Catalog: 10,148 entries, 10,026 unique titles; core KR1–KR5 5,298 entries, 5,242 unique titles; 1,721 no dynasty; 1,112 no people; editions WYG 3,437, SJB 1,536, ZHDZ 1,535, SBCK 137. `https://github.com/kanripo/KR-Catalog`
- Kanripo samples: `KR1a0001` ZIP 78,035 bytes / 72 files / 160,163 bytes uncompressed; `KR1a0002` 32,470 bytes WYG; `KR1h0001` 孟子 punctuated; `KR3a0001` 孔子家語 SBCK commentary; `KR2b0007` 資治通鑑 296 TOC links/295 files; `KR2a0001` 史記 130 links/14 files, `tls` branch. Raw URLs in §2.1.
- Kanripo KR1 master-edition audit (third party): WYG 658, SBCK 50, tls 9, CHANT 2 across 719 repos; 28 catalogue-WYG texts are SBCK on master. `https://github.com/tokushige-koyasan/kr1-corpus/blob/main/NOTICE_KANRIPO.md`
- Kanripo licence: org description + website footer; no per-repo LICENSE in samples. `https://www.kanripo.org/` (Cloudflare); `https://github.com/kanripo`
- Chinese Wikisource statistics: 5,441,175 content pages; 11,445,114 all pages; 228 files; 126,121 users. `https://zh.wikisource.org/wiki/Special:Statistics`
- Chinese Wikisource rights: CC BY-SA 4.0. `https://zh.wikisource.org/w/api.php?action=query&meta=siteinfo&siprop=rightsinfo`
- Chinese Wikisource dump: 12,754,816,815 bytes; last modified 2026-12-03. `https://dumps.wikimedia.org/zhwikisource/latest/zhwikisource-latest-pages-articles.xml.bz2`
- Chinese Wikisource category search: `deepcat:"作品类型"` 115,533; `deepcat:"四庫全書"` 1,061; `deepcat:"十三經"` 205; `deepcat:"正史"` 330; `deepcat:"全唐詩"` 642. These are page counts, not unique works.
- Chinese Wikisource API 429 observed after rapid requests; use 1 req/s, `maxlag=5`, descriptive UA.
- Internet Archive: `mediatype:texts AND (language:Chinese OR language:zho OR language:chi)` 766,127; with PD/CC `licenseurl` 31,499. `https://archive.org/advancedsearch.php`
- Gutendex Chinese: 444. `https://gutendex.com/books?languages=zh`
- LibriVox Chinese: 26 items / 82.6 hours (`language:zho` 25 + `language:chi` 1). `https://archive.org/advancedsearch.php?q=collection%3Alibrivoxaudio+AND+%28language%3Azho+OR+language%3Achi%29`
- `LibriVoxLanguage.swift` already has `LibriVoxLanguage(id: "zho", languageCode: "zh", tokens: ["zho", "chi", "Chinese"])`; `LibriVoxLanguageCounts["zho"] == 26`.
- `ReadWithAILanguage` already maps `cmn`/`zho`/`chi` → `zh`; `ReadWithAIDurationEstimate` currently has 14 cps + 7.0 Japanese; both need the Chinese/script extension described above.

**Limits:** this is provider research and site-text interpretation, not legal advice. ctext terms were read from a 2023-12-08 archive because the live site blocks automated access; verify the current terms before any deal. Kanripo has no per-repo licence file in the samples; the org-level CC BY-SA 4.0 statement is the licence evidence, and counsel should confirm it covers the specific editions Voxglass ships. Counts drift; regenerate rather than hard-code. No app source, tests, docs site, or git state was modified for this report.
