# Litteratureaudio (French) — direct-library research

**Status:** research only. I added only this report; I made no app source, test, docs-site, or git changes.

**Checked:** 2026-12-05 UTC (live site/API). Counts drift by a few records per day.

**Repo contract read first:** `README.md` (direct-library contract, priority order, 16-language UI) and `CLAUDE.md` (“Adding a content source — privacy policy is mandatory”, Swift 6, physical-device-first).

---

## Bottom line

Litteratureaudio is technically easy to integrate: it exposes public WordPress REST endpoints, a custom `play` endpoint that returns ordered tracks with direct MP3 URLs, and static `Accept-Ranges` MP3 files. A bundled audio index plus live per-book detail would fit Voxglass’s existing Liber Liber/Wolne Lektury architecture cleanly.

The blocker is rights, not code:

- The site is **audio-only**. It hosts **no text or EPUB catalogue**; “Consulter la version texte” links go to Wikisource, Gallica, ebooksgratuits, archive.org, publisher/personal pages, or forum threads. There is no honest “Litteratureaudio Books” stream to add.
- The site’s own help says the **audio files and translations are not public domain** and that, absent another licence, reuse requires **prior permission from the narrator(s)**. Only **740 of 9,907** audio-catalogue entries carry an explicit Creative Commons term; **9,167 have no licence term** and fall back to “permission required.”
- Of the 740 CC entries, **649 are Non-Commercial** (`BY-NC`, `BY-NC-SA`, `BY-NC-ND`). Only **91** are CC0/BY/BY-SA/BY-ND, and only **78** if No-Derivatives is also excluded.
- Voxglass is free today, but has an optional tip and stated future monetization. Whether that is “non-commercial” for CC NC purposes needs counsel, not an engineering assumption.

**Recommendation:** do **not** expose a Litteratureaudio menu entry, and never add its network requests without the privacy disclosure, until either (a) the association/narrators grant written permission covering streaming **and** offline downloads, or (b) the owner explicitly accepts a much smaller, rights-cleared subset (78–91 works) and the contract is amended for an audio-only direct library. If approved, ship it as **Litteratureaudio Audiobooks only**, with `languageID = "fre"`, a bundled audio index, live detail, and the privacy-policy update in the same PR. Do not invent a Books/EPUB stream.

---

## 1. Site/API reality

### Host, anti-bot, and rate limits

| Check | Result |
|---|---|
| Server / CDN | Apache; **no Cloudflare** headers, no `cf-ray`. |
| HTML homepage | Without a cookie, returns a 2,132-byte “Cliquez pour continuer” interstitial asking for JavaScript/cookies. It sets `couverturedulivre=ouverte` for 7 days and reloads. With that cookie, the real 237 KB homepage. |
| API / MP3 | **Do not require the cookie.** `/wp-json/...`, `/wp-json/play/...`, and `/mp3/...` all returned 200 without it. |
| Rate limiting | No `RateLimit-*`, `Retry-After`, or 429 observed across a 100-page/4-worker catalogue pull. Do not assume unlimited: use a descriptive User-Agent, 2–4 concurrent requests for generation, backoff on 5xx/timeouts, and cache. |
| robots.txt | Disallows `/?s=` (HTML search), `/*?download=`, `/*?nonce=`, `/*/d?nonce=`, `/*?replytocom=`. It does **not** disallow `/wp-json/` or `/mp3/`. REST responses carry `X-Robots-Tag: noindex`. |
| Tracking on HTML pages | Pages load Google Analytics/AdSense. Use the JSON/MP3 endpoints only; never load the site’s HTML/JS in a WebView. |
| Official API? | None documented. The WordPress REST API and the custom `play` namespace are discoverable but unversioned and without an SLA. Treat them as third-party endpoints and parse defensively. |

### Endpoint map (all verified live)

| Endpoint | Status / shape | Use |
|---|---|---|
| `GET https://www.litteratureaudio.com/wp-json/wp/v2/posts` | 200; `X-WP-Total: 10118`, `X-WP-TotalPages: 102` with `per_page=100`. Standard WP pagination. | Full post catalogue, search, incremental refresh. |
| `GET .../wp-json/wp/v2/posts?categories=1&per_page=100&page=N` | 200; category `Livre audio`; `X-WP-Total: 9907`, 100 pages. | The audio catalogue index. |
| `GET .../wp-json/wp/v2/posts/{id}` | 200; one post with `title.rendered`, `link`, `meta`, `licence`, `auteur`, `voix`, `modified`. | Metadata; `meta.post` / `meta.items` enumerate tracks; `meta.duration` is total milliseconds. |
| `GET .../wp-json/wp/v2/posts?search=...` | 200; paginated. “Victor Hugo” returned `X-WP-Total: 450` (broad full-text, includes mentions). | Optional live search; less precise than the local index. |
| `GET .../wp-json/wp/v2/auteur?search=...` | 200; taxonomy terms with counts. `hugo` → `Victor Hugo`, id 229, count 822. | Author-name search and index term join. |
| `GET .../wp-json/wp/v2/voix?per_page=100` | 200; narrator (“donneur de voix”) terms; 371 terms. | Narrator names for index. |
| `GET .../wp-json/wp/v2/licence?per_page=100` | 200; 7 terms. | Licence join. |
| `GET .../wp-json/wp/v2/station?per_page=100&page=N` | 200; custom post type `station` = “Pistes”; `X-WP-Total: 62887`, 629 pages. Each track has `meta.stream`, `meta.duration` (often 0), `voix`, `auteur`, `featured_media`. | Bulk track inventory only. It has no parent/post filter; track grouping comes from the **post** meta, not this endpoint. |
| `GET .../station` (HTML page) | **404.** | Do not use. |
| `GET .../wp-json/play/play/{postID}` | 200. **Array** for a playlist, **object** for a single track. Each track has `id`, `title`, `stream_url`, `artwork_url`, `user` (HTML `<span class="voix">Name</span>`), `user_url`, `duration` (often `""` for playlist tracks), `download_url` (nonce wrapper). | **Best detail endpoint.** Use this for import. |
| `GET .../wp-json/play/search?search=...` | 200; max **10 posts** plus matching `user` records. No pagination. `author` is the narrator, not the work author. Unknown query → `[]`. | Type-ahead only; not a full search API. |
| `GET .../embed/{postID}` | **500** in testing. | Do not use. |
| `GET .../mp3/<file>.mp3` | 200; `Content-Type: audio/mpeg`, `Accept-Ranges: bytes`, ETag/Last-Modified, long cache. | Direct playback/download. |

