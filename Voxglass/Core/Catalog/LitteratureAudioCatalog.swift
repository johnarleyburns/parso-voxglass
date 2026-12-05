import Foundation
import Observation

/// One French audiobook work from the bundled Litteratureaudio index.
///
/// Only works with an explicit Creative Commons or public-domain term are
/// bundled. Recordings with no licence term require prior narrator permission
/// and are deliberately absent.
public struct LitteratureAudioBook: Codable, Identifiable, Equatable, Sendable {
    public var postID: Int
    public var slug: String
    public var title: String
    public var authors: [String]
    public var narrators: [String]
    public var detailsURL: URL
    public var durationSeconds: TimeInterval?
    public var trackCount: Int
    public var licence: LitteratureAudioLicence

    public init(
        postID: Int,
        slug: String,
        title: String,
        authors: [String],
        narrators: [String],
        detailsURL: URL,
        durationSeconds: TimeInterval? = nil,
        trackCount: Int,
        licence: LitteratureAudioLicence
    ) {
        self.postID = postID
        self.slug = slug
        self.title = title
        self.authors = authors
        self.narrators = narrators
        self.detailsURL = detailsURL
        self.durationSeconds = durationSeconds
        self.trackCount = trackCount
        self.licence = licence
    }

    public var id: String { "litteratureaudio:\(postID)" }
    public var languages: [String] { ["fre"] }
    public var hasAudio: Bool { true }
    public var duration: TimeInterval? { durationSeconds }

    public var authorLine: String {
        authors.isEmpty ? String(localized: "Unknown author", bundle: .module)
            : authors.joined(separator: ", ")
    }

    public var narratorLine: String {
        narrators.joined(separator: ", ")
    }

    public var mediaLabel: String { "Audiobook" }

    /// Attribution shown in the book's About section and preview.
    public var attributionText: String {
        let narrator = narratorLine.isEmpty
            ? String(localized: "Narrator not listed", bundle: .module)
            : String(localized: "Narrated by \(narratorLine)", bundle: .module)
        return String(
            localized: "Litteratureaudio.com — Des Livres à Lire et à Entendre. \(narrator). License: \(licence.displayName).",
            bundle: .module
        )
    }
}

public enum LitteratureAudioLicence: String, Codable, CaseIterable, Hashable, Sendable {
    case publicDomain = "domainepublic"
    case by
    case bySA = "by-sa"
    case byND = "by-nd"
    case byNC = "by-nc"
    case byNCSA = "by-nc-sa"
    case byNCND = "by-nc-nd"

    /// These are the only terms the bundled index accepts.
    public var displayName: String {
        switch self {
        case .publicDomain: return "CC0 / public domain"
        case .by: return "CC BY 4.0"
        case .bySA: return "CC BY-SA 4.0"
        case .byND: return "CC BY-ND 4.0"
        case .byNC: return "CC BY-NC 4.0"
        case .byNCSA: return "CC BY-NC-SA 4.0"
        case .byNCND: return "CC BY-NC-ND 4.0"
        }
    }

    public var deedURL: URL? {
        switch self {
        case .publicDomain:
            return URL(string: "https://creativecommons.org/publicdomain/zero/1.0/deed.fr")
        case .by:
            return URL(string: "https://creativecommons.org/licenses/by/4.0/deed.fr")
        case .bySA:
            return URL(string: "https://creativecommons.org/licenses/by-sa/4.0/deed.fr")
        case .byND:
            return URL(string: "https://creativecommons.org/licenses/by-nd/4.0/deed.fr")
        case .byNC:
            return URL(string: "https://creativecommons.org/licenses/by-nc/4.0/deed.fr")
        case .byNCSA:
            return URL(string: "https://creativecommons.org/licenses/by-nc-sa/4.0/deed.fr")
        case .byNCND:
            return URL(string: "https://creativecommons.org/licenses/by-nc-nd/4.0/deed.fr")
        }
    }
}

/// The app-owned snapshot built by `scripts/build_litteratureaudio_index.py`.
public struct LitteratureAudioIndex: Codable, Equatable, Sendable {
    public var schema: Int
    public var generatedAt: String
    public var source: String
    public var provider: String
    public var licencePolicy: String
    public var count: Int
    public var licenceCounts: [String: Int]
    public var books: [LitteratureAudioBook]

