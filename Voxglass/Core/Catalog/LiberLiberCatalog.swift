import Foundation
import Observation

/// One Liber Liber audio or text work. Audiobooks come from the bundled
/// catalogue; text works come from the live site search.
public struct LiberLiberBook: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var author: String
    public var url: URL
    public var language: String
    public var hasAudio: Bool

    public init(
        id: String,
        title: String,
        author: String,
        url: URL,
        language: String = "it",
        hasAudio: Bool
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.url = url
        self.language = language
        self.hasAudio = hasAudio
    }

    public var authorLine: String {
        let trimmed = author.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Autore sconosciuto" : trimmed
    }

    public var languages: [String] { [language] }
    public var mediaLabel: String { hasAudio ? "Audiolibro" : "Testo" }
}

public struct LiberLiberDetail: Equatable, Sendable {
    public struct AudioFile: Equatable, Sendable {
        public var url: URL
        public var title: String
    }

    public var title: String?
    public var author: String?
    public var audioFiles: [AudioFile]
    public var epubURL: URL?
    public var coverURL: URL?
    public var license: String?
}

/// The Italian direct-library language gate. An empty selection means all
/// languages, so the source is available there too.
public enum LiberLiberSource {
    public static let languageID = "ita"

    public static func isEnabled(for selectedLanguages: Set<String>) -> Bool {
        selectedLanguages.isEmpty || selectedLanguages.contains(languageID)
    }
}

/// Local ranking shared by the bundled audiobook index and live text results.
public enum LiberLiberSearch {
    public static func rank(
        _ query: String,
        in books: [LiberLiberBook],
        limit: Int = 50
    ) -> [LiberLiberBook] {
        let folded = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !folded.isEmpty else { return [] }
        let tokens = folded.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !tokens.isEmpty else { return [] }

        var scored: [(score: Int, book: LiberLiberBook)] = []
        for book in books {
            let title = fold(book.title)
            let author = fold(book.author)
            let haystack = "\(title) \(author)"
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
            for token in tokens {
                if title == token {
                    score += 500
                } else if title.hasPrefix(token) {
                    score += 300
                } else if title.contains(token) {
                    score += 200
                }
                if author.contains(token) { score += 100 }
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

    private static func fold(_ value: String) -> String {
        GutenbergCatalogIndex.fold(value)
            .replacingOccurrences(of: "à", with: "a")
            .replacingOccurrences(of: "è", with: "e")
            .replacingOccurrences(of: "é", with: "e")
            .replacingOccurrences(of: "ì", with: "i")
            .replacingOccurrences(of: "ò", with: "o")
            .replacingOccurrences(of: "ù", with: "u")
    }
}

/// A place in Liber Liber's A–Z title index.
public struct LiberLiberBrowsePage: Equatable, Sendable {
    private static let letters = "abcdefghijklmnopqrstuvwxyz".map(String.init) + ["0-9"]

    private var letter: Int
    private var page: Int

    public static let first = LiberLiberBrowsePage(letter: 0, page: 1)

    var path: String {
        let index = "opere/libri/opere-\(Self.letters[letter])"
        return page == 1 ? index : "\(index)/page/\(page)"
    }

    var nextInLetter: LiberLiberBrowsePage { .init(letter: letter, page: page + 1) }

    var nextLetter: LiberLiberBrowsePage? {
        letter + 1 < Self.letters.count ? .init(letter: letter + 1, page: 1) : nil
    }
}

public enum LiberLiberError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse
    case noPlayableAudio
    case noReadableText

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Liber Liber returned an unexpected response."
        case .noPlayableAudio:
            return "This Liber Liber title has no playable audio files."
        case .noReadableText:
            return "This Liber Liber title has no downloadable EPUB."
        }
    }
}

/// Client for the public Liber Liber site. Audiobook search is local; the
/// larger text catalogue uses the site's search page and is independent of
/// the bundled audio index.
public struct LiberLiberClient: @unchecked Sendable {
    public static let audioIndexName = "liberliber-audiobooks"

