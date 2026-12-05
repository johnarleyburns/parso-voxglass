import Foundation
import Observation

/// Errors surfaced by the optional Wolne Lektury public-domain library.
public enum WolneLekturyError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse
    case noPlayableAudio
    case noReadableText

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Wolne Lektury returned an unexpected response."
        case .noPlayableAudio:
            return "This Wolne Lektury title has no playable audio files."
        case .noReadableText:
            return "This Wolne Lektury title has no readable EPUB file."
        }
    }
}

/// One work from the Wolne Lektury catalogue. The list endpoint is enough for
/// search results; audio/EPUB links are loaded lazily from the detail endpoint.
public struct WolneLekturyBook: Codable, Identifiable, Equatable, Sendable {
    public var slug: String
    public var title: String
    public var author: String
    public var genre: String?
    public var epoch: String?
    public var kind: String?
    public var hasAudio: Bool
    public var coverURL: URL?
    public var detailsURL: URL

    public init(
        slug: String,
        title: String,
        author: String,
        genre: String? = nil,
        epoch: String? = nil,
        kind: String? = nil,
        hasAudio: Bool = false,
        coverURL: URL? = nil,
        detailsURL: URL
    ) {
        self.slug = slug
        self.title = title
        self.author = author
        self.genre = genre
        self.epoch = epoch
        self.kind = kind
        self.hasAudio = hasAudio
        self.coverURL = coverURL
        self.detailsURL = detailsURL
    }

    /// Stable across launches and matches the content-key namespace.
    public var id: String { "wolne:\(slug)" }
    public var authorLine: String {
        let trimmed = author.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Unknown author" : trimmed
    }
    public var languages: [String] { ["pl"] }
    public var mediaLabel: String { hasAudio ? "Audiobook" : "Text" }
}

/// Detail response used when a book is opened. `media` contains MP3 chapter
/// entries for audiobooks; `epub` is present for most text editions.
public struct WolneLekturyDetail: Decodable, Equatable, Sendable {
    public struct Author: Decodable, Equatable, Sendable {
        public var name: String
    }

    public struct Media: Decodable, Equatable, Sendable {
        public var url: String
        public var type: String
        public var name: String?
        public var artist: String?
        public var director: String?
    }

    public var title: String?
    public var authors: [Author]?
    public var media: [Media]?
    public var epub: String?
    public var cover: String?
    public var simpleCover: String?
    /// Per-chapter durations parsed from the work's HTML page. The JSON media
    /// objects omit them, but the player page exposes `data-duration` for every
    /// track. Keys are absolute MP3 URL strings.
    public var chapterDurations: [String: TimeInterval]? = nil

    private enum CodingKeys: String, CodingKey {
        case title
        case authors
        case media
        case epub
        case cover
        case simpleCover = "simple_cover"
        case chapterDurations
    }

    public var audioFiles: [Media] {
        (media ?? []).filter { $0.type.caseInsensitiveCompare("mp3") == .orderedSame }
    }

    public var epubURL: URL? {
        epub.flatMap(URL.init(string:))
    }

    public var coverURL: URL? {
        if let simpleCover, let url = URL(string: simpleCover) {
            return url
        }
        if let cover, let url = URL(string: cover) {
            return url
        }
        return nil
    }
}

/// Small client for the public Wolne Lektury JSON API.
public struct WolneLekturyClient: @unchecked Sendable {
    public static let catalogRefreshInterval: TimeInterval = 7 * 24 * 60 * 60

    private let session: URLSession
    private let baseURL: URL

    public init(
        session: URLSession = WolneLekturyClient.interactiveSession(),
        baseURL: URL = URL(string: "https://wolnelektury.pl/api/")!
    ) {
        self.session = session
        self.baseURL = baseURL
    }

