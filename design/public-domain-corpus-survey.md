# Public-domain and Creative Commons text/audio corpora not yet in Voxglass

**Status:** research only. I added only this report; I did not modify app source, tests, the docs site, or git state.

**Checked:** 2026-12-06 UTC (live APIs, GitHub, Internet Archive advanced search, Wikimedia statistics, publisher/site terms). Counts drift; regenerate indexes instead of hard-coding these numbers.

**Repo contract read first:** `README.md` (direct-library contract, text-only Aozora/PBY precedents, audio-only Litteratureaudio precedent, 16-language UI), `CLAUDE.md` (“Adding a content source — privacy policy is mandatory”, Swift 6, physical-device-first), `design/aozora-bunko-japanese-research.md`, `design/project-ben-yehuda-hebrew-research.md`, `design/chinese-text-project-research.md`, `design/litteratureaudio-french-research.md`, and `design/kanripo-books-integration.md`.

**Counting rule:** unless stated otherwise, a “page” is a namespace-0 article/page on Wikisource, a “work” is a provider’s own catalogue record (which may be a poem, short story, chapter, or book), and a “text” is one OpenITI file/edition. These are source records, not deduplicated Voxglass titles. A provider’s “free to read” is not the same as an open licence; I record both.

**Not legal advice.** Where a licence is non-commercial, no-derivatives, permission-only, or edition-dependent, treat it as a blocker until counsel clears it. Voxglass has an optional tip and stated future monetization; “free app today” is not a safe assumption for NC material.

---

## Bottom line

- **The best clean work-level source is Perseus/Scaife plus First1KGreek** for Latin and Ancient Greek: **2,699 works in 3,860 editions** on Scaife, plus **1,201 First1KGreek editions** and **320 authors**, under **CC BY-SA 4.0** in the GitHub text repositories. It is work-level TEI, needs no page-corpus pipeline, and directly fills the two languages where Voxglass has almost no text beyond Gutenberg.
- **The biggest new audio opportunity is Ganjoor (Persian), not another Internet Archive collection.** Ganjoor exposes **247 poets, 140,017 poems and 31,295 published recitations** through a keyless API and a static JSON export. Reciters grant **unrestricted reuse, including commercial use, with attribution**; the poem text itself has a real rights caveat because Ganjoor has not cleared its source editions. A vetted major-poet subset is a credible two-stream Persian library.
- **Wikisource is the largest clean text opportunity, but it is a page corpus, not a work catalogue.** Current namespace-0 page counts include **Russian 635,492, Ukrainian 424,567, Arabic 94,971, Gujarati 66,632, Czech 63,383, Bengali 39,514, Tamil 38,613, Telugu 26,285, Korean 25,621, Dutch 22,491, Hungarian 21,823, Malayalam 20,870, Sanskrit 20,457, Turkish 20,207, Vietnamese 19,131, Indonesian 14,590 and Urdu 11,920**. Transcriptions are **CC BY-SA 4.0 + GFDL**; underlying texts are PD by policy. `ws-export.wmcloud.org` can already produce an EPUB for a work-level page (a Russian novel test returned a 4.35 MB EPUB), so the hard part is discovery/deduplication, not conversion.
- **LibriVox is much smaller than the README’s “70,000+” suggests.** LibriVox reports **21,955 catalogued works / 20,648 completed titles**, with **2,738 non-English works in 49 languages**; Internet Archive’s `collection:librivoxaudio` has **22,002 items**. “70,000+” does not match the current work count; it likely counts sections/tracks rather than works. The non-English long tail is tiny: Russian 76, Ancient Greek 46, Latin 16, Arabic 3, Persian 0, Bengali 0, Hindi 2, Tamil 2, Telugu 1, Sanskrit 0, Vietnamese 0, Turkish 0, Czech 1, Yiddish 0. Text + on-device narration is the only scalable way to fill most of those gaps.
- **There is no large, clean, new PD/CC audiobook library beyond LibriVox, Ganjoor and the three already-integrated European audio sources.** Internet Archive’s `audio_bookspoetry` has 77,171 items, but 55,169 are outside LibriVox and **41,864 of those are one Vietnamese story-upload collection (`truyenaudioarchive`)** with no reliable per-item licence. The remainder is mostly unvetted user uploads. Raw Internet Archive audio is not a shortcut.
- **Reject the large-but-dirty sources.** OpenITI and GRETIL are CC BY-NC-SA; Shamela has no open licence; Hindawi is all-rights-reserved; Rekhta is a copyrighted modern-poetry platform; Granth Sanjeevani is subscription/no-download; Tamil Virtual Academy forbids commercial redistribution; Bichitra is all-rights-reserved; CELT forbids commercial reuse; TVVN is all-rights-reserved; PHI is personal-study-only; ФЭБ is non-commercial-only. DLI/NDLI, HathiTrust, Google Books, NLK and ITKC are large but rights-restricted or not text-exportable. None should be treated as a bulk solution.

---

## 1. Cross-cutting findings

### 1.1 LibriVox number correction

| Measure | Current value | Source |
|---|---:|---|
| LibriVox catalogued works | **21,955** | `librivox.org` statistics, 2026-12-06 |
| Completed titles | **20,648** | `librivox.org` statistics |
| Non-English works | **2,738** | `librivox.org` statistics |
| Languages | **49** | `librivox.org` statistics |
| Internet Archive `collection:librivoxaudio` items | **22,002** | archive.org advanced search |
| README planning claim | “70,000+ audiobooks” | stale; does not match current work count; likely sections/tracks |

This matters for prioritization: adding a text source with on-device narration usually adds far more *works* than waiting for LibriVox to grow in that language. It also means “LibriVox already covers X” should be checked against 76 Russian, 46 Ancient Greek, 16 Latin, 3 Arabic, 2 Hindi, 2 Tamil, 1 Telugu, 1 Korean, 1 Indonesian, 0 Persian, 0 Bengali, 0 Sanskrit, 0 Vietnamese and 0 Turkish works — not against the global 22k.

### 1.2 Wikisource: one adapter, many languages

Wikisource is not a single catalogue. Each language edition has its own pages, templates, quality, and rights templates. But the access pattern is shared:

- **MediaWiki API** for page metadata, search, categories, and links.
- **XML dumps** for bulk metadata; do not dump full text into the app.
- **`ws-export.wmcloud.org`** for EPUB/HTML/plain-text export by page title. It supports Russian, Arabic, Bengali, Tamil, Telugu, Gujarati, Malayalam, Sanskrit, Korean, Vietnamese, Turkish, Czech, Hungarian, Dutch, Hebrew, Yiddish, Latin and many others. Parameters observed: `lang`, `page`, `format` (`epub`, `html`, `txt`, `mobi`, `pdf`, `rtf`), `fonts`, `credits`, `images`, `nocache`, `uselang`.
- **Work-level discovery is the missing piece.** Wikisource pages are chapters, poems, verses, laws, or whole works. There is no single work-level CSV. A generator must use `Portal:`/author pages, `Index:`/`Page:` proofreading structures, category trees, Wikidata sitelinks (`P31` literary work, `P629` edition/translation, sitelinks to `*.wikisource.org`), and heuristics for subpage families. Expect duplicates, multi-part works, anthologies, and pages with no scan backing.
- **Rights are page-level.** Underlying texts are PD by Wikisource policy, but transcription/editorial contributions are CC BY-SA 4.0 + GFDL. Some pages host CC BY-SA texts, translations, or permission-only material. A work-level rights filter must read page templates; do not label the whole edition “public domain.”
- **`ws-export` is a WMCloud tool, not an official Wikimedia API.** Treat it as a third-party host with no SLA; add it to the privacy policy if used from the app, cache aggressively, and fall back to MediaWiki parse/export.

**Recommendation:** build a generic `WikisourceCatalog` once. Ship Russian first (largest clean Russian corpus), then Arabic, Ukrainian, Bengali, Tamil, Telugu, Gujarati, Malayalam, Sanskrit, Korean, Czech, Dutch, Turkish or Vietnamese in descending value. Do not build a separate scraper per language. This changes the README’s blanket Wikisource deferral: `ws-export` removes most of the EPUB-conversion cost, but work-level discovery, dedupe and rights filtering remain. Attribution and share-alike apply to the transcription and to Voxglass’s adapted `.voxtext`; the app needs a licence/attribution surface.

### 1.3 Ganjoor is a real two-stream source, with a text-rights caveat

Ganjoor is not just a poem website. It has:

- **247 published poets / 140,017 poems**, generated 2026-12-02, in `github.com/ganjoor/ganjoor-data` as static JSON.
- **31,295 published recitations** through `GET https://api.ganjoor.net/api/audio/published?PageNumber=…&PageSize=1000`, with `mp3Url`, `mp3SizeInBytes`, `xmlUrl` (timed text), and `inSyncWithText`.
- **Reciter terms that permit commercial reuse:** `ava.ganjoor.net/about` says that by submitting a recitation the reciter accepts that the work may be reused **without restriction and freely, in both free and commercial works**, with the only condition being to name the reciter and the original source.
- **Text terms that do not permit a blanket PD claim:** the Ganjoor FAQ says its data are **“not necessarily” free** (“لزوماً خیر”), that Ganjoor has not done an independent legal review, that many texts come from printed critical editions whose editorial rights may still exist, and that some cases such as Hafez or Saadi with a known print source can be assumed free. This is the opposite of a clean Wikisource-style licence.

