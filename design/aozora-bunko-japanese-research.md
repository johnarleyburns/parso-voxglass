# Aozora Bunko (Japanese) — direct-library research

**Status:** research only. I added only this report; I did not modify app source, tests, docs-site, or git state. The working tree also contains unrelated concurrent changes (`.regen/` and `LitteratureAudioCatalog.swift`) that I did not touch.

**Checked:** 2026-12-05 UTC (live site, official CSV snapshot dated 2026-08-21). Counts drift as Aozora publishes works.

**Repo contract read first:** `README.md` (direct-library contract, priority order, 16-language UI), `CLAUDE.md` (“Adding a content source — privacy policy is mandatory”, Swift 6, physical-device-first), and the existing direct-library work in `LitteratureAudioCatalog.swift`, `WolneLekturyCatalog.swift`, `LiberLiberCatalog.swift`, `MergedSearchRanker.swift`, `DiscoverView.swift`, and `LibraryRepository.swift`.

---

## Bottom line

Aozora Bunko (青空文庫) is technically straightforward to integrate, but it is **a text library, not an audiobook library**. It has no official API and no official EPUB. The useful source of truth is the official CSV catalogue plus each work’s stable “図書カード” page and its XHTML file. A bundled index plus live per-work XHTML fetch fits Voxglass’s `Read with AI`/direct-library architecture cleanly.

The rights position is better than Litteratureaudio’s but needs precision:

- Aozora’s top page says **17,840 works: 17,352 with copyright expired (“著作権なし”) and 488 with copyright remaining, including permission/CC works (“著作権あり”)**.
- The 17,352 figure is **public domain in Japan**, not automatically worldwide. Aozora’s own guidance says Japanese terms changed from life+50 to life+70 in 2018, but works whose 50-year term had already expired were not revived. **4,456** of the 17,352 works have a contributor who died in **1956–1967**; those are PD in Japan but remain in copyright in life+70 countries until 2027–2038.
- Of the 17,352 Japan-PD works, **12,877** are on the Aozora main server and have every listed contributor dead by **1955** (worldwide-safe under life+70 as of 2026). **12,398** of those have no translator; **479** are translations.
- The 488 “著作権あり” works are not a single licence bucket. **282** are hosted on the Aozora main server (of which 264 HTML files: 195 CC BY, 5 CC BY-SA, 15 CC BY-ND, 42 CC BY-NC-ND, 6 CC BY-NC, 1 no machine-readable licence, and 18 text-ZIP-only unchecked), **100** are external link-only pages (60 no licence, 30 dead/unreachable, 6 CC BY, 1 CC BY-SA, 3 no HTML), and **106** have no file at all. Exclude all 488 from v1.
- Aozora has **no audio**. The only meaningful Japanese public-domain audio is LibriVox’s **37 Japanese items / 97.7 hours**, which Voxglass already exposes through its LibriVox source. Do not duplicate it inside Aozora.

**Recommendation:** ship **Aozora Bunko Books only** as a text-only direct library, gated on the existing picker id `jpn`, using a bundled index of **12,409** worldwide-safe non-translation works and live XHTML → `.voxtext` conversion. Make the text-only exception explicit in the direct-library contract, mirroring the Litteratureaudio audio-only exception. Defer the 4,456 Japan-only cohort, the 488 copyright/permission works, and the 479 translations until counsel clears the translation/wartime-extension question. Do not build an “Aozora Bunko Audiobooks” stream.

The realistic v1 impact is **≈12,400 Aozora works** (≈12,430 including the 21 Japanese Gutenberg editions), not the README’s 17,373 planning number. That is still roughly 590× the 21 Japanese Gutenberg EPUBs currently available.

---

## 1. Source/API reality

### Host, robots, and rate limits

| Check | Result |
|---|---|
| Host / server | `https://www.aozora.gr.jp/` — nginx, static HTML/ZIP, no Cloudflare/CDN interstitial observed. |
| `robots.txt` | Only named crawlers: `Slurp` crawl-delay 20, `msnbot` 3000, `baiduspider` 3000. **No wildcard `Disallow`** for the catalogue or file paths. Still be polite; robots is not a licence to hammer the site. |
| Rate limiting | No `RateLimit-*`, `Retry-After`, or 429 observed across the research requests (including several hundred HTML fetches at low concurrency). Do not assume unlimited. Use a descriptive User-Agent, 2–3 concurrent requests for generation, 0.2–0.5 s delay, caching, and backoff on 5xx/timeouts. |
| Caching headers | `ETag`, `Last-Modified`, `Accept-Ranges: bytes`, no `Cache-Control`. Conditional GET works; persist ETag/Last-Modified if caching source pages. |
| Tracking | Aozora pages are ordinary static pages; no analytics/AdSense observed in the work/card pages used here. The app should still use URLSession only; no WebView. |
| Official API? | **None.** Aozora documents CSV/index pages, not an API. |
| Unofficial API | The old aozorahack API host (`www.aozorahack.net`) **did not resolve** on 2026-12-05. Do not depend on it. `aozorahack.org` is a GitHub Pages project site, not an API. |
| Bulk access | The official CSV is the intended bulk route. The FAQ points to GitHub mirrors, but the official mirror currently 404s (below). |

### Endpoint map (verified live)

| Endpoint | Status / shape | Use |
|---|---|---|
| `GET https://www.aozora.gr.jp/` | 200; UTF-8; top-page count `収録作品数：17840（著作権なし：17352、著作権あり：488）`. | Human-facing counts only; do not scrape. |
| `GET https://www.aozora.gr.jp/index_pages/index_top.html` | 200; **EUC-JP** (meta `charset=euc-jp`); “総合インデックス” for published and in-progress works. | Human index; not the app source. |
| `GET .../index_pages/index_all.html` | 200; EUC-JP; all-author index. | Human index. |
| `GET .../index_pages/person_*.html` | 200; EUC-JP; author pages. | Human index. |
| `GET .../index_pages/sakuhin_*.html` | 200; UTF-8 (meta `charset=utf-8`); work lists in 50-item pages. | Human index. |
| `GET .../index_pages/list_person_all_extended_utf8.zip` | 200; `application/zip`; **2,092,746 bytes**; contains `list_person_all_extended_utf8.csv` (**17,161,785 bytes**, 55 columns, 19,502 person-work rows). `Last-Modified: 2026-08-21 17:59:41 GMT`. | **Primary catalogue source.** |
| `GET .../index_pages/list_person_all_utf8.zip` | 200; `application/zip`; 651,331 bytes; 14-column CSV (4,912,303 bytes), includes `状態` = 公開 for all 19,502 rows. | Smaller status/attribution companion; extended CSV is richer. |
| `GET https://www.aozora.gr.jp/cards/{personID}/card{workID}.html` | 200; `text/html`; observed **Shift_JIS**; stable by FAQ (person ID + work ID); links to all file formats. | Stable per-work landing page; use to resolve current file URLs and to show source/attribution. |
| `GET https://www.aozora.gr.jp/cards/{personID}/files/{workID}_{serial}.html` | 200; `text/html`; observed **Shift_JIS** (XHTML 1.1). The numeric suffix changes when the file is updated. | Work text for parsing. |
| `GET https://www.aozora.gr.jp/cards/{personID}/files/{workID}_ruby_{serial}.zip` | 200; `application/zip`; Shift_JIS text with Aozora notation. | Fallback only; XHTML is easier and already has ruby/gaiji resolved. |
| `GET https://www.aozora.gr.jp/annotation/` | 200; Aozora notation specification; CC BY 4.0. | Parser reference, not runtime. |
| `GET https://www.aozora.gr.jp/guide/kijyunn.html` | 200; “青空文庫収録ファイルの取り扱い規準”. | Rights/attribution terms. |
| `GET .../guide/roudoku.html` | 200; “青空文庫収録ファイルの朗読配信について”. | Reading/audio/TTS rights. |
| `GET .../guide/shuuroku.html` | 200; submission policy for permission/copyright works. | Explains CC/permission works. |
| `GET .../guide/linkkijyunn.html` | 200; link policy. | Direct links allowed for PD/freely usable works; external copyright works need the rights holder. |
| `GET .../guide/aozora_bunko_faq.html` | 200; FAQ (Shift_JIS). | Copyright, translation, wartime-extension warnings. |
| `GET .../shiryo_pdlocked.html` | 200; list of authors whose term was extended. | Explains 1968→2039 and non-revival. |

