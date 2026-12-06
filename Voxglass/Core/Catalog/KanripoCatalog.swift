import Foundation
import Observation

enum KanripoText {
    static func text(_ key: String) -> String {
        NSLocalizedString(key, tableName: "Kanripo", bundle: .module, comment: "")
    }
}

/// The written standard selected for a Kanripo import. The source text is
/// Traditional; Simplified is a display/narration conversion, not a new
/// source edition.
public enum KanripoScript: String, Codable, CaseIterable, Sendable {
    case hans = "Hans"
    case hant = "Hant"

    public var languageTag: String {
        self == .hans ? "zh-Hans" : "zh-Hant"
    }

    public static func preferred(locale: Locale = .current) -> KanripoScript {
        let identifier = locale.identifier
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
        if identifier.contains("hans") || identifier.hasSuffix("-cn")
            || identifier.hasSuffix("-sg") {
            return .hans
        }
        if identifier.contains("hant") || identifier.hasSuffix("-tw")
            || identifier.hasSuffix("-hk") || identifier.hasSuffix("-mo") {
            return .hant
        }
        return .hant
    }

    /// ICU's Traditional-Simplified transliteration. The app keeps the
    /// Traditional source title and work ID in the attribution so a converted
    /// edition remains traceable.
    public func convert(_ text: String) -> String {
        let mutable = NSMutableString(string: text)
        let changed = CFStringTransform(
            mutable,
            nil,
            "Traditional-Simplified" as CFString,
            self == .hant
        )
        return changed ? mutable as String : text
    }
}

/// One Kanripo work from the bundled Tier A WYG index.
public struct KanripoWork: Codable, Identifiable, Equatable, Sendable {
    public var workID: String
    public var title: String
    public var titleSimplified: String
    public var sortTitle: String
    public var authors: [String]
    public var authorsSimplified: [String]
    public var contributors: [KanripoContributor]
    public var dynasty: String?
    public var category: String
    public var subcategory: String
    public var baseEdition: String
    public var baseEditionLabel: String
    public var baseEditionSource: String
    public var baseEditionConfidence: String
    public var mixedWitness: Bool
    public var branch: String
    public var commit: String
    public var repo: String
    public var sourceURL: URL
    public var readmeURL: URL
    public var textBaseURL: URL
    public var extent: String?
    public var bookCount: Int?
    public var chapterCount: Int
    public var fileCount: Int
    public var characterCount: Int?
    public var punctuationDensity: Double
    public var commentaryRatio: Double?
    public var lowPunctuation: Bool
    public var rights: String

    public init(
        workID: String,
        title: String,
        titleSimplified: String,
        sortTitle: String,
        authors: [String],
        authorsSimplified: [String],
        contributors: [KanripoContributor],
        dynasty: String?,
        category: String,
        subcategory: String,
        baseEdition: String,
        baseEditionLabel: String,
        baseEditionSource: String,
        baseEditionConfidence: String,
        mixedWitness: Bool,
        branch: String,
        commit: String,
        repo: String,
        sourceURL: URL,
        readmeURL: URL,
        textBaseURL: URL,
        extent: String?,
        bookCount: Int?,
        chapterCount: Int,
        fileCount: Int,
        characterCount: Int?,
        punctuationDensity: Double,
        commentaryRatio: Double?,
        lowPunctuation: Bool,
        rights: String
    ) {
        self.workID = workID
        self.title = title
        self.titleSimplified = titleSimplified
        self.sortTitle = sortTitle
        self.authors = authors
        self.authorsSimplified = authorsSimplified
        self.contributors = contributors
        self.dynasty = dynasty
        self.category = category
        self.subcategory = subcategory
        self.baseEdition = baseEdition
        self.baseEditionLabel = baseEditionLabel
        self.baseEditionSource = baseEditionSource
        self.baseEditionConfidence = baseEditionConfidence
        self.mixedWitness = mixedWitness
        self.branch = branch
        self.commit = commit
        self.repo = repo
        self.sourceURL = sourceURL
        self.readmeURL = readmeURL
        self.textBaseURL = textBaseURL
        self.extent = extent
        self.bookCount = bookCount
        self.chapterCount = chapterCount
        self.fileCount = fileCount
        self.characterCount = characterCount
        self.punctuationDensity = punctuationDensity
        self.commentaryRatio = commentaryRatio
        self.lowPunctuation = lowPunctuation
        self.rights = rights
    }