**Recommendation:** treat Ganjoor as a **conditional two-stream candidate**: audio is clear; text needs a vetted subset (major classical poets with pre-1931/known editions, no AI translations/annotations). If text clearance stalls, ship the audio stream as an audio-only exception, or pair Ganjoor audio with clean Persian Wikisource text where the poem can be matched.

### 1.4 “Free to read” is not an open licence

The following are large but do **not** grant Voxglass the rights it needs for a shipped app with offline downloads and future monetization:

| Source | What it actually says |
|---|---|
| Shamela | Free searchable library, 8,000 books / 7M pages; no open licence, no per-work rights; built from modern printed editions. |
| Hindawi | Free reading, but “all rights reserved” to the Hindawi Foundation; modern translations and editions. |
| Rekhta | Copyrighted modern Urdu poetry platform; takedown/copyright page, no open licence. |
| Granth Sanjeevani | Subscription; “Download is strictly Dis-allowed”; digitized content is viewing-only for paid members. |
| Tamil Virtual Academy | Free learning use; commercial redistribution explicitly refused. |
| Bichitra | Tagore variorum with 47,520 manuscript pages and 91,637 printed pages; “all rights reserved” by SCTR, Jadavpur University. |
| CELT | 1,354 documents / 16M words; “may not be used for commercial gain unless you get in touch with us and receive express written permission.” |
| TVVN | Vietnamese diaspora library; “All rights reserved.” |
| PHI Latin Texts | Personal study only; no copies except personal fair use. |
| ФЭБ | Non-commercial use only; “Commercial use prohibited.” |
| Yiddish Book Center | Free read/download of 12,000+ titles, but no per-work rights field and scans are not OCR-clean; “most out-of-print” is not a licence. |

### 1.5 Non-commercial licences are blockers, not footnotes

- **OpenITI**: CC BY-NC-SA 4.0. A 9,108-title Arabic/Persian corpus is tempting, but NC conflicts with the optional tip/future monetization unless counsel explicitly clears it. Also 760 uncorrected OCR texts and modern-edition provenance.
- **GRETIL**: 783 of 784 TEI files are CC BY-NC-SA 4.0; only one is CC BY-SA 4.0.
- **Lit2Go**: 5,000+ passages, classroom-use terms; not a PD library.
- **Litteratureaudio**: already shipped with a 740-work CC/PD filter; the other 9,167 need narrator permission. Do not expand without permission.

If the owner is willing to run Voxglass as strictly non-commercial, OpenITI and GRETIL become technically viable. Until then, they belong in the deferred list.

### 1.6 Critical editions and translations are the main rights trap

A work can be public domain while the edition, translation, preface, notes, or OCR is not. This affects:

- **Perseus**: original Greek/Latin editions are PD; modern translations (Loeb, Oxford, Focus) are not. Scaife’s 3,860 editions include translations; filter to original-language editions from CC BY-SA repositories.
- **Wikisource**: page templates distinguish PD-old, CC BY-SA, and permission-only; translations may be separately licensed.
- **Ganjoor**: the print source may be a 20th-century critical edition; the poem is PD, the editor’s apparatus may not be.
- **MEK**: permission-only modern works sit beside PD works; the metadata must be filtered.
- **Runeberg**: life+70 in Sweden does not equal US PD for later publications; check publication date as well as death year.
- **YBC**: most titles are out of print, not necessarily PD; no per-work rights field.
- **DLI/NDLI**: scans of modern editions and government publications; “digitized” is not “PD.”
- **NLK/ITKC**: modern Korean translations and annotations are separately copyrighted.

---

## 2. Russian

| Source | Language | Approx. size | Format / access | Licence / rights | Work-level? | Fit / effort | Verdict |
|---|---|---|---:|---|---|---|---|
| **Russian Wikisource** | ru | **635,492** namespace-0 pages | MediaWiki API, XML dumps, `ws-export` EPUB/HTML/TXT | Transcriptions CC BY-SA 4.0 + GFDL; underlying texts PD by policy; page templates vary | **No — page corpus** | High: build work-level index, live EPUB export; exclude non-PD/translation/legal pages | **Pursue** — the only large clean Russian text source |
| ФЭБ (feb-web.ru) | ru | Large scholarly editions; site frozen since 2015 | HTML/ASP; no API | “Commercial use prohibited”; non-commercial reuse with attribution | Work-level editions | Medium parser, rights block | **Reject** |
| Russian State Library (rsl.ru) | ru | Millions of scans | Viewer/registration; no bulk | Rights restricted; no redistribution | Book-level | High | **Reject** |
| Lib.ru | ru | Very large (tens of thousands of texts; not a clean count) | Legacy HTML/encodings; no API | Rights-unclean: mixes PD and modern copyrighted works; no per-work licence | Work/page mix | Medium | **Reject/defer** |
| Internet Archive | ru | Large | Items/PDFs/OCR | Mixed; no coherent rights filter | Item-level | High | **Reject as a source** |

**Russian Wikisource notes.** The 635k figure is pages, not works: it includes novels, chapters, poems, legal acts, periodicals, and author pages. A work-level generator will produce far fewer records, but still tens of thousands. `ws-export` handles Russian; a test export of a Russian novel returned a 4.35 MB EPUB. The main risks are page-family grouping, multi-volume works, Soviet-era translations, and pages that are PD in Russia but not the US. Label provider-specific status rather than “public domain” globally.

**ФЭБ** is a scholarly edition repository, not a mass-market library. Its terms allow non-commercial use with attribution and prohibit commercial use; the site has not been updated since 2015. It is useful as a reference for editions but not shippable.

**Lib.ru** is often suggested because of its size, but it is exactly the kind of source the app should avoid: no per-work licence, many modern copyrighted texts, old encodings, and no stable catalogue. Do not build on it.

**Russian audio.** LibriVox has **76 Russian works**; no large native PD/CC Russian audiobook library was found in this survey. Russian Wikisource text plus on-device narration is the realistic expansion.

---

## 3. Latin and Ancient Greek

| Source | Language | Approx. size | Format / access | Licence / rights | Work-level? | Fit / effort | Verdict |
|---|---|---|---:|---|---|---|---|
| **Perseus / Scaife Viewer** | grc, lat (plus translations) | **2,699 works in 3,860 editions**; 85.9M words (41.0M Greek, 17.0M Latin); 1,951 Greek + 668 Latin | Scaife reader; GitHub TEI (`PerseusDL/canonical-greekLit`, `canonical-latinLit`); `catalog.json`/`__cts__.xml`; CTS API not reliable publicly | GitHub text repos **CC BY-SA 4.0**; translations vary; Perseus 4 site is all-rights-reserved/commercial-prohibited | **Yes — work/edition** | Medium: TEI parser, CTS URNs, polytonic Greek, line numbers; exclude modern translations | **Ship next** |
| **First1KGreek** | grc, lat, some deu/fra/eng | **1,201 editions / 320 authors**; 25.58M Greek words, 5.25M Latin words, 6k Arabic words | Static GitHub TEI; `catalog.json`; Scaife reader links | **CC BY-SA 4.0** | **Yes — edition** | Medium: TEI, edition metadata, translations | **Ship next** |
| Latin Library | lat | Hundreds of texts | HTML scrape; no API/bulk | Says texts are PD; “personal or educational use”; no explicit commercial licence; no translations | Work-level | Low parser, rights risk | **Defer** |
| PHI Latin Texts | lat | Large | Web only; personal-study click-through | “Personal study only”; no copies except personal fair use | Work-level | N/A | **Reject** |
| GRETIL | sa, pali, prakrit, Tamil, Old Javanese, Tibetan | **784 TEI files** | Bulk ZIP/GitHub TEI | **783 CC BY-NC-SA 4.0**, 1 CC BY-SA 4.0 | Work-level | Medium, but NC | **Reject/defer** |
| Internet Archive | lat/grc | Large scans | Items/PDFs | Mixed; no coherent rights | Item-level | High | **Defer** |

**Perseus/Scaife details.** Scaife’s current homepage reports **2,699 works in 3,860 editions and translations (1,951 in Greek and 668 in Latin), 85.9M words**, release `v2026-03-27-001`. The numbers include translations; do not assume all 3,860 editions are open. The GitHub repositories are **CC BY-SA 4.0** (verified via GitHub API for `PerseusDL/canonical-greekLit`, `PerseusDL/canonical-latinLit`, `OpenGreekAndLatin/First1KGreek`). The old Perseus 4 site says Tufts holds overall copyright, commercial use is prohibited, and some texts are used by agreement with Loeb/Oxford/Focus. **Source from GitHub TEI, not Perseus 4 HTML.** The Scaife CTS API host (`scaife-cts.perseus.org`) had a TLS certificate/name mismatch during testing; `scaife.perseus.org/api/cts` returned HTML, not a CTS XML response. Treat the reader/GitHub files as the stable access path.

**First1KGreek details.** `catalog.json` has 1,201 entries, 320 `group_name` authors; 1,166 entries have `grc`, 925 have `lat` (many editions include translations). The repo is about 958 MB and updated 2026-12-05. This is an ideal work-level source for a first classical text library: one edition per record, TEI header with licence, and Scaife URLs already in the catalogue.

**Latin Library** is easy to scrape and genuinely useful for Latin, but its “about” page only says the texts are PD and presented for personal/educational use; it does not grant commercial redistribution. It is a defer, not a reject, if counsel accepts a PD-only scrape with attribution — but Perseus/First1K is cleaner and work-level.

**PHI** is a hard reject: the click-through says personal study only and no copies except personal fair use. It is not a distribution licence.