**Encoding:** the catalogue CSV is UTF-8 with BOM; index pages are mixed EUC-JP/UTF-8; card/work XHTML is predominantly Shift_JIS (19,222 of 19,502 HTML rows) with 61 UTF-8 rows; text ZIPs are 19,185 Shift_JIS / 10 UTF-8 rows. Decode CP932 with a UTF-8 fallback and inspect the HTML/XML declaration or BOM; do not trust the HTTP `Content-Type` (it often omits `charset`).

**Worked examples:**

```sh
curl -sS -A 'Voxglass/1.1 (iOS; Aozora Bunko research)' \
  'https://www.aozora.gr.jp/index_pages/list_person_all_extended_utf8.zip' \
  -o /tmp/aozora-list.zip

curl -sS -A 'Voxglass/1.1 (iOS; Aozora Bunko research)' \
  'https://www.aozora.gr.jp/cards/000148/card752.html' \
  -o /tmp/card752.html

curl -sS -A 'Voxglass/1.1 (iOS; Aozora Bunko research)' \
  'https://www.aozora.gr.jp/cards/000148/files/752_14964.html' \
  -o /tmp/752_14964.html
```

### Official API? GitHub mirrors, Hugging Face, Internet Archive, EPUB

| Source | Result | Use |
|---|---|---|
| Official API | **None.** | No. |
| `github.com/aozorabunko/aozorabunko` | **404** on 2026-12-05, despite the FAQ still naming it. | Do not depend on it. |
| `github.com/aozorahack/aozorabunko_text` | 200; 17,436 `.txt` files; last commit **2023-03-22**; README says it includes copyright-remaining files. | Stale; mixed rights; not a production source. |
| `github.com/takahashim/aozorabunko_html` | Last push 2023-03-22; HTML mirror (~289 MB). | Stale mirror; not official. |
| `github.com/P4suta/aozorabunko_text` | Updated 2026-11-23; third-party UTF-8 text mirror (~286 MB). | Unverified/rehosted; not a rights source. |
| Hugging Face | e.g. `globis-university/aozorabunko-clean` (tagged CC BY 4.0, JSON, 10K–100K rows, last modified 2023-10-27), `ohtaman/aozora` (parquet), `geniacllm/aozora_bunko` (CC BY 4.0, JSON). | Derived ML corpora; their dataset licence does not establish rights in every underlying work. Do not bundle. |
| Internet Archive `collection:aozorabunko` | 4,000 items; 2011 Voyager Japan deposit; many have EPUB/PDF/DjVu derivatives. | Not the official/current catalogue; do not use as the text source. |
| Official EPUB | **None.** Cards offer text ZIP, XHTML/HTML, and legacy `.ebk` for some works; no EPUB download. | Convert XHTML directly to `.voxtext`; no EPUB round-trip. |
| Third-party EPUB | AozoraEpub3 (converter), BOOK☆WALKER (account required; its EPUBs carry BOOK☆WALKER logo/redistribution restrictions), Internet Archive derivatives. | Not suitable for Voxglass. |

**Conclusion:** use the official CSV for the bundled index and the official card/XHTML for live text. Do not build on GitHub/Hugging Face mirrors or Internet Archive’s Aozora derivatives.

### Aozora XHTML structure

A typical work file is XHTML 1.1:

- `div.metadata` → `h1.title`, `h2.author` (drop from body);
- `div.main_text` → prose, with `<br />` line breaks;
- `h3 class="o-midashi"` / `h4 class="naka-midashi"` / `h5 class="ko-midashi"` → section headings;
- `<ruby><rb>親譲</rb><rp>（</rp><rt>おやゆず</rt><rp>）</rp></ruby>` → ruby;
- `<span class="notes">［＃改ページ］</span>` / `［＃「…」は底本では「…」］` → editorial notes;
- `<img class="gaiji" src="../../../gaiji/…png" alt="※(「てへん＋劣」、第3水準1-84-77)" />` → external-character images;
- `<img class="illustration" … alt="挿絵１" />` for some works;
- `div.bibliographical_information` → 底本, publisher, inputter, proofreader, dates, Aozora provenance;
- `div.notation_notes` → notation notes;
- `div.after_text` → translation/provenance/licence block for permission/CC works.

`坊っちゃん` has 3,042 `<ruby>` elements and no images. `こころ` has 3 `h3` parts, **110 `h4` sections**, 4,567 ruby elements, 4 gaiji images, and 5 `span.notes`. `注文の多い料理店` has 57 ruby elements and no images. Aozora’s XHTML is horizontal by default; the source is designed with vertical layout in mind, but there is no `writing-mode` in the files. Vertical display is a reader-side CSS feature, not source markup.

---

## 2. Catalogue size

Snapshot: official extended CSV `list_person_all_extended_utf8.csv`, 19,502 person-work rows, 17,840 unique work IDs, 1,335 person IDs, generated 2026-08-21. Top-page counts on 2026-12-05 agree: 17,840 / 17,352 / 488.

### Raw counts

| Measure | Count |
|---|---:|
| Unique works | **17,840** |
| Person-work rows | 19,502 |
| Unique persons | 1,335 |
| Works with copyright flag `なし` (Japan PD) | **17,352** |
| Works with copyright flag `あり` (copyright/permission) | **488** |
| Works with an XHTML/HTML URL | 17,710 |
| Works with a text ZIP URL | 17,665 |
| Works with either file | **17,731** |
| Works with both | 17,644 |
| Works with no file URL | 109 |
| PD works with either file | 17,349 |
| PD works with no file | 3 (`更級日記`, `みだれ髪（昭和8年）`, `みだれ髪（明治34年）`) |
| PD works on the Aozora main server | **17,345** |
| PD works linked to an external host | 7 (`実語教`, `更級日記`, `著作権法`, `春と修羅`, `源氏物語`, `みだれ髪` ×2) |
| Copyright-flag works with either file | 382 |
| Copyright-flag works on the Aozora main server | 282 |
| Copyright-flag works linked externally | 100 |
| Copyright-flag works with no file | 106 |

There is no illustration role in the CSV; roles are only 著者 (18,304 rows), 翻訳者 (1,148), 校訂者 (28), 編者 (16), その他 (6). The catalogue is work-level, not book-level: it includes novels, short stories, essays, poems, letters, laws, and serialized episodes.

CSV consistency check: no `作品著作権フラグ == なし` work has a contributor marked `人物著作権フラグ == あり`. The work-level flag is the first filter, but the contributor death-year filter is still required for worldwide PD.

### Rights cohorts (the number that matters)

| Cohort | Count | Meaning |
|---|---:|---|
| Japan-PD, all contributors dead ≤1955, main server | **12,877** | Worldwide-safe under life+70 as of 2026. |
| — of which no translator | **12,398** | Conservative v1 core. |
| — of which translations | **479** | Translator died ≤1955; wartime-extension review needed. |
| — translations with translator death ≤1945 | **343** | Safe even with the ~10-year 戦時加算, if the translator is from an Allied country. Includes 56 `源氏物語` records (与謝野晶子, d. 1942). |
| — translations with translator death 1946–1955 | **132** | Need individual 戦時加算 review. |
| — translations with missing translator death | 4 | Exclude. |
| Japan-PD, contributor death 1956–1967, main server | **4,456** | PD in Japan; not life+70 until 2027–2038. |
| Japan-PD, no contributor death date, main server | 12 | 11 ancient/government works are treated as PD (confirm the Ministry of Education pamphlets with counsel); `長瀬金平` (b. 1885, death unknown) is not safe. |
| Copyright flag `あり` | 488 | Excluded from v1. |

The three main-server cohorts partition the 17,345 PD main-server works: 12,877 + 4,456 + 12. The other 7 PD works are external links and are excluded.

**Recommended v1 catalogue = 12,409 works:** 12,398 non-translation works + 11 ancient/government works with no death date (`土佐日記`, `隋書倭国伝`, `宋書倭国伝`, `魏志倭人伝`, `後漢書倭伝`, `日本国憲法` ×2, `大日本帝国憲法`, `警察官職務執行法`, `新憲法の解説`, `あたらしい憲法のはなし`). All have an XHTML file on the main server.

**If counsel clears the low-risk translations:** add the 343 translations with translator death ≤1945 → **12,752 works**. If counsel clears all 479 translations → **12,888 works**. Do not silently include translations; the CSV does not encode translator nationality or 戦時加算.

