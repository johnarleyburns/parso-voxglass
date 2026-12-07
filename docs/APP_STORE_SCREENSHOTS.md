# App Store screenshots — English and German

This page records how the Voxglass iPhone, iPad and Apple Watch screenshots are
created, reviewed and published. CarPlay captures are intentionally out of scope
for this review.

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

| Locale | iPhone | iPad | Watch |
| --- | --- | --- | --- |
| en-US / en-GB | 10 (5 dark + 5 light) | 10 (5 dark + 5 light) | 2 (watchOS is always dark) |
| de-DE | 8 (4 dark + 4 light) | 8 (4 dark + 4 light) | 2 (watchOS is always dark) |

The full English set includes the Listen shelf and optional Support screen.
Localized store sets use the four-screen localized sequence (Now Playing, My
Books, Find, Settings) so no English generated copy can leak into a localized
shot. Watch screenshots are dark-only: watchOS has no light appearance, so the
old light/dark pairs were duplicates.

## Review findings fixed in this change

1. **Now Playing could save the wrong book.** The readiness marker fired for any
   presented Now Playing sheet. A restored *Frankenstein* session satisfied the
   marker before *Art of War* was presented, so the old English captures showed
   Frankenstein. The marker now checks the requested title first.
2. **German Now Playing title was not guaranteed.** The localized seed relied on
   Werther appearing in the first 12 popular German LibriVox results. It is now
   imported deterministically (`leiden_werther_librivox`).
3. **The Listen shot contained a truncated “Your reading” card** (`… wit…` and
   `Longest day: T`). Screenshot seeds now hide that generated card.
4. **Localized iPad light Now Playing was missing** from the published set.
   The listing now uploads eight localized iPad screens. The watch set dropped
   duplicate light/dark pairs: watchOS has no light appearance.
5. **Existing App Info localizations were never updated** when the localized
   name, subtitle or privacy URL changed. The publisher now patches the existing
   App Info record.
6. **Localized modes now always use `--localized-only`** so a forgotten workflow
   input cannot create a longer, partly untranslated set.
7. **Cross-links** were added to the English and German listings, and the
   English/German website footers now link the source code.

## Regenerating

```sh
# English full set
gh workflow run app-store-screenshots.yml --ref main -f mode=iphone-pair -f language=en \
  -f search='Alice in Wonderland' -f now_playing='Art of War'
gh workflow run app-store-screenshots.yml --ref main -f mode=ipad-pair -f language=en \
  -f search='Alice in Wonderland' -f now_playing='Art of War'
gh workflow run app-store-screenshots.yml --ref main -f mode=watch-pair -f language=en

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

## Capture runs

| Locale | Device | Run |
| --- | --- | --- |
| en | iPhone | 47707172873 |
| en | iPad | 47710240925 |
| en | Watch | 47707177558 |
| de | iPhone | 47707180228 |
| de | iPad | 47707182794 |
| de | Watch | 47707185239 |

The artifact names are `screenshots-iphone-pair`, `screenshots-ipad-pair` and
`screenshots-watch-pair`; language captures live under an `en/` or `de/`
subdirectory. The combined workflow artifact is `app-store-screenshots`.

## Published in App Store Connect

Editable version **1.1.1** now carries:

- **en-US** — 10 iPhone, 10 iPad, 2 Watch; localized metadata from
  `marketing/en-US.json`
- **en-GB** — 10 iPhone, 10 iPad, 2 Watch; localized metadata from
  `marketing/en-GB.json`
- **de-DE** — 8 iPhone, 8 iPad, 2 Watch; localized metadata from
  `marketing/de-DE.json`

The sets were verified with the listing inspector:

```text
en-US APP_IPHONE_67 (10) / APP_IPAD_PRO_3GEN_129 (10) / APP_WATCH_SERIES_10 (2)
en-GB APP_IPHONE_67 (10) / APP_IPAD_PRO_3GEN_129 (10) / APP_WATCH_SERIES_10 (2)
de-DE APP_IPHONE_67 (8)  / APP_IPAD_PRO_3GEN_129 (8)  / APP_WATCH_SERIES_10 (2)
```

The version is intentionally left **editable**, not submitted, so the owner can
review the listing in App Store Connect before release.