**Pagination:** `per_page` max is **100**. `per_page=101` and `per_page=200` return HTTP 400. Use `page=1...N`, read `X-WP-Total`/`X-WP-TotalPages`/`Link: rel="next"`. `orderby=modified&order=desc` is supported for refresh.

**Worked examples:**

```sh
curl -sS 'https://www.litteratureaudio.com/wp-json/wp/v2/posts?categories=1&per_page=100&page=1&_fields=id,slug,link,title,modified,meta.duration,licence,auteur,voix'

curl -sS 'https://www.litteratureaudio.com/wp-json/play/play/376731'
# -> [ { "id":"376759", "title":"Chap 01 - ...", "stream_url":".../mp3/...mp3",
#        "user":"<span class=\"voix\">Daniel Luttringer</span>", "duration":"" }, ... ]

curl -sS 'https://www.litteratureaudio.com/wp-json/play/play/376116'
# -> { "id":376116, "stream_url":".../mp3/...mp3", "duration":"180000", ... }

curl -sSI 'https://www.litteratureaudio.com/mp3/Anonyme_-_L_Homme_qui_a_tue_Hitler_Chap01.mp3'
# -> 200, audio/mpeg, accept-ranges: bytes
```

**Post metadata shape** (important for a compact index):

```json
{
  "id": 376731,
  "title": {"rendered": "L&rsquo;Homme qui a tué Hitler"},
  "link": "https://www.litteratureaudio.com/livre-audio-gratuit-mp3/lhomme-qui-a-tue-hitler.html",
  "meta": {
    "type": "playlist",
    "post": "376759,376760,376761,376762",
    "items": ["376759:Chap 01 - ...", "376760:Chap 02 - ..."],
    "duration": 5340000
  },
  "licence": [],
  "auteur": [216],
  "voix": [1869]
}
```

- `meta.type` is `playlist` (4,990), `single` (4,887), or legacy `"1"` (30 playable singles). Do not rely on `type` alone; test `meta.stream` / `meta.items` or call `play/play`.
- `meta.duration` is **milliseconds**. 43 of 9,907 entries have `0`.
- `meta.items` gives track IDs and titles; `meta.post` gives comma-separated IDs for playlists. Stream URLs are not in the post; fetch `play/play/{postID}`.
- For single posts, `meta.stream` is the MP3 URL directly.
- HTML entities are common in `title.rendered` (`&rsquo;`, `&eacute;`, `&laquo;`). Decode fully, or prefer `play/play` titles (plain UTF-8) for chapters.

### Audio URL patterns, ranges, durations

- 400/400 sampled `station` tracks used `https://www.litteratureaudio.com/mp3/<filename>.mp3`; no external hosts and no non-MP3 formats in the sample. Treat the URL as opaque rather than constructing filenames.
- `download_url` is a nonce wrapper (`...?nonce=...` or `/d?nonce=...`) and robots-disallowed. **Persist `stream_url`, never the nonce URL.**
- MP3s are static and support byte ranges, so AVPlayer streaming and resumable downloads work. URLs do not appear to expire.
- Per-track durations are usually blank/0. `play/play` gives `duration` for singles (ms string) but playlist tracks are often `""`. Use post `meta.duration` for the book total and probe per-track duration at import (bounded concurrency).
- 40/40 random `play/play/{id}` calls succeeded (237 tracks total); no empty stream in that sample. Still guard empty `stream_url` and `[]`.

### Narrators

- Each track’s `user` is an HTML span: `<span class="voix">Daniel Luttringer</span>`, with `user_url` to the narrator page. This is the best per-recording narrator field.
- The post’s `voix` taxonomy lists all narrators for the work (one or more). Use it for book-level narrator metadata and search.
- **Collective projects** often use a single `voix` term and `user` value such as `Projet collectif`, while the actual individual credits (role-by-role) live only in the page prose. Do not promise exact per-role credits from structured data; preserve the collective label and, if needed, the source page URL.
- The site’s association page says 335 narrators; the API exposes 371 `voix` terms (including collectives/inactive aliases). Use API terms, not the marketing number.

### Licences (per work, not per track)

The `licence` taxonomy is on the **post**, not on `station` tracks. All tracks in a work share the post’s licence. Terms (API, category `Livre audio`):

| Slug | Meaning | Count in audio catalogue | All posts |
|---|---|---:|---:|
| `domainepublic` | CC0 / public-domain dedication | 3 | 3 |
| `by` | CC BY | 51 | 51 |
| `by-sa` | CC BY-SA | 24 | 24 |
| `by-nd` | CC BY-ND | 13 | 13 |
| `by-nc` | CC BY-NC | 32 | 34 |
| `by-nc-sa` | CC BY-NC-SA | 330 | 336 |
| `by-nc-nd` | CC BY-NC-ND | 287 | 288 |
| *(none)* | No explicit licence | **9,167** | 9,369 |

- Item pages link the CC 4.0 deed (e.g. `https://creativecommons.org/licenses/by-nc-sa/4.0/deed.fr`), even though term names omit the version.
- **740** audio-catalogue works have an explicit CC term; **9,167** do not. Across all post types, 749 have a term.
- **91** are non-NC (`CC0` 3 + `BY` 51 + `BY-SA` 24 + `BY-ND` 13). **78** if ND is excluded too.
- **649** are NC (`BY-NC` 32 + `BY-NC-SA` 330 + `BY-NC-ND` 287).

### Text/EPUB: none