**GRETIL** is a huge Sanskrit corpus but almost entirely **CC BY-NC-SA 4.0**; only one file is CC BY-SA. It is technically easy (bulk ZIP, TEI) but not usable under the current monetization plan.

**Audio.** LibriVox has **16 Latin** and **46 Ancient Greek** works. Perseus text plus on-device narration is the expansion path; no separate audio source is needed.

---

## 4. Arabic

| Source | Language | Approx. size | Format / access | Licence / rights | Work-level? | Fit / effort | Verdict |
|---|---|---|---:|---|---|---|---|
| **Arabic Wikisource** | ar | **94,971** namespace-0 pages | MediaWiki API, dumps, `ws-export` | Transcriptions CC BY-SA 4.0 + GFDL; texts PD by policy; page templates vary | **No — page corpus** | High: work-level extraction, Arabic templates, poetry/prose; exclude translations/non-PD | **Pursue** |
| OpenITI | ar (plus fa, mss) | **9,108 unique titles / 14,107 text files / ~3,600 authors**; Arabic 13,320 texts / 8,755 titles; Persian 354 texts; 2.35B words | Zenodo release `2025.1.9` (5.9 GB full, 2.9 GB primary), GitHub mARkdown | **CC BY-NC-SA 4.0** | **Yes — book/edition** | Medium-High: mARkdown, 760 OCR texts, NC | **Defer** |
| Shamela | ar | **8,000 books / 7M pages / 3,000 authors** | HTML/search; library download | No open licence; modern printed editions; no per-work rights | Book-level | Medium | **Reject** |
| Hindawi | ar | Thousands of Arabic books/translations | HTML/PDF; free reading | **All rights reserved** to Hindawi Foundation | Book-level | Low parser, rights block | **Reject** |
| KITAB | ar | OpenITI derivative + text-reuse data | Metadata/reuse portal | Follows OpenITI; no separate corpus licence | Work-level | N/A | **Reject as a source** |

**Arabic Wikisource** is the cleanest large Arabic text source. It has 94,971 pages, but much is Quran, hadith, law, biography, and poetry; a work-level literary subset will be smaller. `ws-export` supports Arabic; the parser must handle RTL, poetry line breaks, annotations, and page templates. This is the best Arabic candidate after OpenITI’s NC problem.

**OpenITI** is the largest machine-readable classical Arabic corpus: **9,108 unique titles, 14,107 files, ~3,600 authors, 2.35B words**, release `2025.1.9`. Its texts are generally reproductions of modern printed editions with editorial matter removed, but **760 are uncorrected OCR**, and the release is **CC BY-NC-SA 4.0**. The NC term is the blocker; if the owner ever accepts a non-commercial posture, OpenITI becomes a top-tier source. The primary-version ZIP is 2.9 GB, so it can be processed server-side into a smaller curated index.

**Shamela** is huge (8,000 books, 7M pages) and technically easy to search, but it is a compilation of modern editions with no open licence. **Hindawi** is free to read but all-rights-reserved and full of modern translations. **KITAB** is a research project over OpenITI, not an independent rights-cleared corpus. None should be shipped.

**Arabic audio.** LibriVox has **3 Arabic works**. No comparable native PD/CC Arabic audiobook library was found; Arabic Wikisource + narration is the path.

---

## 5. Persian

| Source | Language | Approx. size | Format / access | Licence / rights | Work-level? | Fit / effort | Verdict |
|---|---|---|---:|---|---|---|---|
| **Ganjoor** | fa | **247 poets / 140,017 poems / 31,295 recitations** | Keyless JSON API; static `ganjoor-data` repo; MP3 + timed XML | Text: classical PD but **no site licence**; FAQ says not necessarily free; audio: **free commercial reuse with attribution** | **Yes — poem/work** | Low-Medium: JSON, audio XML; text rights vetting | **Pursue conditionally** — best new audio + work-level Persian |
| Persian Wikisource | fa | **35,032** namespace-0 pages | MediaWiki API, `ws-export` | CC BY-SA 4.0 + GFDL; texts PD by policy | No — page corpus | High | **Pursue as clean fallback** |

**Ganjoor details.** The static export `github.com/ganjoor/ganjoor-data` tracks **247 poets / 140,017 poems**, generated 2026-12-02, with `manifest.json`, per-poet JSON, per-category `_cat.json`, and per-poem JSON. The API is keyless for reads (`/api/ganjoor/poets`, `/api/ganjoor/poet/{id}`, `/api/ganjoor/poem/{id}`, `/api/ganjoor/poem/{id}/verses`). There is no documented rate limit or SLA; the FAQ warns the API may change without notice. Audio is the standout: **31,295 published recitations**, each with `mp3Url` (e.g. `https://i.ganjoor.net/a2/2623-ff.mp3`), `mp3SizeInBytes`, a timed `xmlUrl`, and `inSyncWithText`. One Hafez ghazal had 14 recitations. Many poems are short; group them by poet/book for browsing, but do not promise novel-length listening for every record.

**Ganjoor text rights.** The FAQ’s exact answer to “Are Ganjoor’s data free from copyright?” begins **“لزوماً خیر!”** (“not necessarily!”). It explains that many works are by non-contemporary poets corrected by early-14th-century-Hijri scholars, but this is not universal; in cases such as Hafez or Saadi where the paper source is known and there is no copyright suspicion, one may assume it is free. It adds that Ganjoor has not done an independent legal review, that many books came from other sources that did not state their rights, that even user-typed texts came from printed books which may have editorial/compilation rights, and that a rights-holder complaint led to removal of one work. This is a clear warning, not a licence.

**Recommendation.** Start with a **vetted major-poet subset** (Hafez, Saadi, Rumi, Ferdowsi, Khayyam, Attar, Nezami, etc.) where the source edition is pre-1931 or otherwise documented; exclude AI translations, annotations, and modern critical apparatus. Ship the audio stream with reciter attribution and the timed XML for read-along. If text clearance is slow, ship **Ganjoor Audiobooks** as an audio-only exception; it would add more native audio than any other new source found in this survey. Do not claim the whole 140k corpus is public domain.

**Persian Wikisource** is smaller but clean: 35,032 pages, CC BY-SA 4.0, `ws-export` support. It is the fallback for text if Ganjoor’s editions are not cleared. Persian is not an interface language, but it can be a book language; LibriVox has **0 Persian** works, so either source is a large net gain.

---

## 6. Indic languages

### 6.1 North and East India

| Source | Language | Approx. size | Format / access | Licence / rights | Work-level? | Fit / effort | Verdict |
|---|---|---|---:|---|---|---|---|
| Hindi Wikisource | hi | **6,047** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL; PD texts | No — page corpus | Medium | **Small; quick win only** |
| Rekhta | ur | Very large (hundreds of thousands of verses/ghazals) | HTML/app; no open API | Copyrighted modern poetry/compilation; no open licence | Poem-level | Low parser, rights block | **Reject** |
| Granth Sanjeevani | sa, en, hi, other Indic + European | **20,000+ books / 25M pages** | JSPUI; subscription; viewing only | “Download is strictly Dis-allowed”; paid access | Book-level | High, rights block | **Reject** |
| **Bengali Wikisource** | bn | **39,514** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL; PD texts | No — page corpus | High | **Pursue after Wikisource adapter** |
| Bichitra (Tagore variorum) | bn, en | **47,520 manuscript pages + 91,637 printed pages** | JS web app; page images/transcriptions | **All rights reserved**, SCTR Jadavpur University | Work-level variorum | High, rights block | **Reject text use** |
| Urdu Wikisource | ur | **11,920** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL; PD texts | No — page corpus | Medium | **Moderate; clean Urdu alternative to Rekhta** |
| Marathi Wikisource | mr | **4,760** pages | MediaWiki | CC BY-SA 4.0 + GFDL | No | Medium | **Small** |
| Punjabi Wikisource | pa | **3,149** pages | MediaWiki | CC BY-SA 4.0 + GFDL | No | Medium | **Small** |
| Assamese Wikisource | as | **4,562** pages | MediaWiki | CC BY-SA 4.0 + GFDL | No | Medium | **Small** |
| Odia Wikisource | or | **1,318** pages | MediaWiki | CC BY-SA 4.0 + GFDL | No | Medium | **Small** |

**Hindi is a real gap.** Hindi Wikisource has only **6,047** pages, Granth Sanjeevani is paywalled, and DLI/NDLI are rights-mixed. There is no large clean work-level Hindi corpus comparable to Bengali or Tamil. Do not spend a large integration effort here until a better source is found; a Hindi Wikisource quick win is possible but small.

**Bengali** is one of the largest Indic Wikisource editions: 39,514 pages, CC BY-SA, `ws-export` support, and no native audio (LibriVox Bengali 0). Bichitra is a magnificent Tagore resource but all-rights-reserved; do not copy its transcriptions. Use Bengali Wikisource for Tagore and other PD authors instead.

**Urdu:** Rekhta is the obvious large source but is a copyrighted modern-poetry platform; its copyright page is a takedown process, not a reuse licence. Urdu Wikisource has 11,920 pages and is the clean alternative, though much smaller.

### 6.2 South India

