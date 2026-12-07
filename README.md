# Voxglass

A privacy-first iOS audiobook player for the public-domain **LibriVox** catalog, sourced through the
**Internet Archive** (`archive.org`). No accounts, no tracking, no analytics — nothing you listen to
leaves your device (content is fetched from archive.org).

**Website:** https://johnarleyburns.github.io/parso-voxglass/ · **App Store:** https://apps.apple.com/us/app/voxglass/id6788798079 · **Support:** https://github.com/johnarleyburns/parso-voxglass/issues

The shipped app targets iPhone and iPad, with Apple Watch and CarPlay companion surfaces.

Mac Catalyst support was tried and removed: the separate signing identity, provisioning profiles,
and App Store Connect record it required caused repeated, hard-to-diagnose release failures with
little payoff. The app does not build or ship as Mac Catalyst.

## TestFlight and human QA

The release system reconciles accepted uploads with App Store Connect on a
schedule. `testflight-uploaded` means Apple accepted the archive;
`testflight-processing` means it is not ready; `ready-for-qa` means the exact
version/build is processed (`VALID`). `testflight-distribution-confirmed` is
extra tester-group evidence. `testflight-access-unverified` does not mean the
build cannot be installed—it only records an unavailable or empty group query.
Testers should install the exact build named in the issue's **TestFlight
availability** comment, run its checklist, then record device, OS, build, and
pass/fail on the issue. Only the human owner closes issues.

## Highlights

- Stream or download the full LibriVox catalog (22,000+ public-domain audiobooks) sourced through the
  Internet Archive. Multi-format audio: FLAC, Opus, Vorbis, MP3.
- **Never lose your place**: resume at the exact chapter and offset across restart, force-quit, crash,
  upgrade, and delete-and-reinstall. Positions persist redundantly (SQLite + UserDefaults snapshots),
  and identity is content-keyed, so a re-imported book keeps its position.
- **Variable playback speed** (0.5×–3.5× with per-book memory), **sleep timer** (fixed durations,
  end-of-chapter, fade-out), **bookmarks** with notes, **lock-screen & Control Center artwork**,
  per-chapter narrator display, customizable skip intervals, volume normalization, and skip silence.
- On-device library with playback positions, favorites, playlists, recently-played history, and
  filter/sort (SQLite, no account).
- **Personalized recommendations, cached locally**: the "Recommended for You" shelf is built on-device
  from your listening history and persisted, so it appears instantly on cold launch — even offline —
  and never flashes back to generic popular titles. An animated launch splash hands off cleanly to
  the app.
- **Dark-mode-first design** with Dynamic Type support. No ads, no telemetry, no tracking — nothing
  you listen to leaves your device.
- Future monetization will come from audiobook sales and library partnership integrations —
  the app itself remains free, private, and ad-free.

## Languages

Voxglass ships in **16 languages**: English, English (UK), German (Deutsch), French (Français),
Spanish (Español), Italian (Italiano), Brazilian Portuguese (Português do Brasil), Dutch (Nederlands),
Finnish (Suomi), Greek (Ελληνικά), Japanese (日本語), Simplified Chinese (简体中文), Traditional Chinese
(繁體中文), Russian (Русский), Polish (Polski), and Hebrew (עברית, right-to-left).

The app follows the iPhone's language. To use a different language for Voxglass only, open
**Settings › Voxglass › Language** on the iPhone (the About screen has a shortcut). The iPhone app,
Apple Watch app, widgets, Live Activity, CarPlay screens, Siri phrases and the microphone permission
prompt are all localized, with plural forms for every language (including Russian and Polish
few/many forms and the Hebrew dual). Book titles, authors and narrators are catalog data and are
never translated. Siri doesn't support Greek, so the Greek App Shortcut phrases are localized but
can't be spoken; Greek users get the shortcuts in the Shortcuts app and Spotlight.

### Book languages

The library filter (Settings › Languages, and the first-run setup) covers **every language in the
LibriVox collection** — 48 languages plus books tagged as multilingual and books with no language tag
at all — independently of the interface language. Language names are shown in the interface language,
the picker lists the largest languages first with an **All Languages** sheet (searchable, with book
counts) for the rest, and leaving every language off includes all of them. Latin and Ancient Greek
audiobooks are fully searchable even though there is no Latin or Ancient Greek interface; Ancient
Greek (`grc`) and Modern Greek (`ell`) are separate choices.

