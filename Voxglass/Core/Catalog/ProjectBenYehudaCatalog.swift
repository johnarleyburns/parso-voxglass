import Foundation
import Observation

/// One Project Ben-Yehuda Hebrew work from the bundled, rights-vetted index.
///
/// The index is generated from the official `2026-03` public-domain dump with
/// a life+70 filter: every Wikidata-linked author/translator must be known
/// dead by 1955, and the 11 known permission-only and 15 unverified works are
/// excluded. Project Ben-Yehuda is text-only in Voxglass; there is no native
/// audiobook stream.
public struct ProjectBenYehudaWork: Codable, Identifiable, Equatable, Sendable {
    public var workID: String
    public var title: String
    public var authors: [String]
    public var translators: [String]
    public var originalLanguage: String
    public var genre: String
    public var sourceEdition: String
    public var htmlPath: String
    public var sourceURL: URL
    public var textURL: URL
    public var maxContributorDeathYear: Int

    public init(
        workID: String,
        title: String,
        authors: [String],
        translators: [String],
        originalLanguage: String,
        genre: String,
        sourceEdition: String,
        htmlPath: String,
        sourceURL: URL,
        textURL: URL,
        maxContributorDeathYear: Int
    ) {
        self.workID = workID
        self.title = title
        self.authors = authors
        self.translators = translators
        self.originalLanguage = originalLanguage
        self.genre = genre
        self.sourceEdition = sourceEdition
        self.htmlPath = htmlPath
        self.sourceURL = sourceURL
        self.textURL = textURL
        self.maxContributorDeathYear = maxContributorDeathYear
    }

    public var id: String { "benyehuda:\(workID)" }
    public var languages: [String] { [ProjectBenYehudaSource.languageID] }
    public var hasAudio: Bool { false }

    public var authorLine: String {
        authors.isEmpty
            ? String(localized: "Unknown author", bundle: .module)
            : authors.joined(separator: " · ")
    }

    public var translatorLine: String {
        translators.joined(separator: " · ")
    }

    public var displayTitle: String { title }
    public var sourceLabel: String { "Project Ben-Yehuda" }
}

public struct ProjectBenYehudaIndex: Codable, Equatable, Sendable {
    public struct Counts: Codable, Equatable, Sendable {
        public var dumpWorks: Int
        public var sitePublicDomain: Int
        public var noVerifiedContributor: Int
        public var unsafeContributor: Int
        public var permissionOnlyExcluded: Int
        public var unverifiedExcluded: Int
        public var eligible: Int
        public var translations: Int
        public var pre1930DeathCore: Int
    }

    public var schema: Int
    public var generatedAt: String
    public var snapshotDate: String
    public var source: String
    public var sourceRelease: String
    public var sourceModified: String
    public var provider: String
    public var rightsPolicy: String
    public var rightsSource: String
    public var contributorSnapshot: String
    public var count: Int
    public var counts: Counts
    public var genres: [String: Int]
    public var works: [ProjectBenYehudaWork]
}

/// Hebrew direct-library language gate. The existing picker id is `heb`; an
/// empty selection means every language.
public enum ProjectBenYehudaSource {
    public static let languageID = "heb"

    public static func isEnabled(for selectedLanguages: Set<String>) -> Bool {
        selectedLanguages.isEmpty || selectedLanguages.contains(languageID)
    }
}

public enum ProjectBenYehudaError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse
    case noReadableText
    case indexUnavailable

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return String(localized: "Project Ben-Yehuda returned an unexpected response.", bundle: .module)
        case .noReadableText:
            return String(localized: "This Project Ben-Yehuda work has no readable text.", bundle: .module)
        case .indexUnavailable:
            return String(localized: "The bundled Project Ben-Yehuda catalog is unavailable.", bundle: .module)
        }
    }
}