| Source | Language | Approx. size | Format / access | Licence / rights | Work-level? | Fit / effort | Verdict |
|---|---|---|---:|---|---|---|---|
| **Tamil Wikisource** | ta | **38,613** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No — page corpus | High | **Pursue after adapter** |
| **Project Madurai** | ta | **~1,023 work numbers / 1,163 table rows**; many are parts | Static HTML, PDF, EPUB; `pmuni*.html` | All works PD or with consent; third-party distribution permitted if header/credit kept; **contact coordinators before online distribution** | **Yes — work-level** | Low: HTML/PDF/EPUB parser | **Best Indic quick win** |
| Tamil Virtual Academy | ta | **2,631 books** in digital library | Web/PDF; learning platform | Free learning use; **commercial redistribution refused** | Book-level | Medium, rights block | **Reject** |
| Telugu Wikisource | te | **26,285** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No — page corpus | High | **Pursue after adapter** |
| Kannada Wikisource | kn | **1,560** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No | Medium | **Weak; gap** |
| Malayalam Wikisource | ml | **20,870** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No | High | **Pursue after adapter** |
| Gujarati Wikisource | gu | **66,632** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No | High | **Surprisingly large; consider after Tamil/Bengali** |

**Project Madurai** is the cleanest work-level Tamil source: ancient Tamil classics, ~1,023 work numbers, HTML/PDF/EPUB, with a stated policy that all works are PD or used with consent. Its FAQ is from 2009 and uses an outdated “ca. 75 years after the lifespan” formulation; verify each author/edition rather than treating the FAQ as a legal rule. Its terms are not a standard open licence: “Distribution of the etext collections by third party is permitted, provided the header page containing the Project Logo and credit acknowledgements are kept intact. Please contact the Project Coordinators before online distribution.” That is workable with attribution and a written note, but not a CC licence. It is the best Indic quick win because the parser is simple and the works are already grouped.

**Tamil Virtual Academy** is large (2,631 books) and includes commentaries and audio, but its FAQ explicitly says commercial redistribution is not allowed. Do not ship it.

**Telugu** has 26,285 Wikisource pages but no work-level catalogue; **Kannada** is only 1,560 pages and is a gap; **Malayalam** has 20,870 pages; **Gujarati** has 66,632 pages, one of the largest Indic editions and an unexpected find.

### 6.3 Sanskrit and classical Indian

| Source | Language | Approx. size | Format / access | Licence / rights | Work-level? | Fit / effort | Verdict |
|---|---|---|---:|---|---|---|---|
| Sanskrit Wikisource | sa | **20,457** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No — page corpus | High | **Moderate** |
| GRETIL | sa, pali, prakrit, Tamil, Old Javanese, Tibetan | **784 TEI files** | Bulk ZIP, GitHub TEI | **783 CC BY-NC-SA 4.0**, 1 CC BY-SA | Work-level | Medium, NC | **Reject/defer** |
| **SARIT** | sa, prakrit, other Indic | **89 TEI texts**; 88 CC BY-SA (61 BY-SA 4.0, 27 BY-SA 3.0), 1 MIT | GitHub TEI, search UI | **CC BY-SA** per text header; 1 MIT | **Yes — text** | Low-Medium: TEI, small | **Niche ship** |
| Sanskrit Documents | sa | Thousands of stotras/texts; no reliable public count | HTML/PDF; Cloudflare challenge | No clear site-wide licence; individual files vary | Work-level-ish | Medium, rights/anti-bot | **Defer** |
| DLI / NDLI | multiple Indic + en | **578,534** Internet Archive `digitallibraryindia` items; NDLI aggregator much larger | IA items/PDFs/OCR; NDLI search | Rights mixed: PD, in-copyright, government; no per-item bulk licence | Book-level | High | **Defer/reject as bulk** |

**SARIT** is small but unusually clean: 89 TEI texts, 88 under CC BY-SA and 1 MIT, work-level headers, GitHub-hosted. It will not move the needle by count, but it is a low-effort, high-quality Sanskrit addition and a useful complement to a future Sanskrit Wikisource stream. **GRETIL** is much larger (784 files) but almost entirely NC; do not ship it under the current plan.

**Sanskrit Documents** is a large devotional/text collection, but it was behind a Cloudflare block during testing and has no clear site-wide licence. Do not build on it without written permission.

**DLI/NDLI** is the classic “looks huge” trap: 578,534 Internet Archive items in `digitallibraryindia`, plus NDLI’s aggregator. The scans are useful for research, but rights are mixed and there is no clean per-item PD/CC feed. It is not a bulk app source.

---

## 7. Korean

| Source | Language | Approx. size | Format / access | Licence / rights | Work-level? | Fit / effort | Verdict |
|---|---|---|---:|---|---|---|---|
| **Korean Wikisource** | ko | **25,621** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL; PD texts | No — page corpus | High | **Best clean Korean source** |
| RIDI (the likely “RIDIE”) | ko | Commercial ebook/webtoon platform | App/web; subscription | Copyrighted commercial content; no PD/CC corpus | Book-level | N/A | **Reject** |
| National Library of Korea (NLK) | ko | **~1.33M digitized books/items**; **73,115 old books / 134,297 volumes** (2021 figures) | NLK viewer; Open API key with manual approval; some full-text download | Free only for PD/approved; copyrighted items library-only | Book-level | High: API approval, viewer, rights filter | **Defer** |
| Korean Classics DB / ITKC | ko, lzh | **~370M characters, 473k images**; 388 translated books / 84 varieties | Web DB; some OpenAPI | **All rights reserved**; modern Korean translations/annotations | Work-level DB | High, rights block | **Defer** |

**Korean Wikisource** is the clear winner: 25,621 pages, CC BY-SA, `ws-export` support, and Korean is already an interface language. It is a page corpus, but the same Wikisource adapter handles it. LibriVox Korean is only **3 works**, so text + narration is the practical expansion.

**RIDI** is a commercial Korean ebook platform (the user’s “RIDIE” appears to be a typo or a different project; no PD corpus named RIDIE was found). It is not a source.

**NLK** has a large digitized collection, but free use is limited to PD/approved items, the API needs a key and manual approval, and the viewer is not a bulk text export. **ITKC** has 370M characters but all rights reserved and modern translations; it is a reference database, not an app source.

---

## 8. Vietnamese, Indonesian, Malay, Turkish

| Source | Language | Approx. size | Format / access | Licence / rights | Work-level? | Fit / effort | Verdict |
|---|---|---|---:|---|---|---|---|
| **Vietnamese Wikisource** | vi | **19,131** pages; 755 pages in `PVCC-Việt Nam` | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL; PD texts | No — page corpus | High | **Moderate; clean Vietnamese** |
| TVVN | vi | Large diaspora library | HTML/PDF | **All rights reserved** | Book/article | Low, rights block | **Reject** |
| National Library of Vietnam | vi, lzh, fr | **5,280 Han-Nom manuscripts; 1,157 Indochina books; 1,965 Sino-Nom books** | Scans/viewer; some full text | Rights unclear; library access; not a bulk open licence | Book-level | High | **Defer** |
| Việt Điển | vi, lzh | **783 Hán-Nôm texts** | OCR web/API | Machine OCR, uncorrected; source rights vary | Text/page | Medium, rights unclear | **Defer** |
| Indonesian Wikisource | id | **14,590** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No — page corpus | High | **Moderate** |
| Balai Pustaka | id | Large state-publisher catalogue | Books/PDF; commercial | Copyright/permission; not PD | Book-level | N/A | **Reject** |
| Malay Wikisource | ms | **1,368** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No | Medium | **Small** |
| Malay Concordance Project | ms | **165 texts / 5.8M words / 140k verses** | HTML search; no bulk API | “Feel free to use” for scholarship; no explicit open licence | Text corpus | Medium, rights unclear | **Defer** |
| Turkish Wikisource | tr | **20,207** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No — page corpus | High | **Moderate; clean Turkish** |
| Milli Kütüphane (Turkey) | tr, ota | Large manuscript/printed collection | Viewer; registration | Rights reserved; no bulk reuse | Book-level | High | **Reject/defer** |

**Vietnamese** is a genuine gap: Wikisource has only 19,131 pages and 755 explicitly PD-Vietnam pages; TVVN is all-rights-reserved; NLV’s scans are not a clean text feed; Việt Điển is machine OCR with unclear rights. There is no large, clean, work-level Vietnamese PD corpus comparable to the Japanese Aozora or Hebrew PBY. Treat Vietnamese as a Wikisource-only opportunity, not a new direct library with thousands of books.

**Indonesian** has 14,590 Wikisource pages; Balai Pustaka is a state publisher with copyright/permission, not PD. **Malay** has only 1,368 Wikisource pages; the Malay Concordance Project has 165 classical texts but is a research tool with no explicit open licence. **Turkish** has 20,207 Wikisource pages; Milli Kütüphane is restricted. For all four, Wikisource is the clean path, and none currently justifies a bespoke importer.

---

## 9. European languages

### 9.1 Central and Eastern Europe

| Source | Language | Approx. size | Format / access | Licence / rights | Work-level? | Fit / effort | Verdict |
|---|---|---|---:|---|---|---|---|
| Catalan Wikisource | ca | **10,522** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No — page corpus | Medium | **Moderate** |
| **Czech Wikisource** | cs | **63,383** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No — page corpus | High | **Strong clean Czech** |
| **Hungarian MEK** | hu | **29,267 documents; 360 audiobooks** | OAI-PMH listed (returned 502 in test), OPDS, metadata ZIP/XML/RDF, HTML/EPUB/PDF | Metadata **CC0**; full texts PD or permission-only; per-document rights | **Yes — document/book** | Medium: rights filter, encoding, OAI fragile | **Conditional; strong Hungarian work-level** |
| Romanian Wikisource | ro | **15,919** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No — page corpus | High | **Moderate** |
| Bulgarian Wikisource | bg | **2,344** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No | Medium | **Weak; gap** |
| **Ukrainian Wikisource** | uk | **424,567** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No — page corpus | High | **Strong; same adapter as Russian** |
| Belarusian Wikisource | be | **32,985** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No | High | **Addition if Belarusian is wanted** |