The list lives in `Voxglass/Core/Catalog/LibriVoxLanguage.swift`, with every spelling archive.org uses
for each language (`deu`/`ger`/`German`, …). `swift run librivox-languages` re-scans the whole
collection, regenerates the per-language book counts in `LibriVoxLanguageCounts.swift`, and fails if
archive.org has started using a language value that no entry claims — add it to the right entry (or a
new one) and run it again.

Find and Settings show the curated core list from `LibriVoxLanguage.primary`: English, German,
French, Spanish, Italian, Portuguese, Dutch, Polish, Finnish, Japanese, Chinese (both written
standards), and Hebrew, plus the device language. The full collection stays available behind
**All Languages**, so Russian, Latin, Ancient Greek, and the long tail are never removed.

**Direct libraries:** Polish, Italian, French, Japanese, Hebrew, Chinese, Persian, Latin, and
Ancient Greek have optional direct libraries.
When Polish is enabled, the Find catalogue menu exposes **Wolne Lektury Audiobooks** and **Wolne
Lektury Books** as independent sources; when Italian is enabled it exposes **Liber Liber Audiobooks**
and **Liber Liber Books**; when French is enabled it exposes **Litteratureaudio Audiobooks**; when
Japanese is enabled it exposes **Aozora Bunko Books**; when Hebrew is enabled it exposes **Project
Ben-Yehuda Books**; when Chinese is enabled it exposes **Kanripo Books**; when Persian is enabled it exposes
**Ganjoor Audiobooks**; when Latin or Ancient Greek is enabled it exposes **Perseus Books**. Every
source is included in **All** by default.
Native recordings import as audiobooks; text editions use the Read with AI path. Each stream loads,
caches, searches, and reports errors independently — one endpoint being unavailable must never empty
another — and only loads when its language is enabled (an empty selection means all languages). Each
new direct library must follow the same contract: independent streams, included in All, a
catalogue-menu entry, and a same-PR privacy-policy update naming the provider and what it serves.

Six provider exceptions are explicit. **Litteratureaudio is audio-only:** it has no text or EPUB
catalogue, so it adds one menu entry, not a fake Books stream. Its bundled index contains **only the
740 works with an explicit Creative Commons or public-domain term**; the 9,167 works whose site terms
require prior narrator permission are deliberately excluded. **Aozora Bunko is text-only:** it has no
native audio, so it adds one Books entry, not a fake audiobook stream. Its bundled index contains
**17,345 works that Aozora marks as public domain in Japan** and hosts on its main server, including
translations and the Japan-only life+50 cohort, per the owner's legal decision. The 488
copyright/permission-only works are excluded. **Project Ben-Yehuda is text-only:** it has no native
audio catalogue, so it adds one Books entry. Its bundled index contains **22,993 Hebrew works** whose
Wikidata-linked authors and translators are known dead by 1955, minus the 11 works PBY now serves only
by permission and all 15 unverified/unopenable records. The dump's blanket public-domain statement is
not treated as a per-work licence; the 2,503 works with no verified contributor and 933 with an
unsafe contributor are excluded. The app labels these works **“Public domain in Israel.”** **Kanripo is text-only:** it adds one Books
entry. It bundles the Tier A **Wenyuange Siku Quanshu (1782)** set from KR1–KR5 after validating each
work's actual repository branch and chapter `BASEEDITION`; KR6, ZHDZ, SJB, SBCK, HFL, CK-KZ, DZJY,
`tls`, and `CHANT` editions are excluded. The Kanripo transcription is **CC BY-SA 4.0**, not public
domain, and the app labels it accordingly. WYG text is unpunctuated; the app warns rather than
inserting punctuation. **Ganjoor is audio-only:** the 13,758 bundled poems carry 31,296 published
recitations whose reciters permit free reuse with attribution. Ganjoor's poem *text* editions have an
unresolved rights caveat, so the app ships no Ganjoor text or AI translations. **Perseus and
First1KGreek are text-only:** they add 2,081 original-language CC BY-SA editions (1,938 Ancient Greek,
143 Latin) from the GitHub TEI repositories, with no modern translations and no native audio.