    public static func interactiveSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 60
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }

    /// Text catalogue only. This stream is independent of the audiobook
    /// endpoint so a text search still works when audio discovery is down.
    public func fetchBooks() async throws -> [WolneLekturyBook] {
        try await fetchList(path: "books/")
    }

    /// Native audiobook catalogue only. Every item is marked `hasAudio`.
    public func fetchAudiobooks() async throws -> [WolneLekturyBook] {
        try await fetchList(path: "audiobooks/").map { item in
            var book = item
            book.hasAudio = true
            return book
        }
    }

    /// Combined convenience view used only by the All source. The two streams
    /// are fetched independently; a failed audiobook request does not discard
    /// a healthy text catalogue.
    public func fetchCatalog() async throws -> [WolneLekturyBook] {
        async let books = fetchBooks()
        async let audiobooks = fetchAudiobooks()
        let allBooks = try await books
        let allAudiobooks = (try? await audiobooks) ?? []
        return Self.merge(books: allBooks, audiobooks: allAudiobooks)
    }

    static func merge(
        books: [WolneLekturyBook],
        audiobooks: [WolneLekturyBook]
    ) -> [WolneLekturyBook] {
        var bySlug: [String: WolneLekturyBook] = [:]
        for book in books { bySlug[book.slug] = book }
        for audiobook in audiobooks {
            if var existing = bySlug[audiobook.slug] {
                existing.hasAudio = true
                if existing.coverURL == nil { existing.coverURL = audiobook.coverURL }
                bySlug[audiobook.slug] = existing
            } else {
                var value = audiobook
                value.hasAudio = true
                bySlug[audiobook.slug] = value
            }
        }
        return bySlug.values.sorted {
            $0.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                < $1.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        }
    }

    public func fetchDetail(slug: String, detailsURL: URL? = nil) async throws -> WolneLekturyDetail {
        let url = try endpoint(path: "books/\(slug)/")
        let (data, response) = try await session.data(for: request(for: url))
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw WolneLekturyError.invalidResponse
        }
        var detail = try JSONDecoder().decode(WolneLekturyDetail.self, from: data)
        guard !detail.audioFiles.isEmpty else { return detail }
        let pageURL = detailsURL ?? URL(string: "https://wolnelektury.pl/katalog/lektura/\(slug)/")
        if let pageURL,
           let durations = try? await fetchChapterDurations(from: pageURL) {
            detail.chapterDurations = durations
        }
        return detail
    }

    /// The JSON media list omits durations, but the public player page carries
    /// them as `data-duration` on each playlist entry. This is exact and avoids
    /// one network probe per chapter.
    public func fetchChapterDurations(from pageURL: URL) async throws -> [String: TimeInterval] {
        let (data, response) = try await session.data(for: htmlRequest(for: pageURL))
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw WolneLekturyError.invalidResponse
        }
        return Self.parseChapterDurationsHTML(String(decoding: data, as: UTF8.self))
    }

    static func parseChapterDurationsHTML(_ html: String) -> [String: TimeInterval] {
        let itemPattern = #"(?is)<li\b([^>]*\bdata-mp3\s*=\s*['"][^'"]+['"][^>]*)>"#
        let mp3Pattern = #"(?is)\bdata-mp3\s*=\s*['"]([^'"]+)['"]"#
        let durationPattern = #"(?is)\bdata-duration\s*=\s*['"]([0-9]+(?:\.[0-9]+)?)['"]"#
        guard let itemRegex = try? NSRegularExpression(pattern: itemPattern),
              let mp3Regex = try? NSRegularExpression(pattern: mp3Pattern),
              let durationRegex = try? NSRegularExpression(pattern: durationPattern) else {
            return [:]
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        var result: [String: TimeInterval] = [:]
        for item in itemRegex.matches(in: html, range: range) {
            guard let attrRange = Range(item.range(at: 1), in: html) else { continue }
            let attributes = String(html[attrRange])
            let attrNSRange = NSRange(attributes.startIndex..<attributes.endIndex, in: attributes)
            guard let mp3 = mp3Regex.firstMatch(in: attributes, range: attrNSRange),
                  let mp3Range = Range(mp3.range(at: 1), in: attributes),
                  let duration = durationRegex.firstMatch(in: attributes, range: attrNSRange),
                  let durationRange = Range(duration.range(at: 1), in: attributes),
                  let seconds = TimeInterval(attributes[durationRange]),
                  seconds > 0 else { continue }
            result[String(attributes[mp3Range])] = seconds
        }
        return result
    }

    private func fetchList(path: String) async throws -> [WolneLekturyBook] {
        let url = try endpoint(path: path)
        let (data, response) = try await session.data(for: request(for: url))
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw WolneLekturyError.invalidResponse
        }
        let items = try JSONDecoder().decode([ListItem].self, from: data)
        return items.map(\.book)
    }

    private func request(for url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Voxglass/1.1 (iOS; Wolne Lektury)", forHTTPHeaderField: "User-Agent")
        return request
    }

    private func htmlRequest(for url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        request.setValue("Voxglass/1.1 (iOS; Wolne Lektury)", forHTTPHeaderField: "User-Agent")
        return request
    }

    private func endpoint(path: String) throws -> URL {
        try Self.endpointURL(path: path, baseURL: baseURL)
    }

    static func endpointURL(path: String, baseURL: URL) throws -> URL {
        let base = baseURL.absoluteString.hasSuffix("/")
            ? baseURL.absoluteString
            : baseURL.absoluteString + "/"
        guard var components = URLComponents(string: base + path) else {
            throw WolneLekturyError.invalidResponse
        }
        components.queryItems = [URLQueryItem(name: "format", value: "json")]
        guard let result = components.url else { throw WolneLekturyError.invalidResponse }
        return result
    }

    private struct ListItem: Decodable {
        var slug: String
        var title: String
        var author: String?
        var genre: String?
        var epoch: String?
        var kind: String?
        var hasAudio: Bool?
        var simpleThumb: String?
        var cover: String?
        var url: String?

        private enum CodingKeys: String, CodingKey {
            case slug
            case title
            case author
            case genre
            case epoch
            case kind
            case hasAudio = "has_audio"
            case simpleThumb = "simple_thumb"
            case cover
            case url
        }

        var book: WolneLekturyBook {
            let details = url.flatMap(URL.init(string:))
                ?? URL(string: "https://wolnelektury.pl/katalog/lektura/\(slug)/")!
            let coverURL = simpleThumb.flatMap(URL.init(string:))
                ?? cover.flatMap { raw -> URL? in
                    if let absolute = URL(string: raw), absolute.scheme != nil {
                        return absolute
                    }
                    return URL(string: "https://wolnelektury.pl/media/\(raw)")
                }
            return WolneLekturyBook(
                slug: slug,
                title: title,
                author: author ?? "",
                genre: genre,
                epoch: epoch,
                kind: kind,
                hasAudio: hasAudio ?? false,
                coverURL: coverURL,
                detailsURL: details
            )
        }
    }
}

