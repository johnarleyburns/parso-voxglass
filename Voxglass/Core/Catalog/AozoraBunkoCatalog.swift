import Foundation
import Observation

/// One Aozora Bunko work from the bundled Japanese index.
///
/// The index includes every Aozora work whose `作品著作権フラグ` is `なし`
/// (copyright expired in Japan) and whose text is hosted on the Aozora main
/// server. That is the owner-approved rights policy, including translations
/// and the Japan-only life+50 cohort.
public struct AozoraBunkoWork: Codable, Identifiable, Equatable, Sendable {
    public var workID: String
    public var title: String
    public var titleReading: String
    public var sortReading: String
    public var subtitle: String
    public var subtitleReading: String
    public var writingStyle: String
    public var cardURL: URL
    public var htmlURL: URL
    public var contributors: [AozoraContributor]

    public init(
        workID: String,
        title: String,
        titleReading: String,
        sortReading: String,
        subtitle: String,
        subtitleReading: String,
        writingStyle: String,
        cardURL: URL,
        htmlURL: URL,
        contributors: [AozoraContributor]
    ) {
        self.workID = workID
        self.title = title
        self.titleReading = titleReading
        self.sortReading = sortReading
        self.subtitle = subtitle
        self.subtitleReading = subtitleReading
        self.writingStyle = writingStyle
        self.cardURL = cardURL
        self.htmlURL = htmlURL
        self.contributors = contributors
    }

    public var id: String { "aozora:\(workID)" }
    public var languages: [String] { ["jpn"] }
    public var hasAudio: Bool { false }

    public var authors: [AozoraContributor] {
        contributors.filter { $0.role == AozoraContributor.authorRole }
    }

    public var translators: [AozoraContributor] {
        contributors.filter { $0.role == AozoraContributor.translatorRole }
    }

    public var editors: [AozoraContributor] {
        contributors.filter { $0.role == AozoraContributor.editorRole }
    }

    public var authorLine: String {
        let names = authors.map(\.name)
        return names.isEmpty
            ? String(localized: "Unknown author", bundle: .module)
            : names.joined(separator: "、")
    }

    public var translatorLine: String {
        translators.map(\.name).joined(separator: "、")
    }

    public var displayTitle: String {
        subtitle.isEmpty ? title : "\(title) — \(subtitle)"
    }

    public var sourceLabel: String { "Aozora Bunko (青空文庫)" }
}

public struct AozoraContributor: Codable, Equatable, Sendable {
    public static let authorRole = "著者"
    public static let translatorRole = "翻訳者"
    public static let editorRole = "校訂者"
    public static let compilerRole = "編者"
    public static let otherRole = "その他"

    public var name: String
    public var reading: String
    public var romanized: String
    public var role: String

    public init(name: String, reading: String, romanized: String, role: String) {
        self.name = name
        self.reading = reading
        self.romanized = romanized
        self.role = role
    }
}

public struct AozoraBunkoIndex: Codable, Equatable, Sendable {
    public struct Counts: Codable, Equatable, Sendable {
        public var totalWorks: Int
        public var japanPublicDomain: Int
        public var copyrightFlagged: Int
        public var eligible: Int
        public var translations: Int
        public var externalLink: Int
        public var noFile: Int
    }

    public var schema: Int
    public var generatedAt: String
    public var source: String
    public var sourceModified: String
    public var provider: String
    public var rightsPolicy: String
    public var count: Int
    public var counts: Counts
    public var works: [AozoraBunkoWork]
}

/// Japanese direct-library language gate. The existing book-language picker id
/// is `jpn`; an empty selection means every language.
public enum AozoraBunkoSource {
    public static let languageID = "jpn"

    public static func isEnabled(for selectedLanguages: Set<String>) -> Bool {
        selectedLanguages.isEmpty || selectedLanguages.contains(languageID)
    }
}

public enum AozoraBunkoError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse
    case noReadableText
    case indexUnavailable

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return String(localized: "Aozora Bunko returned an unexpected response.", bundle: .module)
        case .noReadableText:
            return String(localized: "This Aozora Bunko work has no readable text.", bundle: .module)
        case .indexUnavailable:
            return String(localized: "The bundled Aozora Bunko catalog is unavailable.", bundle: .module)
        }
    }
}