The 11 no-death allowlist needs a one-line comment in the generator; it is a rights exception, not a heuristic. `長瀬金平` is excluded because the only data is “born 1885” with no death date.

### Dedupe: do not use title-only dedupe

Across the full catalogue, a naive title+author dedupe collapses **438 `銭形平次捕物控` records** (serialized episodes), **121 `手紙` records** (individual letters), and **57 `源氏物語` records** into one row each. That is wrong: Aozora treats each as a separate work record, and users may want the individual episode/letter/chapter.

There are genuine alternate editions:
- `銀河鉄道の夜` has 4 records (different 底本 / 新字旧仮名 / 旧字旧仮名);
- `地獄変`, `杜子春`, `戯作三昧`, `羅生門`, `舞姫`, `高瀬舟` each have 2–3 editions;
- a conservative same-title/same-author/same-subtitle/same-first-appearance dedupe would remove about **230 records** from the 12,409 set, giving ~12,179.

That heuristic is still unsafe: it would merge 26 same-titled 中原中也 poems and 16 same-titled 伊藤野枝 letters. **Recommendation:** treat the 12,409 work IDs as the importable catalogue; label editions in the preview (文字遣い種別 / 底本) and let the user choose. Do not auto-dedupe by title in v1. The “realistic unique-work count” is therefore **≈12,400 importable works**, not 17,352; a bibliographic title count is not derivable from the CSV without false merges.

### Works with illustrations

There is **no aggregate illustration count** in the official CSV, and images are not a separate catalogue field. Aozora’s XHTML does sometimes embed illustrations:

- A random sample of **120 v1-eligible non-translation works** found **1 work (0.8%)** with `<img class="illustration">` (`旅客機事件`).
- Among 330 reachable copyright-flag works (excluded from v1), **111 (34%)** had illustration images, concentrated in 大久保ゆう’s children’s/Sherlock translations (e.g. `赤毛連盟` has 10, `あのときの王子くん` 47, `アリスはふしぎの国で` 42).
- The text mirror/Aozora text ZIPs strip images; the CSV has no illustrator role. Some original editions had illustrations, but Aozora does not catalogue them as a separate work type.

**Practical answer:** the v1 set is effectively text-only; expect only a small minority with embedded images. Drop `<img class="illustration">` in v1 (no image caching, no image rights, no broken TTS alt text), warn that images were omitted, and use generated typographic covers (`CoverPlate`) rather than source images. Do not claim “illustrated editions.”

### Works with audio

**Aozora has no audio catalogue.** The only meaningful Japanese public-domain audio is LibriVox:

- `collection:librivoxaudio AND language:jpn` on archive.org: **37 items**, **97.7 hours** total.
- 26+ of 37 are read by `ekzemplaro`; 2 by `kaseumin`; 1 by `Uchida Masatomo`; the rest are group/other. Single-narrator dominance and volunteer quality; no systematic quality score.
- Median duration 1 h 52 min; longest `明暗` 16 h 39 min; shortest `コーカサスの禿鷹` 13 min.
- Archive metadata carries `licenseurl: http://creativecommons.org/publicdomain/mark/1.0/`; formats include 64/128 kbps MP3.
- **25 of 37** have an exact Japanese-title match in the Aozora PD catalogue; this is title-only, not author-verified (e.g. `蒲団` also matches a different author). The rest are romanized/variant titles or not in Aozora.

This is already the existing LibriVox Japanese source. See §4.

---

## 3. Licensing

This section is provider research and site-text interpretation, **not legal advice**. Worldwide distribution needs counsel, especially for translations and the 1956–1967 cohort.

### What Aozora says (exact rules)

From `guide/kijyunn.html` (“青空文庫収録ファイルの取り扱い規準”, revised 2022-01-01):

- **Copyright-expired works:** “ファイルは、有償・無償であるかを問わず、自由に複製・再配布・共有することができます。また、ファイルを元に、実演・口述・翻案など自由に活用することもできます。” — free copy/redistribute/share, and free performance, recitation, adaptation. No payment or permission required.
- **Copyright-remaining works:** “私的使用の範囲を越える利用および複製・再配布は、著作権者の許しがない限り、できません。” — beyond private use, permission is required. If a CC licence is noted on the card/file/author page, use is allowed within that licence.
- **Translations:** “翻訳された作品では、書いた人に加え、訳した人にも著作権が生じます。書いた人の権利が切れていても、訳した人の権利が生きていれば、その作品は「著作権の切れていない作品」に該当します。” — both author and translator rights matter.
- **Attribution:** Aozora **requests** that title, author, translator, 底本, inputter, proofreader, dates, and the “青空文庫作成ファイル” provenance not be removed. This is a request, not an additional licence condition, but Voxglass should comply.
- **Data:** the card/index CSV (“書架情報”) is provided under **CC BY 4.0**. The work manual is CC BY-NC 4.0; the annotation list is CC BY 4.0.
- **Name:** “青空文庫” may be used freely as a source indication and as a general name for public domain; it does not imply Aozora’s endorsement.

From `guide/roudoku.html`:

- For copyright-expired works, reading/recording is allowed **without prior permission, paid or free**.
- For copyright-remaining works, CC-licensed works may be used under the CC terms.
- This covers TTS/Read with AI for the PD subset. It does not grant rights to a narrator’s voice or to a third-party audio recording.

From `guide/shuuroku.html`:

- Aozora accepts copyright-remaining works only when the rights holder agrees; main-server permission works are expected to carry a CC licence.
- External link-only works may be on the rights holder’s server, and Aozora cannot grant permission for them.

From `guide/linkkijyunn.html`:

- Direct links to Aozora files are allowed for works whose copyright has expired or which are freely usable.
- For copyright-valid external files, ask the rights holder; Aozora cannot grant/deny permission. This is another reason to exclude the 100 external link-only works.

### Japan PD is not worldwide PD

Aozora’s FAQ says Japanese law is life+70 (formerly life+50), and translations require the translator’s and editor’s rights to have expired too. `shiryo_pdlocked.html` is explicit:

- The 2018 extension did **not** revive expired terms.
- Authors who died in **1967 or earlier** are not revived.
- An author who died in **1968** becomes PD on **2039-01-01** (the page’s example).

Therefore:

| Contributor death year | Japan | Life+70 countries (EU/UK/etc.) | Voxglass v1 |
|---|---|---|---|
| ≤1955 | PD | PD from 2026 or earlier | **Include** (non-translation core). |
| 1956–1967 | PD (term expired before 2018) | Still protected until 2027–2038 | **Defer**; re-run the index yearly. |
| ≥1968 | Protected | Protected | Exclude. |
| Missing | Case-by-case | Case-by-case | Only the 11 ancient/government allowlist. |

The 4,456 deferred works are the main gap between the README’s 17,352/17,373 planning number and a worldwide-safe v1. Re-running the generator each January will add cohorts as their life+70 terms expire (1956 deaths in 2027, …, 1967 deaths in 2038).

**US caveat:** works first published before 1930 can be PD in the US regardless of author death, while EU life+70 may still protect them. Voxglass ships worldwide without geofencing, so use the conservative life+70 filter rather than a US-only rule. Counsel should confirm the treatment of pre-1930 Japanese publications and any US formalities.

### The 488 copyright/permission works

Top page: 488 “著作権あり”. The CSV flag is `あり`; cards say `＊著作権存続＊`. The CSV does **not** contain the licence; it is in the file’s `after_text` block (e.g. `クリエイティブ・コモンズ 表示 2.1 日本`). I fetched the 361 HTML URLs (331 reachable; 30 dead) and classified them:

| Group | Count | Notes |
|---|---:|---|
| Main-server works with files | **282** | 264 HTML + 18 text-ZIP-only. |
| — CC BY | 195 | The sample uses CC BY 2.1 JP; parse the exact deed/version per file. |
| — CC BY-SA | 5 | Share-alike; adaptation review. |
| — CC BY-ND | 15 | No derivatives; TTS/format conversion may be a derivative. |
| — CC BY-NC-ND | 42 | Non-commercial + no derivatives. |
| — CC BY-NC | 6 | Non-commercial. |
| — no machine-readable licence in HTML | 1 | Treat as permission-only. |
| — text-ZIP-only, licence not checked | 18 | Treat as unknown. |
| External link-only works | **100** | 60 no licence, 30 dead/unreachable, 6 CC BY, 1 CC BY-SA, 3 no HTML. |
| No file at all | **106** | Not importable. |
| **Total** | **488** | Exclude all from v1. |