/// Loads, caches, and searches the two Wolne Lektury streams independently.
/// The audiobook endpoint is never required for a text search, and vice versa.
@MainActor
@Observable
public final class WolneLekturyStore {
    public private(set) var books: [WolneLekturyBook] = []
    public private(set) var audiobooks: [WolneLekturyBook] = []
    public private(set) var isLoadingBooks = false
    public private(set) var isLoadingAudiobooks = false
    public private(set) var booksError: String?
    public private(set) var audiobooksError: String?

    @ObservationIgnored private let client: WolneLekturyClient
    @ObservationIgnored private let storageDirectory: URL
    @ObservationIgnored private var booksLoadedAt: Date?
    @ObservationIgnored private var audiobooksLoadedAt: Date?
    @ObservationIgnored private var booksAreLoaded = false
    @ObservationIgnored private var audiobooksAreLoaded = false
    @ObservationIgnored private var booksTask: Task<Void, Never>?
    @ObservationIgnored private var audiobooksTask: Task<Void, Never>?

    public init(
        client: WolneLekturyClient = WolneLekturyClient(),
        storageDirectory: URL? = nil
    ) {
        self.client = client
        let directory = storageDirectory
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("Voxglass/WolneLektury", isDirectory: true)
        self.storageDirectory = directory
        loadCacheIfPresent()
    }

