# App Store screenshots — all supported languages

This page records how the Voxglass iPhone, iPad and Apple Watch screenshots are
created, reviewed and published for the 14 App Store localizations. CarPlay
captures are intentionally out of scope for this review.

## Surfaces and cross-links

- **App Store:** https://apps.apple.com/us/app/voxglass/id6788798079
- **English website screenshots:** https://johnarleyburns.github.io/parso-voxglass/#screens
- **German website screenshots:** https://johnarleyburns.github.io/parso-voxglass/de/#screens
- **Source code:** https://github.com/johnarleyburns/parso-voxglass
- **Generator:** `scripts/generate-app-store-screenshots.sh`
- **App Store publisher:** `scripts/app_store_listing.rb`
- **Workflow:** `.github/workflows/app-store-screenshots.yml`

The App Store descriptions link the screenshots page, website and source. The
website footer links the App Store and source. The workflow and publisher are
linked above.

## Sets

| Locale group | iPhone | iPad | Watch |
| --- | --- | --- | --- |
| en-US / en-GB | 10 (5 dark + 5 light) | 10 (5 dark + 5 light) | 2 (watchOS is always dark) |
| de-DE | 8 (4 dark + 4 light) | 8 (4 dark + 4 light) | 2 (watchOS is always dark) |
| fr-FR, es-ES, it, pt-BR, nl-NL, pl, fi, ja, he, zh-Hans, zh-Hant | 8 (4 dark + 4 light) | 7 (4 dark + 3 light) | 4 (legacy dark/light pair) |

The full English set includes the Listen shelf and optional Support screen.
Localized store sets use the four-screen localized sequence (Now Playing, My
Books, Find, Settings) so no English generated copy can leak into a localized
shot. The refreshed English watch home and player capture the compact,
standalone watch UI; the other localizations keep their existing localized sets
because the watch refresh was intentionally scoped to English.

## Review findings fixed in the screenshot refresh

1. **Now Playing could save the wrong book.** The readiness marker fired for any
   presented Now Playing sheet. A restored *Frankenstein* session satisfied the
   marker before *Art of War* was presented, so the old English captures showed
   Frankenstein. The marker now checks the requested title first.
2. **German Now Playing title was not guaranteed.** The localized seed relied on
   Werther appearing in the first 12 popular German LibriVox results. It is now
   imported deterministically (`leiden_werther_librivox`).
3. **The Listen shot contained a truncated “Your reading” card** (`… wit…` and
   `Longest day: T`). Screenshot seeds now hide that generated card.
4. **Localized iPad light Now Playing was missing from some published sets.**
   The publisher supports eight localized iPad screens; the 11 locales other
   than en-US, en-GB and de-DE retain their existing seven-screen sets because
   this refresh was scoped to English. The de-DE watch set dropped duplicate
   light/dark pairs because watchOS has no light appearance.
5. **Existing App Info localizations were never updated** when the localized
   name, subtitle or privacy URL changed. The publisher now patches the existing
   App Info record.
6. **Localized modes now always use `--localized-only`** so a forgotten workflow
   input cannot create a longer, partly untranslated set.
7. **Cross-links** were added to every App Store listing, and every localized
   website footer now links the source code.

## Regenerating

```sh
# English full set
gh workflow run app-store-screenshots.yml --ref main -f mode=iphone-pair -f language=en \
  -f search='Alice in Wonderland' -f now_playing='Art of War'
gh workflow run app-store-screenshots.yml --ref main -f mode=ipad-pair -f language=en \
  -f search='Alice in Wonderland' -f now_playing='Art of War'
gh workflow run app-store-screenshots.yml --ref main -f mode=watch-pair -f language=en
gh workflow run app-store-screenshots.yml --ref main -f mode=add-book -f language=en

# German localized set
gh workflow run app-store-screenshots.yml --ref main -f mode=localized-all -f language=de \
  -f search='Die Leiden des jungen Werther' -f now_playing='Die Leiden des jungen Werther'
```

Download the `screenshots-*` artifacts, flatten the language subdirectories, and
publish through the listing workflow with `publish=apply`:

```sh
gh workflow run app-store-screenshots.yml -f publish=apply -f publish_locale=en-US \
  -f publish_run_ids=<english-run-ids> -f publish_metadata=marketing/en-US.json \
  -f publish_confirm=UPDATE
gh workflow run app-store-screenshots.yml -f publish=apply -f publish_locale=de-DE \
  -f publish_run_ids=<german-run-id> -f publish_metadata=marketing/de-DE.json \
  -f publish_localized=true -f publish_confirm=UPDATE
```

The website assets are the PNG captures resized to the existing webp dimensions:

- iPhone: 900 × 1955
- iPad: 1200 × 1600
- Watch: 416 × 496
- Add Audiobook (iPhone): 900 × 1955 — `docs/assets/iphone-dark-add-book.webp`

## Capture runs

| Locale | Device | Run |
| --- | --- | --- |
| en, en-GB | iPhone | 53083666198 |
| en, en-GB | iPad | 53083667819 |
| de, ja | iPhone | 53080528357 |
| fr, es, it | iPhone | 53083088397 |
| de, fr, es, it | iPad | 53083091233 |
| pt-BR, nl, pl, fi | iPhone | 53083670138 |
| pt-BR, nl, pl, fi | iPad | 53083671957 |
| he, zh-Hans, zh-Hant, fa | iPhone | 53083673778 |
| ja, he, zh-Hans, zh-Hant, fa | iPad | 53083675955 |
| en | Watch | 47740024693 |
| en | Add Audiobook | 47741819111 |
| de | Watch | 47707185239 |

The artifact names are `screenshots-iphone-pair`, `screenshots-ipad-pair`,
`screenshots-watch-pair` and `screenshots-add-book`; language captures live
under a subdirectory per language. One run can take several languages, such as
`-f language=de,fr`; each uses `search` and `nowPlaying` from its marketing file.
Publish iPhone and iPad sets and keep Watch with `-f publish_phone_and_ipad=true`. The combined workflow artifact is
`app-store-screenshots`.

## Published in App Store Connect

Version **1.1.1** carries metadata for all 14 localizations from
`marketing/<locale>.json`:

```text
en-US en-GB de-DE fr-FR es-ES it pt-BR nl-NL pl fi ja he zh-Hans zh-Hant
```

Every description names its own language's exact works total and contributing
sources, plus “sources for 14 other languages,” followed by the global source
line below. Every description also states that a downloaded book plays on Apple
Watch with no iPhone nearby:

```text
Library totals: 173,201 works and editions — LibriVox 21,816 · Project Gutenberg 78,377
· Litteratureaudio 740 · Liber Liber 5,093 · Wolne Lektury 7,693 · Aozora Bunko 17,345
· Project Ben-Yehuda 22,993 · Kanripo 3,305 · Ganjoor 13,758 · Perseus/First1KGreek 2,081
```

Screenshot sets were verified with the listing inspector:

```text
en-US APP_IPHONE_67 (10) / APP_IPAD_PRO_3GEN_129 (10) / APP_WATCH_SERIES_10 (2)
en-GB APP_IPHONE_67 (10) / APP_IPAD_PRO_3GEN_129 (10) / APP_WATCH_SERIES_10 (2)
de-DE APP_IPHONE_67 (8)  / APP_IPAD_PRO_3GEN_129 (8)  / APP_WATCH_SERIES_10 (2)
11 other localizations: APP_IPHONE_67 (8) / APP_IPAD_PRO_3GEN_129 (7) / APP_WATCH_SERIES_10 (4)
```

The English iPhone, iPad and watch sets were refreshed from the compact Now
Playing and watch UI. The 11 other localizations keep their existing localized
screenshots apart from the metadata update.

## Submission

Version **1.1.1** was submitted for review on 2026-12-07 with build **851**,
whose app target matches merged main. The review submission covers all 14
localizations above; no per-language submission is needed because Apple reviews
the version once. State after submission:

```text
version 1.1.1 state=WAITING_FOR_REVIEW build=851
review-detail contact=johnarleyburns@gmail.com notes=3435
```

The submit command attaches a VALID build, verifies App Review notes, reuses an
open draft submission when present, and marks the submission submitted. The
approved consumable tip needs no re-submission with this version.