    public var id: String { "kanripo:\(workID)" }
    public var languages: [String] { [KanripoSource.languageID] }
    public var hasAudio: Bool { false }
    public var contentKey: String { "kanripo-\(workID)" }

    public func displayTitle(script: KanripoScript) -> String {
        script == .hans ? titleSimplified : title
    }

    public func displayAuthors(script: KanripoScript) -> [String] {
        script == .hans ? authorsSimplified : authors
    }

    public func authorLine(script: KanripoScript = .hant) -> String {
        let names = displayAuthors(script: script)
        return names.isEmpty
            ? String(localized: "Unknown author", bundle: .module)
            : names.joined(separator: " · ")
    }

    public var sourceLabel: String { "Kanripo" }
}

public struct KanripoContributor: Codable, Equatable, Sendable {
    public var name: String
    public var role: String
    public var dynasty: String?
    public var dates: String?

    public init(name: String, role: String, dynasty: String?, dates: String?) {
        self.name = name
        self.role = role
        self.dynasty = dynasty
        self.dates = dates
    }
}

public struct KanripoIndex: Codable, Equatable, Sendable {
    public struct Counts: Codable, Equatable, Sendable {
        public var catalogFiles: Int
        public var catalogEntries: Int
        public var coreEntries: Int
        public var wygCatalogEntries: Int
        public var wygCoreEntries: Int
        public var wygKr1: Int
        public var wygKr2: Int
        public var wygKr3: Int
        public var wygKr4: Int
        public var wygKr5: Int
        public var wygKr6Excluded: Int
        public var excludedKr6: Int
        public var excludedEdition: Int
        public var excludedMissingRepo: Int
        public var excludedEmptyRepo: Int
        public var excludedNoWyg: Int
        public var included: Int
        public var lowPunctuation: Int
    }

    public var schema: Int
    public var generatedAt: String
    public var source: String
    public var sourceCommit: String
    public var sourceModified: String
    public var provider: String
    public var rightsPolicy: String
    public var licenseURL: String
    public var count: Int
    public var counts: Counts
    public var works: [KanripoWork]
}

public enum KanripoSource {
    /// The existing LibriVox picker id for Chinese, covering both scripts.
    public static let languageID = "zho"

    public static func isEnabled(for selectedLanguages: Set<String>) -> Bool {
        selectedLanguages.isEmpty || selectedLanguages.contains(languageID)
    }
}

public enum KanripoError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse
    case noReadableText
    case indexUnavailable
    case archiveTooLarge
    case noTableOfContents

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return KanripoText.text("Kanripo returned an unexpected response.")
        case .noReadableText:
            return KanripoText.text("This Kanripo work has no readable text.")
        case .indexUnavailable:
            return KanripoText.text("The bundled Kanripo catalog is unavailable.")
        case .archiveTooLarge:
            return KanripoText.text("This Kanripo text archive is too large to import.")
        case .noTableOfContents:
            return KanripoText.text("This Kanripo work has no table of contents.")
        }
    }
}

/// Local Chinese search over the bundled Kanripo index. Queries are folded
/// across Traditional and Simplified forms and punctuation/whitespace so
/// `论语` finds `論語` and `史记` finds `史記`.
public enum KanripoSearch {
    private static let ignored: Set<Character> = Set(
        "，。；：！？、「」『』（）〈〉《》…—·,.;:!?()[]{}<>\"'“”‘’ \t\r\n"
    )

    public static func fold(_ value: String) -> String {
        let normalized = value.precomposedStringWithCompatibilityMapping
            .folding(
                options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                locale: Locale(identifier: "zh")
            )
        return String(normalized.filter { !ignored.contains($0) })
    }