    public var isAvailable: Bool { !books.isEmpty || !audiobooks.isEmpty }
    public var isBooksAvailable: Bool { !books.isEmpty }
    public var isAudiobooksAvailable: Bool { !audiobooks.isEmpty }

    /// Loads both streams for the All source. Failures stay on their own stream.
    public func loadIfNeeded(force: Bool = false) async {
        await loadBooksIfNeeded(force: force)
        await loadAudiobooksIfNeeded(force: force)
    }

    public func loadBooksIfNeeded(force: Bool = false) async {
        if let booksTask {
            await booksTask.value
            return
        }
        if !force, booksAreLoaded,
           let booksLoadedAt,
           Date().timeIntervalSince(booksLoadedAt) < WolneLekturyClient.catalogRefreshInterval {
            return
        }
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performLoadBooks()
        }
        booksTask = task
        await task.value
        booksTask = nil
    }

    public func loadAudiobooksIfNeeded(force: Bool = false) async {
        if let audiobooksTask {
            await audiobooksTask.value
            return
        }
        if !force, audiobooksAreLoaded,
           let audiobooksLoadedAt,
           Date().timeIntervalSince(audiobooksLoadedAt) < WolneLekturyClient.catalogRefreshInterval {
            return
        }
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performLoadAudiobooks()
        }
        audiobooksTask = task
        await task.value
        audiobooksTask = nil
    }

    private func performLoadBooks() async {
        isLoadingBooks = true
        defer { isLoadingBooks = false }
        do {
            let fetched = try await client.fetchBooks()
            guard !fetched.isEmpty else { throw WolneLekturyError.invalidResponse }
            books = fetched
            booksAreLoaded = true
            booksLoadedAt = Date()
            booksError = nil
            saveCache(fetched, name: "books.json")
        } catch {
            if books.isEmpty { loadBooksCacheIfPresent() }
            if books.isEmpty { booksError = error.localizedDescription }
        }
    }

    private func performLoadAudiobooks() async {
        isLoadingAudiobooks = true
        defer { isLoadingAudiobooks = false }
        do {
            let fetched = try await client.fetchAudiobooks()
            guard !fetched.isEmpty else { throw WolneLekturyError.invalidResponse }
            audiobooks = fetched
            audiobooksAreLoaded = true
            audiobooksLoadedAt = Date()
            audiobooksError = nil
            saveCache(fetched, name: "audiobooks.json")
        } catch {
            if audiobooks.isEmpty { loadAudiobooksCacheIfPresent() }
            if audiobooks.isEmpty { audiobooksError = error.localizedDescription }
        }
    }

    /// All-source search. Duplicate slugs collapse to one result and keep the
    /// audiobook flag when either stream has a native recording.
    public func search(_ query: String, limit: Int = 50) -> [WolneLekturyBook] {
        let merged = WolneLekturyClient.merge(books: books, audiobooks: audiobooks)
        return WolneLekturySearch.rank(query, in: merged, limit: limit)
    }

    public func searchBooks(_ query: String, limit: Int = 50) -> [WolneLekturyBook] {
        WolneLekturySearch.rank(query, in: books, limit: limit)
    }

    public func searchAudiobooks(_ query: String, limit: Int = 50) -> [WolneLekturyBook] {
        WolneLekturySearch.rank(query, in: audiobooks, limit: limit)
    }

    public func detail(for book: WolneLekturyBook) async throws -> WolneLekturyDetail {
        try await client.fetchDetail(slug: book.slug, detailsURL: book.detailsURL)
    }

    private func loadCacheIfPresent() {
        loadBooksCacheIfPresent()
        loadAudiobooksCacheIfPresent()
    }

    private func loadBooksCacheIfPresent() {
        let cached = loadCache(named: "books.json")
        guard !cached.isEmpty else { return }
        books = cached
        booksAreLoaded = true
        booksLoadedAt = cacheDate(named: "books.json")
    }

    private func loadAudiobooksCacheIfPresent() {
        let cached = loadCache(named: "audiobooks.json")
        guard !cached.isEmpty else { return }
        audiobooks = cached
        audiobooksAreLoaded = true
        audiobooksLoadedAt = cacheDate(named: "audiobooks.json")
    }

    private func loadCache(named name: String) -> [WolneLekturyBook] {
        let url = storageDirectory.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url),
              let cached = try? JSONDecoder().decode([WolneLekturyBook].self, from: data) else {
            return []
        }
        return cached
    }

    private func cacheDate(named name: String) -> Date? {
        let url = storageDirectory.appendingPathComponent(name)
        return (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
            .contentModificationDate
    }

    private func saveCache(_ books: [WolneLekturyBook], name: String) {
        do {
            try FileManager.default.createDirectory(
                at: storageDirectory,
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(books)
            try data.write(to: storageDirectory.appendingPathComponent(name), options: .atomic)
        } catch {
            // A cache failure must not block search; the in-memory catalogue is
            // still usable and the next launch will try the network again.
        }
    }
}

/// Pure local ranking for the Wolne Lektury catalogue. Kept separate from the
/// store so search quality can be tested without a network or a cache.
public enum WolneLekturySearch {
    public static func rank(
        _ query: String,
        in books: [WolneLekturyBook],
        limit: Int = 50
    ) -> [WolneLekturyBook] {
        let folded = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !folded.isEmpty else { return [] }
        let tokens = folded.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !tokens.isEmpty else { return [] }

        var scored: [(score: Int, book: WolneLekturyBook)] = []
        for book in books {
            let title = fold(book.title)
            let author = fold(book.author)
            let subjects = fold(
                [book.genre, book.epoch, book.kind].compactMap { $0 }.joined(separator: " ")
            )
            let haystack = "\(title) \(author) \(subjects)"
            guard tokens.allSatisfy({ haystack.contains($0) }) else { continue }

            var score = 0
            if title == folded {
                score += 2_000
            } else if title.hasPrefix(folded) {
                score += 1_600
            } else if title.contains(folded) {
                score += 1_200
            }
            if author.contains(folded) { score += 800 }
            if subjects.contains(folded) { score += 400 }
            for token in tokens {
                if title == token {
                    score += 500
                } else if title.hasPrefix(token) {
                    score += 300
                } else if title.contains(token) {
                    score += 200
                }
                if author.contains(token) { score += 100 }
                if subjects.contains(token) { score += 50 }
            }
            scored.append((score, book))
        }

        return scored
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                return fold($0.book.title) < fold($1.book.title)
            }
            .prefix(limit)
            .map(\.book)
    }

    /// Gutenberg's fold handles accents but not stroke letters such as Polish
    /// `ł`, so an ASCII query like "Boleslaw" would otherwise miss "Bolesław".
    private static func fold(_ value: String) -> String {
        GutenbergCatalogIndex.fold(value)
            .replacingOccurrences(of: "ł", with: "l")
            .replacingOccurrences(of: "ø", with: "o")
            .replacingOccurrences(of: "đ", with: "d")
    }
}

/// The language gate for the optional Wolne Lektury source. An empty selection
/// means "all languages", so the source is available there too.
public enum WolneLekturySource {
    public static let languageID = "pol"

    public static func isEnabled(for selectedLanguages: Set<String>) -> Bool {
        selectedLanguages.isEmpty || selectedLanguages.contains(languageID)
    }
}
