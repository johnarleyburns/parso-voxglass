import Foundation
import Observation

/// One original-language edition from Perseus or First1KGreek.
public struct PerseusWork: Codable, Identifiable, Equatable, Sendable {
    public var source: String
    public var urn: String
    public var title: String
    public var author: String
    public var language: String
    public var editionLabel: String
    public var repo: String
    public var xmlURL: URL
    public var scaifeURL: URL
    public var wordCount: Int?
    public var rights: String

    public init(
        source: String,
        urn: String,
        title: String,
        author: String,
        language: String,
        editionLabel: String,
        repo: String,
        xmlURL: URL,
        scaifeURL: URL,
        wordCount: Int?,
        rights: String
    ) {
        self.source = source
        self.urn = urn
        self.title = title
        self.author = author
        self.language = language
        self.editionLabel = editionLabel
        self.repo = repo
        self.xmlURL = xmlURL
        self.scaifeURL = scaifeURL
        self.wordCount = wordCount
        self.rights = rights
    }

    public var id: String { "perseus:\(urn)" }
    public var languages: [String] { [language] }
    public var hasAudio: Bool { false }
    public var displayTitle: String { title }
    public var authorLine: String {
        author.isEmpty ? String(localized: "Unknown author", bundle: .module) : author
    }
    public var sourceLabel: String { source }
    public var isGreek: Bool { language == "grc" }

    /// The text's own page in its source GitHub repository.
    public var repositoryURL: URL {
        // raw.githubusercontent.com/<owner>/<repository>/<branch>/<file>
        let path = xmlURL.path.split(separator: "/").map(String.init)
        guard xmlURL.host == "raw.githubusercontent.com", path.count > 3 else { return xmlURL }
        let file = path.dropFirst(3).joined(separator: "/")
        let page = "\(path[1])/blob/\(path[2])/\(file)"
        switch path[0] {
        case "PerseusDL": return URL(string: "https://github.com/PerseusDL/\(page)") ?? xmlURL
        case "OpenGreekAndLatin": return URL(string: "https://github.com/OpenGreekAndLatin/\(page)") ?? xmlURL
        default: return xmlURL
        }
    }

    /// The credit Perseus asks reusers to show, naming the library and linking to it.
    public var citation: String {
        let library = source == "Perseus"
            ? "Perseus Digital Library, Tufts University"
            : "First1KGreek, Open Greek and Latin Project and Perseus Digital Library"
        let edition = editionLabel.isEmpty || editionLabel == title ? "" : " \(editionLabel)."
        let byline = author.isEmpty ? "" : "\(author). "
        return "\(byline)\(title).\(edition) \(library). \(PerseusSource.libraryURL.absoluteString)"
    }
}

public struct PerseusIndex: Codable, Equatable, Sendable {
    public struct Counts: Codable, Equatable, Sendable {
        public var total: Int
        public var greek: Int
        public var latin: Int
        public var perseus: Int
        public var first1k: Int
        public var authors: Int
    }

    public var schema: Int
    public var generatedAt: String
    public var source: String
    public var provider: String
    public var rightsPolicy: String
    public var licenceURL: String
    public var count: Int
    public var counts: Counts
    public var works: [PerseusWork]
}

public enum PerseusSource {
    public static let languageIDs: Set<String> = ["lat", "grc"]
    public static let libraryURL = URL(string: "http://www.perseus.tufts.edu/")!

    public static func isEnabled(for selectedLanguages: Set<String>) -> Bool {
        selectedLanguages.isEmpty || !selectedLanguages.isDisjoint(with: languageIDs)
    }
}

public enum PerseusError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse
    case noReadableText
    case indexUnavailable

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return String(localized: "Perseus returned an unexpected response.", bundle: .module)
        case .noReadableText:
            return String(localized: "This edition has no readable text.", bundle: .module)
        case .indexUnavailable:
            return String(localized: "The bundled Perseus catalog is unavailable.", bundle: .module)
        }
    }
}

public enum PerseusSearch {
    private static let ignored = CharacterSet.punctuationCharacters
        .union(.whitespacesAndNewlines)

    public static func fold(_ value: String) -> String {
        let folded = value.precomposedStringWithCompatibilityMapping
            .folding(
                options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                locale: Locale(identifier: "en")
            )
            .replacingOccurrences(of: "ς", with: "σ")
        return String(folded.unicodeScalars.filter { !ignored.contains($0) })
    }

    public static func rank(
        _ query: String,
        in works: [PerseusWork],
        limit: Int = 50
    ) -> [PerseusWork] {
        PerseusPreparedSearchIndex(works: works).search(query, limit: limit)
    }
}

struct PerseusPreparedSearchIndex: Sendable {
    struct Record: Sendable {
        let work: PerseusWork
        let title: String
        let author: String
        let haystack: String
    }