**Czech** is a strong Wikisource candidate: 63,383 pages, clean CC BY-SA, and LibriVox Czech is only **1 work**. The National Digital Library/Kramerius has much more, but rights are mixed and bulk text is not clean. Wikisource is the practical source.

**Catalan** has 10,522 Wikisource pages; the Biblioteca Virtual Miguel de Cervantes and the Arxiu de Revistes Catalanes Antigues (ARCA) add works/periodicals, but their rights are mixed and there is no clean PD-only bulk feed. Wikisource is the clean path.

**Hungarian MEK** is the best work-level Central European candidate. It has **29,267 catalogued documents**, **360 freely downloadable audiobooks**, CC0 metadata, and multiple export formats. But it is not a PD-only library: it hosts permission-only modern works, and the OAI endpoint returned **502 Bad Gateway** during testing. A generator can use the metadata ZIP/XML/RDF export, filter per-document rights, and fetch EPUB/HTML. It is a good two-stream candidate for Hungarian (360 audio), but the audio rights need checking before shipping.

**Ukrainian** is the second-largest clean Slavic Wikisource after Russian: **424,567 pages**. It shares the Russian adapter, so the marginal engineering after Russian is low. `ws-export` supports Ukrainian. This is a very high-value, low-marginal-cost addition.

**Romanian** has 15,919 pages; the Biblioteca Digitală a României is larger but rights-mixed. **Bulgarian** has only 2,344 pages and is a gap; `Slovo.bg` and `Chitanka` are copyrighted/unauthorised, so do not use them as shortcuts.

### 9.2 Nordic and Finnish

| Source | Language | Approx. size | Format / access | Licence / rights | Work-level? | Fit / effort | Verdict |
|---|---|---|---:|---|---|---|---|
| Danish Wikisource | da | **4,067** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No | Medium | **Small** |
| Swedish Wikisource | sv | **32,873** pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No | High | **Moderate** |
| Norwegian Wikisource | no | Small (low thousands) | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No | Medium | **Small** |
| Icelandic Wikisource | is | Small (low thousands) | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No | Medium | **Small** |
| **Project Runeberg** | sv, da, no, fi, is, et, sme | **6,203 titles / 3.52M pages** (end-2025) | Static HTML/facsimile; alphabetical catalog; no API | PD in life+70 countries; some later works may still be US-copyrighted; no explicit commercial licence | **Yes — edition/book** | Medium: scrape HTML/OCR, convert; jurisdiction check | **Defer/secondary** |
| Icelandic Saga Database | is, non, en + translations | Dozens of sagas + translations | Static HTML/XML/EPUB/PDF | **Public domain**; free to copy/modify/distribute | **Yes — saga** | Low: static/EPUB | **Niche; good Icelandic** |
| Bokselskap | no | **400+ books** | EPUB/HTML | Free; PD/permission per work | Book-level | Low-Medium, rights filter | **Defer** |

**Project Runeberg** is the largest Nordic work-level source: **6,203 titles, 3.52M pages**, PD under life+70. It covers Swedish, Danish, Norwegian, Finnish, Icelandic and others. But it is HTML/facsimile, not clean EPUB; some 1950s publications are PD in Sweden but may still be US-copyrighted; and there is no API. It is a secondary candidate after Wikisource, not a first-tier one. The README’s “Finnish 70 / Russian 12 relevant titles” understates the whole collection but is a reasonable filter for Finnish specifically.

**Icelandic Saga Database** is small but clean: all saga texts are PD, with plain text/HTML/XML/EPUB/PDF. It is a low-effort Icelandic/old Norse niche, not a large library.

### 9.3 Yiddish, Ladino, Esperanto, Welsh and Irish

| Source | Language | Approx. size | Format / access | Licence / rights | Work-level? | Fit / effort | Verdict |
|---|---|---|---:|---|---|---|---|
| **Yiddish Book Center / Spielberg Digital Yiddish Library** | yi | **12,000+ titles** | Internet Archive `nationalyiddishbookcenter`; PDF/page scans; some OCR | Free read/download; most out-of-print but **no per-work rights field**; not a blanket PD licence | **Yes — book scan** | High: OCR/HTR, rights filter | **Defer** |
| Yiddish Wikisource | yi | Small (low thousands) | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No | Medium | **Small but clean** |
| Ladino | lad | No large PD/CC corpus found | NLI/Aki Yerushalayim archives; mixed | Rights unclear; small | N/A | High | **Gap** |
| Esperanto Wikisource | eo | ~5,000+ pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No | Medium | **Small** |
| Welsh Wikisource | cy | ~5,000+ pages | MediaWiki, `ws-export` | CC BY-SA 4.0 + GFDL | No | Medium | **Small** |
| Irish / CELT | ga, en, la, fr | **1,354 documents / 16M words** (homepage); 1,638 texts / 19M words (2021 FAQ) | HTML/TEI; no bulk open licence | **Commercial use prohibited without express permission**; all rights reserved in encoding/editorial matter | Document-level | Medium, rights block | **Reject** |

**Yiddish** is the largest unintegrated Jewish-language corpus: 12,000+ titles, free read/download, hosted on Internet Archive. But it is scans, not clean text; most titles are out of print rather than verified PD; there is no per-work rights field; and OCR is incomplete. A rights-vetted, OCR’d subset could be valuable, but it is a high-effort project, not a quick library. The recorded Yiddish audiobooks are permission-based, not PD.

**Ladino** has no large PD/CC corpus that I could verify. NLI and `Aki Yerushalayim` have important collections, but they are small, rights-mixed, or image-only. Treat Ladino as a gap.

**Esperanto** and **Welsh** are small but clean Wikisource opportunities; neither justifies a dedicated importer before the larger editions.

**Irish** is a gap. There is no separate Irish Wikisource edition of significant size; CELT is large (1,354 documents, 16M words) but explicitly non-commercial/all-rights-reserved. Do not ship CELT.

### 9.4 Other European additions worth knowing

| Source | Language | Approx. size | Licence / rights | Verdict |
|---|---|---|---:|---|
| Dutch Wikisource | nl | **22,491** pages | CC BY-SA 4.0 + GFDL | **Moderate; Dutch is an interface language and LibriVox Dutch is only 210 works** |
| Portuguese Wikisource | pt | **39,724** pages | CC BY-SA 4.0 + GFDL | **Moderate** |
| Domínio Público (Brazil) | pt | **189,982 items: 174,376 texts, 2,493 sounds, 11,906 images, 1,207 videos** | Claims PD or permission; user uploads; translations/editions may be copyrighted; Cloudflare | **Defer** — large but rights-unclean |
| Spanish Wikisource | es | **90,357** pages | CC BY-SA 4.0 + GFDL | **Low priority** — Spanish already has Gutenberg/LibriVox |
| Biblioteca Virtual Miguel de Cervantes | es, ca | Very large | Mixed rights; no exact PD count | **Defer** |
| German/French/Italian/Polish Wikisource | de/fr/it/pl | 658k / 729k / 227k / 1M+ pages | CC BY-SA 4.0 + GFDL | **Low priority** — already well covered by Gutenberg/direct libraries |

**Dutch** is an underrated gap: 22,491 Wikisource pages and 210 LibriVox works, but the app has a Dutch interface and Gutenberg Dutch coverage is thin. It is a better candidate than several languages with larger page counts but no UI presence. **Portuguese** is similar but larger; `Domínio Público` is not safe as a bulk source.

---

## 10. Audio

### 10.1 LibriVox per-language counts

Counts are archive.org items matching `collection:librivoxaudio AND language:<ISO 639-3>`, 2026-12-06. They are item counts, not hours; a multi-part book is one item. These works are already in the existing LibriVox source; they are shown to quantify the gaps, not as a new source.

| Language | Works | Language | Works | Language | Works |
|---|---:|---|---:|---|---:|
| English | 19,229 | German | 851 | French | 275 |
| Spanish | 568 | Dutch | 210 | Portuguese | 107 |
| Italian | 89 | Russian | 76 | Ancient Greek | 46 |
| Japanese | 37 | Polish | 31 | Chinese | 26 |
| Hebrew | 24 | Latin | 16 | Finnish | 16 |
| Swedish | 13 | Catalan | 11 | Danish | 10 |
| Esperanto | 10 | Bulgarian | 4 | Ukrainian | 4 |
| Arabic | 3 | Korean | 3 | Romanian | 3 |
| Hindi | 2 | Hungarian | 2 | Tamil | 2 |
| Czech | 1 | Indonesian | 1 | Irish | 1 |
| Norwegian | 1 | Telugu | 1 | Persian | 0 |
| Bengali | 0 | Sanskrit | 0 | Turkish | 0 |
| Vietnamese | 0 | Yiddish | 0 | Welsh | 0 |
| Icelandic | 0 | Malay | 0 | — | — |

**What this means:** for Persian, Bengali, Sanskrit, Turkish, Vietnamese, Yiddish, Welsh, Icelandic and Malay, LibriVox has effectively no native audio. For Russian, Arabic, Ukrainian, Hindi, Tamil and Telugu, it has a handful. The only large new audio source found is Ganjoor; everything else is either already integrated or not clean.

### 10.2 Internet Archive audio beyond LibriVox