    public static func simplified(_ value: String) -> String {
        KanripoScript.hans.convert(value)
    }

    public static func traditional(_ value: String) -> String {
        KanripoScript.hant.convert(value)
    }

    public static func rank(
        _ query: String,
        in works: [KanripoWork],
        limit: Int = 50
    ) -> [KanripoWork] {
        KanripoPreparedSearchIndex(works: works).search(query, limit: limit)
    }
}

struct KanripoPreparedSearchIndex: Sendable {
    struct Record: Sendable {
        let work: KanripoWork
        let title: String
        let titleSimplified: String
        let authors: String
        let authorsSimplified: String
        let haystack: String
    }

    let records: [Record]

    init(works: [KanripoWork]) {
        records = works.map { work in
            let traditional = work.title + " " + work.authors.joined(separator: " ")
            let simplified = work.titleSimplified + " " + work.authorsSimplified.joined(separator: " ")
            let haystack = KanripoSearch.fold(
                [
                    work.workID,
                    traditional,
                    simplified,
                    work.dynasty ?? "",
                    work.category,
                    work.subcategory,
                    work.baseEdition
                ].joined(separator: " ")
            )
            return Record(
                work: work,
                title: KanripoSearch.fold(work.title),
                titleSimplified: KanripoSearch.fold(work.titleSimplified),
                authors: KanripoSearch.fold(work.authors.joined(separator: " ")),
                authorsSimplified: KanripoSearch.fold(work.authorsSimplified.joined(separator: " ")),
                haystack: haystack
            )
        }
    }

    func search(_ query: String, limit: Int = 50) -> [KanripoWork] {
        let raw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return [] }
        let queryForms = [
            KanripoSearch.fold(raw),
            KanripoSearch.fold(KanripoSearch.simplified(raw)),
            KanripoSearch.fold(KanripoSearch.traditional(raw))
        ].filter { !$0.isEmpty }
        guard !queryForms.isEmpty else { return [] }
        let tokens = raw
            .split(whereSeparator: \.isWhitespace)
            .map { KanripoSearch.fold(String($0)) }
            .filter { !$0.isEmpty }

        var scored: [(score: Int, record: Record)] = []
        for record in records {
            var bestScore = 0
            for form in queryForms {
                guard tokens.allSatisfy({ record.haystack.contains($0) || record.haystack.contains(form) }) else {
                    continue
                }
                var score = 0
                if record.title == form || record.titleSimplified == form {
                    score += 2_000
                } else if record.title.hasPrefix(form) || record.titleSimplified.hasPrefix(form) {
                    score += 1_600
                } else if record.title.contains(form) || record.titleSimplified.contains(form) {
                    score += 1_200
                }
                if record.authors.contains(form) || record.authorsSimplified.contains(form) {
                    score += 800
                }
                if KanripoSearch.fold(record.work.workID) == form {
                    score += 1_000
                }
                if let dynasty = record.work.dynasty,
                   KanripoSearch.fold(dynasty) == form {
                    score += 400
                }
                let category = KanripoSearch.fold(record.work.category)
                let subcategory = KanripoSearch.fold(record.work.subcategory)
                if category.contains(form) || subcategory.contains(form) {
                    score += 300
                }
                for token in tokens {
                    if record.title == token || record.titleSimplified == token {
                        score += 500
                    } else if record.title.hasPrefix(token) || record.titleSimplified.hasPrefix(token) {
                        score += 300
                    } else if record.title.contains(token) || record.titleSimplified.contains(token) {
                        score += 200
                    }
                    if record.authors.contains(token) || record.authorsSimplified.contains(token) {
                        score += 100
                    }
                }
                bestScore = max(bestScore, score)
            }
            if bestScore > 0 {
                scored.append((bestScore, record))
            }
        }

        return scored
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                let left = $0.record.work.sortTitle
                let right = $1.record.work.sortTitle
                if left != right {
                    return left.localizedStandardCompare(right) == .orderedAscending
                }
                return $0.record.work.workID < $1.record.work.workID
            }
            .prefix(limit)
            .map(\.record.work)
    }
}

