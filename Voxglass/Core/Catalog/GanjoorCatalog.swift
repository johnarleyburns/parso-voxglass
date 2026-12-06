import Foundation
import Observation

public struct GanjoorRecitation: Codable, Identifiable, Equatable, Sendable {
    public var recitationID: Int
    public var title: String
    public var artist: String
    public var artistURL: URL?
    public var mp3URL: URL
    public var xmlURL: URL?
    public var sizeBytes: Int
    public var inSyncWithText: Bool

    public var id: Int { recitationID }
    public var estimatedDuration: TimeInterval {
        sizeBytes > 0 ? Double(sizeBytes) / 16_000.0 : 0
    }

    public init(
        recitationID: Int,
        title: String,
        artist: String,
        artistURL: URL?,
        mp3URL: URL,
        xmlURL: URL?,
        sizeBytes: Int,
        inSyncWithText: Bool
    ) {
        self.recitationID = recitationID
        self.title = title
        self.artist = artist
        self.artistURL = artistURL
        self.mp3URL = mp3URL
        self.xmlURL = xmlURL
        self.sizeBytes = sizeBytes
        self.inSyncWithText = inSyncWithText
    }
}

/// One Ganjoor poem with one or more published recitations.
public struct GanjoorPoem: Codable, Identifiable, Equatable, Sendable {
    public var poemID: Int
    public var title: String
    public var fullTitle: String
    public var poet: String
    public var poetSlug: String
    public var sourceURL: URL
    public var recitations: [GanjoorRecitation]
    public var recitationCount: Int
    public var durationSeconds: Double

    public init(
        poemID: Int,
        title: String,
        fullTitle: String,
        poet: String,
        poetSlug: String,
        sourceURL: URL,
        recitations: [GanjoorRecitation],
        recitationCount: Int,
        durationSeconds: Double
    ) {
        self.poemID = poemID
        self.title = title
        self.fullTitle = fullTitle
        self.poet = poet
        self.poetSlug = poetSlug
        self.sourceURL = sourceURL
        self.recitations = recitations
        self.recitationCount = recitationCount
        self.durationSeconds = durationSeconds
    }

    public var id: String { "ganjoor:\(poemID)" }
    public var languages: [String] { [GanjoorSource.languageID] }
    public var hasAudio: Bool { true }
    public var duration: TimeInterval? { durationSeconds > 0 ? durationSeconds : nil }
    public var displayTitle: String { title }
    public var authorLine: String { poet }
    public var narratorLine: String {
        Array(Set(recitations.map(\.artist))).sorted().joined(separator: ", ")
    }
    public var sourceLabel: String { "Ganjoor" }

    public var attributionText: String {
        let narrators = narratorLine.isEmpty
            ? String(localized: "Reciter not listed", bundle: .module)
            : String(localized: "Recited by \(narratorLine)", bundle: .module)
        return String(
            localized: "Ganjoor — Persian poetry recitations. \(narrators). Reciters permit free reuse, including commercial use, with attribution to the reciter and the original source.",
            bundle: .module
        )
    }
}

public struct GanjoorIndex: Codable, Equatable, Sendable {
    public struct Counts: Codable, Equatable, Sendable {
        public var poems: Int
        public var recitations: Int
        public var poets: Int
        public var audioBytes: Int
    }

    public var schema: Int
    public var generatedAt: String
    public var source: String
    public var provider: String
    public var rightsPolicy: String
    public var licenceURL: String
    public var language: String
    public var count: Int
    public var counts: Counts
    public var poems: [GanjoorPoem]
}

public enum GanjoorSource {
    public static let languageID = "fas"

    public static func isEnabled(for selectedLanguages: Set<String>) -> Bool {
        selectedLanguages.isEmpty || selectedLanguages.contains(languageID)
    }
}

public enum GanjoorError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse
    case noPlayableAudio
    case indexUnavailable

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return String(localized: "Ganjoor returned an unexpected response.", bundle: .module)
        case .noPlayableAudio:
            return String(localized: "This Ganjoor poem has no playable recitations.", bundle: .module)
        case .indexUnavailable:
            return String(localized: "The bundled Ganjoor catalog is unavailable.", bundle: .module)
        }
    }
}

/// Persian search. Arabic/Persian diacritics, Arabic variants (`ي`/`ك`), and
/// punctuation are folded so `حافظ` and `حافظ` with marks match.
public enum GanjoorSearch {
    private static let ignored = CharacterSet.punctuationCharacters
        .union(.whitespacesAndNewlines)

    public static func fold(_ value: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in value.precomposedStringWithCompatibilityMapping.unicodeScalars {
            switch scalar.value {
            case 0x0610...0x061A, 0x064B...0x065F, 0x0670, 0x06D6...0x06ED:
                continue
            case 0x064A, 0x0649:
                result.append(UnicodeScalar(0x06CC)!)
            case 0x0643:
                result.append(UnicodeScalar(0x06A9)!)
            case 0x0629, 0x06C0:
                result.append(UnicodeScalar(0x0647)!)
            case 0x0623, 0x0625, 0x0622:
                result.append(UnicodeScalar(0x0627)!)
            case 0x0624:
                result.append(UnicodeScalar(0x0648)!)
            case 0x0626:
                result.append(UnicodeScalar(0x06CC)!)
            default:
                result.append(scalar)
            }
        }
        let folded = String(result)
            .folding(
                options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                locale: Locale(identifier: "fa")
            )
        return String(folded.unicodeScalars.filter { !ignored.contains($0) })
    }