There is **no text or EPUB endpoint, category, or download** on Litteratureaudio. It is an audiobook library. The page’s “Consulter la version texte de ce livre audio” is an outbound link. In a 30-page sample:

- 27 pages had a text link; 3 had none.
- Hosts included `fr.wikisource.org` (7), `ebooksgratuits.com` (3), `gallica.bnf.fr` (2), `archive.org`, publisher/personal pages, `litteratureaudio.com/sujet/...` forum threads, and one commercial publisher page.
- None was an EPUB hosted by Litteratureaudio.

The site’s own “E-books gratuits sur internet” page is a link list (Classiques des sciences sociales, Ebooks libres et gratuits, Gallica, Wikisource), not a Litteratureaudio text catalogue. Do not turn those links into a Voxglass text stream: licences, formats, and even availability vary per link, and some are commercial.

---

## 2. Catalogue size and language gating

### Size (live API, 2026-12-05 UTC)

| Measure | Count |
|---|---:|
| All WordPress posts | 10,118 |
| `Livre audio` category | **9,907** |
| `Sommaire` category (serialized-book index posts; not playable) | 185 |
| `Sélection Thématique` category | 21 |
| `Blog` category | 4 |
| `station` tracks | **62,887** |
| Playlist works | 4,990 |
| Single works | 4,887 |
| Legacy single works (`meta.type = "1"`) | 30 |
| Explicit CC works in audio catalogue | 740 |
| No explicit licence in audio catalogue | 9,167 |
| Author terms | 1,894 |
| Narrator (`voix`) terms | 371 |
| Raw total duration (sum of post `meta.duration`) | ~24,206 hours |
| Average duration | ~2 h 27 min |
| Longest listed work | ~99.6 hours |

- **Unique works are lower than 9,907.** Normalized title+author grouping gives **9,504** keys; title-only gives 9,190. There are 384 duplicate title/author groups containing 787 records (alternate narrations/versions and repeated short works). This is a heuristic, not a rights or bibliographic dedupe.
- Victor Hugo alone has 128 audio works (`posts?categories=1&auteur=229`); the `auteur` term reports 822 because it also counts 689 `station` tracks. Author-based browsing/search matters, but do not treat taxonomy term counts as work counts.
- “9,906” in the README is one day stale; use 9,907 for this snapshot.

### Language gating: use `fre`, not `fr` or `fra`

- French is **already** an interface language (one of the 16) and already has a book-language row: `LibriVoxLanguage(id: "fre", languageCode: "fr", tokens: ["fre", "fra", "French"])`. `LibriVoxLanguageCounts` currently shows 316 French LibriVox titles.
- **No 16-language UI change and no project.yml `knownRegions` change is needed for French.** The new source menu labels need translations in all existing locales, but French is already a locale.
- The direct-library gate must use the **book-language picker value `fre`**:

```swift
public enum LitteratureAudioSource {
    public static let languageID = "fre"
    public static func isEnabled(for selectedLanguages: Set<String>) -> Bool {
        selectedLanguages.isEmpty || selectedLanguages.contains(languageID)
    }
}
```

- `LitteratureAudioBook.languages` should be `["fre"]` so `MergedSearchRanker` language filtering and `GutenbergLanguagePreference.codes(for:)` work identically to Wolne/Liber Liber.
- Do not gate on the interface locale (`fr`) or on `fra` alone. If legacy settings ever contain `fra`, consider an explicit alias in the gate, but the picker stores `fre`.
- If text is added later, the **speech** language is BCP-47 (`fr-FR` or `fr`), not `fre`; `ReadWithAILanguage.canonicalCode` already maps `fre`/`fra`/`fr` to `fr`.

### Audio and text independence

- Audio can be a fully independent stream: bundled index search is local; detail/MP3 are live; a failed detail or MP3 does not affect search or other sources.
- There is no Litteratureaudio text stream to make independent. Adding a `Litteratureaudio Books` menu entry with an empty/fake endpoint would violate the contract and mislead users.
- French text is already covered by Project Gutenberg through the existing Gutenberg/Read with AI stream; adding a direct text stream would be a separate rights/product decision, not a Litteratureaudio feature. (The README’s 1,113 EPUB figure belongs to Italian, not French; do not reuse it as a French count.) If a **direct** French text stream is required, choose a separate provider (e.g. a future Wikisource/Gallica pipeline) with its own rights review, privacy disclosure, and independent tests. Do not repurpose Litteratureaudio’s outbound text links.

**Contract consequence:** the current `CLAUDE.md` contract says every direct library must expose independent audio and text streams and include both in All. Litteratureaudio cannot satisfy that as scoped. The owner must either (a) amend the contract for audio-only providers, or (b) pair it with a separate French text source. This is an explicit decision, not something to paper over with an empty Books entry.

---

## 3. Licensing

### What the site says (exact)

From the help page, section 5.2 (“Quels sont les droits d’utilisation de vos fichiers audio et de vos traductions ?”, `https://www.litteratureaudio.com/aide#5-2`):

> « Les fichiers audio et les traductions que nous proposons ne sont pas dans le domaine public et restent la propriété intellectuelle de leurs auteurs respectifs. En l’absence d’autre mention, toute utilisation d’un fichier audio ou d’une traduction est donc soumise à l’accord préalable du ou des donneurs de voix en question. Cet accord ne pose généralement pas de problème dès lors que votre demande va dans le sens d’une utilisation circonscrite, désintéressée (pas de profit), avec mention claire de la source. »

Translation: the audio files and translations are **not public domain**; they remain the intellectual property of their authors. Absent another licence, any use requires the **prior agreement of the narrator(s)**. Such agreement is usually given for a circumscribed, non-profit use with clear source attribution. Permission requests go to `contact@litteratureaudio.com`.

Item pages reinforce this. A page with no CC term shows:

> « Licence d’utilisation : Réutilisation du livre audio soumise à autorisation préalable. »