There are **201 CC BY + 6 CC BY-SA** works across the HTML set. A future rights-cleared subset could include the **195 main-server CC BY** works (and possibly the 5 BY-SA after a share-alike review), but not the 15 BY-ND, 42 BY-NC-ND, 6 BY-NC, 1 unknown, 18 unchecked, or the 100 external/unknown works. Do not treat the 488 as “all permission-only” or “all CC”; parse the file’s `after_text` if this subset is ever added.

Aozora’s FAQ says main-server copyright-remaining works “必ず CCL つき” (always carry a CC licence), but the observed 1 no-licence file and 18 zip-only files mean the generator must verify, not assume. The HTML `after_text` is the authoritative per-work licence location.

### Translation and 戦時加算

Aozora’s FAQ warns that translations can carry **戦時加算** (wartime addition, historically ~3,794 days ≈ 10.4 years) for rights holders from Allied countries. The CSV does not encode nationality or the extension.

- **479** PD-flag translations have all contributors dead ≤1955; by death year alone they look safe.
- **343** have translator death ≤1945; even with a ~10-year addition, they are PD by 2026. This subset includes 56 `源氏物語` records (与謝野晶子, d. 1942).
- **132** have translator death 1946–1955; 1946 + 70 + ~10 = 2026/2027, so these need individual review.
- **4** have a missing translator death; exclude.

For a zero-translation-risk v1, use the 12,409 non-translation set. For the larger catalogue, have counsel review the 343 (and then the 132) rather than assuming all 479 are safe.

### Attribution and copying requirements

For each imported work, preserve and display:

- Work title, subtitle, author(s), translator(s), 底本 (source edition), publisher, inputter, proofreader, publication/update dates.
- Source: **Aozora Bunko (青空文庫)**, work ID, and the stable card URL.
- Rights statement: “Public domain in Japan and life+70 countries” only for the vetted subset; for anything else, the exact CC licence/deed or “permission required.”
- Aozora’s provenance notice (“青空文庫作成ファイル” / volunteer input and proofreading) in the About/summary.
- The CSV/index attribution: “Bibliographic data from Aozora Bunko, CC BY 4.0.”

Do **not**:

- Copy the card’s `作品について` editorial prose into `Book.summary`; it is original commentary, not the work, and is not needed.
- Use the printed 底本’s cover or illustrations; Aozora does not license those images as a catalogue.
- Relicense the text as CC BY; PD text remains PD, and CC-licensed text keeps its original licence.
- Describe all Aozora files as “public domain.” The 488 copyright-flag works and the 4,456 Japan-only cohort are not worldwide PD.

### Voice/audio rights

- Aozora has **no recordings**, so there are no narrator/voice rights to clear for the text.
- TTS/Read with AI of a PD work is expressly within Aozora’s “実演・口述・翻案” allowance. For CC works, the CC terms govern; BY-ND/NC needs review.
- LibriVox recordings are separate: archive metadata uses CC Public Domain Mark 1.0; LibriVox dedicates its recordings to the public domain. They are already in Voxglass’s LibriVox source. Do not use Aozora text or LibriVox audio for voice cloning/TTS training; Voxglass only narrates locally.
- Do not imply that Aozora endorses Voxglass; the name is a source indication only.

### Jurisdiction / counsel checklist

1. Confirm the 12,409 non-translation set is PD in every market where Voxglass ships (life+70 plus any local extensions).
2. Confirm the 11 ancient/government works (especially the Ministry of Education works) are PD worldwide.
3. Decide whether to include the 343 low-risk translations; review 戦時加算 for the 132.
4. Confirm the 4,456 Japan-only cohort is excluded until its life+70 date (or geofenced, which Voxglass does not do).
5. Confirm that converting XHTML to `.voxtext` and TTS is a permitted adaptation for the PD set and does not trigger CC BY-ND/SA issues for any future CC subset.
6. Confirm the US pre-1930 rule does not create a conflict with the worldwide filter.
7. Retain the dated Aozora pages, CSV snapshot, filter script, and counts in the release record (`docs/CONTENT_RIGHTS_EVIDENCE.md`).

---

## 4. Audio: independent stream or text-only exception?

### LibriVox Japanese counts and quality

| Measure | Value |
|---|---:|
| LibriVox items with `language:jpn` | **37** |
| Total duration | **97.7 hours** |
| Median duration | 1 h 52 min |
| Longest | `明暗` 16 h 39 min |
| Shortest | `コーカサスの禿鷹` 13 min |
| Narrators | 26+ `ekzemplaro`; 2 `kaseumin`; 1 `Uchida Masatomo`; rest group/other |
| Ratings/reviews | One item (`こころ`) has 5/5 from 1 review; no systematic quality score |
| Rights | CC Public Domain Mark 1.0 |
| Formats | 64/128 kbps MP3 (archive.org derivatives) |
| Aozora title overlap | 25/37 exact Japanese-title matches in the Aozora PD catalogue; not author-verified |

Quality is volunteer LibriVox: generally intelligible, but one narrator dominates, some items are early-2010s recordings, and there is no professional QA. It is already exposed through the existing LibriVox catalogue and `All`; Voxglass does not need a second copy.

### Options

1. **Text-only Aozora direct library (recommended).** One `Books` stream, explicit contract exception. The existing LibriVox Japanese source already covers audio separately; do not pretend Aozora supplies it.
2. **Pair Aozora text with a separate LibriVox Japanese wrapper.** This would create an “Aozora + LibriVox” audio stream that is not Aozora, duplicate 37 items already in LibriVox, and require a second source label/attribution. It adds no catalogue and confuses provenance. Do not do it.
3. **Wait for a native Aozora audio provider.** There is none. Do not block the text library on audio.

### Contract wording

Litteratureaudio is being added as an **audio-only** exception. Aozora is the symmetric **text-only** exception. Amend `CLAUDE.md`/`README.md` direct-library contract to say, in effect:

> A direct library exposes the stream(s) its provider actually has. It must not invent an empty stream. If a provider is audio-only or text-only, name the exception in the source menu, keep that stream independent, include it in All when its language is enabled, and disclose the provider in the same PR. Cross-source tests must prove that a failure in one provider/stream does not empty the others.

Then Aozora can ship `Aozora Bunko Books` without a fake `Audiobooks` entry. The same PR should note that LibriVox Japanese remains a separate source.

---

## 5. Integration design

### Scope and files

Add:

- `Voxglass/Core/Catalog/AozoraBunkoCatalog.swift` — models, index loader, client, store, search, source gate, error types.
- `Voxglass/Core/ReadWithAI/AozoraXHTMLParser.swift` — pure parser/segmenter.
- `Voxglass/Core/ReadWithAI/AozoraTextImporter.swift` — writes `.voxtext` chapters and returns `ReadWithAIImport`.
- `Voxglass/Core/Resources/CuratedLists/aozora-bunko-works.json` — bundled index.
- `scripts/build_aozora_bunko_index.py` — release-time generator (matches `scripts/build_litteratureaudio_index.py`; a Swift tool is fine if preferred, but Python is simpler for CSV/death-date logic).
- `Voxglass/Features/Discover/AozoraBunkoBookPreview.swift` — preview/import sheet.
- `VoxglassTests/AozoraBunkoTests.swift` + `VoxglassTests/Fixtures/Aozora/` — fixtures.
- `VoxglassTests/AozoraXHTMLParserTests.swift` — parser fixtures (or one combined suite).

Do **not** add a new `SourceKind` for v1. Aozora is a local text book narrated by the system voice, i.e. the existing `.readWithAI` path. Adding `.aozoraBunko` would require updating every `kind == .readWithAI` check in playback, Watch transfer, voice selection, backup, and library filtering. Use `.readWithAI`, `Source.title = "Aozora Bunko"`, and `stableIdentifier = "aozora-<workID>"`. Update the `SourceKind.readWithAI` doc comment from “EPUB-derived text book” to “local text book” so Aozora is not misdescribed. Revisit a distinct badge only if the product later needs one.

### Model and source gate