@MainActor
@Observable
public final class KanripoStore {
    public private(set) var works: [KanripoWork] = []
    public private(set) var isLoaded = false
    public private(set) var isLoading = false
    public private(set) var error: String?
    public private(set) var generatedAt: String?
    public private(set) var counts: KanripoIndex.Counts?

    @ObservationIgnored private var prepared: KanripoPreparedSearchIndex?
    @ObservationIgnored private var loadTask: Task<(KanripoIndex, KanripoPreparedSearchIndex)?, Never>?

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
            () -> (KanripoIndex, KanripoPreparedSearchIndex)? in
            guard let index = KanripoClient.loadIndex() else { return nil }
            return (index, KanripoPreparedSearchIndex(works: index.works))
        }
        loadTask = task
        let result = await task.value
        loadTask = nil
        isLoading = false
        apply(result)
    }

    private func apply(_ result: (KanripoIndex, KanripoPreparedSearchIndex)?) {
        guard let (index, prepared) = result else {
            error = KanripoError.indexUnavailable.localizedDescription
            return
        }
        works = index.works
        generatedAt = index.generatedAt
        counts = index.counts
        self.prepared = prepared
        isLoaded = true
        error = nil
    }

    public func search(_ query: String, limit: Int = 50) -> [KanripoWork] {
        prepared?.search(query, limit: limit) ?? []
    }
}

public struct KanripoClient: @unchecked Sendable {
    public static let indexName = "kanripo-works"
    public static let maxArchiveBytes = 256 * 1024 * 1024

    private let session: URLSession

    public init(session: URLSession = KanripoClient.interactiveSession()) {
        self.session = session
    }

    public static func interactiveSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 300
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }

    public static func loadIndex(bundle: Bundle? = nil) -> KanripoIndex? {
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
              let index = try? JSONDecoder().decode(KanripoIndex.self, from: data),
              index.schema == 1,
              index.rightsPolicy == "cc-by-sa-4.0-premodern",
              index.count == index.works.count,
              !index.works.isEmpty,
              index.works.allSatisfy({ $0.baseEdition == "WYG" }),
              index.works.allSatisfy({ $0.workID.hasPrefix("KR") && !$0.workID.hasPrefix("KR6") }),
              index.works.allSatisfy({ $0.commit.range(of: #"^[0-9a-f]{40}$"#, options: .regularExpression) != nil }),
              index.works.allSatisfy({ $0.sourceURL.host == "github.com" }),
              Set(index.works.map(\.workID)).count == index.works.count else {
            return nil
        }
        return index
    }

    public func fetchReadme(for work: KanripoWork) async throws -> Data {
        try await fetch(work.readmeURL)
    }

    public func fetchChapter(for work: KanripoWork, file: String) async throws -> Data {
        guard !file.contains("/"), !file.contains(".."), file.hasSuffix(".txt") else {
            throw KanripoError.invalidResponse
        }
        let url = work.textBaseURL.appendingPathComponent(file)
        return try await fetch(url)
    }

    public func downloadArchive(for work: KanripoWork) async throws -> URL {
        let url = URL(string: "https://codeload.github.com/kanripo/\(work.workID)/zip/\(work.commit)")!
        var request = URLRequest(url: url)
        request.setValue("application/zip", forHTTPHeaderField: "Accept")
        request.setValue("Voxglass/1.1 (iOS; Kanripo)", forHTTPHeaderField: "User-Agent")
        let (temporary, response) = try await session.download(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw KanripoError.invalidResponse
        }
        let size = (try? temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= Self.maxArchiveBytes else {
            try? FileManager.default.removeItem(at: temporary)
            throw KanripoError.archiveTooLarge
        }
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("kanripo-\(UUID().uuidString).zip")
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: temporary, to: destination)
        return destination
    }

    private func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("text/plain", forHTTPHeaderField: "Accept")
        request.setValue("Voxglass/1.1 (iOS; Kanripo)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              !data.isEmpty else {
            throw KanripoError.invalidResponse
        }
        return data
    }
}