    public init(
        schema: Int,
        generatedAt: String,
        source: String,
        provider: String,
        licencePolicy: String,
        count: Int,
        licenceCounts: [String: Int],
        books: [LitteratureAudioBook]
    ) {
        self.schema = schema
        self.generatedAt = generatedAt
        self.source = source
        self.provider = provider
        self.licencePolicy = licencePolicy
        self.count = count
        self.licenceCounts = licenceCounts
        self.books = books
    }
}

/// The French direct-library language gate. French is already a book-language
/// picker value (`fre`); an empty selection means every language.
public enum LitteratureAudioSource {
    public static let languageID = "fre"

    public static func isEnabled(for selectedLanguages: Set<String>) -> Bool {
        selectedLanguages.isEmpty || selectedLanguages.contains(languageID)
    }
}

public enum LitteratureAudioError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse
    case noPlayableAudio
    case indexUnavailable

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return String(localized: "Litteratureaudio returned an unexpected response.", bundle: .module)
        case .noPlayableAudio:
            return String(localized: "This Litteratureaudio title has no playable audio tracks.", bundle: .module)
        case .indexUnavailable:
            return String(localized: "The bundled Litteratureaudio catalog is unavailable.", bundle: .module)
        }
    }
}

public struct LitteratureAudioDetail: Equatable, Sendable {
    public struct Track: Equatable, Sendable {
        public var id: String
        public var title: String
        public var streamURL: URL
        public var narrator: String?
        public var duration: TimeInterval?
    }

    public var tracks: [Track]
    public var totalDuration: TimeInterval?

    public init(tracks: [Track], totalDuration: TimeInterval? = nil) {
        self.tracks = tracks
        self.totalDuration = totalDuration
    }
}