| Collection/query | Items | Rights/quality | Verdict |
|---|---:|---|---|
| `collection:librivoxaudio` | **22,002** | PD; already integrated | Existing |
| `collection:audio_bookspoetry` | **77,171** | Mixed; includes LibriVox + user uploads | Not a source |
| `audio_bookspoetry AND NOT librivoxaudio` | **55,169** | 41,864 are `truyenaudioarchive` (Vietnamese stories); remainder unvetted | Reject |
| `collection:truyenaudioarchive` | **41,864** | No reliable PD/CC per-item licence | Reject |
| `collection:oldtimeradio` | **57,652** | Old radio; rights mixed, often unclear | Reject |
| `collection:78rpm` | **334,163** | Music recordings; rights mixed | Reject (not books) |
| `collection:opensource_audio` | **3,128,637** | Entirely mixed user uploads | Reject |

The raw Internet Archive audio counts are not evidence of a usable library. The dominant non-LibriVox cluster is a single Vietnamese story-upload collection; the rest is heterogeneous. There is no per-item PD/CC feed that would let Voxglass safely add thousands of works.

### 10.3 Wikimedia Commons spoken articles

English Wikipedia’s `Category:Spoken articles` has **1,972 pages** (2026-12-06); other languages have smaller spoken-article projects. Spoken-article text is CC BY-SA; check each Commons audio file’s licence. This is **article-level**, not book-level: short encyclopedia articles, not literature. It could support a “spoken Wikipedia” feature, but it is not a direct-library text/audio source and adds little to LibriVox.

### 10.4 Other CC audio libraries

| Source | Language | Size | Terms | Verdict |
|---|---|---:|---|---|
| Ganjoor | fa | **31,295 recitations** | Free commercial reuse with reciter/source attribution | **Best new audio** |
| MEK audiobooks | hu | **360** | Free download; per-work rights unclear | **Defer until rights checked** |
| Yiddish Book Center audio collections | yi | Hundreds to 1,000+ recordings (collection-level) | Permission-based; not PD | **Defer** |
| Lit2Go | en | 5,000+ passages | Classroom-use terms; not PD | **Reject/defer** |
| Storynory | en | Children’s stories | Free children’s audio; not a PD corpus; check current terms | **Reject** |
| Books Should Be Free | en | LibriVox mirror | Same as LibriVox; no new works | **No value** |
| Litteratureaudio | fr | 740 licensed | CC/PD subset already shipped | Existing |
| Wolne Lektury | pl | 1,565 | CC BY-SA/Free Art | Existing |
| Liber Liber | it | 106 | PD/free | Existing |

**Audio conclusion:** Ganjoor is the only large new audio corpus with clear commercial-reuse terms. For every other language, the practical path is text (Wikisource/Perseus/Project Madurai/MEK) plus on-device narration, not another audio aggregator.

---

## 11. Integration assessment

### 11.1 Granularity and effort

| Source | Granularity | What that means for effort |
|---|---|---|
| Perseus / First1KGreek | Work/edition | One CTS record per edition; parser is the main work. |
| Ganjoor | Poem | Many short works; group by poet/book; audio is per poem. |
| Wikisource | Page | Work discovery, subpage grouping, dedupe and rights templates are the main work; `ws-export` handles conversion. |
| Project Madurai | Work | Already grouped; HTML/PDF/EPUB parser only. |
| MEK | Document/book | Already grouped; rights filter and encoding are the main work. |
| Project Runeberg | Edition/book | Already grouped; HTML/OCR conversion and jurisdiction check. |
| Yiddish Book Center | Book scan | Already grouped, but OCR/HTR and per-work rights are the main work. |
| OpenITI | Book/edition | Already grouped; mARkdown and NC licence. |
| Arabic/Bengali/Tamil/Telugu/Gujarati/Malayalam/Sanskrit/Korean/Czech/Dutch Wikisource | Page | Same as Wikisource; no per-language parser after the adapter exists. |

### 11.2 Model fit

| Source | Model | Index strategy | Parser complexity | Likely exclusions | Effort | Value |
|---|---|---|---|---|---|---|
| Perseus + First1KGreek | Text-only | Bundle `catalog.json` + `__cts__.xml`; fetch TEI from pinned GitHub commit | Medium: TEI, CTS URNs, polytonic Greek, line numbers | Modern translations, Loeb/OUP/Focus texts, commentary, images | Medium | **High** |
| Ganjoor | **Two-stream** | Bundle poet/category/poem snapshot; live JSON/MP3/XML or cache | Low: JSON; low: timed XML | Unvetted text editions, AI translations/annotations, non-PD poets | Medium (text), Low (audio) | **Very high** |
| Wikisource | Text-only | Bundle work-level index generated from categories/portals/Wikidata; live `ws-export` EPUB | Medium-High: wikitext, templates, page families, rights templates | Non-PD pages, translations, legal docs, no-scan pages, duplicates | High | **Very high** |
| Project Madurai | Text-only | Bundle work table + live HTML/PDF/EPUB | Low: HTML/EPUB | Recent consent-only works; keep header/credit | Low | **Medium-High** |
| MEK | Two-stream potential | Bundle metadata export; live EPUB/HTML/audio | Medium: encoding, rights metadata, OAI fragile | Permission-only works, modern translations, unclear audio | Medium | **Medium** |
| Project Runeberg | Text-only | Bundle catalog; live HTML/facsimile | Medium: OCR/HTML, multi-volume | Post-1930 works, translations, US-copyright risk | Medium | **Medium** |
| Yiddish Book Center | Text-only | Bundle IA identifiers; live PDF/OCR | High: OCR/HTR, rights filter | In-copyright works, no per-work rights, scans without OCR | High | **Medium** |
| SARIT | Text-only | Bundle GitHub TEI | Low-Medium | None significant; 1 MIT | Low | **Low-Medium** |
| Arabic Wikisource / Bengali / Tamil / Telugu / Gujarati / Malayalam / Sanskrit / Korean / Czech / Dutch | Text-only | Same Wikisource adapter | Medium-High; shared | Same as Wikisource | High initially, low marginal | **High** |

### 11.3 Contract implications

- **Two-stream:** Ganjoor is the only new source that genuinely offers both text and audio at scale. MEK has 360 audiobooks but rights need checking. YBC has recorded books but permission-based.
- **Text-only exceptions:** Perseus/First1K, Wikisource, Project Madurai, MEK text, Runeberg, YBC text. Follow the Aozora/PBY precedent: one Books entry, no fake audiobook stream.
- **Audio-only exception:** if Ganjoor text is not cleared, Ganjoor Audiobooks is analogous to Litteratureaudio but with much better reuse terms for the recordings. It needs a clear provider label and attribution.
- **Independent streams:** for Ganjoor and MEK, audio and text endpoints must be separate; one failing must not empty the other.
- **All:** both streams included by default; catalogue-menu entries, not filter pills.
- **Privacy policy:** name every new host in `docs/privacy.html`, localized pages, and in-app About/privacy copy in the same PR: `api.ganjoor.net`, `i.ganjoor.net`, `ganjoor.net`, `raw.githubusercontent.com` (Perseus/First1K), `scaife.perseus.org`, `*.wikisource.org`, `ws-export.wmcloud.org`, `projectmadurai.org`, `mek.oszk.hu`, `archive.org` (YBC/IA).
- **Caching:** bundle indexes; use ETag/Last-Modified; pin GitHub commits/tags; cache EPUBs and audio; back off on 429/5xx.
- **Labels:** do not use a blanket “Public domain.” Use provider-specific labels: “CC BY-SA edition” for Perseus/First1K/SARIT, “CC BY-SA 4.0 transcription; underlying text public domain” for Wikisource, “Public domain per source edition; text rights pending” for Ganjoor text, “Free recitation; commercial reuse permitted with attribution” for Ganjoor audio, “Public domain or used with permission; verify per work” for Project Madurai.

### 11.4 Recommended sequencing

1. **Perseus/First1KGreek** — work-level, clean, no Wikisource dependency. Build the TEI importer and ship Latin/Ancient Greek.
2. **Ganjoor audio + vetted text** — build the JSON/MP3/timed-XML importer; start with the major-poet subset; counsel review for text. This is the largest native-audio gain.
3. **Wikisource adapter** — build once; ship Russian, then Arabic, then Ukrainian, then Bengali/Tamil/Telugu/Gujarati/Malayalam/Sanskrit/Korean/Czech/Dutch as capacity allows.
4. **Project Madurai** — low-effort Tamil quick win while the Wikisource adapter is being built; obtain written distribution confirmation and preserve headers.
5. **MEK / Runeberg / SARIT / Icelandic Saga DB** — niche work-level additions after rights filters.

---

## 12. Ranked top 5 next sources after Kanripo

Kanripo (Chinese, ~3,300–3,400 validated WYG Tier A works) is treated as the already-researched next Chinese source and is not re-ranked here. The table starts after it.