```swift
public struct AozoraBunkoContributor: Codable, Equatable, Sendable {
    public var name: String
    public var reading: String?
    public var romanized: String?
    public var deathYear: Int?
}

public struct AozoraBunkoWork: Codable, Identifiable, Equatable, Sendable {
    public var workID: String
    public var title: String
    public var titleReading: String
    public var subtitle: String?
    public var authors: [AozoraBunkoContributor]
    public var translators: [AozoraBunkoContributor]
    public var cardURL: URL
    public var htmlURL: URL
    public var firstPublished: String?
    public var ndc: String?
    public var writingStyle: String?
    public var maxContributorDeathYear: Int?
    public var rights: AozoraBunkoRights

    public var id: String { "aozora:\(workID)" }
    public var languages: [String] { ["jpn"] }
    public var hasAudio: Bool { false }
    public var displayTitle: String { ... } // title + subtitle when present
    public var authorLine: String { ... }
}

public enum AozoraBunkoRights: String, Codable, Sendable {
    case publicDomainWorldwide = "pd-worldwide"
    // Future: case ccBy, ccBySa, permissionRequired
}

public enum AozoraBunkoSource {
    public static let languageID = "jpn" // existing LibriVox picker id
    public static func isEnabled(for selectedLanguages: Set<String>) -> Bool {
        selectedLanguages.isEmpty || selectedLanguages.contains(languageID)
    }
}
```

- `languages = ["jpn"]` so `MergedSearchRanker`’s `GutenbergLanguagePreference` matches the picker; `ReadWithAILanguage.canonicalCode` separately maps `jpn` to `ja` for voice selection.
- `AozoraBunkoSource.languageID = "jpn"`; do not gate on interface locale `ja` or on `jpn` vs `ja` confusion.
- No 16-language UI change is needed: Japanese is already a locale and a LibriVox book language (`LibriVoxLanguage(id: "jpn", languageCode: "ja", tokens: ["jpn", "Japanese"])`; `LibriVoxLanguageCounts["jpn"] == 37`).
- New menu/privacy strings still need all 16 locales; provider name stays untranslated.

### Bundled index vs live search

**Use a bundled index; no live search.** Aozora has no search API, and the official index pages are human HTML (EUC-JP/UTF-8) not a query endpoint. Fetching the 2.0 MB CSV ZIP / 17.2 MB CSV at runtime is wasteful and requires parsing 19,502 rows on device.

| Stream | Strategy |
|---|---|
| Search | Bundled `aozora-bunko-works.json` (12,409 records) for instant offline search. |
| Per-work text | Live `GET` of the card/XHTML on import; no runtime catalogue scrape. |
| Refresh | Release-time generator; commit a new snapshot. Show `generatedAt`/source in About or the source panel. |
| Offline | Imported `.voxtext` chapters are local; search works offline. Only first import needs network. |

If the owner later wants new works without an app update, add an optional “refresh catalogue” flow that downloads the CSV and caches it; do not make it the launch path. A hosted R2 snapshot is possible but adds a second privacy disclosure and maintenance burden; not v1.

**Index size:** 12,409 records is ~3.1 MB with minimal search fields, ~4.5–5 MB with readings/NDC/attribution fields, and ~6.9 MB if every extended CSV field is kept. A 3–5 MB JSON resource is acceptable; keep it compact and optionally gzip/inflate at load.

### Search

Add a pure `AozoraBunkoSearch.rank` (testable without network), following `WolneLekturySearch`/`LiberLiberSearch` but with Japanese fields:

- Search `title`, `titleReading`, `subtitle`, author names and readings, romanized author names, `firstPublished`, and `ndc`. Tokens must all match the haystack.
- Fold with NFKC (full-width/half-width), `GutenbergCatalogIndex.fold` for case/diacritics, then **katakana → hiragana** so `ボッチャン` and `ぼっちゃん` both find `坊っちゃん`. `GutenbergCatalogIndex.fold` alone does not convert kana.
- Rank exact title/reading > title prefix > title contains > author/reading > NDC/subjects, then title-reading order.
- Do not transliterate kanji to romaji at runtime; the CSV readings and romanized names cover common queries.
- Search is local and offline; there is no live Aozora search request.

### Index generator

Add `scripts/build_aozora_bunko_index.py` (Python is the v1 choice; a `Tools/AozoraBunkoIndex` Swift port is optional). Follow the Litteratureaudio generator pattern: cache under `/tmp/opencode/aozora-index-cache`, descriptive UA, no CI live fetch, print counts, commit the snapshot.

Steps:

1. Download `https://www.aozora.gr.jp/index_pages/list_person_all_extended_utf8.zip` with UA `Voxglass/1.1 (iOS; Aozora Bunko index)`; verify HTTP 200 and ZIP integrity.
2. Parse `list_person_all_extended_utf8.csv` as UTF-8 BOM with a real CSV parser (fields contain commas/quotes). Group rows by `作品ID`; keep all role rows.
3. Exclude unless `作品著作権フラグ == "なし"`.
4. Exclude unless the `XHTML/HTMLファイルURL` is `https://www.aozora.gr.jp/...` and ends in `.html`/`.htm` (main server only; no external link-only works).
5. Compute `maxContributorDeathYear` across 著者/翻訳者/校訂者/編者/その他. Exclude if missing or >1955, except the 11-work ancient/government allowlist. Exclude `長瀬金平` (missing death).
6. For the conservative v1, exclude any work with a 翻訳者. For the optional larger set, allow translations with translator death ≤1945 and mark them for counsel.
7. Normalize: NFC/NFKC text, trim, drop empty titles; build `title`, `titleReading`, `subtitle`, `authors`, `translators`, `cardURL`, `htmlURL`, `firstPublished`, `ndc`, `writingStyle`, `maxContributorDeathYear`, `rights = "pd-worldwide"`.
8. Validate: `count == len(works)`, all URLs `https://www.aozora.gr.jp/`, no external hosts, no translator in conservative mode, no `maxContributorDeathYear > 1955` outside the allowlist, no duplicate `workID`, no empty title/cardURL/htmlURL. Fail loudly.
9. Write `Voxglass/Core/Resources/CuratedLists/aozora-bunko-works.json` with a header:

```json
{
  "schema": 1,
  "generatedAt": "2026-12-05",
  "source": "https://www.aozora.gr.jp/index_pages/list_person_all_extended_utf8.zip",
  "sourceModified": "2026-08-21",
  "provider": "Aozora Bunko (青空文庫)",
  "rightsPolicy": "worldwide-pd-life70-no-translations",
  "count": 12409,
  "counts": {
    "totalWorks": 17840,
    "japanPd": 17352,
    "copyrightFlagged": 488,
    "eligible": 12409,
    "deferredJapanOnly": 4456,
    "translationsDeferred": 479,
    "noFile": 3
  },
  "works": [ ... ]
}
```

10. Print the counts and a short by-death-year/NDC summary. Add a `--check` mode that validates the committed snapshot and exits nonzero on drift; release tool only, never CI against the live site.

The 11-work allowlist and the translation policy must be explicit constants with comments; do not bury them in a broad “missing death means old” heuristic.

### XHTML parsing

Implement a small, deterministic tokenizer/parser in Core, not `NSAttributedString` HTML (WebKit/main-thread, may load resources) and not a regex-only strip (it will duplicate ruby and leak notes).

Requirements:

- **Decode** CP932 (Shift_JIS) with UTF-8 fallback; strip BOM; handle `&amp;`, `&quot;`, `&#...;`, `&nbsp;`.
- **Drop**: `head`, `script`, `style`, `div.metadata`, `div#contents`, `div.bibliographical_information`, `div.notation_notes`, `div.after_text` from the body (parse bibliography/licence separately).
- **Ruby**: keep the base text (`<rb>` or the text outside `<rt>`/`<rp>`); skip `<rt>` and `<rp>` so TTS does not read the kanji twice (`親譲（おやゆず）り` → `親譲り`). If a ruby element has no `<rb>`, keep its non-`rt`/`rp` text.
- **Gaiji**: `<img class="gaiji" … alt="※(...)">` → `※` (or a small Unicode map later). Never read the descriptive `alt` (“てへん＋劣…”) aloud.
- **Illustrations**: `<img class="illustration" …>` → drop entirely; record a warning `imagesOmitted`. Do not use `alt` (“挿絵１”) as prose.
- **Notes**: skip bracketed `span.notes` (`［＃…］`); if the note text contains `［＃改ページ］`, insert a paragraph break before skipping. Other bracketed notes (`［＃「…」は底本では…］`) are editorial; drop. If a `span.notes`/`warichu` block is an authorial 割注 rather than a bracketed editorial note, keep its text in parentheses; do not drop authored prose.
- **Headings**: capture `h3`/`h4`/`h5`; `h1`/`h2` are title/author metadata. Use the deepest repeated heading level for chapter splitting. Prefix parent headings so repeated “一” titles are unique: `上 先生と私 一`, not `一` 110 times.
- **Line breaks**: `<br>` → `\n`; collapse 3+ newlines to 2; trim leading/trailing full-width spaces per line; preserve paragraph boundaries.
- **Indentation**: ignore `div.jisage_*` CSS; keep the text. Do not insert indentation spaces into `.voxtext`.
- **Vertical writing**: no source marker; Aozora XHTML is horizontal. `.voxtext` is plain text; do not insert vertical control characters. A vertical reading view is a separate UI feature.
- **Chapter splitting**: `h3`/`h4`/`h5`; if none, one chapter. For `こころ`, split at `h4` → 110 chapters, each prefixed by its `h3` part. For `坊っちゃん`, split at `h4` → 11 chapters. For a short story/essay/poem, one chapter. If a work has only one huge chapter, optionally split at `［＃改ページ］` or a maximum character count at a paragraph boundary; do not split mid-sentence.
- **Uniqueness**: ensure chapter titles are unique; append `（2）` if a collision remains. `LibraryRepository.readWithAIChapters` reuses by title, so duplicates break reuse.
- **Bibliography**: parse `div.bibliographical_information` for 底本, publisher, inputter, proofreader, dates; append to `Book.summary`. Do not include it in the spoken text.
- **Licence/afterword**: parse `div.after_text` for `creativecommons.org/licenses/...` and “著作権” statements; only needed if a future CC subset is added. For v1 PD works, treat `after_text` as provenance/licence, not body. For a translation, check whether an afterword is part of the translated work before dropping it; v1 is non-translation, so this is deferred.
- **Warnings**: empty section, no prose, images omitted, gaiji replaced, malformed HTML. Surface a concise warning in preview; do not fail the whole book for one bad section.

**Do not generate EPUB.** Direct XHTML → sections → `.voxtext` is simpler, preserves chapter splitting, avoids ZipReader/OPF round-trips, and matches the existing Read with AI playback unit. An EPUB export tool can be added later for sharing, not for import.

### Import and attribution

`AozoraTextImporter.prepare` should:

1. Fetch the bundled `htmlURL`; on 404/410, fetch the stable `cardURL` and resolve the current `XHTML/HTMLファイルURL` (the serial suffix changes when Aozora updates a file). Fallback to the text ZIP only if HTML is unavailable (v1 eligible works all have HTML).
2. Parse into chapters; guard `!chapters.isEmpty` else throw `AozoraBunkoError.noReadableText`.
3. Write one UTF-8 `.voxtext` per chapter under `Application Support/ReadWithAI/<UUID>/chapter-00000.voxtext`, using the same durable-file pattern as `ReadWithAIImporter`.
4. Build `ReadWithAIImport`:

```swift
ReadWithAIImport(
    title: work.displayTitle,
    authors: work.authors.map(\.name),
    summary: attributionBlock(work, parsed),
    sourceTitle: "Aozora Bunko",
    sourceURL: work.cardURL,
    stableIdentifier: "aozora-\(work.workID)",
    language: "ja",
    isPending: true,
    chapters: chapters
)
```

5. Import via `libraryStore.importReadWithAI`. The content key becomes `read-with-ai:aozora-<workID>` (from `stableIdentifier`), which is reimport-stable and ASCII-safe. Do not use `ContentKey.normalize` on Japanese titles; it strips non-ASCII.
6. If an existing book is found, return it. Reimport currently replaces chapters only when the chapter-title list changes (`readWithAIChaptersChanged`); if Aozora updates text without changing headings, the old text remains. For v1, document this; optionally add a source revision/hash field later. Do not create a second book for an update.
7. `Book`: authors from 著者 (fallback localized “Unknown author”), narrators `[]`, `coverURL = nil`, `isPending = true`, summary attribution. Do not copy card prose or use source images.
8. Attribution block example:

```text
Aozora Bunko (青空文庫) — work 000752
Author: 夏目 漱石
Source edition: ちくま日本文学全集 夏目漱石 (筑摩書房, 1992)
Input: 真先芳秋; proofreading: 柳沢成雄
Public domain in Japan and life+70 countries.
https://www.aozora.gr.jp/cards/000148/card752.html
```

Use localized labels, but keep the provider name, work ID, and source URL verbatim. For translations, add `Translator: …` and do not put the translator in `Book.authors`.

**Why `.readWithAI`:** the playback engine, Watch transfer, voice picker, per-book language, backup, and `BookPageView` already treat `.readWithAI` as local `.voxtext` + system voice. A new `SourceKind` would require touching every one of those paths; not justified for v1. The source line in My Books is `Source.title = "Aozora Bunko"`; the badge says `READ WITH AI`, which is accurate.

### Read with AI language and per-book persistence

- `ReadWithAILanguage.canonicalCode("jpn") == "ja"` already exists (alias table). Add an explicit test for `jpn`, `ja`, `ja-JP`, `Japanese`.
- Set `ReadWithAIImport.language = "ja"` (not `jpn`) so the speech engine selects a Japanese voice. `AozoraBunkoWork.languages` stays `["jpn"]` for the book-language picker/ranker.
- `LibraryRepository.importReadWithAI` calls `ReadWithAIVoicePreferences.setLanguage(language, for: bookID)`, so the per-book language persists in `voxglass.readWithAI.language.byBook.v1`. Test it across reimport and relaunch.
- If no Japanese voice is installed, the existing missing-language voice UI should explain how to add one; do not silently fall back to the interface-language voice.
- The voice picker remains per book; changing the voice does not change the stored language.

### Duration handling

- `.voxtext` chapters get `ReadWithAIDurationEstimate.duration(for:)`, currently **14 characters/second** at 1×. Japanese TTS is slower; 14 cps will make the estimated book short and the remaining-time label optimistic.
- Recommend a language-aware rate: `ja` ≈ **7.0 cps** (calibrate with a 1–2 minute sample), other languages 14.0. Use the same function in:
  - `AozoraTextImporter` / `ReadWithAIImporter` when writing chapter durations;
  - `ReadWithAISpeechAudioEngine.load` for `estimatedDuration`;
  - `ReadWithAISpeechAudioEngine.characterOffset` / `time(forCharacterOffset:)` for progress;
  - `LibraryRepository.readWithAIChapters` fallback.
- Add `charactersPerSecond(languageCode:rate:)` or a `language` parameter; do not change only the import side, or progress and duration will disagree.
- If the owner does not want a cross-cutting estimate change, ship with the existing estimate and document that Japanese remaining time is approximate; the player’s progress is character-based and internally consistent. Do not probe a remote audio duration; there is no audio.
- Book total = sum of chapter estimates; `BookWithChapters.totalDuration` already returns nil if any chapter lacks a duration.

### Find menu, All, and UI

- `FindSourceFilter`: add `case aozoraText`; `SearchDestination`: add `aozoraText`.
- Menu entry in `DiscoverView.discoverCatalogMenu`:

```swift
if aozoraBunkoEnabled {
    Text("Aozora Bunko Books").tag(FindSourceFilter.aozoraText)
}
```

Keep the provider name untranslated; localize “Books” (Japanese: `青空文庫の本`). **Do not add `Aozora Bunko Audiobooks`.**
- `aozoraBunkoEnabled = AozoraBunkoSource.isEnabled(for: selectedLanguages)`.
- `All` starts an Aozora task with LibriVox/Gutenberg/Wolne/Liber/Litteratureaudio; `refreshCombinedResults` passes `aozoraBunko: aozoraResults`; `MergedSearchRanker` adds the parameter and loop.
- `MergedSearchCandidate`: add `.aozoraBunko(AozoraBunkoWork)`; `id = book.id` (`aozora:<workID>`); `isHumanNarrated = false`; `downloads = 0`; `languages = ["jpn"]`; UI metadata `AOZORA BUNKO · READ WITH AI`.
- Exclusive `.aozoraText`: search local index; `refreshAozoraOnlyResults` ranks only Aozora so its row is primary. No `promotingWolne` equivalent is needed.
- Add Aozora to `isSearchingCurrentSource`, `hasActiveCatalogResultsSurface`, `cancelSearchRequests`, `searchProgressLabel`, empty/error panels, and the task await/cancel group. Use a source-specific “Catalogue unavailable” panel with Retry for index decode failure; a per-work preview alert for fetch/parse failure. A failed Aozora fetch must not empty LibriVox/Gutenberg results.
- Language-change handler: if `!aozoraBunkoEnabled`, clear `aozoraResults` and reset `sourceFilter` if it is `.aozoraText`; mirror the existing Wolne/Liber/Litteratureaudio branches.
- `AppServices` inject `AozoraBunkoStore`; `VoxglassApp` exposes it in the environment.
- Preview sheet: title/author/translator, card/source link, rights line (“Public domain in Japan and life+70 countries” for v1), “Preview with Read with AI”; show preparation progress (“Downloading text…”, “Preparing chapters…”) and error/retry. There is no separate audio action.
- Library badge: `.readWithAI` → `READ WITH AI`; source detail line shows “Aozora Bunko”. `Book.summary` shows the attribution block in About.
- Search result row: metadata “AOZORA BUNKO · READ WITH AI”; do not show `hasAudio`.
- `MergedSearchRanker.titleCore`/`authorKey` are Latin-centric. Japanese titles fold but author keys won’t match LibriVox’s romaji (`夏目 漱石` vs `Sōseki Natsume`), so expect separate rows for the same work. Accept that in v1; do not globally rewrite `authorKey` without tests. A future `authorAliases`/romanized field could group them.

