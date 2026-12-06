# Project Ben-Yehuda (Hebrew) — direct-library research

**Status:** research only. I added only this report; I did not modify app source, tests, docs-site, or git state. The working tree contains unrelated concurrent changes (the in-progress Aozora Bunko integration) that I read but did not touch.

**Checked:** 2026-12-05 UTC (live site/API docs, dump release `2026-03`, GitHub/Hugging Face metadata). Counts drift as Project Ben-Yehuda publishes works and reclassifies rights.

**Repo contract read first:** `README.md` (direct-library contract, priority order, 16-language UI, Hebrew is already an interface language), `CLAUDE.md` ("Adding a content source — privacy policy is mandatory", Swift 6, physical-device-first), `design/aozora-bunko-japanese-research.md`, `design/litteratureaudio-french-research.md`, and the existing direct-library code in `WolneLekturyCatalog.swift`, `LiberLiberCatalog.swift`, `LitteratureAudioCatalog.swift`, `MergedSearchRanker.swift`, `FindSearchLifecycle.swift`, `DiscoverView.swift`, `LibraryRepository.swift`, `ReadWithAIImport.swift`, and the in-progress `AozoraBunkoCatalog.swift` / `AozoraTextImporter.swift`.

---

## Bottom line

Project Ben-Yehuda (PBY, פרויקט בן־יהודה) is a good next text-only direct library. It is technically simpler than Aozora: the dump is UTF-8 (no Shift_JIS), already has clean Pandoc-style HTML with heading levels, and the per-work pages are stable. The catalogue is much larger than the README's planning number:

- The site has **67,550 works** (4,226 titles, 4,230 creators, 7,550 translations) on 2026-12-05.
- **26,766** are marked public domain ("נחלת הכלל"); **38,131** are permission-only ("מוגש ברשות פרסום"); **121** orphan; **25** unknown; **2,361** copyrighted (the four checkbox buckets plus `copyrighted` sum to 67,404, leaving 146 unclassified/overlapping — verify via the API, not the footer counts).
- The official public-domain dump's `2026-03` release contains **26,455 works**: 13,140 poetry, 7,213 articles/essays, 3,523 prose, 1,192 reference, 502 memoir, 462 letters, 254 fables, 167 drama, 2 lexicon. It has **1,814 translations**, **1,203 distinct author strings**, and **21,205 works with a source edition**.
- The dump is **not a perfectly clean rights set**. Its LICENSE says "Public domain", but an independent HeOCR audit found **11 works that PBY now serves only by permission** and **15 works whose pages could not be rights-verified**; the 11 are still present in the dump. I confirmed three of them (`/read/3826`, `/read/4145`, `/read/5811`) show "מוגש ברשות פרסום" today. The dump also contains works by authors who died after 1955 (e.g., S. Yizhar, d. 2006; Aharon Shemi, d. 2010; Shmuel Avitsur, d. 1999), some of which PBY labels public domain.

There is **no native PBY audio catalogue**. Its "taped readings" are YouTube videos; an audiobooks library is listed as a future plan. LibriVox already has **24 Hebrew items / 129.1 hours**, exposed through the existing LibriVox source.

**Recommendation:** ship **Project Ben-Yehuda Books** as a **text-only** direct library, gated on the existing picker id `heb`, using a bundled index and live HTML → `.voxtext` conversion. Start with a **rights-vetted 22,970-work index**: every work whose credited authors and translators have known death years ≤1955, minus the 11 known permission-only works and the 11 otherwise-safe works in HeOCR's 15-work unverified list. Do **not** build an audiobook stream. If the owner prefers the provider-label policy used for Aozora, the provider-labelled set (26,429 after the 11 permission + 15 unverified exclusions) is a one-constant switch, but only after written PBY confirmation and an audit of the modern/death >1955 works. If counsel requires US-safe works, start with the **10,691-work** subset whose contributors all died ≤1929 and expand after a publication-date audit.

The realistic v1 impact is **≈22,970 PBY works** (≈22,976 including the 6 Hebrew Gutenberg EPUBs already available), versus the README's stale 10,078 planning number. A stricter US-safe core is still **≈10,700 works** — roughly 1,780× the 6 Gutenberg Hebrew EPUBs.

---

## 1. Source/API reality

### Host, robots, and rate limits