| Rank | Source | Language | Approx. size | Licence | Format / access | Effort | Recommendation |
|---:|---|---|---|---|---|---|---|
| **1** | **Perseus/Scaife + First1KGreek** | Latin, Ancient Greek | **2,699 works / 3,860 editions**; First1K **1,201 editions / 320 authors** | **CC BY-SA 4.0** in GitHub text repos; translations vary | TEI XML, `catalog.json`, `__cts__.xml`, Scaife reader; static GitHub | **Medium** | **Ship next.** Cleanest work-level source; exclude modern translations; source from GitHub, not Perseus 4. |
| **2** | **Ganjoor** | Persian | **247 poets / 140,017 poems / 31,295 recitations** | Text: classical PD but **no site licence**; audio: **free commercial reuse + attribution** | Keyless JSON API, static JSON, MP3 + timed XML | **Medium** (text vetting), **Low** (audio) | **Pursue conditionally.** Start with vetted major poets; audio-only fallback if text clearance stalls. Best new native audio. |
| **3** | **Russian Wikisource** | Russian | **635,492** namespace-0 pages | **CC BY-SA 4.0 + GFDL** transcriptions; texts PD by policy | MediaWiki API, XML dumps, `ws-export` EPUB/HTML | **High** | **Build the Wikisource adapter; ship Russian first.** Largest clean Russian text source. |
| **4** | **Arabic Wikisource** | Arabic | **94,971** pages | **CC BY-SA 4.0 + GFDL**; texts PD by policy | MediaWiki API, `ws-export` | **High** | **Second Wikisource edition.** Reuse the adapter; work-level extraction is the main cost. |
| **5** | **Ukrainian Wikisource** | Ukrainian | **424,567** pages | **CC BY-SA 4.0 + GFDL**; texts PD by policy | MediaWiki API, `ws-export` | **High initial / low marginal** after Russian | **Third Wikisource edition.** Same adapter; huge clean Ukrainian corpus; LibriVox Ukrainian only 4. |

**Best quick win outside the top 5:** **Project Madurai (Tamil)** — ~1,023 work-level classics, PD/consent, HTML/PDF/EPUB, low parser effort. It is a better first Indic shipment than a full Bengali/Telugu Wikisource extraction, provided the coordinators confirm online distribution and the header/credit requirement is preserved.

**Next Wikisource editions after the top 5:** Gujarati **66,632**, Czech **63,383**, Bengali **39,514**, Tamil **38,613**, Telugu **26,285**, Korean **25,621**, Dutch **22,491**, Malayalam **20,870**, Sanskrit **20,457**, Turkish **20,207**, Vietnamese **19,131**, Indonesian **14,590**, Urdu **11,920**. The marginal cost after the adapter exists is mostly discovery/QA, not a new parser.

---

## 13. Large sources that should be rejected or deferred

| Source | Why it looks attractive | Why it should not ship now |
|---|---|---|
| **OpenITI** | 9,108 titles / 14,107 files / 2.35B words of Arabic | **CC BY-NC-SA 4.0**; 760 uncorrected OCR texts; modern-edition provenance; NC conflicts with monetization. Defer unless owner accepts non-commercial. |
| **GRETIL** | 784 Sanskrit/Pali/Prakrit TEI texts | **783/784 CC BY-NC-SA 4.0**; only one CC BY-SA. Defer. |
| **Shamela** | 8,000 Arabic books / 7M pages | No open licence; modern printed editions; no per-work rights. Reject. |
| **Hindawi** | Thousands of free Arabic books | All rights reserved; modern translations/editions. Reject. |
| **Rekhta** | Huge Urdu poetry collection | Copyrighted modern poetry/compilation; takedown page, no open licence. Reject. |
| **Granth Sanjeevani** | 20,000+ books / 25M pages | Subscription; “Download is strictly Dis-allowed”; viewing only. Reject. |
| **Tamil Virtual Academy** | 2,631 books, commentaries, audio | Commercial redistribution explicitly refused. Reject. |
| **Bichitra** | 47,520 manuscript + 91,637 printed pages of Tagore | All rights reserved by SCTR, Jadavpur University. Reject text use; use Bengali Wikisource for PD Tagore. |
| **CELT** | 1,354 documents / 16M words of Irish history/literature | Commercial use prohibited without express permission; encoding/editorial matter all rights reserved. Reject. |
| **TVVN** | Large Vietnamese diaspora library | “All rights reserved.” Reject. |
| **PHI Latin Texts** | Major Latin corpus | Personal study only; no copies except personal fair use. Reject. |
| **ФЭБ** | Major Russian scholarly editions | Non-commercial only; commercial use prohibited; site frozen since 2015. Reject. |
| **Russian State Library / Lib.ru / Internet Archive Russian texts** | Huge Russian holdings | Restricted access or rights-unclean; no per-work licence. Reject as bulk sources. |
| **DLI / NDLI** | 578,534 Internet Archive items; huge Indic aggregator | Rights mixed; modern editions; no clean per-item PD/CC feed. Defer. |
| **NLK / ITKC** | 1.33M digitized Korean items; 370M characters | Free only for PD/approved; API approval; viewer; modern translations all rights reserved. Defer. |
| **Yiddish Book Center** | 12,000+ Yiddish titles, free download | Scans not text; no per-work rights field; most out-of-print but not verified PD; OCR incomplete. Defer pending rights/OCR audit. |
| **Project Runeberg** | 6,203 Nordic titles / 3.52M pages | PD life+70 but HTML/facsimile, no API, US-copyright risk for later works. Defer/secondary. |
| **MEK** | 29,267 Hungarian documents + 360 audiobooks | Metadata CC0 but full texts PD/permission mix; OAI 502; audio rights unclear. Conditional, not automatic. |
| **Domínio Público** | 174,376 Portuguese texts + 2,493 sounds | Claims PD/permission but user uploads; translations/editions may be copyrighted; Cloudflare. Defer. |
| **Latin Library** | Large Latin text site | PD claim but only personal/educational use; no commercial licence. Defer unless counsel clears. |
| **Sanskrit Documents** | Large stotra/text collection | No clear site-wide licence; Cloudflare block. Defer. |
| **Internet Archive non-LibriVox audio** | 55k items outside LibriVox | 41,864 one unlicensed Vietnamese upload collection; remainder mixed. Reject. |
| **Wikimedia Commons spoken articles** | ~2,000 English spoken articles | Article-level, not books; CC BY-SA; little value vs LibriVox. Low priority. |
| **Lit2Go / Storynory** | Thousands of audio passages | Classroom-use or other non-PD terms. Reject/defer. |
| **HathiTrust / Google Books** | Millions of volumes | Research agreement / access restrictions / no bulk text; not a direct-library source. Defer. |

---

## 14. Specific gaps where no good PD/CC source exists

These are the places not to waste a large integration effort on until something changes:

- **Hindi:** only **6,047** Wikisource pages; Granth Sanjeevani is paywalled; DLI rights are mixed. No large clean work-level Hindi corpus. A Hindi Wikisource quick win is possible, but do not promise thousands of books.
- **Kannada:** only **1,560** Wikisource pages; no large clean work-level Kannada source found.
- **Urdu:** **11,920** Wikisource pages; Rekhta is copyrighted. Clean Urdu is possible only at Wikisource scale.
- **Vietnamese:** **19,131** Wikisource pages / 755 explicit PD-Vietnam pages; TVVN all-rights; NLV scans rights-unclear; Việt Điển OCR rights-unclear. No large clean work-level corpus.
- **Indonesian / Malay:** **14,590 / 1,368** Wikisource pages; Balai Pustaka is copyrighted; Malay Concordance is research-use. No large clean work-level corpus.
- **Turkish:** **20,207** Wikisource pages; Milli Kütüphane restricted. No work-level clean corpus.
- **Korean beyond Wikisource:** **25,621** pages; NLK/ITKC restricted. No clean bulk work-level corpus.
- **Ladino:** no large PD/CC corpus verified.
- **Irish:** CELT is non-commercial/all-rights-reserved; no significant Irish Wikisource. Gap.
- **Bulgarian:** **2,344** Wikisource pages; Slovo.bg/Chitanka are copyright/unauthorised. Gap.
- **Yiddish text:** 12,000+ scans but no clean text/rights feed; OCR/HTR project needed.
- **Persian text:** Ganjoor’s text rights are edition-dependent; Persian Wikisource is only 35,032 pages. The audio is clear; the text is not a blanket PD corpus.
- **Arabic text:** Arabic Wikisource is clean but page-level; OpenITI is NC. There is no large clean work-level non-NC Arabic corpus.
- **Russian/Ukrainian text:** only Wikisource at scale; ФЭБ/RSL/Lib.ru are not clean. This is why the Wikisource adapter matters.
- **Indic work-level corpora:** Bengali/Tamil/Telugu/Gujarati/Malayalam/Sanskrit are page corpora; Project Madurai is the main work-level Tamil exception; SARIT is the main clean Sanskrit exception. Do not expect a ready-made 10k-work level catalogue.
- **Native audio in most languages:** LibriVox has 0 in Persian, Bengali, Sanskrit, Turkish, Vietnamese, Yiddish, Welsh, Icelandic and Malay; only a handful in Russian, Arabic, Ukrainian, Hindi, Tamil, Telugu. Ganjoor is the only large new audio corpus found. For everything else, text + AI narration is the answer, not another audio library.

---

## Appendix A — verified counts and dates