A CC page shows the deed badge and link, e.g. `CC BY-NC-SA : Attribution - Pas d’Utilisation Commerciale - Partage dans les Mêmes Conditions` linking to `creativecommons.org/licenses/by-nc-sa/4.0/deed.fr`.

This directly contradicts the README’s planning assumption that the non-CC recordings are “presented as public-domain readings.” The **underlying text** may be public domain in France; the **recording** is not, and the site says so.

### Layered rights to review

1. **Underlying work**: site says authors/translators dead >70 years (French public domain). Voxglass ships worldwide; status can differ by territory.
2. **Translation**: the site says translations are not public domain. A translation credit may be required even when the source text is PD. The API has no translator field; translator credits appear only in page prose (e.g. “Traduction : Nicolas Artaud”).
3. **Narration/performance**: owned by the narrator(s); the CC term (if any) is the narrator’s chosen licence. No term = permission required.
4. **Music/illustrations**: pages list “Références musicales” and cover-art credits. The recording licence may not cover embedded music or cover images. Do not assume.
5. **Database rights**: bulk-extracting 9,907 records from an EU/French site may implicate sui generis database rights even for factual metadata. Ask the association before building a bulk index.

### CC variant implications (for counsel, not engineering)

| Licence | Works | Main obligation / risk |
|---|---:|---|
| CC0 | 3 | No attribution legally required; preserve source anyway. |
| CC BY | 51 | Attribution required; commercial use allowed. |
| CC BY-SA | 24 | Attribution + share-alike for adaptations. Keep original MP3 bytes; if Voxglass transcodes/remixes, share-alike may attach. |
| CC BY-ND | 13 | Attribution; no derivatives. Stream/download original bytes; do not transcode. |
| CC BY-NC | 32 | Attribution; non-commercial only. Optional tip/future monetization needs counsel. |
| CC BY-NC-SA | 330 | Attribution + non-commercial + share-alike. |
| CC BY-NC-ND | 287 | Attribution + non-commercial + no derivatives. |
| No term | 9,167 | Prior narrator permission required; the site’s default is not a licence. |

**Practical reading:** 91 works are in the least-restrictive CC set (78 if ND is unacceptable). 649 are NC and need a commercial/non-commercial determination. 9,167 need permission. The planned “French native audio from 316 to ~10,200” impact is **not available** on the current site terms without permission.

### Attribution Voxglass must preserve

For every imported recording, preserve and display:

- Work title, author, and translator if credited.
- Narrator(s), per track where known; collective label where the source only gives one.
- Source: **Litteratureaudio.com**, operated by **Des Livres à Lire et à Entendre**; link to the item page.
- Exact licence name and deed URL (e.g. “CC BY-SA 4.0” + link). Do not reduce it to “public domain.”
- “No modifications” statement if Voxglass only streams/downloads the original; if any adaptation occurs, state it and comply with SA/ND.
- A takedown/contact path (`contact@litteratureaudio.com`) in the source details or support page.

Do **not** copy the site’s descriptive prose into `Book.summary` without permission; it is original editorial text. Use only factual metadata plus a generated attribution block. Cover art has no stated licence; either omit covers or use the source-hosted image with credit after review.

### Permission path

Send a written request to `contact@litteratureaudio.com` covering:

- Who: Voxglass / Parso Consulting; free iOS app; no ads, analytics, accounts, or tracking.
- What: stream **and** offline-download the recordings inside the app; display title/author/narrator/licence/source; no resale, no AI training, no voice cloning, no redistribution of isolated audio files.
- Scope: all 9,907 or a named subset; worldwide; duration; attribution wording; takedown process.
- Ask the association to confirm whether it can grant permission on behalf of narrators or identify the rights holders for each work.
- Retain the dated permission and item-level provenance with the release record (extend `docs/CONTENT_RIGHTS_EVIDENCE.md`).

This is research, not legal advice. Have counsel review CC NC/ND, translation/music rights, and worldwide public-domain status before shipping.

---

## 4. Integration design

### Scope decision first

Pick one before writing code:

1. **Preferred if the association grants permission:** audio-only direct library, all rights-cleared works, bundle index, live detail, privacy update, contract amendment for audio-only.
2. **If permission is refused:** ship only the 78–91 non-NC CC works after counsel clears ND/SA; describe it honestly as a small curated set.
3. **If the owner insists on the current two-stream contract:** do not ship Litteratureaudio now; pursue a separate French text source first.

The design below assumes option 1 or 2: **audio only**.

### Proposed Swift types / store / client boundaries

Put this in `Voxglass/Core/Catalog/LitteratureAudioCatalog.swift` (new), following the existing `LiberLiberCatalog.swift`/`WolneLekturyCatalog.swift` style.

```swift
public struct LitteratureAudioBook: Codable, Identifiable, Equatable, Sendable {
    public var postID: Int
    public var slug: String
    public var title: String
    public var authors: [String]
    public var narrators: [String]
    public var detailsURL: URL
    public var coverURL: URL?
    public var duration: TimeInterval?
    public var trackCount: Int
    public var licence: LitteratureAudioLicence
    public var modifiedAt: Date?

    public var id: String { "litteratureaudio:\(postID)" }
    public var languages: [String] { ["fre"] }
    public var hasAudio: Bool { true }
    public var authorLine: String {
        authors.isEmpty
            ? String(localized: "Unknown author", bundle: .module)
            : authors.joined(separator: ", ")
    }
}

public enum LitteratureAudioLicence: String, Codable, Sendable {
    case cc0 = "domainepublic"
    case by = "by"
    case bySa = "by-sa"
    case byNd = "by-nd"
    case byNc = "by-nc"
    case byNcSa = "by-nc-sa"
    case byNcNd = "by-nc-nd"
    case permissionRequired = "permission-required"
}

public struct LitteratureAudioDetail: Equatable, Sendable {
    public struct Track: Equatable, Sendable {
        public var id: Int
        public var title: String
        public var streamURL: URL
        public var narrator: String?
        public var duration: TimeInterval?
    }
    public var tracks: [Track]
    public var coverURL: URL?
    public var licence: LitteratureAudioLicence
    public var totalDuration: TimeInterval?
}

public struct LitteratureAudioClient: @unchecked Sendable {
    public static let audioIndexName = "litteratureaudio-audiobooks"
    public static func interactiveSession() -> URLSession
    public static func loadAudioIndex(bundle: Bundle? = nil) -> [LitteratureAudioBook]
    public func detail(for book: LitteratureAudioBook) async throws -> LitteratureAudioDetail
}

@MainActor @Observable
public final class LitteratureAudioStore {
    public private(set) var audiobooks: [LitteratureAudioBook]
    public private(set) var audiobooksError: String?
    public func search(_ query: String, limit: Int = 50) -> [LitteratureAudioBook]
    public func detail(for book: LitteratureAudioBook) async throws -> LitteratureAudioDetail
}
```