/// Local ranking over the bundled index. French accents and ligatures fold so
/// `miserables` finds `Les Misérables` and `coeur` finds `cœur`.
public enum LitteratureAudioSearch {
    public static func rank(
        _ query: String,
        in books: [LitteratureAudioBook],
        limit: Int = 50
    ) -> [LitteratureAudioBook] {
        let folded = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !folded.isEmpty else { return [] }
        let tokens = folded.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !tokens.isEmpty else { return [] }

        var scored: [(score: Int, book: LitteratureAudioBook)] = []
        for book in books {
            let title = fold(book.title)
            let authors = fold(book.authorLine)
            let narrators = fold(book.narratorLine)
            let haystack = "\(title) \(authors) \(narrators)"
            guard tokens.allSatisfy({ haystack.contains($0) }) else { continue }

            var score = 0
            if title == folded {
                score += 2_000
            } else if title.hasPrefix(folded) {
                score += 1_600
            } else if title.contains(folded) {
                score += 1_200
            }
            if authors.contains(folded) { score += 800 }
            if narrators.contains(folded) { score += 600 }
            for token in tokens {
                if title == token {
                    score += 500
                } else if title.hasPrefix(token) {
                    score += 300
                } else if title.contains(token) {
                    score += 200
                }
                if authors.contains(token) { score += 100 }
                if narrators.contains(token) { score += 80 }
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

    static func fold(_ value: String) -> String {
        GutenbergCatalogIndex.fold(value)
            .replacingOccurrences(of: "œ", with: "oe")
            .replacingOccurrences(of: "æ", with: "ae")
            .replacingOccurrences(of: "ç", with: "c")
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
    }
}

/// Client for the public Litteratureaudio WordPress endpoints. Search is
/// entirely local; only opening a work uses the live `play/play/{postID}`
/// detail endpoint.
public struct LitteratureAudioClient: @unchecked Sendable {
    public static let audioIndexName = "litteratureaudio-audiobooks"

    private let session: URLSession
    private let baseURL: URL

    public init(
        session: URLSession = LitteratureAudioClient.interactiveSession(),
        baseURL: URL = URL(string: "https://www.litteratureaudio.com/")!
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

    public static func loadIndex(bundle: Bundle? = nil) -> LitteratureAudioIndex? {
        let bundle = bundle ?? .module
        let data: Data?
        if let url = bundle.url(forResource: audioIndexName, withExtension: "json"),
           let value = try? Data(contentsOf: url) {
            data = value
        } else if let url = bundle.url(
            forResource: audioIndexName,
            withExtension: "json",
            subdirectory: "Resources/CuratedLists"
        ), let value = try? Data(contentsOf: url) {
            data = value
        } else {
            return nil
        }
        guard let data,
              let index = try? JSONDecoder().decode(LitteratureAudioIndex.self, from: data),
              index.schema == 1,
              index.licencePolicy == "explicit-cc-or-public-domain-only",
              index.count == index.books.count,
              !index.books.isEmpty else {
            return nil
        }
        return index
    }

    public func detail(for book: LitteratureAudioBook) async throws -> LitteratureAudioDetail {
        let url = baseURL
            .appendingPathComponent("wp-json/play/play/\(book.postID)")
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Voxglass/1.1 (iOS; Litteratureaudio)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw LitteratureAudioError.invalidResponse
        }
        return try Self.parseDetail(data, totalDuration: book.durationSeconds)
    }

    static func parseDetail(
        _ data: Data,
        totalDuration: TimeInterval? = nil
    ) throws -> LitteratureAudioDetail {
        let json = try JSONSerialization.jsonObject(with: data)
        let objects: [[String: Any]]
        if let array = json as? [[String: Any]] {
            objects = array
        } else if let object = json as? [String: Any] {
            objects = [object]
        } else {
            throw LitteratureAudioError.invalidResponse
        }

        var tracks: [LitteratureAudioDetail.Track] = []
        var seen = Set<String>()
        for object in objects {
            guard let rawStream = object["stream_url"] as? String,
                  let streamURL = safeStreamURL(rawStream) else { continue }
            let identity = streamURL.absoluteString
            guard seen.insert(identity).inserted else { continue }
            let rawID = object["id"].map { String(describing: $0) } ?? identity
            let title = cleanHTML(object["title"] as? String ?? "Chapitre \(tracks.count + 1)")
            let narrator = cleanHTML(object["user"] as? String ?? "")
            let duration = parseMilliseconds(object["duration"])
            tracks.append(LitteratureAudioDetail.Track(
                id: rawID,
                title: title.isEmpty ? "Chapitre \(tracks.count + 1)" : title,
                streamURL: streamURL,
                narrator: narrator.isEmpty ? nil : narrator,
                duration: duration
            ))
        }

        guard !tracks.isEmpty else { throw LitteratureAudioError.noPlayableAudio }
        return LitteratureAudioDetail(tracks: tracks, totalDuration: totalDuration)
    }

    private static func safeStreamURL(_ raw: String) -> URL? {
        guard let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              host == "litteratureaudio.com" || host.hasSuffix(".litteratureaudio.com") else {
            return nil
        }
        return url
    }

    private static func parseMilliseconds(_ raw: Any?) -> TimeInterval? {
        let milliseconds: Double?
        if let value = raw as? Double {
            milliseconds = value
        } else if let value = raw as? Int {
            milliseconds = Double(value)
        } else if let value = raw as? String, !value.isEmpty {
            milliseconds = Double(value)
        } else {
            milliseconds = nil
        }
        guard let milliseconds, milliseconds > 0 else { return nil }
        return milliseconds / 1_000
    }

    private static func cleanHTML(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#039;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Loads the bundled audio index and exposes local search.
@MainActor
@Observable
public final class LitteratureAudioStore {
    public private(set) var audiobooks: [LitteratureAudioBook]
    public private(set) var error: String?
    public private(set) var generatedAt: String?
    public private(set) var provider: String?

    @ObservationIgnored private let client: LitteratureAudioClient

    public init(
        client: LitteratureAudioClient = LitteratureAudioClient(),
        bundle: Bundle? = nil
    ) {
        self.client = client
        if let index = LitteratureAudioClient.loadIndex(bundle: bundle) {
            audiobooks = index.books
            generatedAt = index.generatedAt
            provider = index.provider
            error = index.books.isEmpty
                ? LitteratureAudioError.indexUnavailable.localizedDescription
                : nil
        } else {
            audiobooks = []
            generatedAt = nil
            provider = nil
            error = LitteratureAudioError.indexUnavailable.localizedDescription
        }
    }

    public var isAvailable: Bool { !audiobooks.isEmpty }

    public func search(_ query: String, limit: Int = 50) -> [LitteratureAudioBook] {
        LitteratureAudioSearch.rank(query, in: audiobooks, limit: limit)
    }

    public func detail(for book: LitteratureAudioBook) async throws -> LitteratureAudioDetail {
        try await client.detail(for: book)
    }
}