**Translation status:** every string has a first-pass translation marked `needs_review` in the
String Catalogs. A native speaker should review each language in Xcode's catalog editor and flip
reviewed entries to `translated`. Drafts ship to TestFlight so reviewers can check them in context;
`scripts/audit_app_store_release.sh` reports how many remain, and running it with
`REQUIRE_REVIEWED_TRANSLATIONS=1` before the final App Store submission fails while any entry still
needs review. Term choices are recorded in the localization glossary.

**Adding or changing UI text:** write it as a SwiftUI literal, `LocalizedStringKey`, or
`String(localized:)` (with `bundle: .module` in `Voxglass/Core`) — never pass UI text through a plain
`String` parameter, and never build sentences from English fragments or hand-made plurals. Then run
`scripts/sync_localization_catalogs.sh`, which extracts strings with the Swift compiler and syncs the
catalogs the same way Xcode does, and add the new keys in every language as `needs_review`.

## Competitive position

The LibriVox catalog on iOS is effectively owned by one competitor: **LibriVox Audiobooks** (BookDesign
LLC, 4.8★ / 32K ratings), free with ads or a **subscription** — $1.99/mo, $9.99/yr, or $24.99 lifetime —
that buys ad removal only. Recent reviews are dominated by complaints about an unnavigable redesign,
broken speed control, missing narrator names, and ads with volume spikes. A newer entrant, **Lex Reader**
(MWM, $9.99/mo premium), offers free synchronized text+audio over LibriVox but lacks CarPlay and player
depth — synchronized read-along is Voxglass's named v1.1 differentiator.

**Voxglass already beats BookDesign's paid tier** — speed, sleep timer, bookmarks,
lock-screen artwork, per-chapter narrators, volume normalization, skip silence, playlists, favorites,
robust local position restore, CarPlay, offline downloads, Folder Watch, 10-band EQ, listening stats,
library backup & restore, and the full catalog — all free, no ads at all. Future monetization will
come from audiobook sales and library partnerships, not feature gates.

The opening is: *the same catalog in a player that respects you*.

## Roadmap

### Shipped
- [x] Variable playback speed, sleep timer, bookmarks, lock-screen/Control Center artwork (P0 table stakes).
- [x] Customizable skip intervals, library sort/filter, playlists (P1 parity).
- [x] Volume normalization, Dynamic Type support (P2 differentiation).
- [x] Offline downloads, 10-band EQ, Folder Watch, listening stats, library backup & restore,
      bookmarks & favorites sync.
- [x] **Resume reliability**: resume at the right chapter and offset from every
      entry point, crash/force-quit durability, content-keyed identity, free position sync — the app
      never loses your place.
- [x] **CarPlay** — free and standalone: search, browse, resume, and play entirely from the car, no
      phone needed.
- [x] **Wolne Lektury (Polish)** — independent native-audiobook and book/EPUB catalogues in Find's
      catalogue menu and in All when Polish is enabled.
- [x] **Liber Liber (Italian)** — a bundled 103-title native-audiobook index plus independent live
      book/EPUB search in Find's catalogue menu and in All when Italian is enabled.
- [x] **Litteratureaudio (French)** — a bundled 740-work native-audiobook index containing only works
      with an explicit CC/public-domain term, shown in Find's catalogue menu and in All when French is
      enabled. Audio-only: Litteratureaudio has no text or EPUB catalogue.
- [x] **Aozora Bunko (Japanese)** — a bundled 17,345-work text-only index of works Aozora marks as
      public domain in Japan, with live XHTML → `.voxtext` import and a Japanese Read with AI voice.
      Shown in Find's catalogue menu and in All when Japanese is enabled. No native Aozora audio.
- [x] **Project Ben-Yehuda (Hebrew)** — a bundled 22,993-work rights-vetted Hebrew text index with
      live dump HTML → `.voxtext` import, niqqud/RTL preservation, and a Hebrew Read with AI voice.
      Shown in Find's catalogue menu and in All when Hebrew is enabled. No native PBY audio.