/// Hebrew search over the bundled index. Niqqud, cantillation, Hebrew
/// punctuation, and Latin diacritics are folded so pointed and unpointed
/// searches match the same work.
public enum ProjectBenYehudaSearch {
    public static func fold(_ value: String) -> String {
        let normalized = value.precomposedStringWithCompatibilityMapping
        var scalars = String.UnicodeScalarView()
        for scalar in normalized.unicodeScalars {
            switch scalar.value {
            case 0x0591...0x05C7:
                // Niqqud and cantillation marks do not change the letters.
                continue
            case 0x05F3, 0x05F4:
                // Hebrew geresh/gershayim are punctuation, not letters.
                continue
            default:
                scalars.append(scalar)
            }
        }
        return String(scalars)
            .folding(
                options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                locale: Locale(identifier: "he")
            )
            .lowercased()
    }

    static func compact(_ value: String) -> String {
        fold(value)
            .replacingOccurrences(of: "\u{200F}", with: "")
            .replacingOccurrences(of: "\u{200E}", with: "")
            .filter { !$0.isWhitespace }
    }

    public static func rank(
        _ query: String,
        in works: [ProjectBenYehudaWork],
        limit: Int = 50
    ) -> [ProjectBenYehudaWork] {
        ProjectBenYehudaPreparedSearchIndex(works: works).search(query, limit: limit)
    }
}

struct ProjectBenYehudaPreparedSearchIndex: Sendable {
    struct Record: Sendable {
        let work: ProjectBenYehudaWork
        let title: String
        let authors: String
        let translators: String
        let haystack: String
    }

    let records: [Record]

    init(works: [ProjectBenYehudaWork]) {
        records = works.map { work in
            let contributors = (work.authors + work.translators).joined(separator: " ")
            let haystack = ProjectBenYehudaSearch.compact(
                [
                    work.workID,
                    work.title,
                    work.sourceEdition,
                    work.genre,
                    contributors
                ].joined(separator: " ")
            )
            return Record(
                work: work,
                title: ProjectBenYehudaSearch.compact(work.title),
                authors: ProjectBenYehudaSearch.compact(work.authors.joined(separator: " ")),
                translators: ProjectBenYehudaSearch.compact(work.translators.joined(separator: " ")),
                haystack: haystack
            )
        }
    }

    func search(_ query: String, limit: Int = 50) -> [ProjectBenYehudaWork] {
        let rawQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawQuery.isEmpty else { return [] }
        let folded = ProjectBenYehudaSearch.compact(rawQuery)
        let tokens = rawQuery
            .split(whereSeparator: \.isWhitespace)
            .map { ProjectBenYehudaSearch.compact(String($0)) }
            .filter { !$0.isEmpty }
        guard !folded.isEmpty, !tokens.isEmpty else { return [] }

        var scored: [(score: Int, record: Record)] = []
        for record in records {
            guard tokens.allSatisfy({ record.haystack.contains($0) }) else { continue }
            var score = 0
            if record.title == folded {
                score += 2_000
            } else if record.title.hasPrefix(folded) {
                score += 1_600
            } else if record.title.contains(folded) {
                score += 1_200
            }
            if record.authors.contains(folded) {
                score += 800
            }
            if record.translators.contains(folded) {
                score += 500
            }
            for token in tokens {
                if record.title == token {
                    score += 500
                } else if record.title.hasPrefix(token) {
                    score += 300
                } else if record.title.contains(token) {
                    score += 200
                }
                if record.authors.contains(token) {
                    score += 100
                }
                if record.translators.contains(token) {
                    score += 60
                }
            }
            scored.append((score, record))
        }

        return scored
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                let left = $0.record.work.title
                let right = $1.record.work.title
                return left.localizedStandardCompare(right) == .orderedAscending
            }
            .prefix(limit)
            .map(\.record.work)
    }
}

/// Loads the bundled 22,993-work index lazily. Project Ben-Yehuda has no
/// unauthenticated search API suitable for shipping; the catalogue ships with
/// the app and is indexed off the main actor.
@MainActor
@Observable
public final class ProjectBenYehudaStore {
    public private(set) var works: [ProjectBenYehudaWork] = []
    public private(set) var isLoaded = false
    public private(set) var isLoading = false
    public private(set) var error: String?
    public private(set) var generatedAt: String?
    public private(set) var counts: ProjectBenYehudaIndex.Counts?