- `LitteratureAudioClient.interactiveSession()`: ephemeral, request timeout 25 s, resource 60 s, `waitsForConnectivity = false`, User-Agent `Voxglass/1.1 (iOS; Litteratureaudio)`, `Accept: application/json`.
- Add a pure `LitteratureAudioSearch.rank` (testable without network) and `LitteratureAudioError` cases: `invalidResponse`, `noPlayableAudio`, `unsupportedLicence`, `indexUnavailable`.
- `loadAudioIndex(bundle:)`: decode `litteratureaudio-audiobooks.json` from `Voxglass/Core/Resources/CuratedLists/` via `Bundle.module` (same fallback path as Liber Liber). No network at init.
- `detail(for:)`: `GET /wp-json/play/play/{postID}`; normalize array vs object; strip `user` HTML; validate `https` + `.mp3`; read `duration` ms; join post licence/cover from the index or a post fetch. Throw `LitteratureAudioError.noPlayableAudio` for empty/blank stream.
- **No text store/client.** If a French text source is added later, make it a separate type/client/store and separate `FindSourceFilter` cases; never share error state with audio.
- Follow Swift 6 strict concurrency and the repo's `Date`/`UUID` seams; inject a clock into the store if it timestamps refreshes (the existing direct stores call `Date()` directly, but new production code should use the seam).

### Audio index vs live text

| Stream | Strategy |
|---|---|
| Audio | **Bundled index** (`litteratureaudio-audiobooks.json`) for instant offline search; **live detail** per import via `play/play/{postID}`. Index refreshed with app releases (or an owner-approved hosted snapshot), not 100 live pages on app launch. |
| Text | **None.** Do not invent one. If added later, live text provider with its own client, cache, error, privacy, and tests. |

A minimal index record needs: `postID`, `slug`, `title`, `authors`, `narrators`, `detailsURL`, `coverURL` (optional), `duration`, `trackCount`, `licence`, `modifiedAt`, plus optional `genre`/`period`/`region` for search. Estimate: ~3.2 MB raw for 9,907 records with minimal fields; ~3.5–4.5 MB with resolved names/licence. That is acceptable as an app resource, but if the owner wants a smaller binary, either compress it (gzip at build, inflate at load) or ship only the rights-cleared subset (~30 KB for 91 works). Do not bundle 62,887 track titles; fetch detail per import.

### Index generation

Add a SwiftPM executable under `Tools/LitteratureAudioIndex` (pattern: `Tools/LibriVoxLanguages`), output `Voxglass/Core/Resources/CuratedLists/litteratureaudio-audiobooks.json`:

1. Fetch `/wp-json/wp/v2/auteur`, `/voix`, `/licence` terms in 100-item pages; build ID→name maps.
2. Fetch `posts?categories=1&per_page=100&page=1...` with fields `id,slug,link,title,modified,meta,licence,auteur,voix`; use 2–4 concurrent requests and backoff.
3. Keep only published `Livre audio` posts with a playable marker (`meta.type` single/playlist/`"1"`, `meta.stream` or `meta.items` non-empty).
4. Apply the rights policy: default to the cleared subset; if full permission is granted, include all. Record `licence` even for permission-required items so the app can enforce download/stream policy.
5. Normalize HTML entities/whitespace; sort by `postID`; dedupe exact `postID`; validate `https` URLs, no nonce/download URLs, no external MP3 hosts.
6. Write a header with `schemaVersion`, `generatedAt`, source URL, counts by licence. Optionally emit a `--check` summary.

Do not run this generator in CI against the live site; run it as a release tool and commit the snapshot. Add a fixture-based decode test. If the owner prefers a Python script, the output contract is what matters, but a Swift tool matches the repo and can be run with `swift run`.

### Search

- Local ranking over the bundled index, same shape as `LiberLiberSearch`/`WolneLekturySearch`: exact title > prefix > contains > author > narrator > genre/period/region.
- Fold French accents and ligatures: `é/è/ê/ë → e`, `à/â → a`, `î/ï → i`, `ô → o`, `ù/û/ü → u`, `ç → c`, `œ → oe`, `æ → ae`, `ÿ → y`. Reuse `GutenbergCatalogIndex.fold` then add the French replacements.
- Search fields: `title`, `authors`, `narrators`, `genre`, `period`, `region`; tokens must all match.
- If live search is ever needed, use `posts?search=` for full-text plus `auteur?search=` for author names; do not rely on `play/search` (10 posts + users, no pagination). Do not use the HTML `/?s=` page (robots-disallowed, cookie interstitial, analytics).
- Merged All ranking: add `.litteratureAudio(LitteratureAudioBook)` to `MergedSearchCandidate`, `isHumanNarrated = true`, `downloads = 0`, `languages = ["fre"]`. Add a `litteratureAudio` parameter to `MergedSearchRanker.rank` and a loop with `languageAllowed`.
- `MergedSearchRanker.titleCore` only strips English articles. French titles like “Les Misérables” may not group with a LibriVox “Misérables” row. Accept separate rows for v1, or add a French-aware title core carefully (global change; test all sources).
- For the exclusive source, call `rank(query: ..., litteratureAudio: results, preferredLanguages: selectedLanguages)` with only that array, so a Litteratureaudio row is primary (same pattern as `refreshWolneOnlyResults`/`refreshLiberLiberOnlyResults`).