| Item | Value | Date/source |
|---|---:|---|
| Russian Wikisource pages | 635,492 | Wikimedia API, 2026-12-06 |
| Ukrainian Wikisource pages | 424,567 | Wikimedia API |
| Arabic Wikisource pages | 94,971 | Wikimedia API |
| Persian Wikisource pages | 35,032 | Wikimedia API |
| Bengali Wikisource pages | 39,514 | Wikimedia API |
| Tamil Wikisource pages | 38,613 | Wikimedia API |
| Telugu Wikisource pages | 26,285 | Wikimedia API |
| Gujarati Wikisource pages | 66,632 | Wikimedia API |
| Malayalam Wikisource pages | 20,870 | Wikimedia API |
| Sanskrit Wikisource pages | 20,457 | Wikimedia API |
| Urdu Wikisource pages | 11,920 | Wikimedia API |
| Hindi Wikisource pages | 6,047 | Wikimedia API |
| Kannada Wikisource pages | 1,560 | Wikimedia API |
| Korean Wikisource pages | 25,621 | Wikimedia API |
| Vietnamese Wikisource pages | 19,131 | Wikimedia API |
| Indonesian Wikisource pages | 14,590 | Wikimedia API |
| Malay Wikisource pages | 1,368 | Wikimedia API |
| Turkish Wikisource pages | 20,207 | Wikimedia API |
| Czech Wikisource pages | 63,383 | Wikimedia API |
| Hungarian Wikisource pages | 21,823 | Wikimedia API |
| Romanian Wikisource pages | 15,919 | Wikimedia API |
| Bulgarian Wikisource pages | 2,344 | Wikimedia API |
| Dutch Wikisource pages | 22,491 | Wikimedia API |
| Swedish Wikisource pages | 32,873 | Wikimedia API |
| Danish Wikisource pages | 4,067 | Wikimedia API |
| Catalan Wikisource pages | 10,522 | Wikimedia API |
| Greek Wikisource pages | 12,947 | Wikimedia API |
| Belarusian Wikisource pages | 32,985 | Wikimedia API |
| Ganjoor poets / poems | 247 / 140,017 | `ganjoor-data` README, generated 2026-12-02 |
| Ganjoor recitations | 31,295 | `api/audio/published` pagination, 2026-12-06 |
| OpenITI unique titles / files / authors | 9,108 / 14,107 / ~3,600 | release `2025.1.9` |
| OpenITI Arabic texts / titles | 13,320 / 8,755 | release `2025.1.9` |
| OpenITI Persian texts | 354 | release `2025.1.9` |
| Perseus/Scaife works / editions | 2,699 / 3,860 | Scaife homepage, 2026-12-06 |
| Perseus/Scaife words | 85.9M | Scaife homepage |
| First1KGreek editions / authors | 1,201 / 320 | `catalog.json` |
| First1KGreek Greek / Latin words | 25.58M / 5.25M | `catalog.json` |
| GRETIL TEI files | 784 | `wujastyk/GRETIL-corpus`, 2026-12-06 |
| GRETIL CC BY-NC-SA / CC BY-SA files | 783 / 1 | computed from TEI headers |
| SARIT TEI texts | 89 | `wujastyk/SARIT-corpus` |
| SARIT CC BY-SA 4.0 / 3.0 / MIT | 61 / 27 / 1 | computed from TEI headers |
| MEK documents / audiobooks | 29,267 / 360 | MEK/OSZK, 2026-12-06 |
| Project Runeberg titles / pages | 6,203 / 3.52M | Runeberg timeline/Nordic Studies, end-2025 |
| Yiddish Book Center titles | 12,000+ | YBC site, 2026-12-06 |
| NLK digitized / old books / volumes | ~1.33M / 73,115 / 134,297 | NLK guide (2021 figures) |
| ITKC characters / images | ~370M / 473k | AKS description |
| Shamela books / pages / authors | 8,000 / 7M / 3,000 | Shamela homepage |
| Bichitra manuscript / printed pages | 47,520 / 91,637 | Bichitra homepage |
| Tamil TVA books | 2,631 | TVA FAQ |
| Granth Sanjeevani books / pages | 20,000+ / 25M | Granth Sanjeevani site |
| DLI `digitallibraryindia` items | 578,534 | archive.org advanced search |
| Vietnam NLV Han-Nom / Indochina / Sino-Nom | 5,280 / 1,157 / 1,965 | NLV information resources |
| Malay Concordance texts / words | 165 / 5.8M | MCP homepage |
| Domínio Público total / texts / sounds | 189,982 / 174,376 / 2,493 | Wikipedia/statistics, 2025 |
| CELT documents / words | 1,354 / 16M | CELT homepage |
| LibriVox works / completed / non-English / languages | 21,955 / 20,648 / 2,738 / 49 | LibriVox statistics, 2026-12-06 |
| LibriVox archive.org items | 22,002 | archive.org |
| Project Madurai work numbers / rows | ~1,023 / 1,163 | computed from `pmworks.html` |

## Appendix B — verified endpoints and commands

```sh
# Wikisource counts
curl -sS 'https://ru.wikisource.org/w/api.php?action=query&meta=siteinfo&siprop=statistics&format=json'

# Wikisource EPUB export (tested; 4.35 MB for a Russian novel)
curl -sSL 'https://ws-export.wmcloud.org/?lang=ru&format=epub&page=<url-encoded-page-title>' -o book.epub

# Ganjoor catalogue / audio
curl -sS 'https://api.ganjoor.net/api/ganjoor/poets'
curl -sS 'https://api.ganjoor.net/api/ganjoor/poem/2623/recitations'
# repeat PageNumber=1,2,... until a page returns fewer than 1000 records
curl -sS 'https://api.ganjoor.net/api/audio/published?PageNumber=1&PageSize=1000'

# First1KGreek catalogue
curl -sSL 'https://raw.githubusercontent.com/OpenGreekAndLatin/First1KGreek/master/catalog.json'

# Perseus licences / counts
curl -sS 'https://api.github.com/repos/PerseusDL/canonical-greekLit'
curl -sS 'https://api.github.com/repos/PerseusDL/canonical-latinLit'
curl -sS 'https://api.github.com/repos/OpenGreekAndLatin/First1KGreek'

# OpenITI release
curl -sSL 'https://raw.githubusercontent.com/OpenITI/RELEASE/master/README.md'

# GRETIL / SARIT licence distribution (after downloading the repos)
grep -h -o -i 'https\?://creativecommons.org/licenses/[a-z-]*/[0-9.]*' gretil/*.xml | sort | uniq -c
grep -h -o -i 'https\?://creativecommons.org/licenses/[a-z-]*/[0-9.]*' sarit/*.xml | sort | uniq -c

# MEK metadata / OAI (OAI returned 502 during testing)
curl -sSL 'https://mek.oszk.hu/html/export.html'
curl -sSL 'https://mek.oszk.hu/cgi-bin/MEKOAI/oai.cgi?verb=Identify'

# LibriVox per-language counts
curl -sS 'https://archive.org/advancedsearch.php?q=collection%3Alibrivoxaudio+AND+language%3Arus&fl%5B%5D=identifier&rows=0&output=json'

# Project Madurai table
curl -sSL 'https://projectmadurai.org/pmworks.html'
```

## Appendix C — exact licence/terms quotes worth preserving

- **Wikisource:** “Source texts on Wikisource are in the public domain by policy. Wikisource transcriptions and contributor edits are dual-licensed under CC BY-SA 4.0 and the GNU Free Documentation License.” (Wikimedia Enterprise project-data page; Wikimedia Terms of Use.)
- **Ganjoor audio:** “By submitting your recitation to Ganjoor, you accept that your work may be reused without restriction and freely, in both free and commercial works. The only condition required by Ganjoor is naming the reciter and the original source.” (Translation of `ava.ganjoor.net/about`.)
- **Ganjoor text:** “لزوماً خیر!” (“not necessarily!”) in answer to whether Ganjoor data are copyright-free; the FAQ says Ganjoor has not independently verified the rights and that users must investigate each work.
- **OpenITI:** “OpenITI releases are published under the CC BY-NC-SA 4.0 license.” (KITAB documentation; Zenodo record `2025.1.9`.)
- **GRETIL:** 783 of 784 TEI headers point to `https://creativecommons.org/licenses/by-nc-sa/4.0`; one points to `by-sa/4.0`.
- **Perseus 4:** “Any commercial use or publication without authorization is strictly prohibited.” (Perseus copyright page.)
- **CELT:** “Our texts may not be used for commercial gain unless you get in touch with us and receive express written permission to do so.” (CELT FAQ.)
- **PHI:** “I agree to use this web site only for personal study and not to make copies except for my personal use under ‘Fair Use’ principles of Copyright law.” (PHI click-through.)
- **ФЭБ:** “Коммерческое использование запрещено.” (“Commercial use prohibited.”)
- **Tamil Virtual Academy:** “Can I redistribute the e-books of Tamil Virtual Academy Programmes commercially? No. You may use the e-books ... for learning Tamil language.” (TVA FAQ.)
- **Granth Sanjeevani:** “Download is strictly Dis-allowed.” (Copyright & takedown policy.)
- **Bichitra:** “সর্বস্বত্ব সংরক্ষিত” (“All rights reserved”), SCTR, Jadavpur University.
- **Hindawi:** “جميع الحقوق محفوظة لمؤسسة هنداوي” (“All rights reserved to Hindawi Foundation”).
- **TVVN:** “© 2021 tvvn.org. All rights reserved.”
- **Project Madurai:** “Distribution of the etext collections of Project Madurai by third parties is permitted, provided the header page containing the Project Logo and credit acknowledgements are kept intact. Please contact the Project Coordinators before online distribution.”
- **Latin Library:** “The texts are presented merely for ease of on-line reading or for downloading for personal or educational use.” It says it has taken precautions that the texts are PD, but grants no commercial licence.
- **Runeberg:** “When they have been dead for more than 70 years, the copyright expires, and we are free to publish their works.” It is life+70, not a worldwide US-PD statement for all titles.
- **Yiddish Book Center:** “More than 12,000 Yiddish titles available to read online or download free of charge.” Free access is not a per-work PD/CC statement.

---

*End of report. No app source, tests, docs site, or git state were changed.*