| Check | Result |
|---|---|
| Host / server | `https://benyehuda.org/` — Caddy, Rails app; HTTP/2; no Cloudflare interstitial observed. |
| `robots.txt` | Only `User-Agent: Semrushbot` / `Disallow: /`. **No wildcard disallow** for works, API docs, or downloads. `https://benyehuda.org/robots.txt`. |
| Rate limiting | Real but not documented on the HTML pages. After roughly 270 rapid paginated `/works` requests, the server returned **HTTP 429 `Retry later`**. Do not scrape the catalogue aggressively. The API asks for **≤50 requests/minute**. |
| API limit | "לא יותר מ־50 בקשות בדקה" — no more than 50 requests per minute, per `https://benyehuda.org/page/api`. The key is free, self-service, emailed immediately from `https://benyehuda.org/api_keys/new`; abusive use can have the key revoked. |
| Caching | HTML pages carry ETag/cache headers; the dump files on GitHub raw carry ETag and a 5-minute cache; jsDelivr pins a one-year immutable cache for a tag. |
| Tracking | The public `/read/{id}` page loads Google Analytics and external fonts. **Do not load the site HTML/JS in a WebView.** Use URLSession against the dump/static files (or the API's download URL). |
| API authentication | Every API call requires a `key`. There is no unauthenticated JSON endpoint: `/api/v1/texts/10` returns `401 {"error":"key not found or disabled"}`. A key **must not be embedded in the app**. |
| Official API? | Yes, but key-only and rate-limited; documented at `https://benyehuda.org/page/api` and `https://benyehuda.org/api-docs/index.html`. Swagger JSON: `https://benyehuda.org/api/v1/swagger_doc`. |

**Practical policy:** bundle the index, fetch per-work dump HTML from a pinned GitHub release tag at low concurrency, cache, and back off on 429/5xx. Never use the site's HTML search at runtime. For a release-time metadata audit, request an API key and stay at ≤50 requests/minute; or scrape the public PD filter pages at ≤1 request/second with a descriptive User-Agent.

### Endpoint map (verified)

| Endpoint | Status / shape | Use |
|---|---|---|
| `GET https://benyehuda.org/` | 200; UTF-8; header counts: 4,226 titles, 67,550 works, 4,230 creators, 22,248 dictionary entries. | Human counts only. |
| `GET https://benyehuda.org/page/about` | 200; rights statement in Hebrew: PD works may be used commercially; permission-only works are only on PBY and cannot be redistributed. | Rights source. |
| `GET https://benyehuda.org/page/api` | 200; API description, key registration, 50/min limit. | API policy. |
| `GET https://benyehuda.org/api/v1/swagger_doc` | 200 JSON; Swagger 2.0; paths `/api/v1/texts/{id}`, `/api/v1/texts/batch`, `/api/v1/search`, `/api/v1/authorities/{id}`. | API contract. |
| `POST https://benyehuda.org/api/v1/search` | 201; JSON body with `key`, `view`, `file_format`, `snippet`, `sort_by`, `sort_dir`, `search_after`, `genres`, `periods`, `intellectual_property_types`, `author`, `title`, `fulltext`, `author_ids`, `original_language`, `uploaded_between`, `created_between`, `published_between`. | Best release-time metadata audit if a key is obtained. |
| `GET https://benyehuda.org/api/v1/texts/{id}?key=…` | 200; metadata + `download_url`; `file_format` = `html`, `txt`, `pdf`, `epub`, `docx`, `odt`. | Per-work metadata/download if a key exists. |
| `POST https://benyehuda.org/api/v1/texts/batch` | 201; `ids` array, same `view`/`file_format`. | Batch metadata. |
| `GET https://benyehuda.org/api/v1/authorities/{id}?key=…` | 200; author metadata, roles, texts, life data. | Authority/death-year audit. |
| `GET https://benyehuda.org/read/{id}` | 200; HTML work page; canonical URL; rights badge; source edition; download dialog. | Human/source URL per work. |
| `GET https://benyehuda.org/read/{id}/read` | 200; full-text HTML page with site chrome and Google Analytics. | Avoid for ingestion; use dump HTML. |
| `POST https://benyehuda.org/download/{id}` | Form POST with CSRF token + session cookie; returns 302 to an ActiveStorage signed URL. Formats: PDF, HTML, DOCX, EPUB, TXT, ODT, KWIC. | Possible official EPUB route; more fragile than the dump. |
| `GET https://github.com/projectbenyehuda/public_domain_dump/releases/tag/2026-03` | 200; release `2026-03`, 10th release, 2026-03-07. | **Primary bulk source.** |
| `GET https://raw.githubusercontent.com/projectbenyehuda/public_domain_dump/2026-03/html/p23/m10.html` | 200; `text/plain; charset=utf-8`, 18,621 bytes, ETag; pinned tag. | **Primary per-work text fetch.** |
| `GET https://cdn.jsdelivr.net/gh/projectbenyehuda/public_domain_dump@2026-03/html/p23/m10.html` | 200; one-year immutable cache. | Optional CDN fallback; adds a third-party host to privacy. |
| `POST https://benyehuda.org/api/v1/search` without key | 401. | Confirms no unauthenticated API. |

**Worked examples:**

```sh
# Catalogue + metadata (5.0 MB CSV, 26,455 works)
curl -sSL -A 'Voxglass/1.1 (iOS; Project Ben-Yehuda research)' \
  'https://github.com/projectbenyehuda/public_domain_dump/releases/download/2026-03/pseudocatalogue.csv' \
  -o pseudocatalogue.csv

# One work, pointed HTML, pinned release tag
curl -sSL -A 'Voxglass/1.1 (iOS; Project Ben-Yehuda research)' \
  'https://raw.githubusercontent.com/projectbenyehuda/public_domain_dump/2026-03/html/p23/m10.html' \
  -o m10.html

# The same work without niqqud
curl -sSL -A 'Voxglass/1.1 (iOS; Project Ben-Yehuda research)' \
  'https://raw.githubusercontent.com/projectbenyehuda/public_domain_dump/2026-03/txt_stripped/p23/m10.txt' \
  -o m10.txt

# Human-facing work page / canonical citation URL
curl -sSL -A 'Voxglass/1.1 (iOS; Project Ben-Yehuda research)' \
  'https://benyehuda.org/read/10' -o work10.html
```

### Official API shape (key-only)

The search body is documented in `postApiV1Search`:

- `intellectual_property_types`: `public_domain`, `by_permission`, `orphan`, `unknown` (the API definition also exposes `copyrighted` on the entity; the search filter deliberately omits it).
- `genres`: `poetry`, `prose`, `drama`, `fables`, `article`, `memoir`, `letters`, `reference`, `lexicon`, `visual_art`.
- `periods`: `ancient`, `medieval`, `enlightenment`, `revival`, `modern`.
- `sort_by`: `alphabetical`, `popularity`, `publication_date`, `first_publication_date`, `creation_date`, `upload_date`; `search_after` is an opaque 2-element cursor.
- `published_between` and `created_between` are year intervals; this is the field to use for a US publication-date audit.
- The entity metadata includes `intellectual_property`, `author_string`, `author_ids`, `translator_genders`, `orig_lang`, `orig_lang_title`, `pby_publication_date`, `orig_publication_date`, `creation_date`, `publication_place`, `publisher`, and a `download_url`.

**Do not ship the API key or call the API from the app.** The app should use the bundled index and the dump's static HTML. The API is for the release-time generator/audit.

### Dump formats and structure

Release `2026-03` assets (verified with HTTP HEAD/GET):

| Asset | Bytes | Notes |
|---|---:|---|
| `html.zip` | **284,496,867** (271.3 MiB) | One HTML file per work, `html/p{authorID}/m{workID}.html`, UTF-8. |
| `txt.zip` | **261,935,354** (249.8 MiB) | Pointed text, `txt/p{authorID}/m{workID}.txt`, UTF-8. |
| `txt_stripped.zip` | **245,998,801** (234.6 MiB) | Text with niqqud/cantillation removed, same paths. |
| `pseudocatalogue.csv` | **5,275,392** (5.0 MiB) | 26,456 lines including header = **26,455 works**; UTF-8 with BOM. |
| `README.md` | 1,427 | "over twenty thousand public domain works"; credit request. |
| `LICENSE` | 488 | "Public domain"; credit request, not a condition. |
| `VERSION` | 8 | `2026-03`. |

Uncompressed, the `txt` tree is **838,836,392 bytes** across 26,455 files; the `html` tree is **963 MB**. The whole dump is ~1.8 GB uncompressed and ~792 MB in the three ZIPs. The GitHub repo's own size is ~896,926 KB (including history).

`pseudocatalogue.csv` columns:

```
ID,path,title,authors,translators,author_uris,translator_uris,original_language,genre,source_edition
```

- `ID` is the manifestation/work ID used by `/read/{id}`; `path` is `/p{authorID}/m{ID}`.
- `authors` and `translators` are semicolon-separated when multiple. **Do not split on commas**: one corporate author is `מפיצי שפת עבר וספרותה, נויורק`.
- `author_uris` / `translator_uris` are Wikidata URLs, semicolon-separated; **856 unique author URIs and 146 translator URIs (904 unique people after dedupe)**, covering most but not all works. **2,600 works have no author URI; 168 translations have no translator URI.**
- `genre` currently leaks Rails i18n keys: `Translation missing: he.poetry`, etc. Normalize to `poetry`, `article`, `prose`, `reference`, `memoir`, `letters`, `fables`, `drama`, `lexicon`.
- `source_edition` is free text (publisher, place, Hebrew/Gregorian year), present for 21,205 works. It is not a reliable first-publication date.
- `original_language` is an ISO code (`de` 761, `ru` 353, `en` 238, `yi` 128, `fr` 117, `la` 45, `da` 39, `grc` 38, `ar` 20, `pl` 15, etc.; `unk` 12).
- The dump has **no license/rights column**. The only licence metadata is the repo `LICENSE`/README (blanket public-domain statement).

### HTML structure

Every dump HTML file has exactly **two `<body>` elements**: an outer RTL wrapper and a nested Pandoc document. Extract the **last `<body>`** and stop at the next `</body>`; this reliably drops the outer credit footer. Verified on all 26,455 files: no file failed this extraction.

The inner document is clean Pandoc HTML:

- `<title>` and `<meta name="author" content="..."/>` — the author meta may combine author/translator with `" / "`; use the index, not this.
- `<h2>`, `<h3>`, `<h4>`, sometimes `<h5>/<h6>`; 20,612 works (**77.9%**) have no headings at all.
- `<p>` prose; `<blockquote>` for poems/quotes (21,724 works); `<br>` for verse line breaks; `<li>` lists (6,367 works); `<pre>/<code>` (208 works).
- `<sup>` footnote markers (6,251 works) and `<div class="footnotes"><hr/><ol><li id="fn:1">…` (6,209 works). Footnotes are editorial/provenance notes; drop them for narration.
- `<img src="/rails/active_storage/...">` in **752 works**, plus `<figure>/<figcaption>` (742 works). Images are **not in the dump**; the `src` is a site-relative ActiveStorage redirect and has no clear image licence. Drop them.
- `<table>` in **213 works** (50 `<td>` in War and Peace alone). Tables are rare; skip with a warning.
- `<hr>` between sections/poems; do not treat every `<hr>` as a chapter.
- Entities are numeric (`&#8216;`, `&#8221;`, `&#8230;`) plus `&nbsp;`, `&amp;`, `&quot;`; decode them.
- Encoding is UTF-8; no BOM in the text files; the CSV has a BOM.

Worked example `html/p23/m10.html` (`חצי-נחמה`, Ahad Ha'am): 18,621 bytes, 16 `<p>`, one footnote block, no headings, outer footer "את הטקסט[ים] לעיל הפיקו מתנדבי פרויקט בן־יהודה באינטרנט" and `https://benyehuda.org/read/10`.

Worked example `html/p98/m3210.html` (`מלחמה ושלום`, Tolstoy / Yosef Eliyahu Trivush): 4,190,875 bytes, 4 `<h2>` volumes, 15 `<h3>` parts, **338 `<h4>` chapters**, 10,719 `<p>`, 50 `<td>`, 125 `<li>`, 126 `<sup>` footnotes. This is the parser's stress fixture.

### GitHub / Hugging Face mirrors

| Source | Result | Use |
|---|---|---|
| Official GitHub `projectbenyehuda/public_domain_dump` | **Primary.** Release `2026-03`, 10th release, 26,455 works, 284 MB HTML ZIP, 262 MB TXT ZIP, 246 MB stripped ZIP. Repo license metadata: `Other` / `NOASSERTION`; the actual `LICENSE` text is a public-domain statement. | Bundle index + fetch pinned raw HTML. |
| GitHub release cadence | 10 releases since 2018; `2026-03` added 1,500 texts; `2025-10` added 5,000; `2025-03`, `2023-11`, `2022-12`, `2021-08`, `2021-02`, `2020-01`. **Latest is 2026-03; there is no 2026-10 release yet.** The site reports 26,766 PD works vs the dump's 26,455; the dump also contains 11 known permission-only works, so the true PD gap is roughly 322. The snapshot lags by months. | Pin the tag; regenerate on each release. |
| Hugging Face `projectbenyehuda/hebrew_projectbenyehuda` | Dataset card; **10,078 examples**, 318,732,537 bytes, last modified **2024-01-18**. Fields: `id`, `url`, `title`, `authors`, `translators`, `original_language`, `genre`, `source_edition`, `text`. Card says `license: mit`. It points at GitHub raw `txt/` files. | **Stale and not authoritative.** The MIT tag is a dataset-card error/package licence, not the text licence. Do not use as the rights source. |
| Hugging Face `HeOCR/htext-pby` | Derived line corpus, `pby-v3.2` 2026-12-03, CC0-1.0, 13,573,140 lines (11,921,307 unpointed + 1,651,833 pointed). It removes 11 permission-only works and 15 unopenable works after a rights re-check. | Research/audit evidence, **not** a work-level app source. Line-level, not chapters; excludes 6-gram evaluation overlaps. |
| GitHub `HeOCR/htext` | Code/data for the above; corpus card at `data/pby/v3.2/CORPUS_CARD.md`. | Cite the 11/15 exclusion lists and the rights audit. |
| Internet Archive / third-party scrapers | No official PBY Internet Archive collection was identified; third-party text mirrors are stale or unverified. | Do not use. |

### Live EPUB / MOBI / PDF

PBY can generate an EPUB (and MOBI/PDF/DOCX/ODT/TXT) per work from the page's download dialog. The endpoint is **not a stable GET**: `POST /download/{id}` requires a CSRF `authenticity_token` and session cookies, then 302s to an ActiveStorage signed URL. Tested on `/read/10` and `/read/3210`:

- EPUB 3, `dc:language=he`, `page-progression-direction="rtl"`, one `0_front.xhtml` plus one or more `N_text.xhtml`.
- `dc:title`, `dc:creator role=aut`, and for translations `dc:contributor role=trl` (War and Peace: `dc:contributor` = Yosef Eliyahu Trivush).
- War and Peace EPUB = 1,076,311 bytes, 9 files; the text is split by volume (3 `N_text.xhtml`), not by chapter.
- The EPUB has no source-edition metadata and no per-chapter nav beyond the front matter and 3 part entries. `EPUBImporter` would split by repeated headings inside each XHTML but does not prefix parent headings, so chapter titles can collide across volumes.
- The download requires a session/CSRF and is generated on demand; a 4 MB work may be slow.

**Use the static dump HTML, not the EPUB**, for v1. It is a plain GET, pinned, cacheable, and has stable heading structure. Keep EPUB as a future fallback/export option only.

---

## 2. Catalogue size

Snapshot: site 2026-12-05; dump release `2026-03` (published 2026-03-07). Counts drift.

### Site totals and rights buckets

| Measure | Count |
|---|---:|
| Works on site | **67,550** |
| Titles/collections | 4,226 |
| Creators | 4,230 |
| Translations | 7,550 |
| Dictionary entries | 22,248 |
| Public domain (`נחלת הכלל`) | **26,766** |
| Permission-only (`מוגש ברשות פרסום`) | **38,131** |
| Orphan | **121** |
| Unknown | **25** |
| Copyrighted (filter value, not shown in the public checkbox list) | **2,361** |
| Sum of the four checkbox buckets + `copyrighted` | 67,404 (146 unaccounted/overlapping) |

Site genre counts (all rights): poetry 33,243; prose 10,381; drama 418; fables 643; article/essay 18,337; memoir 1,221; letters 607; reference 2,672; lexicon 5; visual art 23.

The README's **67,504** total and **10,078** Hebrew planning number are older snapshots; the current site/dump numbers above supersede them. The 10,078 is the 2020-era Hugging Face dataset row count, not a rights-vetted count.

The four checkboxes at `https://benyehuda.org/works` expose `public_domain`, `by_permission`, `orphan`, `unknown`; `copyrighted` is an entity/API value. The 146 difference is a reminder to use the API's `intellectual_property` field, not a footer total, for any release gate.

PBY does **not** expose a Creative Commons licence taxonomy in the dump or API. `by_permission` is the permission-only bucket; there is no CC filter to join. Some individual work pages may mention a CC term, but it is not in the dump/CSV and must not be inferred. Treat every non-`public_domain` work as unavailable.

### Dump totals

| Measure | Count |
|---|---:|
| Works / files | **26,455** |
| HTML files | 26,455 (100%) |
| Pointed TXT files | 26,455 (100%) |
| Stripped TXT files | 26,455 (100%) |
| Translations | **1,814** (6.9%) |
| Works with source edition | **21,205** (80.2%) |
| Distinct author strings | 1,203 |
| Unique author Wikidata URIs | 856 |
| Unique translator Wikidata URIs | 146 |
| Works missing author URI | 2,600 |
| Translations missing translator URI | 168 |
| Unique titles | 25,250 |
| Unique title+author | 25,863 |
| Duplicate title+author rows | 592 (not necessarily duplicates; see below) |
| Total pointed characters | 471,965,242 |
| Total lines | 11,048,048 |
| Text bytes | 838,836,392 |
| Median file size | 4,225 bytes |
| Works < 1 KB | 4,675 |
| Works > 1 MB | 92 |
| Largest TXT | 4,049,059 bytes (`מלחמה ושלום`) |
| Largest HTML | 4,190,875 bytes (`מלחמה ושלום`) |

Dump genres:

| Genre | Works | Share |
|---|---:|---:|
| Poetry | **13,140** | 49.7% |
| Article / essay | **7,213** | 27.3% |
| Prose | **3,523** | 13.3% |
| Reference | **1,192** | 4.5% |
| Memoir | **502** | 1.9% |
| Letters | **462** | 1.7% |
| Fables | **254** | 1.0% |
| Drama | **167** | 0.6% |
| Lexicon | **2** | 0.01% |

This is a **works** library, not a novels library: half the dump is poetry; 4,675 works are under 1 KB; many are single poems, essays, letters, or fables. The "Books" label is the existing direct-library convention, but the preview must show genre/size so users do not expect a full-length book.

### Rights cohorts in the dump (the number that matters)

I mapped every `author_uris`/`translator_uris` to Wikidata death years (904 QIDs; 866 with a death date, 38 without; 2026-12-05 snapshot). Per work, take the **maximum** death year across all credited authors and translators:

| Cohort | Works | Meaning |
|---|---:|---|
| Every credited contributor known, max death **≤1955** | **22,992** | Life+70-safe as of 2026 (70 years after 1955 ends 2025; PD 2026-01-01). |
| — of which non-translation | 21,512 | Safest core. |
| — of which translation | 1,480 | Both author and translator dead ≤1955. |
| No Wikidata URI for at least one contributor | **2,503** | Includes many ancient/anonymous works; cannot machine-verify. |
| URI exists but death year missing | **752** | Includes ancient/medieval and some modern unknowns. |
| Max death **1956–1967** | **83** | Mixed: a few may be PD in Israel under non-revival (roughly deaths through 1957, before the 2008 extension); most 1958–1967 deaths are still protected in Israel until 2028–2037. Exclude pending individual review. |
| Max death **>1967** | **125** | Modern authors/translators; PBY may have permission/voluntary PD, but not statutory life+70. |
| **Total** | **26,455** | |

A stricter US-oriented core: all contributors dead **≤1929** = **10,703** works (10,691 after the exclusions below). This is not a legal conclusion — posthumous first publication after 1930 can still be US-protected — but it is a useful conservative starting point.

**Caveat:** the pseudocatalogue has only `authors` and `translators`; it does not encode editors, compilers, illustrators, or afterword authors. A work can pass this filter and still contain modern editorial matter. Review the `source_edition` and the site's contributor list for any non-author/translator credit before clearing a work.

### Known rights contamination in the dump

HeOCR's `pby-v3.2` re-check removed **11 works that PBY now serves only by permission** and **15 works whose pages could not be opened/rights-verified**. All 11 permission works are still in the dump; I confirmed the site status for `/read/3826`, `/read/4145`, and `/read/5811`:

| Permission-only in dump (exclude) | Title | Author |
|---|---|---|
| 3826 | בביתו של הגביר | אליהו מידניק |
| 4145 | חולשה | אליהו מידניק |
| 4469 | חמץ | אליהו מידניק |
| 4793 | הקבצן העיוור | אליהו מידניק |
| 5169 | עונג שבת | אליהו מידניק |
| 5489 | ברגע האחרון | אליהו מידניק |
| 5811 | מבחר מכתבים | אליהו מידניק |
| 6133 | ר' אייזיק גיחך | אליהו מידניק |
| 6525 | מְגִלַּת הַגְּדוּד | זאב ז'בוטינסקי |
| 61319 | שירים של יעקב שטיינברג מן הארכיון | יעקב שטיינברג |
| 61511 | הזכיה הגדולה: פרק ראשון מתוך 'טוביה החלבן' | שלום עליכם / יוסף חיים ברנר |

The 15 unopenable/unverified works: 466, 4823, 4913, 23747, 23748, 23749, 23750, 23751, 23752, 41704, 42097, 58780, 58781, 58782, 59338. Eleven of these would otherwise pass the ≤1955 death filter; exclude them until PBY confirms their status.

This is the crucial design consequence: **author-death filtering alone is not enough.** All 11 permission works are by authors who died ≤1947, so a life+70 filter would include them. A work can still be restricted for reasons the death year does not capture: a modern translator/editor or afterword, an archive/permission arrangement, a posthumous edition with separate editorial rights, or a PBY rights determination that is more conservative than statutory PD. The index generator must reconcile against the **current site `public_domain` status** (API `intellectual_property_types: ["public_domain"]`, or the public PD filter pages) and carry explicit exclusion lists.

### Shipped implementation note (2026-12-05)

Voxglass shipped **22,993 works**, not the 22,970 research estimate. The difference is the small anonymous-author translation set whose linked translator is verified; the generator's rule is explicit and reproducible. The index excludes the 11 permission-only works, all 15 unverified/unopenable works, 2,503 works with no Wikidata-linked contributor, and 933 works with a known-unsafe contributor. Contributor death years come from the checked-in Wikidata snapshot `scripts/data/pby-contributor-deaths.json`.

### Recommended v1 catalogue

Start with 26,455, then:

1. Exclude every work whose credited authors/translators are not all known-dead ≤1955: **3,463** works.
2. Exclude the **11** known permission-only works above: all 11 are in the otherwise-safe set.
3. Exclude the **11** otherwise-safe works in the 15-work unverified list.
4. Cross-check every remaining work against the current site PD filter; exclude anything the site no longer marks `public_domain`.

Result: **22,970 works** (26,455 − 3,463 − 11 − 11), including **~1,479 translations**. If the 15 unopenable works are later verified, add back 11 → 22,981. Many of the 2,503 no-URI works are ancient/medieval and almost certainly PD; a future manual allowlist or API authority audit can add them, but do not guess in v1. If the owner accepts provider-label PD for the modern/anonymous works, the provider-labelled set (26,429 after the 11 permission + 15 unverified exclusions) is a policy switch, but it is not a rights-vetted set.

### Dedupe: do not use title-only dedupe

A naive title+author dedupe collapses 592 rows. The top repeated title+author pairs are poems, not editions: `ולה איצ̇א` appears 11 times (Elazar ben Yaakov HaBavli), `הַפֶּרַח וּמִבְנֵהוּ` 9 times (Avraham Solodar), `ולה איצ͘א` 7 times (Shlomo ibn Gabirol). These are distinct poems with the same title. Treat each `ID` as a separate work, like Aozora. There may be genuine alternate editions, but a title heuristic is unsafe. The honest unique-work count is **≈22,970 importable work records**, not a bibliographic title count.

### Audio availability

**PBY has no native audio catalogue.**

- The site's "taped readings" initiative (`אנשי רוח ותרבות מקריאים מיצירות הפרויקט`) publishes YouTube videos, not downloadable audio; the videos have no clear reusable licence and are not a catalogue.
- The English About page lists an "Audiobooks library" under "Big plans for the future" — not shipped.
- The API's `external_links` type includes `audio`, but these are per-work links to YouTube/other sites, not a PBY audio stream.

**LibriVox Hebrew:** `collection:librivoxaudio AND language:heb` returns **24 items / 129.07 hours** (archive.org advancedsearch, 2026-12-05). Median 4 h 31 min; longest 16 h 10 min (`The Wishing-Ring`); shortest 34 min (`בגנים`). Formats include 64/128 kbps MP3; archive metadata uses the CC Public Domain Mark 1.0. These are already exposed through the existing LibriVox source and `All`; do not duplicate them inside PBY.

Do **not** build a "Project Ben-Yehuda Audiobooks" entry. A PBY text + LibriVox audio pairing would duplicate existing LibriVox items, mislabel provenance, and add no catalogue. Aozora is the symmetric text-only precedent; PBY should be the second explicit text-only exception.

---

## 3. Licensing

This is provider research and site-text interpretation, **not legal advice**. Worldwide distribution needs counsel, especially for post-1955 contributors, translations, posthumous first publication, and US status.

### What the dump says (exact)

`https://github.com/projectbenyehuda/public_domain_dump/blob/master/LICENSE`:

> Public domain
>
> The data files in this repository are in the public domain, so you are free to make any use of them, and do not need to ask for permission.
>
> If you would like to give credit, please credit "Project Ben-Yehuda volunteers", and include a link to the site. We'd also love to hear about the uses you've made of this dump, as it encourages us to keep producing the dump. E-mail us with a brief description (and links, if/as appropriate) of your re-use, at editor@benyehuda.org.

`README.md` repeats: "All these works are in the public domain, so you are free to make any use of them, and do not need to ask for permission." Credit is requested, **not a condition**.

Important metadata conflicts:

- GitHub's repository licence field is **"Other" / `NOASSERTION`**, because the LICENSE text is not a standard SPDX licence.
- The Hugging Face dataset card says **`license: mit`**. That is a **dataset-card error/package licence**, not a statement about the underlying texts. Do not describe the dump as MIT.
- The dump is a **blanket public-domain statement**, not a per-work licence or a CC0 dedication. It has **no per-work rights field**. For a work that is not actually PD, the statement is wrong; the HeOCR audit proves this happens (11 known permission-only works).
- The site's About page is the rights policy: works marked **"נחלת הכלל"** are public domain and may be used freely, including commercially; works marked **"מוגש ברשות פרסום"** are published only on PBY with the rights holder's explicit permission, and other uses require the rights holder's permission. `https://benyehuda.org/page/about`.

### Attribution requirements

The dump requests, but does not require:

> Credit: Project Ben-Yehuda volunteers — https://benyehuda.org

Voxglass should preserve, per work:

- Work title, subtitle if present, author(s), translator(s), editor/compiler if credited.
- Source edition (`source_edition`) where present; original language for translations.
- Source: **Project Ben-Yehuda (פרויקט בן־יהודה)**, work ID, canonical URL `https://benyehuda.org/read/{id}`.
- Dump release tag (`2026-03`) and licence URL.
- The volunteer credit line and a link to `https://benyehuda.org`.
- Any rights caveat: "Public domain in Israel; contributor death years ≤1955" for the vetted set; do not say "worldwide public domain" unless counsel clears it.

**Moral rights:** Israeli law recognizes attribution and integrity rights for the copyright term. Preserve author/translator/source credits, do not abridge or rewrite the text, and do not present a modified edition as the author's original. TTS playback and `.voxtext` conversion are format/access changes; do not add editorial content.

Do **not**:

- Copy the site's editorial "about this work" prose, genre descriptions, or the card's commentary into `Book.summary`; use factual metadata and a generated attribution block.
- Use the PBY logo, cover images, or the 752 works' embedded images; they are not in the dump and have no stated licence.
- Re-license the text as CC BY or MIT. PD text remains PD; the dump's statement is the source.
- Claim that all 26,455 dump works are clean worldwide PD. At least 11 are permission-only today, and 208 have contributors who died after 1955.

### Contributor / translator rights

PBY's own copyright-expiration task transitions an authority to `public_domain` at **death + 71 years** (i.e., 70 full years plus the current year), and only marks a manifestation PD when **all involved authorities** are PD. That is the right model, but it does not solve:

- **Translations:** the translator has a separate copyright. The dump labels translations PD based on PBY's editorial determination; some translations are by modern translators (e.g., Hananiah Reichman d. 1982, Baruch Karu d. 1972, Amihud d. 1987) and are still marked PD on the site. Apply a translator-death filter.
- **Posthumous/permission-only editions:** a work can be restricted because the manuscript/edition is controlled by an archive or rights holder, because a modern editor/translator added protected material, or because PBY's permission covers only the site. The 11 permission-only works are concrete examples; the dump does not record why.
- **Compilations/editions/afterwords:** an afterword, introduction, or editorial arrangement by a modern contributor can carry separate rights (e.g., Aharon Amir's afterword, d. 2008, is in the dump). Exclude works with modern non-author contributors or treat their text as not cleared.
- **Anonymous/pseudonymous works:** Israeli law gives 70 years from publication (s. 40), not life+70, unless identity becomes known. PBY may use this basis for some modern-looking works. The dump does not record the basis.

**Practical rule:** use the site's current `public_domain` status as the primary gate, then apply the all-contributors-known-dead-≤1955 filter for worldwide life+70 safety. Do not rely on a single author death year or on the dump's blanket label.

### Territory: Israel PD is not automatically worldwide PD

Israeli Copyright Act, 5768-2007:

- **s. 38:** copyright lasts the author's life + **70 years**.
- **s. 39:** joint works: longest-surviving author + 70.
- **s. 40:** anonymous/pseudonymous: 70 years from first publication (or creation), unless identity becomes known.
- **s. 43:** term ends 31 December of the expiry year.
- **s. 78(b):** the 2007 Act does not revive copyright in a work that was not protected under the prior law. The 2007 Act commenced on 25 May 2008; a work whose old life+50 term had already expired before commencement remains PD in Israel. For an author who died in 1956, the 50-year term expired at the end of 2006; for 1957, at the end of 2007. Authors who died in 1958 or later were still protected on commencement and receive life+70 (expiry 2028–2037). The common "1956–1967" shorthand from Japan's 2018 extension does **not** transfer to Israel; treat the dump's 1956–1967 bucket as mixed and exclude it pending individual review.
- WIPO text: `https://www.wipo.int/edocs/lexdocs/laws/en/il/il027en.pdf`; consolidated: `https://wipolex-res.wipo.int/edocs/lexdocs/laws/en/il/il033en.html`.

US:

- Works first published **1930 or earlier** are PD in the US as of 2026.
- Works first published **1931 or later** are generally protected for **95 years from publication**; foreign works may be restored by URAA. The US Copyright Office explains the publication-date dependence at `https://www.copyright.gov/help/faq/faq-duration.html` and Circular 15A (`https://www.copyright.gov/circs/circ15a.pdf`); Wikimedia Commons summarizes the Israel/US double test: "A work is usually protected in the US if ... published after 31 December 1930 and protected in the country of origin on the URAA date" (`https://commons.wikimedia.org/wiki/Commons:Copyright_rules_by_territory/Israel`).
- Voxglass ships worldwide without geofencing. A life+70 filter is not a US clearance for works first published 1931–1977. The 22,970-work v1 is **life+70-safe**, not automatically **US-safe**. Counsel must decide whether to accept the same US caveat as the Aozora report or reduce to the 10,691-work ≤1929-death core / add `first_publication_date` metadata.

**Do not claim "public domain worldwide" for the whole catalogue.** Say "Public domain in Israel; contributors' death years ≤1955" for the vetted set, and put the US/territory caveat in the rights evidence file.

### Permission-only exclusions

Never import:

- The **38,131** works marked `by_permission` on the site.
- The **121** orphan, **25** unknown, and **2,361** copyrighted works.
- The **11 known permission-only works** that are still in the dump (list above).
- Any work whose current site badge is not "נחלת הכלל".
- Any work with a contributor whose death year is unknown or >1955, unless counsel/PBY clears it.
- Any work whose only text is an external link, a modern translation, or a modern editorial afterword without a cleared contributor chain.

The dump is not a licence to redistribute the whole site. The About page is explicit that the full database cannot be downloaded/distributed because permission-only works are not PBY's to sublicense.

### Images and other media

- The 752 works with `<img>` point to site-relative ActiveStorage URLs; the images are **not in the dump**, are not covered by the dump LICENSE as separate files, and have no stated licence. Drop them.
- The 23 `visual_art` site records are not text works in the dump. Do not build an image catalogue.
- Use generated typographic covers (`CoverPlate`) for imported books, not source images or the PBY logo.
- The YouTube readings are not a reusable audio catalogue; do not download or embed them.

### Counsel checklist

1. Approve the **22,970-work** filter (all credited authors/translators dead ≤1955; 11 permission-only + 11 unverified excluded) or choose the provider-labelled set (26,429 after the 11 permission + 15 unverified exclusions).
2. Confirm the **US** treatment for works first published 1931+; decide between the 10,691 ≤1929-death core, an `orig_publication_date` audit, or a documented US caveat.
3. Confirm the **1956–1967** cohort is excluded until its life+70 date (or geofence, which Voxglass does not do).
4. Review **translations** separately: translator death, translator nationality, and any wartime/URAA extension.
5. Confirm that converting HTML to `.voxtext` and narrating locally is permitted for the PD set; counsel should confirm whether it is a format change or an adaptation in each market.
6. Confirm the **11 known permission-only** and **15 unopenable** exclusions, and whether any can be re-included with PBY's written confirmation.
7. Review **posthumous first publication** and **modern editorial matter** (afterwords, introductions, notes) for the remaining set.
8. Retain dated PBY pages, the dump release, the filter script, the Wikidata snapshot, the exclusion lists, and the counts in `docs/CONTENT_RIGHTS_EVIDENCE.md`.
9. Add a **takedown/contact** path (`editor@benyehuda.org`) and a source URL to every imported book.

---

## 4. Integration design

### Scope and files

Follow the in-progress Aozora pattern, not a new `SourceKind`. PBY is a local text book narrated by the system voice, i.e. the existing `.readWithAI` path.

Add:

- `Voxglass/Core/Catalog/ProjectBenYehudaCatalog.swift` — models, index loader, client, store, search, source gate, errors.
- `Voxglass/Core/ReadWithAI/ProjectBenYehudaTextImporter.swift` — HTML parser + `.voxtext` writer; returns `ReadWithAIImport`.
- `Voxglass/Core/Resources/CuratedLists/project-ben-yehuda-works.json` — bundled index.
- `scripts/build_project_ben_yehuda_index.py` — release-time generator (Python matches `build_aozora_bunko_index.py`/`build_litteratureaudio_index.py`).
- `Voxglass/Features/Discover/ProjectBenYehudaBookPreview.swift` — preview/import sheet (or append to `LiberLiberBookPreview.swift` like Aozora).
- `VoxglassTests/ProjectBenYehudaTests.swift` + `VoxglassTests/Fixtures/ProjectBenYehuda/`.
- `VoxglassTests/ProjectBenYehudaHTMLParserTests.swift` (or one combined suite).

Do **not** add a new `SourceKind`. Use:

```swift
SourceKind.readWithAI
Source.title = "Project Ben-Yehuda"
Source.url = workURL // https://benyehuda.org/read/{id}
stableIdentifier = "benyehuda-\(id)"
// importReadWithAI builds content key: read-with-ai:benyehuda-<id>
```

Update the `SourceKind.readWithAI` doc comment from "EPUB-derived text book" to "local text book" so PBY/Aozora are not misdescribed. The badge says `READ WITH AI`; the source detail line says "Project Ben-Yehuda".

### Model and source gate

```swift
public struct ProjectBenYehudaWork: Codable, Identifiable, Equatable, Sendable {
    public var id: Int                 // dump ID / /read/{id}
    public var title: String
    public var authors: [String]
    public var translators: [String]
    public var authorLatin: [String]   // Wikidata labels, search only
    public var translatorLatin: [String]
    public var originalLanguage: String?
    public var genre: ProjectBenYehudaGenre
    public var sourceEdition: String?
    public var sourceEditionYear: Int?
    public var htmlPath: String        // /p23/m10
    public var maxContributorDeathYear: Int?
    public var rights: ProjectBenYehudaRights

    public var workID: String { "benyehuda:\(id)" }
    public var languages: [String] { ["heb"] }
    public var hasAudio: Bool { false }
    public var sourceURL: URL { URL(string: "https://benyehuda.org/read/\(id)")! }
    public var authorLine: String { ... } // "Unknown author" fallback
    public var translatorLine: String { ... }
}

public enum ProjectBenYehudaRights: String, Codable, Sendable {
    case publicDomainIsrael = "pd-israel-life70-vetted"
    // Only after owner/counsel approval; still excludes the 11 known permission-only works.
    case providerPublicDomain = "provider-public-domain"
}
```

- `languages = ["heb"]` so `MergedSearchRanker`'s `GutenbergLanguagePreference` matches the picker.
- `ReadWithAILanguage.canonicalCode("heb") == "he"` already exists; set `ReadWithAIImport.language = "he"` so the speech engine selects a Hebrew voice.
- `ProjectBenYehudaSource.languageID = "heb"`; `isEnabled(for:)` returns true for empty selection or `heb`. Do not gate on interface locale `he` or on BCP-47 `he` alone. Optionally accept `he` as a legacy alias in the gate, but test that `["eng"]` is false.
- `LibriVoxLanguage(id: "heb", languageCode: "he", tokens: ["heb", "Hebrew"])` already exists, and `LibriVoxLanguageCounts["heb"] == 24`. No 16-language UI change is needed.

Client/store boundaries, following `AozoraBunkoClient`/`AozoraBunkoStore`:

```swift
public struct ProjectBenYehudaClient: @unchecked Sendable {
    public static let indexName = "project-ben-yehuda-works"
    public static func interactiveSession() -> URLSession // ephemeral, 25 s request, 90 s resource
    public static func loadIndex(bundle: Bundle? = nil) -> ProjectBenYehudaIndex?
    public func fetchHTML(for work: ProjectBenYehudaWork) async throws -> Data
}

@MainActor @Observable
public final class ProjectBenYehudaStore {
    public private(set) var works: [ProjectBenYehudaWork]
    public private(set) var isLoaded: Bool
    public private(set) var error: String?
    public private(set) var generatedAt: String?
    public private(set) var counts: ProjectBenYehudaIndex.Counts?
    public func loadIfNeeded() async
    public func search(_ query: String, limit: Int = 50) -> [ProjectBenYehudaWork]
}
```

- `interactiveSession`: ephemeral, request timeout 25 s, resource 90 s, `waitsForConnectivity = false`; UA `Voxglass/1.1 (iOS; Project Ben-Yehuda)`.
- `loadIndex`: decode the bundled resource via `Bundle.module` with the same fallback path as Aozora; validate `schema == 1`, accepted `rightsPolicy`, `count == works.count`, non-empty, all `sourceURL` hosts `benyehuda.org`, no duplicate IDs, no permission-only IDs.
- `fetchHTML`: `GET https://raw.githubusercontent.com/projectbenyehuda/public_domain_dump/{sourceRelease}/html{htmlPath}.html` (build the tag from the index header, not a hardcoded year) with `Accept: text/html`; on 404/410, optionally `GET https://benyehuda.org/read/{id}/read` and parse, else throw `invalidResponse`. Do not silently substitute a different work.
- `Store`: load/decode off the main actor, build a prepared search index once, expose `error`/`generatedAt`/`counts` for the source panel; never block app launch on the index.

### Bundled index vs live

Use a **bundled index; no live search**.

| Stream | Strategy |
|---|---|
| Search | Bundled `project-ben-yehuda-works.json` (22,970 records) for instant offline search. |
| Per-work text | Live `GET` of `https://raw.githubusercontent.com/projectbenyehuda/public_domain_dump/2026-03/html{path}.html` on import. Pin the release tag; do not use `master`. |
| Refresh | Release-time generator; commit a new snapshot with `sourceRelease`/`generatedAt`. |
| Offline | Imported `.voxtext` chapters are local; search works offline. Only first import needs network. |
| Failure | Per-work 404/timeout shows a retry alert; a PBY failure must not empty LibriVox/Gutenberg/other sources. |

Do not fetch the 285 MB HTML ZIP at runtime. Do not scrape the site's `/works` pages at runtime. Do not call the key-only API from the app.

**Host choice:** GitHub raw (`raw.githubusercontent.com`) is the simplest v1: static, pinned tag, ETag, no new infrastructure, and the dump is explicitly hosted there. Privacy must then name **GitHub, Inc.** as the text host in addition to PBY. Alternatives:

1. **Official EPUB** from `benyehuda.org` — only PBY is contacted, but requires CSRF/session, is slower, and lacks chapter metadata.
2. **Voxglass R2 mirror** of the 285 MB HTML tree — consistent with the Gutenberg mirror and avoids GitHub, but adds a refresh pipeline and a Cloudflare disclosure (which the current privacy page omits even for Gutenberg).
3. **jsDelivr CDN** — immutable cache, but a third-party CDN and another privacy disclosure.

Recommend GitHub raw for v1, with an R2 mirror as a follow-up if GitHub rate limits or privacy concerns dominate. If GitHub raw is used, disclose it.

### Index size

A compact record set for 22,970 works is **~8–9 MB raw JSON** with title/authors/translators/URIs/Latin labels/genre/source edition/path; **<1 MB gzip** (0.67 MB for a minimal record set; 0.8–0.9 MB with all fields). The Aozora index is 8.0 MB for 17,345 works, so a ~9 MB PBY resource is consistent. Options:

- Bundle raw JSON (~9 MB); simplest, matches Aozora.
- Bundle `.json.gz` and inflate at load; ~0.8 MB app size, small zlib helper.
- Ship the 22,970 vetted set, not the full 26,455; the difference is ~1 MB.

Recommend gzip if app-size review objects; otherwise raw JSON is acceptable.

### Index generator

`scripts/build_project_ben_yehuda_index.py`:

1. Download the release `2026-03` `pseudocatalogue.csv` (5.0 MB) with UA `Voxglass/1.1 (iOS; Project Ben-Yehuda index)`; verify HTTP 200 and row count. Optionally download `html.zip` to compute chapter counts/lengths, but it is 285 MB; skip for v1 or cache under `/home/arley/.cache/pby-research`/`/tmp/opencode`.
2. Parse as UTF-8 BOM CSV with a real CSV parser. `ID` is unique; group/validate; split authors/translators on `;` only; preserve the comma corporate name.
3. Normalize `genre` by stripping `Translation missing: he.`; map to the 9-value enum; unknown → `article` or `other` with a warning.
4. Enrich death years:
   - Read a checked-in `scripts/data/pby-contributor-deaths.json` snapshot generated from Wikidata SPARQL for the 904 QIDs, with `fetchedAt`, QID, label, death year. Do not query Wikidata at app runtime or in CI.
   - For works with no URI/death, `maxContributorDeathYear = nil`; treat as unsafe for v1.
   - This snapshot is metadata evidence, not a rights authority; note that death years can be wrong.
5. Apply the rights policy:
   - `--policy life70-vetted` (default): include only works where every credited author/translator has a known death year ≤1955.
   - Exclude the 11 permission-only IDs and the 15 unopenable IDs (constants with comments).
   - `--policy provider-public-domain`: include every dump work after excluding the 11 known permission-only IDs and 15 unopenable/unverified IDs (→26,429); only after owner/counsel approval. It still carries the 208 contributors who died after 1955 and the 3,255 unverified-contributor works.
6. Cross-check against the current site PD set:
   - Preferred: API key + `POST /api/v1/search` with `intellectual_property_types: ["public_domain"]`, paginated by `search_after`, ≤50/min.
   - Fallback: public `/works?ckb_intellectual_property[]=public_domain` pages at ≤1 req/s with backoff; 268 pages; cache. Page with the site's `search_after_value`/`search_after_id` cursor (`?page=N` alone repeated page 2 in testing), and expect HTTP 429 `Retry later` under rapid pagination.
   - Build a set of current PD IDs; exclude any candidate not in it. Record the audit date.
7. Validate:
   - `count == len(works)`, unique IDs, no empty titles, all `htmlPath` match `^/p\d+/m\d+$`.
   - All canonical URLs `https://benyehuda.org/read/{id}`.
   - No included work has a known `maxContributorDeathYear > 1955` (for life70 policy).
   - No included ID in the permission-only/unverified lists.
   - No duplicates; no `Translation missing:` left.
   - Counts match the expected snapshot; fail loudly on drift.
8. Write:

```json
{
  "schema": 1,
  "generatedAt": "2026-12-05",
  "source": "https://github.com/projectbenyehuda/public_domain_dump/releases/tag/2026-03",
  "sourceRelease": "2026-03",
  "sourceModified": "2026-03-07",
  "provider": "Project Ben-Yehuda (פרויקט בן־יהודה)",
  "rightsPolicy": "pd-israel-life70-vetted",
  "rightsSource": "https://github.com/projectbenyehuda/public_domain_dump/blob/master/LICENSE",
  "count": 22970,
  "counts": {
    "dumpWorks": 26455,
    "sitePublicDomain": 26766,
    "unsafeContributors": 3463,
    "permissionOnlyExcluded": 11,
    "unverifiedExcluded": 11,
    "eligible": 22970,
    "translations": 1479,
    "pre1930DeathCore": 10691
  },
  "works": [ ... ]
}
```

9. `--check` mode validates the committed snapshot without live network; release tool only, never CI against the live site.

### HTML parsing

Write a small, deterministic parser in Core (not `NSAttributedString`/WebKit, which is main-thread and may load resources; not a regex-only strip, which leaks footnotes/credit text).

Requirements:

- **Decode** UTF-8, strip BOM; fallback Windows-1255 only if UTF-8 fails (the dump is UTF-8). Validate for replacement characters.
- **Extract the inner body**: `start = html.rindex("<body")`, `end = html.index("</body>", start)`. Every dump file has exactly two bodies; this drops the outer wrapper and the "את הטקסט[ים] לעיל הפיקו מתנדבי..." credit footer. Fixture-test a file with a nested `<!DOCTYPE html>`.
- **Drop** `head`, `script`, `style`, `div.footnotes` (balanced), `figure`, `table`, `img` (self-closing). Count each omission for warnings.
- **Keep** `p`, `h1`–`h6`, `blockquote`, `li`, `pre`, `br`, `hr`, `strong`, `em`, `s`, `sub`, and link text. Drop tags, not text.
- **Footnotes:** skip `<sup>…</sup>` markers entirely; skip the `div.footnotes` block. If a `sup` is part of a mathematical expression, the loss is acceptable for v1; record `footnotesOmitted`.
- **Images:** `<img>`/`<figure>`/`<figcaption>` → drop; do not read `alt` ("תמונה 1", "1 ילדים דופקים"). Record `imagesOmitted`. Use generated covers.
- **Tables:** drop `<table>` or flatten rows into space-separated text; recommend drop with `tablesOmitted` because TTS reads tables poorly. 213 works.
- **Blockquotes/poetry:** keep the text; `<br>` → `\n`; preserve stanza breaks; collapse 3+ newlines to 2; trim spaces per line; do not collapse a poem into one paragraph.
- **Lists:** each `<li>` becomes its own paragraph (optionally prefixed with `• `; not required for TTS).
- **Headings:** clean inline markup, decode entities, trim. Drop empty headings. Drop an `h1`/`h2` that just repeats the work title/author.
- **Chapter split:** choose the **most frequent heading level with count ≥2** among `h2`–`h6` (ties → shallower). For each section, prefix parent headings above the split level, e.g. `כרך א / חלק א / א`. This yields 338 chapters for War and Peace (h4), one per h2 section when h2 is the only repeated level, and one chapter for the 20,612 headingless works. Ensure chapter titles are unique; append `（2）`/`(2)` on collision. `LibraryRepository.readWithAIChapters` reuses by title, so duplicates break reuse.
- **Huge sections:** 253 headingless works exceed 50,000 characters; the largest is 2,140,982 characters (a letters collection). If a section exceeds ~50,000 graphemes, split at paragraph boundaries into `Part 1`, `Part 2`, …; never split mid-sentence or mid-stanza. Cap at ~300 chapters per book for UI sanity; if a poetry collection has 1,140 headings, group adjacent short poems into parts or keep the section list but test performance.
- **Whitespace:** collapse spaces/tabs inside paragraphs; preserve intentional line breaks; remove page-number-only paragraphs only when they are a standalone 1–4 digit paragraph at a section boundary (risky; prefer leaving them, or drop only after QA).
- **RTL:** the text is logical-order UTF-8; do not reverse it. `.voxtext` is plain text. Set display `layoutDirection = .rightToLeft` and natural alignment when the book language is Hebrew, even if the UI is English. SwiftUI `Text` handles bidi; test mixed Hebrew/Latin paragraphs. Do not insert RLM/LRM globally.
- **Niqqud/cantillation:** 24,265 works (**91.7%**) contain niqqud/cantillation; 32,690,435 combining marks. Default recommendation: **keep the pointed text in `.voxtext`** so the system voice can use the pronunciation metadata; `String.count` counts grapheme clusters, so pointed text does not inflate the duration estimate much. If device QA shows the Hebrew voice reads marks badly, switch to `txt_stripped` or strip only cantillation (U+0591–U+05AF) while keeping niqqud (U+05B0–U+05BD, U+05BF, U+05C1–U+05C2, U+05C4–U+05C5, U+05C7). Do not strip maqaf (U+05BE), paseq (U+05C0), sof pasuq (U+05C3), or nun hafukha (U+05C6).
- **Hebrew punctuation:** preserve geresh/gershayim (`׳`/`״`), maqaf (`־`), sof pasuq (`׃`), and abbreviation marks for display. For search, fold them. For TTS, leave them; QA whether maqaf causes an unwanted pause, and if so normalize only in the speech engine, not the stored text.
- **Entities:** decode numeric decimal/hex and named entities (`&nbsp;`, `&amp;`, `&quot;`, `&#8216;`, `&#8221;`, `&#8230;`, …). Do not use a regex that leaves `&#...;` in the narration.
- **Warnings:** empty section, no prose, images omitted, tables omitted, footnotes omitted, malformed HTML, chunked huge section. Surface a concise warning in the preview; do not fail the whole book for one bad section.

**Do not generate EPUB.** Direct HTML → sections → `.voxtext` matches the playback unit, avoids a ZIP/OPF round-trip, and preserves chapter splitting. An EPUB export can be added later for sharing, not for import.

### Import and attribution

`ProjectBenYehudaTextImporter.prepare` should:

1. Fetch the pinned HTML URL from the index (`htmlPath`). On 404/410, optionally fetch `https://benyehuda.org/read/{id}/read` and parse the body, or show a retry; do not silently use a different work.
2. Parse into sections; guard `!sections.isEmpty` else throw `ProjectBenYehudaError.noReadableText`.
3. Write one UTF-8 `.voxtext` per chapter under `Application Support/ReadWithAI/<UUID>/chapter-00000.voxtext`, using the same durable-file pattern as `ReadWithAIImporter`/`AozoraTextImporter`.
4. Build `ReadWithAIImport`:

```swift
ReadWithAIImport(
    title: work.title,
    authors: work.authors.isEmpty ? [String(localized: "Unknown author", bundle: .module)] : work.authors,
    summary: attributionBlock(work, parsed),
    sourceTitle: "Project Ben-Yehuda",
    sourceURL: work.sourceURL,
    stableIdentifier: "benyehuda-\(work.id)",
    language: "he",
    isPending: true,
    chapters: chapters
)
```

5. Import via `libraryStore.importReadWithAI`. The content key becomes `read-with-ai:benyehuda-<id>`, reimport-stable and ASCII-safe. Do not use `ContentKey.normalize` on Hebrew titles.
6. If an existing book is found, return it. Reimport replaces chapters only when the chapter-title list changes (`readWithAIChaptersChanged`); if PBY updates text without changing headings, the old text remains. Document this; add a source revision/hash later. Do not create a second book.
7. `Book`: authors from `authors` (fallback localized "Unknown author"); translators in `summary`, not `Book.authors`; narrators `[]`; `coverURL = nil`; `isPending = true`; summary attribution.
8. Attribution block example:

```text
Project Ben-Yehuda (פרויקט בן־יהודה) — work 10
Author: אחד העם
Source edition: ...
Public domain in Israel; all credited contributors died by 1955 (life+70-safe).
Source: https://benyehuda.org/read/10
Dump: public_domain_dump 2026-03
Credit: Project Ben-Yehuda volunteers — https://benyehuda.org
```

Use localized labels but keep the provider name, work ID, dump tag, and source URL verbatim. For translations add `Translator: …` and do not put the translator in `Book.authors`. For the 11 known permission-only/unverified works, do not import at all; filter them from the index.

**Why `.readWithAI`:** playback, Watch transfer, voice picker, per-book language, backup, and `BookPageView` already treat `.readWithAI` as local `.voxtext` + system voice. A new `SourceKind` would require touching every one of those paths; not justified. `Source.title = "Project Ben-Yehuda"` carries provenance; the badge `READ WITH AI` is accurate.

### Read with AI language and per-book persistence

- `ReadWithAILanguage.canonicalCode("heb") == "he"` already exists. Add explicit tests for `heb`, `he`, `he-IL`, `Hebrew`.
- Set `ReadWithAIImport.language = "he"` (not `heb`) so the speech engine selects a Hebrew voice.
- `LibraryRepository.importReadWithAI` calls `ReadWithAIVoicePreferences.setLanguage(language, for: bookID)`, so the per-book language persists in `voxglass.readWithAI.language.byBook.v1`. Test across reimport and relaunch.
- If no Hebrew voice is installed, the existing missing-language voice UI should explain how to add one; do not silently fall back to the interface-language voice.
- The voice picker remains per book; changing the voice does not change the stored language.

### Duration handling

`ReadWithAIDurationEstimate` currently uses **14 characters/second** at 1×; the in-progress Aozora change adds a `language:` parameter and **7.0 cps** for Japanese. Hebrew is slower than English but not as slow as Japanese:

- Average Hebrew word length in the dump is **5.57 characters** (sample of 3,000 works, pointed text stripped); at 130–150 wpm that is **12.1–13.9 cps**.
- Recommend **12.0 cps** for Hebrew as the initial calibrated value; verify with a 1–2 minute sample on the actual Apple Hebrew voice and adjust.
- Add `hebrewCharactersPerSecondAtNormalRate = 12.0` and make `charactersPerSecond(rate:language:)` switch on `he`/`iw` (and `heb` if passed). Use the same function in:
  - `ProjectBenYehudaTextImporter` when writing chapter durations;
  - `ReadWithAISpeechAudioEngine.load` for `estimatedDuration`;
  - `ReadWithAISpeechAudioEngine.characterOffset`/`time(forCharacterOffset:)` for progress;
  - `LibraryRepository.readWithAIChapters` fallback (pass `request.language`; the duration backfill should read the stored per-book language or fall back to 14.0).
- If the owner does not want a cross-cutting change, ship with 14.0 and document that Hebrew remaining time is approximate; progress stays character-based and internally consistent. Do not probe a remote audio duration; there is no audio.

### Find menu, All, and UI

Follow the Aozora pattern exactly:

- `FindSourceFilter`: add `case projectBenYehudaBooks`; `SearchDestination`: add `.projectBenYehudaBooks`.
- Menu entry in `DiscoverView.discoverCatalogMenu`:

```swift
if projectBenYehudaEnabled {
    Text("Project Ben-Yehuda Books").tag(FindSourceFilter.projectBenYehudaBooks)
}
```

Keep the provider name untranslated; localize "Books" (Hebrew: `ספרי פרויקט בן־יהודה` or `ספרים`). **Do not add Project Ben-Yehuda Audiobooks.**
- `projectBenYehudaEnabled = ProjectBenYehudaSource.isEnabled(for: selectedLanguages)`.
- `All` starts a PBY task with LibriVox/Gutenberg/Wolne/Liber/Litteratureaudio/Aozora; `refreshCombinedResults` passes `projectBenYehuda: results`; `MergedSearchRanker` adds the parameter and loop.
- `MergedSearchCandidate`: add `.projectBenYehuda(ProjectBenYehudaWork)`; `id = work.workID`; `isHumanNarrated = false`; `downloads = 0`; `languages = ["heb"]`; UI metadata `PROJECT BEN-YEHUDA · READ WITH AI`.
- Exclusive `.projectBenYehudaBooks`: search the local index; `refreshProjectBenYehudaOnlyResults` ranks only PBY so its row is primary.
- Add PBY to `isSearchingCurrentSource`, `hasActiveCatalogResultsSurface`, `cancelSearchRequests`, `searchProgressLabel`, empty/error panels, the task await/cancel group, and the language-change handler. A failed PBY fetch must not empty LibriVox/Gutenberg/other sources.
- `AppServices` inject `ProjectBenYehudaStore`; `VoxglassApp` exposes it in the environment.
- Preview sheet: title, author(s), translator(s), genre, source edition, rights line (“Public domain in Israel; life+70-safe contributors” for v1), “Preview with Read with AI”; show preparation progress (“Downloading text…”, “Preparing chapters…”) and error/retry. No audio action.
- Library badge: `.readWithAI` → `READ WITH AI`; source detail line shows “Project Ben-Yehuda”. `Book.summary` shows the attribution block in About.
- Search result row: metadata “PROJECT BEN-YEHUDA · READ WITH AI”; do not show `hasAudio`.
- `MergedSearchRanker.titleCore`/`authorKey` are Latin-centric. Hebrew titles fold but author keys won’t match LibriVox/Gutenberg transliterations (`אחד העם` vs `Ahad Ha'am`), so expect separate rows for the same work. Accept that in v1; use Wikidata Latin labels for search, not grouping.

### Search

Add a pure `ProjectBenYehudaSearch.rank` (testable without network), following `AozoraBunkoSearch`/`WolneLekturySearch`:

- Fold niqqud/cantillation and Hebrew punctuation; remove geresh/gershayim, maqaf, sof pasuq; collapse whitespace.
- Normalize Hebrew final forms for search (`ך→כ`, `ם→מ`, `ן→נ`, `ף→פ`, `ץ→צ`); keep display forms unchanged.
- Case/diacritic-fold Latin labels for author/translator search.
- Search `title`, `authors`, `translators`, `authorLatin`, `translatorLatin`, `sourceEdition`, `genre`, `originalLanguage`; tokens must all match.
- Rank exact title > prefix > contains > author > translator > genre > source edition, then title order.
- Do not transliterate Hebrew to Latin at runtime; use the Wikidata labels captured in the index.
- Search is local/offline; no live PBY request.

### Tests

Add `VoxglassTests/ProjectBenYehudaTests.swift` (fixture-based, no live network) and `ProjectBenYehudaHTMLParserTests.swift`:

1. `sourceOnlyEnablesForHebrewOrAllLanguages`: `["heb"]` and `[]` true; `["eng"]`, `["ita"]`, `["fre"]` false; optional `["he"]` alias behavior documented.
2. `catalogueWorkCarriesHebrewMetadata`: `languages == ["heb"]`, `hasAudio == false`, `id == "benyehuda:10"`, content key `read-with-ai:benyehuda-10`.
3. `bundledIndexContainsExpectedVettedWorks`: policy `pd-israel-life70-vetted`; `count` matches; all `maxContributorDeathYear <= 1955`; no permission-only IDs; no unverified IDs; all URLs `https://benyehuda.org/read/…`; no duplicate IDs.
4. `searchFoldsNiqqudFinalLettersAndLatinLabels`: `שלום` finds `שָׁלוֹם`; `בית` finds `בַּיִת`; `מנדלה` and `Mendele` find the same author; `בן יהודה` finds `בֶּן־יְהוּדָה`.
5. `parserExtractsInnerBodyAndDropsOuterCredit`: no "את הטקסט... מתנדבי" in output; title/author not duplicated.
6. `parserSplitsWarAndPeaceAtH4WithParentPrefixes`: fixture excerpt with h2/h3/h4; 3+ unique titles; parent prefixes.
7. `parserKeepsPoetryLineBreaksAndBlockquotes`: `<br>` → lines; stanzas preserved.
8. `parserDropsFootnotesImagesAndTablesWithWarnings`: `<sup>` removed; `div.footnotes` removed; `img`/`table` removed; warning counts.
9. `parserHandlesNoHeadingsAsOneChapter`: essay/poem fixture.
10. `parserChunksHugeHeadinglessWork`: 100k text → `Part 1…`; no mid-sentence split.
11. `parserKeepsNiqqudAndRTLText`: pointed fixture; logical order preserved; optional strip mode.
12. `importerWritesVoxtextChaptersAndPersistsHebrew`: `.voxtext` files; `ReadWithAIVoicePreferences.language == "he"`; `Book.summary` contains "Project Ben-Yehuda", ID, URL; `coverURL == nil`; `isPending == true`.
13. `reimportReturnsSameBookWithoutDuplicate`: same stable ID; chapter list stable.
14. `projectBenYehudaIndexFailureDoesNotAffectOtherSources`: PBY empty/error; All still returns LibriVox/Gutenberg; reverse.
15. `rankerIncludesPBYInAllAndFiltersByHebrew`: `heb` includes; `eng` excludes; `isHumanNarrated == false`; exclusive PBY primary.
16. `FindTabContractTests`: menu contains `Project Ben-Yehuda Books`; does not contain `Project Ben-Yehuda Audiobooks`; All remains first; existing sources remain.
17. `privacyPolicyNamesProjectBenYehuda` (and GitHub if used): grep `docs/privacy.html`, every generated locale privacy page, `SettingsView`, and `Localizable.xcstrings`.
18. `ReadWithAILanguageTests`: `heb`/`he`/`he-IL`/`Hebrew` → `he`.
19. `ReadWithAIDurationEstimateTests`: Hebrew sample uses 12.0 cps; Japanese unchanged; other languages unchanged.
20. `indexGeneratorRejectsPermissionOnlyAndUnsafe`: golden counts; the 11/15 lists are rejected; no `maxContributorDeathYear > 1955` in the vetted policy.

Run `swift test` on macOS (Core tests are not in the Linux portable target). Use `URLProtocol` stubs like `WolneLekturyTests`/`AozoraBunkoTests`; never hit the live site in tests. Add fixtures under `VoxglassTests/Fixtures/ProjectBenYehuda/` and include them in `project.yml`/SwiftPM resources if needed.

### Privacy-policy update (same PR, release blocker)

PBY receives ordinary network information (IP, request details) when Hebrew is enabled and the user opens/imports a work. Search runs on the bundled index, so a search alone does not contact PBY. If GitHub raw is used, GitHub also receives the request; disclose it.

Proposed English `docs/privacy.html`:

> Direct libraries: When Polish is enabled, Voxglass contacts Wolne Lektury; when Italian is enabled, Liber Liber; when French is enabled, Litteratureaudio; when Japanese is enabled, Aozora Bunko; when Hebrew is enabled, Project Ben-Yehuda (benyehuda.org) for public-domain Hebrew texts. Project Ben-Yehuda catalogue search runs on-device. When you open or import a work, Voxglass downloads its text from the Project Ben-Yehuda public-domain dump hosted on GitHub (github.com/projectbenyehuda/public_domain_dump); GitHub receives the same ordinary network information. These providers receive the ordinary network information necessary to answer your request, such as your IP address and request details, under their own privacy policies.

Also fix the preceding sentence that says Voxglass contacts only LibriVox/Gutenberg/Internet Archive; it is already inaccurate with the direct libraries.

Proposed in-app `SettingsView` sentence:

> Direct libraries: Voxglass contacts Wolne Lektury when Polish is enabled, Liber Liber when Italian is enabled, Litteratureaudio when French is enabled, Aozora Bunko when Japanese is enabled, and Project Ben-Yehuda when Hebrew is enabled. Project Ben-Yehuda search runs on-device; its text is downloaded from the Project Ben-Yehuda dump hosted on GitHub only when you preview or import a work. Those providers receive the ordinary network information needed to answer your request.

If using R2 instead of GitHub, replace “GitHub” with “Cloudflare R2” and disclose Cloudflare; if using official EPUB, say only `benyehuda.org`.

Files to update in the same change:

- `docs/privacy.html` and every generated `docs/<locale>/privacy.html` (en, de, en-gb, es, fi, fr, it, nl, pl, pt-br, zh-hans, zh-hant). There is **no Hebrew website privacy page**; do not invent one just for this source, but the in-app Hebrew privacy copy must be updated.
- `marketing/site-i18n/*.json` and `scripts/build_localized_site.py`. **Do not run the script blindly:** `AVAILABLE` currently contains only `en` and `de`, and `main()` deletes locale directories not in `AVAILABLE`. Update the source strings/translations and verify the generated `docs/<locale>/privacy.html` actually contains the new sentence, not just the JSON.
- `Voxglass/Features/Settings/SettingsView.swift` privacy copy.
- `Voxglass/Resources/Localizable.xcstrings` for all 16 app locales; run `scripts/sync_localization_catalogs.sh` after adding the SwiftUI literals. Per `CLAUDE.md`, new catalog entries must be populated as `translated`.
- Bump the privacy “Last updated” date.
- `docs/CONTENT_RIGHTS_EVIDENCE.md`: add PBY's dated About/License quotes, the dump release, 26,455/26,766 counts, the 22,970 filter, the 11 permission-only/15 unverified exclusion lists, the 1956–1967 and US caveats, and the Wikidata snapshot date.
- `CLAUDE.md` App Review external-services notes: add Project Ben-Yehuda (text; Israel PD/life+70-vetted; GitHub host if used).
- `README.md` direct-libraries/roadmap: replace the stale 10,078 Hebrew planning number with the shipped vetted count and the text-only exception.
- Inspect `PrivacyInfo.xcprivacy`; no new required-reason API is expected.

**Current-tree warning:** the Aozora work is concurrently adding privacy strings and tests; rebase on the landed Aozora pattern and do not duplicate or overwrite its entries. `SettingsView` already names Litteratureaudio but the `Localizable.xcstrings` direct-libraries key may still list only Wolne/Liber; verify all 16 locales after sync.

### Website / screenshot localization

- Hebrew is already one of the 16 app languages; no `knownRegions`/project.yml change is needed.
- New menu/preview/error/privacy strings need all 16 app locales; provider name “Project Ben-Yehuda” stays untranslated (the Hebrew name `פרויקט בן־יהודה` can appear in the preview/attribution).
- Website: 12 privacy pages exist; no Hebrew page. Adding a Hebrew site locale is optional and out of scope; at minimum the English and existing localized privacy pages name PBY (and GitHub if used). The marketing site's `site-i18n` has 10 JSON locales (no `he`, `de`, `en-gb`); use the existing generator path carefully.
- App Store screenshots: the screenshot script supports Hebrew (`he` → `he_IL`). Adding a catalogue-menu entry does not require new screenshots unless the Find screenshot shows the expanded menu. If regenerating, use `--language he` and keep the provider name untranslated; do not machine-translate it.
- The website feature list/roadmap and App Store listing should say “Project Ben-Yehuda Books” only, not “Audiobooks”.

### Rollout sequence

1. **Rights decision (blocking):** owner/counsel choose the 22,970 life+70-vetted filter, the provider-labelled set (26,429 after the 11 permission + 15 unverified exclusions), or the 10,691 ≤1929 core. Approve the text-only exception. No code PR before this.
2. **Index generator + snapshot:** implement the filter, permission-only/unverified exclusions, Wikidata death snapshot, and site PD reconciliation; generate JSON; validate counts/URLs; commit a fixture. No UI yet.
3. **Parser/importer + tests:** HTML tokenizer, inner-body extraction, headings, footnotes/images/tables, niqqud/RTL, `.voxtext` writer, language/duration persistence.
4. **Core model/store/search + tests:** index decode, `heb` gate, local search, ranker.
5. **Find/All/UI:** `FindSourceFilter`, menu, preview, All task, error/retry, source badge, language-change handling.
6. **Privacy + localization + docs:** same PR; verify generated localized pages, String Catalog, and the in-app sentence.
7. **Physical-device QA:** search Hebrew with/without niqqud and final forms; import a short poem, a prose work, and `מלחמה ושלום`; voice selection, RTL in English and Hebrew UI, resume/relaunch, background, offline after import, index-unavailable and work-404 states. Per `CLAUDE.md`, use the physical iPhone, not a simulator.
8. **TestFlight/release:** label the build accurately; only the owner closes QA.

One PR per the repo's “one task, one PR” rule; privacy, index, parser, tests, and docs are one change. Do not land a menu entry or network request before the privacy disclosure.

---

## 5. Risks, open questions, and recommendation

| Risk / question | Impact | Mitigation / decision |
|---|---|---|
| Dump's blanket PD label is not per-work accurate | At least 11 permission-only works are in the dump; more may exist | Reconcile against current site `public_domain`; exclusion lists; API/filter audit; takedown path. |
| Author-death filter misses posthumous/permission works | 11 permission works have authors dead ≤1947 and would pass a life+70 filter | Site-status gate is primary; death filter is secondary. |
| Translator rights | 1,814 translations; modern translators still marked PD | Require all translators known dead ≤1955; exclude modern translators; counsel review. |
| Territory: Israel PD ≠ life+70/US PD | 1956–1967 cohort; works first published 1931+ may be US-protected | Use 22,970 life+70 set; document US caveat; 10,691 ≤1929 core fallback; counsel. |
| 2,503 no-URI + 752 missing-death works | Could be ancient/anonymous (safe) or modern (unsafe) | Exclude from v1; add manual allowlist/API audit later. |
| Dump staleness | 26,455 vs site 26,766 PD; new works missing | Pin release; regenerate; show `generatedAt`/release; don't scrape runtime. |
| Site/API rate limits | 429 after rapid pagination; 50/min API | Cache; 1 req/s or slower; API key only in release tool; backoff. |
| GitHub raw dependency / privacy | New host; rate limits/availability; must disclose GitHub | Pin tag; ETag/cache; R2 fallback; name GitHub in privacy. |
| Index size | ~8–9 MB raw | Acceptable (Aozora 8 MB); gzip to <1 MB if app-size review objects. |
| HTML parser edge cases | Nested body, footnotes, images, tables, 78% no headings, 253 huge sections, 1,140-chapter work | Tokenizer + fixtures; inner-body extraction; chunking; unique titles; QA War and Peace. |
| Niqqud/cantillation/TTS | 91.7% works pointed; voice may misread or ignore marks | Keep pointed text initially; device QA; fallback to `txt_stripped`; strip cantillation only if needed. |
| RTL in English UI | Text may left-align or bidi-mix | Set `layoutDirection`/alignment from book language; test Hebrew/English UI and mixed paragraphs. |
| Product expectation | 50% poetry, 27% essays; 4,675 works <1 KB | Preview shows genre/size; README says works; consider “Books” label copy. |
| Dedupe | 592 same title+author rows; same-title poems | Keep IDs; no title-only dedupe; label editions. |
| Author matching in All | Hebrew names vs LibriVox/Gutenberg transliterations | Accept separate rows v1; Wikidata Latin labels for search, not grouping. |
| Reimport/update | Text changes without heading changes are not refreshed | Document; add source revision/hash later. |
| Privacy/localization | Missing provider disclosure is a release blocker; no Hebrew website page | Same-PR 12 site pages + 16 app locales; in-app Hebrew; grep test. |
| App Store public-domain claim | Broad “all PD” claim is false for 11/208/3,463 | Claim only the vetted subset; counsel; App Review notes. |
| Audio | PBY has no native audio; fake stream would duplicate LibriVox | Text-only exception; no Audiobooks menu; LibriVox 24/129 h stays separate. |
| HF mirror | 10,078 rows, MIT tag, stale 2024 | Do not use as rights/source; cite only as a mirror. |
| Concurrent Aozora work | Shared `.readWithAI`/privacy/menu code | Rebase on landed Aozora pattern; do not overwrite. |

### Open questions for the owner

1. Which policy: **22,970** life+70-vetted, **26,429** provider-label (after the 11 permission + 15 unverified exclusions; still includes 208 >1955 anomalies), or **10,691** ≤1929-death core?
2. Do you accept a **text-only** PBY direct library and the contract amendment, mirroring Litteratureaudio's audio-only exception?
3. GitHub raw (disclose GitHub), official EPUB (PBY only, CSRF/session), or an R2 mirror (Cloudflare)?
4. Bundle the full 22,970 index (~9 MB raw / <1 MB gzip) or a smaller curated popular subset first?
5. Is Hebrew **12.0 cps** acceptable as the initial duration estimate, or should it ship at 14.0 with a documented approximation?
6. Keep niqqud/cantillation in `.voxtext` for pronunciation, or use `txt_stripped` for narration? Device QA needed.
7. Should the menu say “Project Ben-Yehuda Books” or “Project Ben-Yehuda Works” given the poetry/essay mix?
8. Add a structured `Book.rights`/attribution field, or keep using `summary`?
9. Should the 2,503 no-URI + 752 missing-death works get a manual/API audit after v1?
10. Request a PBY API key for the release-time metadata/publication-date audit? Confirm the key's terms and keep it out of the app.
11. Annual/refresh cadence: regenerate on each dump release, or add an in-app catalogue refresh?
12. Add a Hebrew website privacy page, or keep the website English/German and put Hebrew disclosure only in-app?

### Recommendation

**Ship Project Ben-Yehuda Books as a text-only direct library.** Use a bundled, rights-vetted index of **22,970 works** from the `2026-03` public-domain dump: every work whose credited authors and translators have known death years ≤1955, minus the 11 works PBY now serves only by permission and minus the 11 otherwise-safe works in the 15-work unverified list. Fetch per-work HTML from the pinned dump, parse it to `.voxtext`, gate on `heb`, speak as `he`, include in All, and ship the same-PR privacy update. Do not build an audiobook stream.

This is a conservative but still huge v1: ~22,970 works, roughly 3,800× the 6 Hebrew Gutenberg EPUBs, with a clear path to ~26,429 after the 11 permission + 15 unverified exclusions if PBY confirms the modern/anonymous works and counsel accepts the provider-label policy. The honest headline is **“~23,000 public-domain Hebrew works”**, not “67,000” and not the stale “10,078.” If counsel requires US safety, ship the **10,691-work** ≤1929-death core first and expand after a publication-date audit; if the owner wants the Aozora-style provider-label policy, the provider-labelled set is a one-constant switch but must carry the 11 known permission-only exclusions and a written PBY confirmation.

Do not use the Hugging Face 10,078-row dataset as the source or rights authority. Do not describe the whole dump as clean worldwide public domain. Do not invent a PBY audio stream: LibriVox Hebrew is 24 items / 129.1 hours, already in the app, and PBY has no native audio catalogue.

---

## Appendix: reproduction / verification notes

- Site header 2026-12-05: 4,226 titles, **67,550 works**, 4,230 creators, 22,248 dictionary entries (`https://benyehuda.org/`; `https://benyehuda.org/page/about`).
- Rights filters: public_domain **26,766**; by_permission **38,131**; orphan **121**; unknown **25**; copyrighted **2,361**; the four checkbox buckets plus copyrighted sum to 67,404 (146 unaccounted). URLs: `https://benyehuda.org/works?ckb_intellectual_property%5B%5D=public_domain` (and `by_permission`, `orphan`, `unknown`).
- Dump release `2026-03`: 10th release, 2026-03-07; `html.zip` 284,496,867 B; `txt.zip` 261,935,354 B; `txt_stripped.zip` 245,998,801 B; `pseudocatalogue.csv` 5,275,392 B; 26,455 works. `https://github.com/projectbenyehuda/public_domain_dump/releases/tag/2026-03`.
- Dump LICENSE/README: public domain; credit "Project Ben-Yehuda volunteers" + link; email editor@benyehuda.org. `https://github.com/projectbenyehuda/public_domain_dump/blob/master/LICENSE`.
- Dump stats: 26,455 HTML/TXT/TXT-stripped files; 1,814 translations; 21,205 source editions; 1,203 author strings; 856 author URIs, 146 translator URIs, 904 unique people; 2,600 missing author URI; 168 missing translator URI; 471,965,242 pointed chars; 11,048,048 lines; 838,836,392 text bytes; median 4,225 B; 4,675 <1 KB; 92 >1 MB; largest 4,049,059 B.
- Genres: poetry 13,140; article 7,213; prose 3,523; reference 1,192; memoir 502; letters 462; fables 254; drama 167; lexicon 2.
- Death-year cohorts: 22,992 all-known ≤1955 (21,512 non-translation + 1,480 translation); 2,503 no URI; 752 missing death; 83 1956–1967; 125 >1967; 10,703 ≤1929 (10,691 after exclusions). Wikidata snapshot: 904 QIDs, 866 with death dates, 38 without; fetched 2026-12-05.
- Known permission-only in dump (HeOCR): 3826, 4145, 4469, 4793, 5169, 5489, 5811, 6133, 6525, 61319, 61511. Confirmed `/read/3826`, `/read/4145`, `/read/5811` show "מוגש ברשות פרסום". `https://huggingface.co/datasets/HeOCR/htext-pby`; `https://github.com/HeOCR/htext/blob/main/data/pby/v3.2/CORPUS_CARD.md`.
- Unverified/unopenable (HeOCR): 466, 4823, 4913, 23747, 23748, 23749, 23750, 23751, 23752, 41704, 42097, 58780, 58781, 58782, 59338. Eleven would otherwise pass the ≤1955 filter.
- Recommended v1: 26,455 − 3,463 − 11 − 11 = **22,970**; ~1,479 translations; 10,691 ≤1929 core.
- HTML structure: every file has 2 `<body>` elements; last-body extraction works on all 26,455. Headings: 20,612 no headings; h2 4,735 works; h3 1,061; h4 196; h1 1,208. Multi-chapter after most-frequent heading split: 4,207 works; max 1,140 chapters; 253 single sections >50k chars; largest 2,140,982 chars.
- Tag/feature counts: `<p>` 2,391,745; `<blockquote>` 488,705 / 21,724 works; `<sup>` 188,940 / 6,251 works; `<div class="footnotes">` 6,209 works; `<img>` 4,354 / 752 works; `<table>` 2,023 / 213 works; `<li>` 190,607 / 6,367 works; `<pre>/<code>` 208 works.
- Niqqud: 24,265 works (91.7%) contain combining marks; 32,690,435 marks; average Hebrew word 5.57 chars (3,000-work sample).
- Audio: PBY has no native audio; YouTube readings only; "Audiobooks library" is a future plan (`https://benyehuda.org/page/english`). LibriVox `collection:librivoxaudio AND language:heb` = **24 items / 129.07 hours**, median 4 h 31 min; archive metadata CC Public Domain Mark 1.0. Query: `https://archive.org/advancedsearch.php?q=collection%3Alibrivoxaudio+AND+language%3Aheb&fl%5B%5D=identifier&fl%5B%5D=title&fl%5B%5D=runtime&rows=200&output=json`.
- API: key required; 50 requests/min; `POST /api/v1/search`, `GET /api/v1/texts/{id}`, `POST /api/v1/texts/batch`, `GET /api/v1/authorities/{id}`; file formats html/txt/pdf/epub/docx/odt; `intellectual_property_types` public_domain/by_permission/orphan/unknown; `published_between`/`created_between`; Swagger at `https://benyehuda.org/api/v1/swagger_doc`. Key page: `https://benyehuda.org/api_keys/new`.
- robots.txt: only Semrushbot disallowed. Rapid pagination triggered HTTP 429 `Retry later` after ~270 requests.
- GitHub raw pinned tag: `https://raw.githubusercontent.com/projectbenyehuda/public_domain_dump/2026-03/html/p23/m10.html` (18,621 B, ETag, `text/plain; charset=utf-8`); jsDelivr equivalent is immutable-cached.
- Official EPUB: `POST /download/{id}` with CSRF/session; EPUB 3, RTL, `dc:language=he`, translator as `dc:contributor role=trl`, War and Peace 1,076,311 B / 3 text files; no source edition.
- HF `projectbenyehuda/hebrew_projectbenyehuda`: 10,078 examples, 318,732,537 B, last modified 2024-01-18, card license `mit`; stale and not authoritative.
- Israeli law: Copyright Act 5768-2007 ss. 38 (life+70), 39 (joint), 40 (anonymous), 43 (year-end), 78(b) (no revival); `https://www.wipo.int/edocs/lexdocs/laws/en/il/il027en.pdf`; `https://wipolex-res.wipo.int/edocs/lexdocs/laws/en/il/il033en.html`.
- US: 95 years from publication for 1930+ works; 1930 enters PD 2026; URAA restoration possible. `https://www.copyright.gov/help/faq/faq-duration.html`; `https://commons.wikimedia.org/wiki/Commons:Copyright_rules_by_territory/Israel`.

**Limits:** this is provider research and site-text interpretation, not legal advice. Counts drift; regenerate rather than hardcode. The death-year mapping is Wikidata-based and not a rights authority. The 11/15 exclusion lists come from HeOCR's audit, not a full independent audit of all 26,455 works; the index generator must still reconcile against the current site PD set. No app code, tests, docs site, or git state was modified for this report.