### Import and duration behavior

Add `SourceKind.litteratureAudio` and `ContentKey.litteratureAudio(postID:)` (or a dedicated key passed directly):

```swift
case litteratureAudio
// content key: "litteratureaudio:\(postID)"
```

`LibraryRepository.importLitteratureAudio(_:detail:)`:

1. Guard `!detail.tracks.isEmpty`; else `LitteratureAudioError.noPlayableAudio`.
2. Dedupe by source URL/content key; return existing `BookWithChapters` if present.
3. `ensureDirectSource(kind: .litteratureAudio, title: "Litteratureaudio", url: book.detailsURL)`.
4. `Book`: title from catalog; authors from post `auteur` terms (fallback localized “Unknown author”); narrators = unique non-empty track narrators (or post `voix`); `summary` = generated attribution block (not site prose); `coverURL` only if rights-cleared; `isPending` false for explicit import (or follow existing direct-library behavior).
5. Chapters: one per track, `title` from `play/play` (trim repeated book title/“Chap XX” prefix only if safe), `sortKey` zero-padded index, `duration` from detail/probe, `remoteURL` = `streamURL`, `narrators` = [track narrator] if specific.
6. Durations: use `detail.totalDuration` for book display; probe each track with `AVURLAsset` (bounded concurrency, e.g. 4–6) because `play/play` playlist durations are usually blank and `station.meta.duration` is often 0. Existing `probeDurations` uses an unbounded task group; refactor to a bounded helper for 100+ track books.
7. Keep original MP3 bytes; do not transcode/re-encode. Offline download only if the rights policy allows it.
8. Insert with `bookContentKey: "litteratureaudio:\(postID)"`.

`LibraryStore.importLitteratureAudio` wraps the repository like the Liber Liber/Wolne wrappers. `AppServices` instantiates `LitteratureAudioStore` and `VoxglassApp` injects it into the environment.

**Attribution storage:** `Book` has no licence field. Minimal path: put a concise attribution block in `Book.summary` (shown in the About section) and keep `Source.title = "Litteratureaudio"`. Better path: add an optional `Book.rights`/`Book.attribution` field (nullable JSON column, migration, backup/restore, About UI) so all direct libraries stop losing licence data. Recommend the dedicated field if this is more than a one-off; otherwise summary is acceptable but weaker.

### Read with AI language handling

- **Not used for Litteratureaudio v1**: there is no text/EPUB, and native MP3s play through the normal audio engine.
- If a French text stream is added later: pass an explicit speech language (`fr-FR` or `fr`), not the catalog gate `fre`. `ReadWithAILanguage.canonicalCode` maps `fre`/`fra`/`fr` to `fr`, and `AVSpeechSynthesisVoice` matching uses that canonical code.
- `ReadWithAIImporter.downloadAndPrepare` currently sets `language: document.language` from EPUB `dc:language`; add a `languageOverride` parameter for direct-library text imports so a French EPUB with missing/ambiguous metadata still selects a French voice. `LibraryRepository.importReadWithAI` already persists `request.language` via `ReadWithAIVoicePreferences.setLanguage`; keep that path.
- If the EPUB has no language and no override, the existing backfill detects from text; for French direct text, explicit `fr-FR` is more reliable.

### UI, source menu, and All

- Add `FindSourceFilter.litteratureAudioAudiobooks` and `.litteratureAudioAudiobooks` to `SearchDestination` in `VoxglassPortable/Catalog/FindSearchLifecycle.swift`.
- Menu entry in `DiscoverView.discoverCatalogMenu` (a catalogue-menu entry, **not** a separate filter pill):
  - `Text("Litteratureaudio Audiobooks").tag(FindSourceFilter.litteratureAudioAudiobooks)`.
  - Keep the provider name untranslated; localize the noun (“Audiobooks”/“Livres audio”/…).
  - Show only when `LitteratureAudioSource.isEnabled(for: selectedLanguages)`.
  - **Do not add `Litteratureaudio Books`** unless a real text stream exists.
- `All` remains first and includes the new source by default. On `.all`, start the Litteratureaudio search task with LibriVox/Gutenberg/Wolne/Liber Liber; include it in `refreshCombinedResults`, `isSearchingCurrentSource`, `hasActiveCatalogResultsSurface`, `cancelSearchRequests`, and the `await`/cancel group.
- Exclusive `.litteratureAudioAudiobooks`: search the local index, then refresh combined results with only Litteratureaudio.
- Add a source-specific unavailable panel + Retry (index decode failure) and a preview alert (detail/import failure). A failed detail must not empty the index or other sources.
- `DiscoverView` language-change handler: clear Litteratureaudio results and reset the filter when `fre` is disabled; load when enabled. Do not copy the existing single-source `else` branch — it currently only checks `wolneEnabled` and leaves Liber Liber results behind. While touching this, fix `isSearchingCurrentSource(.all)` to include `isSearchingLiberLiber`; it currently omits it.
- `MergedSearchCandidate` display/open switch: add `.litteratureAudio`; label “Litteratureaudio”; open `LitteratureAudioBookPreview`.
- `SourceKind` badge/displayName in `VoxglassComponents.swift`: `("books.vertical", "LITTERATUREAUDIO")`, display name “Litteratureaudio”.
- New `LitteratureAudioBookPreview.swift`: title/author/narrator/licence/source; action “Preview audiobook”; import via `libraryStore.importLitteratureAudio`; no Read with AI button. For permission-required items, do not show the preview at all (filter them from the index) or show an explicit “Unavailable” state; do not silently import.
- `LibraryDetailLine`/My Books source label will use the new `SourceKind.displayName`; ensure it shows licence/attribution in the book’s About section.

### Privacy-policy update (same PR, release blocker)

Proposed English paragraph for `docs/privacy.html` (and localized pages):