- [x] **Kanripo (Chinese)** — a bundled Tier A WYG text index from Kanseki Repository, with
      ZIP/raw Mandoku → `.voxtext` import, script-aware Simplified/Traditional voices, and a
      Books-only preview. Shown in Find's catalogue menu and in All when Chinese is enabled. No
      native Kanripo audio.
- [x] **Ganjoor (Persian)** — a bundled 13,758-poem / 31,296-recitation native-audio index from
      Ganjoor, with reciter attribution and free-commercial-reuse terms. Audio-only; no Ganjoor text
      or AI translations.
- [x] **Perseus & First1KGreek (Latin, Ancient Greek)** — a bundled 2,081-edition CC BY-SA text index
      from the GitHub TEI repositories, with TEI → `.voxtext` import and no modern translations.
      Shown in Find and All when Latin or Ancient Greek is enabled.

### Future (not yet planned)

- **Skip silence** device-sign-off (the toggle is built but not released).
- **Apple Watch polish** — the companion is shipped; additional complications and richer controls
  remain future work.
- **Widgets, Siri & App Shortcuts** — needs an app-group entitlement and relocated SQLite database.
- **Narrator-centric discovery, Project Gutenberg read-along** — longer-term differentiators unique to
  public-domain content.

## Future directions

Beyond LibriVox and Project Gutenberg, the next integrations should come from **direct public-domain
libraries**, not aggregator indexes. This plan focuses on **native human-read audiobooks** and
**EPUB/text sources that the app can narrate**. English and German are out of scope because existing
LibriVox and Gutenberg coverage is already strong. Wikisource is deferred: its `Index:` pages are
proofreading workspaces, not finished books, and need a separate extraction and dedupe pipeline.

Counts below are source records, not deduplicated unique titles. They are planning numbers, not claim
updates; do not add them to the live per-language claims until a dedupe and quality pass exists.

### Priority order

| Priority | Language | Direct library | Native audio | EPUB / text | Status |
|---:|---|---|---:|---|---|
| 1 | French | Litteratureaudio | 740 licensed works (9,907 total; 9,167 need permission) | — | **Shipped audio-only** with an explicit CC/public-domain filter |
| 2 | Polish | Wolne Lektury | 1,565 audiobooks (1,526 unique titles) | 7,693 books | Shipped |
| 3 | Italian | Liber Liber | 106 audiolibri | 5,093 e-books (2,785 EPUB) | Shipped |
| 4 | Hebrew | Project Ben-Yehuda | — | 22,993 rights-vetted text works | **Shipped text-only** |
| 5 | Japanese | Aozora Bunko | — | 17,345 Japan-PD text works (all Aozora-hosted) | **Shipped text-only** |
| 6 | Chinese | Kanripo Books | — | 3,305 validated WYG text works | **Shipped text-only** |
| 7 | Persian | Ganjoor | 31,296 recitations | 13,758 poems | **Shipped audio-only** |
| 8 | Latin / Ancient Greek | Perseus & First1KGreek | — | 2,081 CC BY-SA editions | **Shipped text-only** |

### 1. French — Litteratureaudio (shipped, audio-only)

- **9,907** audio-catalogue posts and **62,887** tracks, but only **740** works carry an explicit
  Creative Commons or public-domain term. The remaining **9,167** have no licence term and require
  prior narrator permission on the site's own terms.
- Voxglass bundles only the **740 licensed works** (`domainepublic`, `by`, `by-sa`, `by-nd`,
  `by-nc`, `by-nc-sa`, `by-nc-nd`) in
  `Voxglass/Core/Resources/CuratedLists/litteratureaudio-audiobooks.json`. The index is built by
  `scripts/build_litteratureaudio_index.py`; no unlicensed work can enter the catalogue.
- Audio-only: Litteratureaudio hosts no text or EPUB catalogue. This is an explicit exception to the
  usual two-stream contract. French text still comes from Project Gutenberg and Read with AI.
- Integration: stream or download the original MP3, preserve narrator and licence metadata, and show
  the licence deed and Litteratureaudio source in the book details. NC/ND terms remain visible; do not
  transcode, remix, or use the recordings for TTS training.
- Includes poems and short works, so not all 740 are full-length books.