/// Japanese search over the bundled index. Full-width/half-width characters,
/// katakana/hiragana, and Latin diacritics are folded so `ボッチャン`,
/// `ぼっちゃん`, and `坊っちゃん` all match.
public enum AozoraBunkoSearch {
    public static func fold(_ value: String) -> String {
        let normalized = value
            .precomposedStringWithCompatibilityMapping
            .folding(
                options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                locale: Locale(identifier: "ja")
            )
            .lowercased()

        var result = String.UnicodeScalarView()
        for scalar in normalized.unicodeScalars {
            switch scalar.value {
            case 0x30A1...0x30F6:
                // Katakana → hiragana.
                result.append(UnicodeScalar(scalar.value - 0x60)!)
            default:
                result.append(scalar)
            }
        }
        return String(result)
    }

    public static func rank(
        _ query: String,
        in works: [AozoraBunkoWork],
        limit: Int = 50
    ) -> [AozoraBunkoWork] {
        AozoraPreparedSearchIndex(works: works).search(query, limit: limit)
    }

    /// Search uses a whitespace-free folded form so Japanese names written with
    /// or without a space, and Latin multi-word names, match the same way.
    static func compact(_ value: String) -> String {
        fold(value).filter { !$0.isWhitespace }
    }
}

struct AozoraPreparedSearchIndex: Sendable {
    struct Record: Sendable {
        let work: AozoraBunkoWork
        let title: String
        let titleReading: String
        let subtitle: String
        let subtitleReading: String
        let authors: String
        let authorReadings: String
        let haystack: String
    }

    let records: [Record]

    init(works: [AozoraBunkoWork]) {
        records = works.map { work in
            let contributors = work.contributors.map {
                "\($0.name) \($0.reading) \($0.romanized)"
            }.joined(separator: " ")
            let haystack = AozoraBunkoSearch.compact(
                [
                    work.workID,
                    work.title,
                    work.titleReading,
                    work.sortReading,
                    work.subtitle,
                    work.subtitleReading,
                    contributors,
                    work.writingStyle
                ].joined(separator: " ")
            )
            return Record(
                work: work,
                title: AozoraBunkoSearch.compact(work.title),
                titleReading: AozoraBunkoSearch.compact(work.titleReading),
                subtitle: AozoraBunkoSearch.compact(work.subtitle),
                subtitleReading: AozoraBunkoSearch.compact(work.subtitleReading),
                authors: AozoraBunkoSearch.compact(work.authors.map(\.name).joined(separator: " ")),
                authorReadings: AozoraBunkoSearch.compact(
                    work.contributors.map { "\($0.reading) \($0.romanized)" }.joined(separator: " ")
                ),
                haystack: haystack
            )
        }
    }

    func search(_ query: String, limit: Int = 50) -> [AozoraBunkoWork] {
        let rawQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawQuery.isEmpty else { return [] }
        let folded = AozoraBunkoSearch.compact(rawQuery)
        let tokens = rawQuery
            .split(whereSeparator: \.isWhitespace)
            .map { AozoraBunkoSearch.compact(String($0)) }
            .filter { !$0.isEmpty }
        guard !folded.isEmpty, !tokens.isEmpty else { return [] }

        var scored: [(score: Int, record: Record)] = []
        for record in records {
            guard tokens.allSatisfy({ record.haystack.contains($0) }) else { continue }
            var score = 0
            if record.title == folded || record.titleReading == folded {
                score += 2_000
            } else if record.title.hasPrefix(folded) || record.titleReading.hasPrefix(folded) {
                score += 1_600
            } else if record.title.contains(folded) || record.titleReading.contains(folded) {
                score += 1_200
            }
            if record.subtitle == folded || record.subtitleReading == folded {
                score += 900
            }
            if record.authors.contains(folded) || record.authorReadings.contains(folded) {
                score += 800
            }
            for token in tokens {
                if record.title == token || record.titleReading == token {
                    score += 500
                } else if record.title.hasPrefix(token) || record.titleReading.hasPrefix(token) {
                    score += 300
                } else if record.title.contains(token) || record.titleReading.contains(token) {
                    score += 200
                }
                if record.authors.contains(token) || record.authorReadings.contains(token) {
                    score += 100
                }
            }
            scored.append((score, record))
        }

        return scored
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                let left = $0.record.work.sortReading.isEmpty
                    ? $0.record.title
                    : $0.record.work.sortReading
                let right = $1.record.work.sortReading.isEmpty
                    ? $1.record.title
                    : $1.record.work.sortReading
                return left.localizedStandardCompare(right) == .orderedAscending
            }
            .prefix(limit)
            .map(\.record.work)
    }
}