    private let session: URLSession
    private let baseURL: URL

    public init(
        session: URLSession = LiberLiberClient.interactiveSession(),
        baseURL: URL = URL(string: "https://liberliber.it/")!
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

    /// Bundled 103-title audiobook index. This stream never needs a network
    /// request just to show search results.
    public static func loadAudioIndex(bundle: Bundle? = nil) -> [LiberLiberBook] {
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
            return []
        }
        return decodeAudioIndex(data!) ?? []
    }

    static func decodeAudioIndex(_ data: Data) -> [LiberLiberBook]? {
        try? JSONDecoder().decode([LiberLiberBook].self, from: data)
    }

    /// Live text-catalogue search. Audio articles are filtered out so this
    /// stream is independent of the bundled audiobook index.
    public func searchTextBooks(_ query: String, limit: Int = 50) async throws -> [LiberLiberBook] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw LiberLiberError.invalidResponse
        }
        components.queryItems = [URLQueryItem(name: "s", value: trimmed)]
        guard let url = components.url else { throw LiberLiberError.invalidResponse }

        let (data, response) = try await session.data(for: request(for: url))
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw LiberLiberError.invalidResponse
        }
        return Self.parseSearchHTML(String(decoding: data, as: UTF8.self))
            .filter { !$0.hasAudio }
            .prefix(limit)
            .map { $0 }
    }

    /// One page of the site's own A–Z title index, and where the next starts.
    /// A letter without a page is skipped.
    public func browseTextBooks(
        from start: LiberLiberBrowsePage
    ) async throws -> (books: [LiberLiberBook], next: LiberLiberBrowsePage?) {
        var page: LiberLiberBrowsePage? = start
        while let current = page {
            let url = baseURL.appendingPathComponent(current.path, isDirectory: true)
            let (data, response) = try await session.data(for: request(for: url))
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode) || http.statusCode == 404 else {
                throw LiberLiberError.invalidResponse
            }
            let html = http.statusCode == 404 ? "" : String(decoding: data, as: UTF8.self)
            let next = html.contains(current.nextInLetter.path + "/")
                ? current.nextInLetter
                : current.nextLetter
            let books = Self.parseTitleIndexHTML(html)
            if !books.isEmpty { return (books, next) }
            page = next
        }
        return ([], nil)
    }

    public func detail(for book: LiberLiberBook) async throws -> LiberLiberDetail {
        let (data, response) = try await session.data(for: request(for: book.url))
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw LiberLiberError.invalidResponse
        }
        var detail = Self.parseDetailHTML(
            String(decoding: data, as: UTF8.self),
            url: book.url
        )
        // The item page links to a download wrapper; the wrapper contains the
        // real EPUB URL. Resolve it before Read with AI sees the URL.
        if let epub = detail.epubURL, epub.path.contains("/opere/download/"),
           let resolved = try? await resolveEPUBDownload(epub) {
            detail.epubURL = resolved
        }
        return detail
    }

    private func resolveEPUBDownload(_ url: URL) async throws -> URL? {
        let (data, response) = try await session.data(for: request(for: url))
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return nil
        }
        return Self.parseEPUBDownloadHTML(String(decoding: data, as: UTF8.self))
    }

    static func parseEPUBDownloadHTML(_ html: String) -> URL? {
        let pattern = #"(?is)(?:href|value)="(https?://[^"]+\.epub)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        guard let match = regex.firstMatch(in: html, range: range),
              let valueRange = Range(match.range(at: 1), in: html) else { return nil }
        return URL(string: String(html[valueRange]))
    }

    private func request(for url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        request.setValue("Voxglass/1.1 (iOS; Liber Liber)", forHTTPHeaderField: "User-Agent")
        return request
    }

    static func parseSearchHTML(_ html: String) -> [LiberLiberBook] {
        let articlePattern = #"(?is)<article\b[^>]*>(.*?)</article>"#
        let titlePattern = #"(?is)<h2[^>]*class="[^"]*entry-title[^"]*"[^>]*>\s*<a[^>]*href="([^"]+)"[^>]*>(.*?)</a>"#
        guard let articleRegex = try? NSRegularExpression(pattern: articlePattern),
              let titleRegex = try? NSRegularExpression(pattern: titlePattern) else {
            return []
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        var byURL: [String: LiberLiberBook] = [:]
        for match in articleRegex.matches(in: html, range: range) {
            guard let articleRange = Range(match.range(at: 1), in: html) else { continue }
            let article = String(html[articleRange])
            let articleNSRange = NSRange(article.startIndex..<article.endIndex, in: article)
            guard let titleMatch = titleRegex.firstMatch(in: article, range: articleNSRange),
                  let hrefRange = Range(titleMatch.range(at: 1), in: article),
                  let titleRange = Range(titleMatch.range(at: 2), in: article) else {
                continue
            }
            let href = String(article[hrefRange])
            guard href.contains("/autori/autori-"),
                  let url = URL(string: href) else { continue }
            let isAudio = href.hasSuffix("-audiolibro/")
            let title = cleanTitle(String(article[titleRange]), isAudio: isAudio)
            guard !title.isEmpty else { continue }
            let book = LiberLiberBook(
                id: url.path,
                title: title,
                author: displayAuthor(from: url),
                url: url,
                hasAudio: isAudio
            )
            byURL[book.id] = book
        }
        return byURL.values.sorted {
            fold($0.title) < fold($1.title)
        }
    }

    /// The A–Z index links each title to /autori/autori-x/<author>/<work>/.
    static func parseTitleIndexHTML(_ html: String) -> [LiberLiberBook] {
        let pattern = #"(?is)<a[^>]+href="([^"]*/autori/autori-[^"/]+/[^"/]+/[^"/]+/)"[^>]*>(.*?)</a>"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        var seen: Set<String> = []
        return regex.matches(in: html, range: range).compactMap { match in
            guard let hrefRange = Range(match.range(at: 1), in: html),
                  let titleRange = Range(match.range(at: 2), in: html),
                  let url = URL(string: String(html[hrefRange])),
                  !url.path.hasSuffix("-audiolibro"),
                  seen.insert(url.path).inserted else { return nil }
            let title = cleanTitle(String(html[titleRange]), isAudio: false)
            guard !title.isEmpty else { return nil }
            return LiberLiberBook(
                id: url.path,
                title: title,
                author: displayAuthor(from: url),
                url: url,
                hasAudio: false
            )
        }
    }

    static func parseDetailHTML(_ html: String, url: URL) -> LiberLiberDetail {
        let audioPattern = #"(?is)<a[^>]+href="([^"]+\.mp3)"[^>]*>(.*?)</a>"#
        var files: [LiberLiberDetail.AudioFile] = []
        if let regex = try? NSRegularExpression(pattern: audioPattern) {
            let range = NSRange(html.startIndex..<html.endIndex, in: html)
            for match in regex.matches(in: html, range: range) {
                guard let hrefRange = Range(match.range(at: 1), in: html),
                      let titleRange = Range(match.range(at: 2), in: html),
                      let fileURL = URL(string: String(html[hrefRange])) else { continue }
                let title = cleanHTML(String(html[titleRange]))
                files.append(.init(url: fileURL, title: title.isEmpty ? "Capitolo" : title))
            }
        }
        files.sort { $0.url.absoluteString < $1.url.absoluteString }

        let epubURL: URL? = {
            let pattern = #"(?is)href="([^"]*opera_url_epub[^"]*)""#
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
            let range = NSRange(html.startIndex..<html.endIndex, in: html)
            guard let match = regex.firstMatch(in: html, range: range),
                  let hrefRange = Range(match.range(at: 1), in: html) else { return nil }
            return URL(string: String(html[hrefRange]), relativeTo: url)?.absoluteURL
        }()

        let coverURL: URL? = {
            let pattern = #"(?is)<meta[^>]+property="og:image"[^>]+content="([^"]+)""#
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
            let range = NSRange(html.startIndex..<html.endIndex, in: html)
            guard let match = regex.firstMatch(in: html, range: range),
                  let valueRange = Range(match.range(at: 1), in: html) else { return nil }
            return URL(string: String(html[valueRange]))
        }()

        let text = cleanHTML(html)
        let license: String? = {
            guard let start = text.range(of: "licenza:") else { return nil }
            let tail = text[start.upperBound...]
            let end = tail.range(of: "data pubblicazione")
                ?? tail.range(of: "opera elenco")
                ?? tail.range(of: "ISBN")
            let value = String(tail[..<(end?.lowerBound ?? tail.endIndex)])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value
        }()

        let title: String? = {
            let pattern = #"(?is)<title>(.*?)</title>"#
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
            let range = NSRange(html.startIndex..<html.endIndex, in: html)
            guard let match = regex.firstMatch(in: html, range: range),
                  let valueRange = Range(match.range(at: 1), in: html) else { return nil }
            return cleanHTML(String(html[valueRange]))
                .replacingOccurrences(of: " – Liber Liber", with: "")
        }()

        return LiberLiberDetail(
            title: title,
            author: displayAuthor(from: url),
            audioFiles: files,
            epubURL: epubURL,
            coverURL: coverURL,
            license: license
        )
    }

    private static func displayAuthor(from url: URL) -> String {
        let parts = url.pathComponents.filter { $0 != "/" }
        guard let autori = parts.firstIndex(of: "autori"),
              parts.indices.contains(autori + 2) else { return "" }
        return parts[autori + 2]
            .split(separator: "-")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    private static func cleanTitle(_ raw: String, isAudio: Bool) -> String {
        var value = cleanHTML(raw)
        if isAudio {
            value = value.replacingOccurrences(
                of: #"\s*\[audiolibro\]$"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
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

    private static func fold(_ value: String) -> String {
        GutenbergCatalogIndex.fold(value)
            .replacingOccurrences(of: "à", with: "a")
            .replacingOccurrences(of: "è", with: "e")
            .replacingOccurrences(of: "é", with: "e")
            .replacingOccurrences(of: "ì", with: "i")
            .replacingOccurrences(of: "ò", with: "o")
            .replacingOccurrences(of: "ù", with: "u")
    }
}

/// Loads the bundled audiobook index and exposes the two independent streams.
@MainActor
@Observable
public final class LiberLiberStore {
    public private(set) var audiobooks: [LiberLiberBook]
    public private(set) var audiobooksError: String?

    @ObservationIgnored private let client: LiberLiberClient

    public init(
        client: LiberLiberClient = LiberLiberClient(),
        bundle: Bundle? = nil
    ) {
        self.client = client
        let loaded = LiberLiberClient.loadAudioIndex(bundle: bundle)
        audiobooks = loaded
        audiobooksError = loaded.isEmpty ? "Liber Liber audiobook index is unavailable." : nil
    }

    public func searchAudiobooks(_ query: String, limit: Int = 50) -> [LiberLiberBook] {
        LiberLiberSearch.rank(query, in: audiobooks, limit: limit)
    }

    public func searchTextBooks(_ query: String, limit: Int = 50) async -> [LiberLiberBook] {
        (try? await client.searchTextBooks(query, limit: limit)) ?? []
    }

    public func browseTextBooks(
        from page: LiberLiberBrowsePage
    ) async throws -> (books: [LiberLiberBook], next: LiberLiberBrowsePage?) {
        try await client.browseTextBooks(from: page)
    }

    public func searchAll(_ query: String, limit: Int = 50) async -> [LiberLiberBook] {
        let audio = searchAudiobooks(query, limit: limit)
        let text = await searchTextBooks(query, limit: limit)
        var byID = Dictionary(uniqueKeysWithValues: audio.map { ($0.id, $0) })
        for book in text { byID[book.id] = book }
        return Array(byID.values)
    }

    public func detail(for book: LiberLiberBook) async throws -> LiberLiberDetail {
        try await client.detail(for: book)
    }
}