### 2. Polish — Wolne Lektury

- 1,565 audiobook records / 1,526 unique titles, plus 7,693 books with EPUB downloads.
- Integration: use the public API at `https://wolnelektury.pl/api/` for catalogue metadata, EPUBs, and
  audio files.
- Licences: CC BY-SA or Free Art License 1.3. Attribution and share-alike are required. Narrator voice
  rights also restrict AI training and voice cloning, so do not use the recordings as TTS training data.
- Impact: Polish native audio grows from 31 LibriVox titles to roughly 1,596; Polish text grows from
  31 Gutenberg EPUBs to roughly 7,724 before dedupe.

### 3. Italian — Liber Liber

- 106 audiolibri and 5,093 e-books, of which 2,785 are already EPUB; the rest can be converted.
- Integration: import EPUBs directly and stream/download the Libro parlato audio with attribution.
- Licences: public domain or free licences. Check each work's licence and narrator credits.
- Impact: Italian native audio grows from 88 LibriVox titles to roughly 194; Italian text grows from
  1,113 Gutenberg EPUBs to roughly 6,206 before dedupe.

### 4. Hebrew — Project Ben-Yehuda (shipped, text-only)

Full research: `design/project-ben-yehuda-hebrew-research.md`.

- The official GitHub `public_domain_dump` release `2026-03` contains **26,455 works**. The site has
  26,766 public-domain works and 38,131 permission-only works; the README's old 10,078 figure is stale.
- The dump's licence is a blanket public-domain statement with requested attribution to Project
  Ben-Yehuda volunteers, not MIT. It has no per-work rights field. The dump still contains 11 works
  now served only by permission and 15 unopenable/unverified works.
- Voxglass bundles **22,993 works** where every Wikidata-linked author/translator is known dead by
  1955, minus the 11 permission-only and all 15 unverified/unopenable records. The 2,503 works with no
  verified contributor and 933 with a known-unsafe contributor are excluded. A stricter US-oriented
  core is 10,691 works (all contributors dead ≤1929).
- No native audio. LibriVox Hebrew (24 items, 129.1 hours) already exists through the LibriVox source.
- Integration: pinned GitHub raw HTML → `.voxtext`, `heb` gate, `he` speech language, Hebrew-specific
  12 characters/second duration clock, niqqud/RTL preservation, and a Books-only contract exception.
  Generator: `scripts/build_project_ben_yehuda_index.py`; contributor snapshot:
  `scripts/data/pby-contributor-deaths.json`. Do not bundle Hugging Face/Internet Archive derivatives
  as rights sources.
- Impact: Hebrew AI narration grows from 6 Gutenberg EPUBs to roughly 23,000 works. No native audio is
  added.

### 5. Japanese — Aozora Bunko (shipped, text-only)

Full research: `design/aozora-bunko-japanese-research.md`.

- Aozora has **17,840 works**: **17,352** with copyright expired in Japan and **488** still
  copyright/permission-only. It has **no native audio**, no official EPUB, and no official API.
- Voxglass bundles **17,345 works** with Aozora’s `作品著作権フラグ == なし` flag and an
  Aozora-hosted XHTML file on the main server. The 488 copyright/permission works are excluded. The
  index includes **741 translations** and the Japan-only life+50 cohort, per the owner’s legal
  decision. Four external-link-only and three no-file works are not importable.
- Public-domain status is a Japanese-law determination, not a worldwide claim; the app labels these
  works **“Public domain in Japan.”** Re-run `scripts/build_aozora_bunko_index.py` as the catalogue
  and legal position evolve.
- Integration: official CSV index plus live 図書カード/XHTML, decoded from Shift_JIS/CP932, parsed for
  ruby, gaiji, headings, and notes, then written directly as `.voxtext` for Read with AI. Gate on
  `jpn`; the speech language is `ja`, with a Japanese-specific 7 characters/second duration clock.
  Aozora is a **Books-only** exception to the two-stream contract.
- Do not build an Aozora audio stream. LibriVox Japanese (37 items, 97.7 hours) is already available
  through the LibriVox source.
- Impact: Japanese AI narration grows from 21 Gutenberg EPUBs to roughly 17,350 works. No native audio
  is added.