    public static func rank(
        _ query: String,
        in poems: [GanjoorPoem],
        limit: Int = 50
    ) -> [GanjoorPoem] {
        GanjoorPreparedSearchIndex(poems: poems).search(query, limit: limit)
    }
}

struct GanjoorPreparedSearchIndex: Sendable {
    struct Record: Sendable {
        let poem: GanjoorPoem
        let title: String
        let poet: String
        let artists: String
        let haystack: String
    }

    let records: [Record]

    init(poems: [GanjoorPoem]) {
        records = poems.map { poem in
            let artists = poem.recitations.map(\.artist).joined(separator: " ")
            return Record(
                poem: poem,
                title: GanjoorSearch.fold(poem.title),
                poet: GanjoorSearch.fold(poem.poet),
                artists: GanjoorSearch.fold(artists),
                haystack: GanjoorSearch.fold(
                    "\(poem.title) \(poem.fullTitle) \(poem.poet) \(artists)"
                )
            )
        }
    }

    func search(_ query: String, limit: Int = 50) -> [GanjoorPoem] {
        let folded = GanjoorSearch.fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !folded.isEmpty else { return [] }
        let tokens = query.split(whereSeparator: \.isWhitespace)
            .map { GanjoorSearch.fold(String($0)) }
            .filter { !$0.isEmpty }
        var scored: [(Int, Record)] = []
        for record in records {
            guard tokens.allSatisfy({ record.haystack.contains($0) }) else { continue }
            var score = 0
            if record.title == folded { score += 2_000 }
            else if record.title.hasPrefix(folded) { score += 1_600 }
            else if record.title.contains(folded) { score += 1_200 }
            if record.poet.contains(folded) { score += 800 }
            if record.artists.contains(folded) { score += 500 }
            for token in tokens {
                if record.title.contains(token) { score += 200 }
                if record.poet.contains(token) { score += 100 }
                if record.artists.contains(token) { score += 80 }
            }
            scored.append((score, record))
        }
        return scored
            .sorted {
                if $0.0 != $1.0 { return $0.0 > $1.0 }
                let left = $0.1.poem
                let right = $1.1.poem
                if left.poet != right.poet {
                    return left.poet.localizedStandardCompare(right.poet) == .orderedAscending
                }
                return left.title.localizedStandardCompare(right.title) == .orderedAscending
            }
            .prefix(limit)
            .map(\.1.poem)
    }
}

@MainActor
@Observable
public final class GanjoorStore {
    public private(set) var poems: [GanjoorPoem] = []
    public private(set) var isLoaded = false
    public private(set) var isLoading = false
    public private(set) var error: String?
    public private(set) var generatedAt: String?
    public private(set) var counts: GanjoorIndex.Counts?

    @ObservationIgnored private var prepared: GanjoorPreparedSearchIndex?
    @ObservationIgnored private var loadTask: Task<(GanjoorIndex, GanjoorPreparedSearchIndex)?, Never>?

    public init() {}

    public var isAvailable: Bool { !poems.isEmpty }

    public func loadIfNeeded() async {
        if isLoaded { return }
        if let loadTask {
            apply(await loadTask.value)
            return
        }
        isLoading = true
        let task = Task.detached(priority: .userInitiated) {
            () -> (GanjoorIndex, GanjoorPreparedSearchIndex)? in
            guard let index = GanjoorClient.loadIndex() else { return nil }
            return (index, GanjoorPreparedSearchIndex(poems: index.poems))
        }
        loadTask = task
        let result = await task.value
        loadTask = nil
        isLoading = false
        apply(result)
    }

    private func apply(_ result: (GanjoorIndex, GanjoorPreparedSearchIndex)?) {
        guard let (index, prepared) = result else {
            error = GanjoorError.indexUnavailable.localizedDescription
            return
        }
        poems = index.poems
        generatedAt = index.generatedAt
        counts = index.counts
        self.prepared = prepared
        isLoaded = true
        error = nil
    }

    public func search(_ query: String, limit: Int = 50) -> [GanjoorPoem] {
        prepared?.search(query, limit: limit) ?? []
    }
}

public struct GanjoorClient: Sendable {
    public static let indexName = "ganjoor-audio"
    public static let licenceURL = "https://ava.ganjoor.net/about"

    public static func loadIndex(bundle: Bundle? = nil) -> GanjoorIndex? {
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
              let index = try? JSONDecoder().decode(GanjoorIndex.self, from: data),
              index.schema == 1,
              index.rightsPolicy == "ganjoor-recitation-free-commercial-attribution",
              index.count == index.poems.count,
              !index.poems.isEmpty,
              index.poems.allSatisfy({ !$0.recitations.isEmpty }),
              index.poems.allSatisfy({
                  $0.recitations.allSatisfy { $0.mp3URL.host == "i.ganjoor.net" }
              }),
              Set(index.poems.map(\.poemID)).count == index.poems.count else {
            return nil
        }
        return index
    }
}