### Tests

Add `VoxglassTests/AozoraBunkoTests.swift` (fixture-based, no live network) and `VoxglassTests/AozoraXHTMLParserTests.swift` (or a combined suite):

1. `sourceOnlyEnablesForJapaneseOrAllLanguages`: `["jpn"]` and `[]` true; `["eng"]`, `["ita"]`, `["fre"]` false.
2. `catalogueWorkCarriesJapaneseMetadata`: `languages == ["jpn"]`, `hasAudio == false`, stable `id == "aozora:000752"`, content key `read-with-ai:aozora-000752`.
3. `indexDecodesAndSearchesLocally`: fixture with kanji title, kana reading, romaji author; search by title/author/reading/NDC.
4. `searchFoldsKanaAndWidth`: `ぼっちゃん` and `ボッチャン` find `坊っちゃん`; `なつめそうせき` finds `夏目 漱石`; full-width/half-width normalization.
5. `parserKeepsRubyBaseAndDropsReading`: `親譲（おやゆず）り` → `親譲り`, not duplicated.
6. `parserReplacesGaijiAndDropsNotes`: `img.gaiji` → `※`; `span.notes` removed; `［＃改ページ］` → paragraph break.
7. `parserSplitsKokoroAtH4WithUniqueTitles`: fixture excerpt with 3 `h3` + repeated `h4`; assert unique titles prefixed by part; `坊っちゃん` fixture → 11 chapters.
8. `parserHandlesNoHeadingsAsOneChapter`: essay/poem fixture.
9. `parserDecodesShiftJISAndUTF8`: two fixture encodings; malformed HTML falls back without crashing.
10. `cardParserResolvesCurrentXHTMLURLWhenBundledURLIs404`: URLProtocol stub returns card HTML with a new serial; assert import uses the resolved URL.
11. `importWritesVoxtextChaptersAndPersistsJapanese`: assert `.voxtext` files, `chapter.duration`, `ReadWithAIVoicePreferences.language == "ja"`, `Book.summary` contains “Aozora Bunko”, card URL, work ID; `coverURL == nil`; `isPending == true`.
12. `reimportReturnsSameBookWithoutDuplicate`: same stable work ID; chapter list stable.
13. `aozoraIndexFailureDoesNotAffectOtherSources`: Aozora empty/error; All still returns LibriVox/Gutenberg; and a LibriVox failure does not empty Aozora.
14. `rankerIncludesAozoraInAllAndFiltersByJapanese`: preferred `jpn` includes; `eng` excludes; `isHumanNarrated == false`; exclusive Aozora primary.
15. `FindTabContractTests`: menu contains `Aozora Bunko Books`; does not contain `Aozora Bunko Audiobooks`; `All` remains first; existing Wolne/Liber/Litteratureaudio assertions remain.
16. `privacyPolicyNamesAozoraBunko`: grep `docs/privacy.html`, every generated locale privacy page, `SettingsView`, and `Localizable.xcstrings`; fail if missing.
17. `ReadWithAILanguageTests`: add `jpn`/`ja`/`ja-JP` → `ja`.
18. `ReadWithAIDurationEstimateTests`: Japanese sample uses the calibrated cps; other languages unchanged.

Run `swift test` on macOS (Core tests are not in the Linux portable target). Use `URLProtocol` stubs like `WolneLekturyTests`; never hit the live site in tests. Add fixtures under `VoxglassTests/Fixtures/Aozora/` and include them in `project.yml`/SwiftPM resources if needed.

### Privacy-policy update (same PR, release blocker)

Aozora receives ordinary network information (IP address, request details) when Japanese is enabled and the user opens/imports a work. Search runs on the bundled index, so a search alone does not contact Aozora. It serves **text/XHTML only**; no audio, no account, no cookies/analytics.

Proposed English `docs/privacy.html`:

> Direct libraries: When Polish is enabled, Voxglass contacts Wolne Lektury; when Italian is enabled, it contacts Liber Liber; when French is enabled, it contacts Litteratureaudio; when Japanese is enabled, it contacts Aozora Bunko (aozora.gr.jp) when you open or import a Japanese text. Aozora Bunko catalogue search runs on-device. These providers receive the same ordinary network information described above.

Also update the preceding sentence to include “and the direct libraries named below” instead of implying only LibriVox/Gutenberg/Internet Archive. Apply the same correction to the first paragraph of the in-app `SettingsView` privacy block, which has the same inaccuracy.

Proposed in-app `SettingsView` sentence:

> Direct libraries: Voxglass contacts Wolne Lektury when Polish is enabled, Liber Liber when Italian is enabled, Litteratureaudio when French is enabled, and Aozora Bunko when Japanese is enabled, only when you search those live catalogues or open/import a work. Aozora Bunko is contacted only when you open or import a work; its catalogue search runs on-device. Those providers receive the ordinary network information needed to answer your request.

Files to update in the same change:

- `docs/privacy.html` and every generated `docs/<locale>/privacy.html`.
- `marketing/site-i18n/*.json` and `scripts/build_localized_site.py` (the generator now derives `AVAILABLE` from existing locale files; verify it does not delete locales before running it).
- `Voxglass/Features/Settings/SettingsView.swift` privacy copy.
- `Voxglass/Resources/Localizable.xcstrings` for all 16 locales; run `scripts/sync_localization_catalogs.sh` after adding the SwiftUI literals. Per `CLAUDE.md`, new catalog entries must be populated as `translated`.
- Bump the privacy “Last updated” date.
- `docs/CONTENT_RIGHTS_EVIDENCE.md`: add Aozora’s dated quotes, the 12,409/4,456/488/479 counts, the filter policy, and the CC/permission exclusions.
- `CLAUDE.md` App Review external-services notes: add Aozora Bunko (text; public domain in Japan and life+70 countries for the vetted subset).
- `README.md` direct-libraries/roadmap: record the text-only exception and the 12,409 count when shipped.
- Inspect `PrivacyInfo.xcprivacy`; no new required-reason API is expected.

**Current-tree warning:** `SettingsView` already names Litteratureaudio, but the `Localizable.xcstrings` direct-libraries key still lists only Wolne Lektury/Liber Liber (checked 2026-12-05). Do not copy that mismatch into Aozora; run the sync and verify all 16 locales actually contain the new sentence.

### Rollout sequence

1. **Rights decision (blocking):** owner/counsel approve the 12,409 non-translation worldwide-PD filter and the text-only contract exception. Decide whether to include the 343 low-risk translations (→12,752) or all 479 (→12,888) after review.
2. **Index generator + snapshot:** implement the filter, generate JSON, validate counts/URLs/rights, commit a fixture. No UI yet.
3. **Parser/importer + tests:** XHTML tokenizer, ruby/gaiji/notes/headings, `.voxtext` writer, language/duration persistence.
4. **Core model/store/search + tests:** index decode, `jpn` gate, local search, ranker.
5. **Find/All/UI:** `FindSourceFilter`, menu, preview, All task, error/retry, source badge, language-change handling.
6. **Privacy + localization + docs:** same PR; verify generated localized pages, String Catalog, and the in-app sentence.
7. **Physical-device QA:** search in Japanese (kanji/kana/romaji), import a short work and a long work (`こころ`, `坊っちゃん`), voice selection, resume/relaunch, background, offline after import, index-unavailable and work-404 states. Per `CLAUDE.md`, use the physical iPhone, not a simulator.
8. **TestFlight/release:** label the build accurately; only the owner closes QA.