### 6. Chinese — Kanripo Books (shipped, text-only)

Full integration report: `design/kanripo-books-integration.md`.

- Chinese Text Project is **not viable** for Voxglass (rights, anti-scraping, and API restrictions).
- Kanripo Books (Kanseki Repository) is a static GitHub corpus under **CC BY-SA 4.0**, with 9,349 text
  repositories and 5,176 core KR1–KR5 repositories. Voxglass bundles the Tier A **Wenyuange Siku
  Quanshu (1782)** set after validating each work's actual repository branch and chapter
  `BASEEDITION`: **3,305 works**.
- Excluded: KR6/CBETA, ZHDZ (2004), SJB (1988 Sanjia ben), SBCK (pending counsel), HFL, CK-KZ,
  DZJY, `tls`, `CHANT`, and missing/empty repositories. Strict WYG also excludes the canonical
  `tls` editions of the Analects, Mencius, and Shiji; those need a separate rights decision.
- Integration: bundled index, ZIP-first import via `ZipReader` with raw `Readme.org` fallback,
  Mandoku/Org cleaning, commentary omission, 45,000-character chapter splitting, `.voxtext` output,
  `zho` gate, script-aware `zh-Hans`/`zh-Hant` voices, and a Chinese **4.5 characters/second**
  duration clock. Books-only, no native audio. LibriVox Chinese remains 26 items / 82.6 hours.

### Secondary EPUB-only candidates

- **Faded Page (non-English only):** French 266, Polish 10, Spanish 10, Italian 6, Portuguese 6,
  Greek 1, Hebrew 1. Direct EPUBs, Canadian public domain; check jurisdiction before distribution.
- **Project Runeberg:** Finnish 70 and Russian 12 relevant titles. HTML/text, so conversion to EPUB is
  required; Nordic public domain, with the same jurisdiction caveat.
- **Biblioteca Virtual Miguel de Cervantes:** large Spanish catalogue, but mixed rights and no exact
  public-domain count. Defer until a rights filter exists.

### Deliberately deferred

- **Wikisource** — Index pages are not finished books; revisit after the EPUB extraction and dedupe
  pipeline exists.
- **English and German** — already well covered by LibriVox and Gutenberg.
- **Projekt Gutenberg-DE** — 12,500+ German works, but the terms allow private use only.
- **HathiTrust** — 7,048,962 public-domain volumes, but no exact per-language public-domain count and
  bulk text access requires a research agreement.
- **Internet Archive non-LibriVox audio** — large raw counts, but only 84 English, 20 French, and 1
  Russian item are explicitly public domain; most are CC or unmarked.
- **Lit2Go** — 5,000+ English audio passages, but classroom-use terms.
- **Leer Escuchando** — historically about 500 Spanish titles, but the site is not currently
  accessible or verifiable.

## Current focus

Release and QA expectations are defined by the CI workflows and the TestFlight label contract in
`CLAUDE.md`.

Project Gutenberg content is mirrored to Cloudflare R2 for read-along use. The daily systemd timer
on the VPS keeps the mirror current, detects upstream revisions, and rebuilds the on-device search
index for every Gutenberg language. The app uses the mirror as its primary catalog and book source;
gutenberg.org/Gutendex remain fallbacks only when the mirror index is unavailable. Operator details,
bucket layout, permissions, costs, refresh behavior, and integrity guarantees are in
[`docs/gutenberg-r2-mirror.md`](docs/gutenberg-r2-mirror.md).

## Build and verification

Run the host package tests during development and before committing:

```sh
swift test
```

To build the iPhone app, use the `Voxglass` scheme with a concrete iOS Simulator destination:

```sh
xcodebuild \
  -project Voxglass.xcodeproj \
  -scheme Voxglass \
  -destination 'platform=iOS Simulator,name=iPhone 16,OS=latest' \
  -derivedDataPath /tmp/voxglass-derived \
  build CODE_SIGNING_ALLOWED=NO
```

The iPhone scheme embeds the Apple Watch app. Do not add `-sdk iphonesimulator` to this command:
that global SDK override is also applied to the Watch dependency and makes valid WatchKit source
fail as though it were iOS code. Do not use `generic/platform=iOS Simulator` for this combined
scheme because its asset-thinning step can evaluate the Watch icon catalog as an iPhone catalog.