> Direct libraries: When Polish is enabled, Voxglass also contacts Wolne Lektury; when Italian is enabled, it also contacts Liber Liber for native Italian audio and EPUB text; when French is enabled, it also contacts Litteratureaudio (litteratureaudio.com), operated by Des Livres à Lire et à Entendre, for native French audio recordings and cover art. These providers receive the same ordinary network information described above, such as your IP address and request details.

Also fix the older sentence that says nothing leaves the device “except requests for public catalog audio from the Internet Archive” — it is already inaccurate with Wolne/Liber Liber; change it to “except requests for public catalog audio and text from the providers named above.”

In-app `SettingsView` direct-libraries sentence:

> Direct libraries: Voxglass contacts Wolne Lektury when Polish is enabled, Liber Liber when Italian is enabled, and Litteratureaudio when French is enabled, only when you search or choose something to play or download. Those providers receive the ordinary network information needed to answer your request.

Files to update in the same change:

- `docs/privacy.html` and generated `docs/<locale>/privacy.html`.
- `marketing/site-i18n/*.json` (fr, es, it, nl, pl, fi, pt-BR, zh-Hans, zh-Hant) and the German privacy map in `scripts/build_localized_site.py`. **Do not run the script blindly:** `AVAILABLE` currently contains only `en` and `de`, and `main()` deletes locale directories not in `AVAILABLE`. Update the generator/set or use the pipeline that produced the existing `docs/fr` etc., then verify the generated `docs/fr/privacy.html` actually contains the new sentence, not just the source JSON.
- `Voxglass/Features/Settings/SettingsView.swift` privacy text and `Voxglass/Resources/Localizable.xcstrings` for all 16 app locales (state `translated` per the repo translation policy); run `scripts/sync_localization_catalogs.sh` after adding the new SwiftUI literals.
- Bump the privacy “Last updated” date.
- Add Litteratureaudio to the App Review external-services notes in `CLAUDE.md`/submission packet.
- Extend `docs/CONTENT_RIGHTS_EVIDENCE.md` with the dated help-page quote, licence counts, and permission record; update `README.md` direct-libraries/roadmap entries if shipped.
- Check `PrivacyInfo.xcprivacy`; no new required-reason API is expected, but verify.

A missing privacy update is a release blocker. Do not merge a menu entry, network request, or source type without it.

### Tests

Add `VoxglassTests/LitteratureAudioTests.swift` (fixture-based, no live network) plus contract updates:

1. `sourceOnlyEnablesForFrenchOrAllLanguages`: `["fre"]` and `[]` true; `["eng"]`, `["ita"]`, `["fra"]` false (or explicitly document alias behavior).
2. `catalogueBookCarriesFrenchMetadata`: `languages == ["fre"]`, `hasAudio`, stable `id`, content key `litteratureaudio:<postID>`.
3. `audioIndexDecodesAndSearchesLocally`: fixture with accents/narrators; search finds title/author/narrator.
4. `searchFoldsFrenchAccentsAndLigatures`: “miserables” → “Les Misérables”; “coeur” → “cœur”; “francois” → “François”.
5. `detailNormalizesPlaylistArrayAndSingleObject`: two fixtures (array + object); tracks ordered, stream URLs parsed, duration ms converted.
6. `detailParsesPerTrackNarratorAndStripsHTML`: `<span class="voix">…</span>` → plain name; collective label preserved.
7. `licenceMappingCoversAllSevenTermsAndDefault`: every slug + no term → `permissionRequired`; CC deed URLs.
8. `importCreatesChaptersWithRemoteMP3sAndNarrators`: stub detail; assert chapter remote URLs, narrator, title, duration fallback.
9. `importRejectsEmptyOrStreamlessDetail`: `noPlayableAudio`, no partial book row.
10. `indexUnavailableDoesNotAffectOtherSources`: Litteratureaudio empty/error; LibriVox/Gutenberg/All still return results.
11. `rankerIncludesLitteratureAudioInAllAndFiltersByLanguage`: preferred `fre` includes; `eng` excludes; `isHumanNarrated` true.
12. `exclusiveSourceKeepsLitteratureAudioPrimary`: ranker with only the array returns Litteratureaudio primary.
13. `FindTabContractTests`: menu contains “Litteratureaudio Audiobooks”; no “Litteratureaudio Books”; All still first; `All` search includes the new task; existing Wolne/Liber assertions remain.
14. `privacyPolicyNamesProvider`: grep `docs/privacy.html`, every generated locale privacy page, and `SettingsView` for “Litteratureaudio”; fail if missing.
15. Optional: `downloadPolicyHonorsLicence`: permission-required items cannot be downloaded; CC items follow policy.

Because there is no text stream, the literal “text still works when audio fails” test cannot be written for this provider. The tests above cover index/detail independence; if a French text stream is added later, add the two-way test required by the contract.

Run `swift test` (macOS full `VoxglassCoreTests`; Linux CI only runs portable tests, and this catalog code is in Core, so add macOS coverage). Use `URLProtocol` stubs like `WolneLekturyTests` for the store/client; never hit the live site in tests. Regenerate the Xcode project only if `project.yml` changes (new Core resource is already processed by SwiftPM).

### Rollout sequence

1. **Rights decision (blocking):** written permission or owner-approved cleared subset; counsel review of CC NC/ND, translations, music, covers, worldwide PD. No code PR before this.
2. **Index generator + snapshot:** build the tool, generate JSON, validate counts/licences/URLs, commit fixture. No UI yet.
3. **Core types/client/store + tests:** decode, search, detail, import; keep the existing direct-library patterns.
4. **Import/preview:** `SourceKind`, content key, repository, preview sheet, duration probing, attribution display.
5. **Find/All/menu:** `FindSourceFilter`, Discover integration, error/retry, language gating, source badge.
6. **Privacy + localization + docs:** same PR; verify generated localized pages and String Catalog.
7. **Physical-device QA:** search, import, stream, offline download, resume, CarPlay, background, failure states; per `CLAUDE.md`, use the physical iPhone, not a simulator.
8. **TestFlight/release:** label the build accurately; only the owner closes QA.