    let records: [Record]

    init(works: [PerseusWork]) {
        records = works.map { work in
            Record(
                work: work,
                title: PerseusSearch.fold(work.title),
                author: PerseusSearch.fold(work.author),
                haystack: PerseusSearch.fold(
                    "\(work.title) \(work.author) \(work.urn) \(work.editionLabel)"
                )
            )
        }
    }

    func search(_ query: String, limit: Int = 50) -> [PerseusWork] {
        let folded = PerseusSearch.fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !folded.isEmpty else { return [] }
        let tokens = query.split(whereSeparator: \.isWhitespace)
            .map { PerseusSearch.fold(String($0)) }
            .filter { !$0.isEmpty }
        var scored: [(Int, Record)] = []
        for record in records {
            guard tokens.allSatisfy({ record.haystack.contains($0) }) else { continue }
            var score = 0
            if record.title == folded { score += 2_000 }
            else if record.title.hasPrefix(folded) { score += 1_600 }
            else if record.title.contains(folded) { score += 1_200 }
            if record.author.contains(folded) { score += 800 }
            for token in tokens {
                if record.title.contains(token) { score += 200 }
                if record.author.contains(token) { score += 100 }
            }
            scored.append((score, record))
        }
        return scored
            .sorted {
                if $0.0 != $1.0 { return $0.0 > $1.0 }
                let left = $0.1.work
                let right = $1.1.work
                if left.author != right.author {
                    return left.author.localizedStandardCompare(right.author) == .orderedAscending
                }
                return left.title.localizedStandardCompare(right.title) == .orderedAscending
            }
            .prefix(limit)
            .map(\.1.work)
    }
}

@MainActor
@Observable
public final class PerseusStore {
    public private(set) var works: [PerseusWork] = []
    public private(set) var isLoaded = false
    public private(set) var isLoading = false
    public private(set) var error: String?
    public private(set) var generatedAt: String?
    public private(set) var counts: PerseusIndex.Counts?

    @ObservationIgnored private var prepared: PerseusPreparedSearchIndex?
    @ObservationIgnored private var loadTask: Task<(PerseusIndex, PerseusPreparedSearchIndex)?, Never>?

    public init() {}

    public var isAvailable: Bool { !works.isEmpty }

    public func loadIfNeeded() async {
        if isLoaded { return }
        if let loadTask {
            apply(await loadTask.value)
            return
        }
        isLoading = true
        let task = Task.detached(priority: .userInitiated) {
            () -> (PerseusIndex, PerseusPreparedSearchIndex)? in
            guard let index = PerseusClient.loadIndex() else { return nil }
            return (index, PerseusPreparedSearchIndex(works: index.works))
        }
        loadTask = task
        let result = await task.value
        loadTask = nil
        isLoading = false
        apply(result)
    }

    private func apply(_ result: (PerseusIndex, PerseusPreparedSearchIndex)?) {
        guard let (index, prepared) = result else {
            error = PerseusError.indexUnavailable.localizedDescription
            return
        }
        works = index.works
        generatedAt = index.generatedAt
        counts = index.counts
        self.prepared = prepared
        isLoaded = true
        error = nil
    }

    public func search(_ query: String, limit: Int = 50) -> [PerseusWork] {
        prepared?.search(query, limit: limit) ?? []
    }
}

public struct PerseusClient: @unchecked Sendable {
    public static let indexName = "perseus-works"

    private let session: URLSession

    public init(session: URLSession = PerseusClient.interactiveSession()) {
        self.session = session
    }

    public static func interactiveSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 120
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }

    public static func loadIndex(bundle: Bundle? = nil) -> PerseusIndex? {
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
              let index = try? JSONDecoder().decode(PerseusIndex.self, from: data),
              index.schema == 1,
              index.rightsPolicy == "cc-by-sa-4.0",
              index.count == index.works.count,
              !index.works.isEmpty,
              index.works.allSatisfy({ $0.language == "grc" || $0.language == "lat" }),
              index.works.allSatisfy({ $0.xmlURL.host == "raw.githubusercontent.com" }),
              Set(index.works.map(\.urn)).count == index.works.count else {
            return nil
        }
        return index
    }

    public func fetchTEI(for work: PerseusWork) async throws -> Data {
        var request = URLRequest(url: work.xmlURL)
        request.setValue("application/xml", forHTTPHeaderField: "Accept")
        request.setValue("Voxglass/1.1 (iOS; Perseus)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              !data.isEmpty else {
            throw PerseusError.invalidResponse
        }
        return data
    }
}

extension PerseusClient {
    public static let licenceURL = "https://creativecommons.org/licenses/by-sa/4.0/"
}