Build the Watch app independently with its Watch scheme and a concrete Watch Simulator destination:

```sh
xcodebuild \
  -project Voxglass.xcodeproj \
  -scheme VoxglassWatch \
  -destination 'platform=watchOS Simulator,name=Voxglass-Agent-Watch,OS=latest' \
  -derivedDataPath /tmp/voxglass-watch-derived \
  build CODE_SIGNING_ALLOWED=NO
```

Simulator names vary by machine. Discover valid destinations with:

```sh
xcodebuild -project Voxglass.xcodeproj -showdestinations -scheme Voxglass
xcodebuild -project Voxglass.xcodeproj -showdestinations -scheme VoxglassWatch
```

The iOS target keeps `TARGETED_DEVICE_FAMILY: "1,2"`, so iPad remains a supported destination and
uses the regular-width sidebar/detail interface when space permits.

On iPad, `⌘1`–`⌘4` switch between Listen, My Books, Discover, and Narration. During narration,
`⌘R` records/stops, `⌘Space` plays the current take, `⌘←`/`⌘→` move between paragraphs, and
`⌘Return` accepts and advances.

Audit the source-side App Store requirements before an archive:

```sh
scripts/audit_app_store_release.sh
```

If `project.yml` changes, regenerate the Xcode project first with `xcodegen generate`.

Run the Swift Testing suite:

```sh
scripts/test.sh
```

The wrapper forwards arguments to `swift test`. The commit hook and CI also run `swift test`.

On Linux, `swift test` builds only `VoxglassPortable` and runs `VoxglassPortableTests`.
The portable production module contains playback presentation and snapshot models, search state,
title and URL parsing, silence detection and volume normalization, duration estimation, and Watch
preparation progress. It has no audio-engine or Apple-framework dependencies. The Linux CI job
runs this suite with warnings treated as errors.

On macOS, `swift test` runs both the portable suite and the full `VoxglassCoreTests` suite.
`VoxglassCore` depends on the portable module and preserves its existing public names through
type aliases, so app code uses the same implementation tested on Linux. Platform playback
and device integration remain in the Apple targets.

When extracting more portable logic, move its implementation to `VoxglassPortable/` and its
tests to `VoxglassPortableTests/`, importing `VoxglassPortable`. Keep any compatibility aliases
in `Voxglass/Core/`; do not copy the implementation into a separate test-only module.

## Manual regression testing before release

Most logic is covered headlessly by `swift test`. UI test suites have been removed; verify the
iPhone and Apple Watch interfaces manually before a release. The **playback platform surface** — lock-screen
Now Playing, Control-Center / headphone remote controls, audio interruptions, and
background/terminate position saves — can only be verified on a **real device**, because it
runs against MediaPlayer / AVAudioSession / UIKit, which the simulator and host tests do not
exercise faithfully. Run this script on a physical device (e.g. a TestFlight build) after any
change to playback, the audio engine, or the Now Playing / remote-command bridge.

**Setup:** install the build on a real iPhone. Import at least one book with more than one
chapter and a cover image. Use wired or Bluetooth headphones for the remote-control steps.

### 1. Core playback
1. Open a book → tap Play. **Expect:** audio starts; the mini-player and Now Playing screen show the correct title, author, and chapter.
2. Tap Pause, then Play. **Expect:** audio stops and resumes from the same spot.
3. Drag the scrubber to a new position. **Expect:** audio jumps there; the elapsed/remaining times update.
4. Tap skip-forward and skip-back. **Expect:** position moves by the configured intervals (default +30s / −15s).
5. Tap next-chapter, then previous-chapter. **Expect:** playback moves between chapters; tapping previous within the first ~8s of a chapter goes to the prior chapter, otherwise it restarts the current one.