One PR per the repo’s “one task, one PR” rule; privacy, index, parser, tests, and docs are one change. Do not land a menu entry or network request before the privacy disclosure.

---

## 6. Risks, open questions, and recommendation

| Risk / question | Impact | Mitigation / decision |
|---|---|---|
| Aozora’s “PD” is Japan-only | 4,456 works look available by the README count but are not worldwide PD | Use the life+70 filter (death ≤1955); defer 1956–1967; re-run yearly. |
| 488 copyright/permission works | Could be mistaken for PD; mixed CC/unknown/external | Exclude all v1; future 195 CC BY (+5 BY-SA after review) only after a licence-field pipeline. |
| 479 translations / 戦時加算 | Death-year filter alone may be insufficient | Conservative v1 excludes translations; counsel review 343 (≤1945) then 132 (1946–1955). |
| 100 external link-only works / 30 dead links | Not covered by Aozora main-server terms; unstable | Exclude; main-server only. |
| 18 zip-only copyright works unchecked | Licence unknown | Exclude; parse text ZIP only in a future review. |
| File URLs change on update | Bundled `htmlURL` can 404 | Resolve current URL from the stable card page; cache/fallback; show retry. |
| No official API / mirror 404 / stale GitHub/HF | Build could depend on a dead or stale source | Official CSV + live card/XHTML only; no third-party mirrors. |
| HTML parser edge cases | Ruby duplication, gaiji descriptions read aloud, notes leaking, chapter-title collisions | Tokenizer + fixtures; drop `rt`/`rp`, use `※`, strip notes, prefix parent headings, test `こころ`/`坊っちゃん`. |
| TTS misreads kanji/old kana/proper nouns | Japanese narration quality varies; ruby is stripped in `.voxtext` | Prefer 新字新仮名 editions; show 文字遣い種別; future pronunciation/ruby layer; do not silently modernize. |
| Duration estimate 14 cps is fast for Japanese | Remaining time/book length looks short | Add language-aware cps (~7.0 for `ja`) used by import and speech engine; calibrate/test. |
| No cover art | Generic library cards | Use `CoverPlate` typographic covers; do not scrape images. |
| Dedupe/serialized works | 438 銭形平次, 121 手紙, 57 源氏物語 look like duplicates but are not | Keep work IDs; label editions; no title-only dedupe. |
| “Books” label for short works | Product expectation mismatch | Preview shows estimated duration/size; README says works, not full-length books. |
| Japanese author names vs LibriVox romaji | Same work may appear twice in All | Accept separate rows v1; future romanized aliases/author matching. |
| `.readWithAI` source identity | Badge says READ WITH AI, not AOZORA BUNKO | Source title/attribution carries Aozora; avoid a new `SourceKind` migration. |
| Reimport doesn’t refresh changed text | Aozora updates a work; old `.voxtext` persists | Document; add source revision/hash + replace on change later. |
| Privacy/localization | Missing provider disclosure is a release blocker | Same-PR English + 16 app locales + generated site pages; grep test. |
| App Store public-domain claim | Broad “all text PD” claim is false for 488/4,456 | Claim only the vetted subset; add Aozora to App Review notes; counsel. |
| Takedown/removal | A work disappears; imported text remains local | Show card/404 error on new imports; user can delete; include source URL/contact. |
| Concurrent Litteratureaudio work | Contract/menu/privacy code is changing | Rebase on the landed Litteratureaudio pattern; do not duplicate its audio-only exception with a fake Aozora audio stream. |

### Open questions for the owner

1. Do you accept a **text-only** Aozora direct library and a contract amendment, mirroring the Litteratureaudio audio-only exception?
2. Is the conservative **12,409 non-translation** catalogue the v1, or should counsel clear the **343** low-risk translations (→12,752) / all **479** (→12,888) first?
3. Should the 195 CC BY main-server works be a follow-up “Aozora CC” subset, or stay out entirely?
4. Is a yearly index refresh enough, or do you want an in-app “refresh catalogue” flow / hosted R2 snapshot?
5. Should the duration estimate change globally to language-aware cps, or only for Aozora with a documented approximation?
6. Do you want a future ruby/pronunciation layer to improve TTS, or accept base-text reading with occasional misreads?
7. Is `.readWithAI` + `Source.title = "Aozora Bunko"` sufficient, or do you want a distinct `SourceKind`/badge (with the playback/Watch migration)?
8. Should `Book` gain a structured rights/attribution field for all direct libraries, or is `summary` enough for v1?
9. Should the catalogue be all 12,409 works, or a curated popular/quality subset first (e.g. 1,000–2,000 well-known works) to keep QA and browsing manageable?
10. How should “Books” be labelled in Japanese/English when many records are short stories, essays, poems, and letters?

### Recommendation

**Ship Aozora Bunko Books as a text-only direct library.** Use the **12,409** worldwide-safe non-translation works, a bundled index, live XHTML → `.voxtext`, the existing `jpn` picker gate, `ja` Read with AI language, All integration, and the same-PR privacy update. Amend the direct-library contract for text-only providers (the symmetric counterpart to Litteratureaudio’s audio-only exception).

Defer the **4,456** Japan-only works, the **488** copyright/permission works, and the **479** translations until counsel clears them; add the 343 low-risk translations first if the owner wants `源氏物語` and the translated canon earlier. Do **not** build an Aozora audio stream: LibriVox Japanese is only 37 items / 97.7 hours, already in the app, and duplicating it would mislabel provenance and weaken All.

Do not use GitHub/Hugging Face/Internet Archive mirrors as the text source. Do not describe all 17,352 “copyright none” works as worldwide public domain. The honest v1 headline is **≈12,400 public-domain Japanese works**, a large and defensible increase over the 21 Gutenberg EPUBs, with a clear path to ~12,900 after translation review.

---

## Appendix: reproduction / verification notes

- Top page 2026-12-05: `収録作品数：17840（著作権なし：17352、著作権あり：488）` (`https://www.aozora.gr.jp/`).
- Official CSV: `list_person_all_extended_utf8.zip` 2,092,746 bytes; CSV 17,161,785 bytes; 19,502 rows; 55 columns; last modified 2026-08-21 17:59:41 GMT.
- Counts: 17,840 works; 1,335 persons; 17,352 PD-flag; 488 copyright-flag; 17,710 HTML; 17,665 text ZIP; 17,731 either; 17,644 both; 109 no file.
- Main-server split: 17,345 PD; 7 external PD; 282 copyright main; 100 external copyright; 106 no file.
- Worldwide-safe: 12,877 PD main-server all contributors ≤1955; 12,398 non-translation; 479 translations; 343 translator death ≤1945; 132 1946–1955; 4 missing; 4,456 with contributor death 1956–1967; 12 no-death main (11 allowlist + 長瀬金平).
- v1: 12,409 (12,398 + 11); optional 12,752 (+343) or 12,888 (+479).
- 488 classification: 282 main (195 BY, 5 BY-SA, 15 BY-ND, 42 BY-NC-ND, 6 BY-NC, 1 no licence, 18 zip-only), 100 external (60 no licence, 30 dead, 6 BY, 1 BY-SA, 3 no HTML), 106 no file.
- Illustrations: 1/120 random v1-eligible sample had `img.illustration`; 111/330 reachable copyright-flag works had illustrations.
- LibriVox: archive advancedsearch `collection:librivoxaudio AND language:jpn` → 37 items, 97.7 h; 25/37 exact Japanese-title match to Aozora PD; CC Public Domain Mark 1.0.
- `robots.txt`: only Slurp/msnbot/baiduspider crawl-delays; no global disallow.
- GitHub: official `aozorabunko/aozorabunko` 404; `aozorahack/aozorabunko_text` last commit 2023-03-22; `takahashim/aozorabunko_html` 2023-03-22; `P4suta/aozorabunko_text` 2026-11-23 (third-party).
- Aozora has no official API; `www.aozorahack.net` did not resolve on 2026-12-05.
- No official EPUB; cards offer XHTML/text ZIP/EBK; AozoraEpub3/BOOK☆WALKER/IA are third-party.

**Limits:** this is provider research and site-text interpretation, not legal advice. The illustration percentage is a 120-work sample, not a full count. Counts drift as Aozora publishes works; regenerate rather than hardcode. No app code, tests, docs site, or git state was modified for this report.