/// Loads the bundled index lazily. Aozora has no search API; the 17k-work
/// catalogue is shipped with the app and indexed off the main actor.
@MainActor
@Observable
public final class AozoraBunkoStore {
    public private(set) var works: [AozoraBunkoWork] = []
    public private(set) var isLoaded = false
    public private(set) var isLoading = false
    public private(set) var error: String?
    public private(set) var generatedAt: String?
    public private(set) var counts: AozoraBunkoIndex.Counts?

    @ObservationIgnored private var prepared: AozoraPreparedSearchIndex?
    @ObservationIgnored private var loadTask: Task<(AozoraBunkoIndex, AozoraPreparedSearchIndex)?, Never>?

    public init() {}

    public var isAvailable: Bool { !works.isEmpty }

    public func loadIfNeeded() async {
        if isLoaded { return }
        if let loadTask {
            await loadTask.value
            return
        }
        isLoading = true
        let task = Task.detached(priority: .userInitiated) {
            () -> (AozoraBunkoIndex, AozoraPreparedSearchIndex)? in
            guard let index = AozoraBunkoClient.loadIndex() else { return nil }
            return (index, AozoraPreparedSearchIndex(works: index.works))
        }
        loadTask = task
        let result = await task.value
        loadTask = nil
        isLoading = false
        guard let (index, prepared) = result else {
            error = AozoraBunkoError.indexUnavailable.localizedDescription
            return
        }
        works = index.works
        generatedAt = index.generatedAt
        counts = index.counts
        self.prepared = prepared
        isLoaded = true
        error = nil
    }

    public func search(_ query: String, limit: Int = 50) -> [AozoraBunkoWork] {
        prepared?.search(query, limit: limit) ?? []
    }
}

/// Client for the Aozora main-server work files. Catalogue search is local;
/// only opening a work fetches its XHTML.
public struct AozoraBunkoClient: @unchecked Sendable {
    public static let indexName = "aozora-bunko-works"

    private let session: URLSession

    public init(session: URLSession = AozoraBunkoClient.interactiveSession()) {
        self.session = session
    }

    public static func interactiveSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 90
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }

    public static func loadIndex(bundle: Bundle? = nil) -> AozoraBunkoIndex? {
        let bundle = bundle ?? .module
        let data: Data?
        if let url = bundle.url(forResource: indexName, withExtension: "json"),
           let value = try? Data(contentsOf: url) {
            data = value
        } else if let url = bundle.url(
            forResource: indexName,
            withExtension: "json",
            subdirectory: "Resources/CuratedLists"
        ), let value = try? Data(contentsOf: url) {
            data = value
        } else {
            return nil
        }
        guard let data,
              let index = try? JSONDecoder().decode(AozoraBunkoIndex.self, from: data),
              index.schema == 1,
              index.rightsPolicy == "japan-public-domain",
              index.count == index.works.count,
              !index.works.isEmpty else {
            return nil
        }
        return index
    }

    public func fetchHTML(for work: AozoraBunkoWork) async throws -> Data {
        if let data = try await fetch(work.htmlURL) {
            return data
        }
        // The numeric suffix in a work file changes when Aozora updates the
        // file. Resolve the current link from the stable card page.
        guard let cardData = try await fetch(work.cardURL),
              let resolved = Self.currentHTMLURL(from: cardData, relativeTo: work.cardURL),
              let data = try await fetch(resolved) else {
            throw AozoraBunkoError.invalidResponse
        }
        return data
    }

    private func fetch(_ url: URL) async throws -> Data? {
        var request = URLRequest(url: url)
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        request.setValue("Voxglass/1.1 (iOS; Aozora Bunko)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AozoraBunkoError.invalidResponse
        }
        if http.statusCode == 404 || http.statusCode == 410 { return nil }
        guard (200..<300).contains(http.statusCode), !data.isEmpty else {
            throw AozoraBunkoError.invalidResponse
        }
        return data
    }

    static func currentHTMLURL(from cardData: Data, relativeTo baseURL: URL) -> URL? {
        let text = String(decoding: cardData, as: UTF8.self)
        let pattern = #"(?is)href\s*=\s*["']([^"']*/files/[^"']+\.html?)["']"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                  in: text,
                  range: NSRange(text.startIndex..<text.endIndex, in: text)
              ),
              let range = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return URL(string: String(text[range]), relativeTo: baseURL)?.absoluteURL
    }
}