    @ObservationIgnored private var prepared: ProjectBenYehudaPreparedSearchIndex?
    @ObservationIgnored private var loadTask: Task<(ProjectBenYehudaIndex, ProjectBenYehudaPreparedSearchIndex)?, Never>?

    public init() {}

    public var isAvailable: Bool { !works.isEmpty }

    public func loadIfNeeded() async {
        if isLoaded { return }
        if let loadTask {
            // Every waiter must apply the shared result. Returning after only
            // awaiting the task left `prepared` nil for the second caller
            // (Discover and the screenshot seed load concurrently), so a
            // search could run before the index was searchable.
            apply(await loadTask.value)
            return
        }
        isLoading = true
        let task = Task.detached(priority: .userInitiated) {
            () -> (ProjectBenYehudaIndex, ProjectBenYehudaPreparedSearchIndex)? in
            guard let index = ProjectBenYehudaClient.loadIndex() else { return nil }
            return (index, ProjectBenYehudaPreparedSearchIndex(works: index.works))
        }
        loadTask = task
        let result = await task.value
        loadTask = nil
        isLoading = false
        apply(result)
    }

    private func apply(
        _ result: (ProjectBenYehudaIndex, ProjectBenYehudaPreparedSearchIndex)?
    ) {
        guard let (index, prepared) = result else {
            error = ProjectBenYehudaError.indexUnavailable.localizedDescription
            return
        }
        works = index.works
        generatedAt = index.generatedAt
        counts = index.counts
        self.prepared = prepared
        isLoaded = true
        error = nil
    }

    public func search(_ query: String, limit: Int = 50) -> [ProjectBenYehudaWork] {
        prepared?.search(query, limit: limit) ?? []
    }
}

/// Client for the pinned dump HTML. Catalogue search is local; only opening a
/// work fetches its UTF-8 HTML. GitHub raw is primary and jsDelivr is a
/// cache-friendly fallback for the same immutable release tag.
public struct ProjectBenYehudaClient: @unchecked Sendable {
    public static let indexName = "project-ben-yehuda-works"
    private static let release = "2026-03"
    private static let jsDelivrPrefix = "https://cdn.jsdelivr.net/gh/projectbenyehuda/public_domain_dump@\(release)/html"

    private let session: URLSession

    public init(session: URLSession = ProjectBenYehudaClient.interactiveSession()) {
        self.session = session
    }

    public static func interactiveSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 120
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }

    public static func loadIndex(bundle: Bundle? = nil) -> ProjectBenYehudaIndex? {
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
              let index = try? JSONDecoder().decode(ProjectBenYehudaIndex.self, from: data),
              index.schema == 1,
              index.rightsPolicy == "pd-israel-life70-vetted",
              index.count == index.works.count,
              !index.works.isEmpty,
              index.works.allSatisfy({ $0.maxContributorDeathYear <= 1955 }),
              Set(index.works.map(\.workID)).count == index.works.count else {
            return nil
        }
        return index
    }

    public func fetchHTML(for work: ProjectBenYehudaWork) async throws -> Data {
        if let data = try await fetch(work.textURL) {
            return data
        }
        let fallback = URL(string: Self.jsDelivrPrefix + work.htmlPath)
        if let fallback, let data = try await fetch(fallback) {
            return data
        }
        throw ProjectBenYehudaError.invalidResponse
    }

    private func fetch(_ url: URL) async throws -> Data? {
        var request = URLRequest(url: url)
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        request.setValue("Voxglass/1.1 (iOS; Project Ben-Yehuda)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ProjectBenYehudaError.invalidResponse
        }
        if http.statusCode == 404 || http.statusCode == 410 { return nil }
        guard (200..<300).contains(http.statusCode), !data.isEmpty else {
            throw ProjectBenYehudaError.invalidResponse
        }
        return data
    }
}