One PR per the repo’s “one task, one PR” rule; privacy and tests are part of the same change. Do not land an intermediate merge that exposes the source without disclosure.

---

## 5. Risks, open questions, recommendation

| Risk / question | Impact | Mitigation / decision |
|---|---|---|
| 9,167 recordings have no licence term and default to prior narrator permission | The planned ~10,200 French audio catalogue is not lawfully available | Obtain written permission or ship only the 78–91 non-NC CC works. |
| 649 CC works are Non-Commercial | Optional tip/future monetization may disqualify NC; counsel needed | Treat NC as unavailable until cleared; do not assume “free app” = non-commercial. |
| ND/SA terms | Transcoding/remixing/offline packaging could trigger ND/SA | Keep original MP3 bytes; no transcoding; legal review of offline copies. |
| No text/EPUB stream | Cannot satisfy the current two-stream direct-library contract | Amend the contract for audio-only, or pair with a separate French text provider. Do not fake a Books entry. |
| Undocumented custom `play` API | Plugin/theme changes can break detail; `/embed` already 500s | Bundled index + defensive parsing + per-book error UI; monitor with fixtures; ask association for stability/notice. |
| Bulk extraction / EU database rights | Index build may be unwelcome or restricted | Ask permission; keep the generator a release tool; do not hammer the site. |
| API/search drift | Live search is broad; `play/search` is only 10 posts; counts change daily | Use bundled index for search; refresh per release or owner-approved snapshot; `--check` counts. |
| Data quality | 43 zero durations, 30 legacy type `"1"`, 787 duplicate records, collective narrator labels, HTML entities | Validate/filter at generation; probe durations; dedupe heuristically; preserve source URL/credits. |
| Translator/music/cover rights | CC recording licence may not cover embedded third-party works | Do not copy prose/covers; preserve translator/music credits where shown; counsel review. |
| Privacy/analytics | Site HTML includes Google Analytics/AdSense | API/MP3 only; no WebView; ephemeral URLSession; disclose provider. |
| App Store / attribution | CC BY/BY-SA require visible attribution; NC/ND restrictions | Durable licence/attribution field or summary; About section; no export of restricted audio. |
| Localization | New menu/privacy strings; site privacy pages | Translate all 16 app locales and all generated site locales; same PR. The site generator currently lists only en/de in `AVAILABLE` and deletes other locale directories, so fix/verify that path before running it. |
| Contract test / privacy automation | No existing privacy test; `FindTabContractTests` reads source text | Add the grep contract test; update menu assertions. |
| Index size | ~3.5–4.5 MB for 9,907 works | Acceptable as a resource; compress or ship only cleared subset if needed. |
| API stability / takedown | Site can change or remove works | Store source URL; show licence/source; provide takedown contact; keep snapshot versioned. |

### Open questions for the owner

1. Will the association grant permission for all 9,907, a subset, or only the CC works? Can it grant on behalf of narrators?
2. Is Voxglass’s optional tip/future monetization compatible with CC BY-NC? Counsel must answer.
3. Does the owner accept an **audio-only** direct library and a contract amendment, or should French wait for a separate text provider?
4. Is the 78–91-work rights-clean subset worth shipping, given the small impact (French native audio 316 → ~407)?
5. Should licence/attribution be a new `Book` field (migration/backup) or stored in `summary` for v1?
6. Should the index be bundled per release or hosted on the existing R2 mirror (new endpoint/privacy disclosure)?
7. How should collective-project narrator credits be displayed when the API only says “Projet collectif”?
8. Do we include cover art at all, given no stated image licence?
9. Do we need a takedown/rights-contact flow in-app before launch?

### Recommendation

**Do not ship Litteratureaudio as a direct library yet.** The technical integration is straightforward, but the current site terms make the planned 9,907-work library a rights problem, and the site cannot supply the text stream the current contract requires. The honest options are:

- **Best:** negotiate written permission with Des Livres à Lire et à Entendre for streaming + offline downloads, then ship an **audio-only** source with a bundled index, live detail, `fre` gating, visible attribution, and the privacy update. Amend the direct-library contract for audio-only providers.
- **Fallback:** ship only the 78–91 non-NC CC works after counsel clears ND/SA, clearly labelled as a small curated set. This is legally cautious but far below the README’s impact estimate.
- **If neither:** defer Litteratureaudio; keep French text on Gutenberg and pursue a rights-clean French audio source or a separate French text provider.

Do not use the site’s outbound “version texte” links as a Voxglass text/EPUB stream, and do not describe the recordings as public domain.

---

## Appendix: reproduction / verification notes

- Homepage interstitial cookie: `couverturedulivre=ouverte`; API/MP3 do not need it.
- `per_page` max 100; 101/200 → HTTP 400.
- `GET /wp-json/wp/v2/posts` total 10,118; `categories=1` total 9,907; `station` total 62,887.
- `GET /station` → 404; `GET /wp-json/wp/v2/station` → 200.
- `GET /embed/376731` → 500; use `GET /wp-json/play/play/376731`.
- `GET /wp-json/play/play/{id}` → array for playlist, object for single.
- MP3 HEAD → `200`, `audio/mpeg`, `accept-ranges: bytes`; static `/mp3/` URL, no cookie.
- 400/400 sampled tracks: same-host `/mp3/*.mp3`; 40/40 sampled details: 237 tracks, no empty stream.
- 9,907 audio posts: 4,990 playlist, 4,887 single, 30 legacy `"1"`; 43 zero total duration.
- 9,907 records → 9,504 normalized title+author keys; 384 duplicate groups / 787 records; 9,190 title-only keys.
- Licence counts are from the live API on 2026-12-05; the public licence page showed slightly older counts. Regenerate rather than hardcoding counts.

**Limits:** this is provider research and site-text interpretation, not legal advice. The 40/40 detail sample and 30-page text-link sample are representative, not exhaustive. The custom `play` endpoint has no documented contract or SLA. No app code, tests, docs site, or git state was modified for this report.