### 2. Speed, sleep timer, bookmarks, EQ
6. Change playback speed (e.g. 1.5×). **Expect:** audio speeds up; the speed persists when you reopen the book.
7. Set a sleep timer for "1 minute" and for "End of chapter". **Expect:** at 1 minute, audio fades out and pauses; "End of chapter" pauses at the chapter boundary without rolling into the next chapter.
8. Add a bookmark, move elsewhere, then jump to the bookmark. **Expect:** playback returns to the bookmarked position (loading a different chapter if needed).
9. Open the EQ, engage it, and change a band / apply a preset. **Expect:** the sound changes; the setting persists across relaunch.

### 3. Lock screen & remote controls (bridge — the critical part)
10. Start playback, lock the phone. **Expect:** the lock screen shows the chapter title, book title, author, **cover artwork**, and a scrubber that advances at the correct rate.
11. From the lock screen / Control Center, tap play/pause, skip-forward, skip-back, next/previous track, and drag the scrubber. **Expect:** each control drives the app correctly and the Now Playing info stays in sync.
12. With headphones, use the inline play/pause and skip buttons. **Expect:** they control playback.
13. Change the skip interval in Settings, then use the lock-screen skip. **Expect:** the new interval is used.

### 4. Interruptions & background durability (bridge)
14. While playing, receive a phone call (or trigger Siri). **Expect:** audio pauses; when the call/Siri ends, audio resumes.
15. While playing, unplug/disconnect headphones. **Expect:** audio pauses (does not blast from the speaker).
16. Play for ~30s, note the position, send the app to the background, then force-quit it. Relaunch. **Expect:** the app restores the same book/chapter at (approximately) the same position — no lost progress.
17. Delete the currently-playing book. **Expect:** playback stops cleanly and the book does not resurface on the next launch.

If every step passes, the playback bridge is behaving. Any failure in sections 3–4 points at the
`SystemPlaybackBridge` / Now Playing / remote-command wiring, not the core playback logic.

## License

Voxglass consumes the published `parso-audio-engine` (PAE) **1.2.2** release;
the app and CI resolve that immutable version rather than a local or migration-branch checkout.

GNU General Public License v3.0 or later, with an additional permission under
GPLv3 §7 allowing distribution through Apple's App Store. See `LICENSE`.

### MP3 export — LAME, reintegrated in a PAE-compliant way

MP3 export (`VoxTranscoder`, `Voxglass/Core/Encoders/LAMEEncoder.swift`) uses
LAME 3.100 (`libmp3lame`, LGPL-2.1-or-later), vendored as real source in this
app's own package (`Sources/CLAMEBridge`) — `parso-audio-engine` (PAE, MIT,
shared with other apps) never links or depends on LAME itself. Voxglass
implements PAE's own `MP3Encoding` protocol (PAE's BYO-CODEC seam) with
`LAMEEncoder`, and PAE's `AudioFileWriter` is told to use it rather than
having its audio handling overridden.

This app previously used LAME via a binary `Lame.xcframework`, moved to
PAE's own from-scratch Glint encoder in the audio-engine-unification's Phase
4 for a dependency-free MP3 path, and has now moved back to LAME as its own
licensing choice — Glint remains PAE's own default for any consumer that
hasn't made that choice for itself. A perceptual A-B of LAME vs Glint on
real spoken-word takes is still owed before either could be called the
better choice on quality alone; this reintegration is a licensing/quality
decision made independently of that open question.

## Automatic TestFlight crash intake

`TestFlight Crash Intake` polls Apple hourly and supports manual dry-run/backfill.
Owner-authored issues are atomically held with `tracking` until usable app crash
evidence is present. Existing controlled issue intake owns repair dispatch; crash
collection never grants CI-maintenance permission or sets human QA labels. The
bootstrap floor is 2026-10-18T20:53:31Z; overlapping scans continue picking up new
and delayed reports automatically. Only sanitized app-owned stack excerpts are
published. Use `TESTFLIGHT_CRASH_INTAKE_ENABLED` and
`TESTFLIGHT_CRASH_AUTOFIX_ENABLED` to control collection and release of new
issues. Already-running repairs need the existing pipeline stop procedure.

Run `ruby scripts/tests/test-testflight-crash-intake.rb` for collector regressions.
The workflow uses existing App Store Connect and owner workflow-token secrets.
Missing logs/symbols remain held and retry hourly; Apple feedback is not a complete
feed of every dashboard crash. Only the owner closes repair issues after device QA.
