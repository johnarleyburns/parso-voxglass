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

    private enum CodingKeys: String, CodingKey {
        case title
        case authors
        case media
        case epub
        case cover
        case simpleCover = "simple_cover"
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

    /// Fetches the complete catalogue. `books/` includes text editions and
    /// `audiobooks/` marks which slugs also have native human narration.
    public func fetchCatalog() async throws -> [WolneLekturyBook] {
        async let books = fetchList(path: "books/")
        async let audiobooks = fetchList(path: "audiobooks/")
        let (allBooks, allAudiobooks) = try await (books, audiobooks)

        var bySlug: [String: WolneLekturyBook] = [:]
        for book in allBooks { bySlug[book.slug] = book }
        for audiobook in allAudiobooks {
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

    public func fetchDetail(slug: String) async throws -> WolneLekturyDetail {
        let url = try endpoint(path: "books/\(slug)/")
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw WolneLekturyError.invalidResponse
        }
        return try JSONDecoder().decode(WolneLekturyDetail.self, from: data)
    }

    private func fetchList(path: String) async throws -> [WolneLekturyBook] {
        let url = try endpoint(path: path)
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw WolneLekturyError.invalidResponse
        }
        let items = try JSONDecoder().decode([ListItem].self, from: data)
        return items.map(\.book)
    }

    private func endpoint(path: String) throws -> URL {
        guard let url = URL(string: path, relativeTo: baseURL),
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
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

/// Loads, caches, and searches the Wolne Lektury catalogue. The index is only
/// consulted when Polish is enabled in the user's book-language selection.
@MainActor
@Observable
public final class WolneLekturyStore {
    public private(set) var books: [WolneLekturyBook] = []
    public private(set) var isLoading = false
    public private(set) var lastError: String?

    @ObservationIgnored private let client: WolneLekturyClient
    @ObservationIgnored private let cacheURL: URL
    @ObservationIgnored private var lastLoadedAt: Date?
    @ObservationIgnored private var isLoaded = false
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    public init(
        client: WolneLekturyClient = WolneLekturyClient(),
        storageDirectory: URL? = nil
    ) {
        self.client = client
        let directory = storageDirectory
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("Voxglass/WolneLektury", isDirectory: true)
        self.cacheURL = directory.appendingPathComponent("catalog.json")
        loadCacheIfPresent()
    }

    public var isAvailable: Bool { !books.isEmpty }

    public func loadIfNeeded(force: Bool = false) async {
        if let loadTask {
            await loadTask.value
            return
        }
        if !force, isLoaded,
           let lastLoadedAt,
           Date().timeIntervalSince(lastLoadedAt) < WolneLekturyClient.catalogRefreshInterval {
            return
        }

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performLoad()
        }
        loadTask = task
        await task.value
        loadTask = nil
    }

    private func performLoad() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let fetched = try await client.fetchCatalog()
            guard !fetched.isEmpty else { throw WolneLekturyError.invalidResponse }
            books = fetched
            isLoaded = true
            lastLoadedAt = Date()
            lastError = nil
            saveCache(fetched)
        } catch {
            if books.isEmpty { loadCacheIfPresent() }
            if books.isEmpty { lastError = error.localizedDescription }
        }
    }

    public func search(_ query: String, limit: Int = 50) -> [WolneLekturyBook] {
        WolneLekturySearch.rank(query, in: books, limit: limit)
    }

    public func detail(for book: WolneLekturyBook) async throws -> WolneLekturyDetail {
        try await client.fetchDetail(slug: book.slug)
    }

    private func loadCacheIfPresent() {
        guard let data = try? Data(contentsOf: cacheURL),
              let cached = try? JSONDecoder().decode([WolneLekturyBook].self, from: data),
              !cached.isEmpty else {
            return
        }
        books = cached
        isLoaded = true
        lastLoadedAt = (try? cacheURL.resourceValues(forKeys: [.contentModificationDateKey]))?
            .contentModificationDate
    }

    private func saveCache(_ books: [WolneLekturyBook]) {
        do {
            try FileManager.default.createDirectory(
                at: cacheURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(books)
            try data.write(to: cacheURL, options: .atomic)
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
