import Testing
import Foundation
@testable import VoxglassCore

@Suite struct GutenbergIndexTests {
    private func makeIndex() -> GutenbergCatalogIndex {
        GutenbergCatalogIndex(
            schema: 1,
            generatedAt: "2026-11-20T00:00:00Z",
            books: [
                GutenbergCatalogIndexBook(
                    id: 1,
                    title: "The Law",
                    authors: ["Doe, Jane"],
                    languages: ["en"],
                    subjects: ["Jurisprudence"],
                    bookshelves: ["Law"],
                    issued: "2000-01-01",
                    epub: "books/1/pg1.epub",
                    cover: "books/1/pg1.cover.medium.jpg"
                ),
                GutenbergCatalogIndexBook(
                    id: 2,
                    title: "American Law & Practice",
                    authors: ["Roe, Richard"],
                    languages: ["en"],
                    subjects: [],
                    bookshelves: ["Law"],
                    issued: "2001-01-01",
                    epub: "books/2/pg2.epub",
                    cover: "books/2/pg2.cover.medium.jpg"
                ),
                GutenbergCatalogIndexBook(
                    id: 3,
                    title: "Frankenstein",
                    authors: ["Shelley, Mary Wollstonecraft"],
                    languages: ["en"],
                    subjects: ["Science fiction"],
                    bookshelves: ["Gothic Fiction"],
                    issued: "1993-10-01",
                    epub: "books/3/pg3.epub",
                    cover: "books/3/pg3.cover.medium.jpg"
                )
            ]
        )
    }

    private func makeLanguageIndex() -> GutenbergCatalogIndex {
        GutenbergCatalogIndex(
            schema: 1,
            generatedAt: "2026-11-20T00:00:00Z",
            books: [
                GutenbergCatalogIndexBook(
                    id: 1,
                    title: "Frankenstein; or, The modern Prometheus",
                    authors: ["Shelley, Mary Wollstonecraft"],
                    languages: ["en"],
                    subjects: [],
                    bookshelves: [],
                    issued: "1993-10-01",
                    epub: "books/1/pg1.epub",
                    cover: "books/1/pg1.cover.medium.jpg"
                ),
                GutenbergCatalogIndexBook(
                    id: 2,
                    title: "Frankenstein, ou le Prométhée moderne",
                    authors: ["Shelley, Mary Wollstonecraft"],
                    languages: ["fr"],
                    subjects: [],
                    bookshelves: [],
                    issued: "1993-10-01",
                    epub: "books/2/pg2.epub",
                    cover: "books/2/pg2.cover.medium.jpg"
                ),
                GutenbergCatalogIndexBook(
                    id: 3,
                    title: "Kalevala",
                    authors: ["Lönnrot, Elias"],
                    languages: ["fi"],
                    subjects: [],
                    bookshelves: [],
                    issued: "1993-10-01",
                    epub: "books/3/pg3.epub",
                    cover: "books/3/pg3.cover.medium.jpg"
                ),
                GutenbergCatalogIndexBook(
                    id: 4,
                    title: "Kalevala : the Epic Poem of Finland — Complete",
                    authors: ["Lönnrot, Elias"],
                    languages: ["en"],
                    subjects: [],
                    bookshelves: [],
                    issued: "1993-10-01",
                    epub: "books/4/pg4.epub",
                    cover: "books/4/pg4.cover.medium.jpg"
                ),
                GutenbergCatalogIndexBook(
                    id: 5,
                    title: "Les Misérables",
                    authors: ["Hugo, Victor"],
                    languages: ["fr"],
                    subjects: [],
                    bookshelves: [],
                    issued: "1993-10-01",
                    epub: "books/5/pg5.epub",
                    cover: "books/5/pg5.cover.medium.jpg"
                )
            ]
        )
    }

    private let baseURL = URL(string: "https://gutenberg.parso.guru")!

    @Test func searchRanksTitleAndAuthorMatches() {
        let results = makeIndex().search("law", baseURL: baseURL)
        #expect(results.map(\.id) == [2, 1])
    }

    @Test func searchMatchesSubjectsAndShelves() {
        let results = makeIndex().search("gothic", baseURL: baseURL)
        #expect(results.map(\.id) == [3])
    }

    @Test func searchRequiresEveryToken() {
        let results = makeIndex().search("mary frankenstein", baseURL: baseURL)
        #expect(results.map(\.id) == [3])
    }

    @Test func resultUsesMirrorPaths() throws {
        let result = try #require(makeIndex().search("law", baseURL: baseURL).last)
        #expect(result.epubURL?.absoluteString == "https://gutenberg.parso.guru/gutenberg/books/1/pg1.epub")
        #expect(result.coverURL?.absoluteString == "https://gutenberg.parso.guru/gutenberg/books/1/pg1.cover.medium.jpg")
    }

    @Test func blankQueryReturnsNothing() {
        #expect(makeIndex().search("   ", baseURL: baseURL).isEmpty)
    }

    @Test func preferredLanguageMovesATiedEditionFirst() {
        let index = makeLanguageIndex()
        #expect(index.search("frankenstein", baseURL: baseURL).map(\.id) == [2, 1])
        #expect(index.search("frankenstein", baseURL: baseURL, preferredLanguages: ["eng"]).map(\.id) == [1, 2])
        #expect(index.search("frankenstein", baseURL: baseURL, preferredLanguages: ["en"]).map(\.id) == [1, 2])
    }

    @Test func languagePreferenceNeverHidesForeignOnlyResults() {
        let results = makeLanguageIndex().search(
            "miserables",
            baseURL: baseURL,
            preferredLanguages: ["eng"]
        )
        #expect(results.map(\.id) == [5])
    }

    @Test func tightForeignResultStillBeatsAPreferredLanguagePartialMatch() {
        let results = makeLanguageIndex().search(
            "kalevala",
            baseURL: baseURL,
            preferredLanguages: ["eng"]
        )
        // Exact Finnish title scores higher than the preferred English
        // translation's prefix match, so preference must not override a
        // materially tighter result.
        #expect(results.map(\.id) == [3, 4])
    }

    @Test func preparedIndexProducesTheSameRankingWithLanguagePreference() {
        let index = makeLanguageIndex()
        let direct = index.search("frankenstein", baseURL: baseURL, preferredLanguages: ["eng"])
        let prepared = index.preparedForSearch().search(
            "frankenstein",
            baseURL: baseURL,
            preferredLanguages: ["eng"]
        )
        #expect(direct.map(\.id) == prepared.map(\.id))
        #expect(direct.map(\.id) == [1, 2])
    }

    @Test @MainActor func storeLoadsACompressedIndexFromDisk() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("gutenberg-index-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let encoded = try JSONEncoder().encode(makeIndex())
        let compressed = try (encoded as NSData).compressed(using: .zlib) as Data
        try compressed.write(to: directory.appendingPathComponent("index.json.zlib"))
        let manifest = GutenbergIndexManifest(
            schema: 1,
            version: "2026-11-20T00:00:00Z",
            index: "index.json.zlib",
            sha256: SHA256Hex.hex(compressed),
            bytes: compressed.count,
            bookCount: 3
        )
        let manifestData = try JSONEncoder().encode(manifest)
        try manifestData.write(to: directory.appendingPathComponent("manifest.json"))

        let store = GutenbergIndexStore(baseURL: baseURL, storageDirectory: directory)
        await store.load()

        #expect(store.isAvailable)
        #expect(store.manifest?.bookCount == 3)
        let results = await store.search("law")
        #expect(results.map(\.id) == [2, 1])
    }

    @Test @MainActor func loadRejectsAnEmptyIndexThatDisagreesWithItsManifest() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("gutenberg-empty-index-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let empty = GutenbergCatalogIndex(schema: 1, generatedAt: "2026-11-20T00:00:00Z", books: [])
        let compressed = try (JSONEncoder().encode(empty) as NSData)
            .compressed(using: .zlib) as Data
        try compressed.write(to: directory.appendingPathComponent("index.json.zlib"))
        let manifest = GutenbergIndexManifest(
            schema: 1,
            version: "2026-11-20T00:00:00Z",
            index: "index.json.zlib",
            sha256: SHA256Hex.hex(compressed),
            bytes: compressed.count,
            bookCount: 3
        )
        try JSONEncoder().encode(manifest)
            .write(to: directory.appendingPathComponent("manifest.json"))

        let store = GutenbergIndexStore(baseURL: baseURL, storageDirectory: directory)
        await store.load()

        #expect(!store.isAvailable)
        #expect(store.lastRefreshError != nil)
    }

    @Test @MainActor func loadAcceptsTheZlibWrappedMirrorIndexFormat() async throws {
        // Python's zlib.compress produces RFC 1950 framing; Apple's
        // NSData.decompressed(.zlib) expects raw DEFLATE. This fixture is the
        // exact mirror format and used to fail with Cocoa 5377.
        let base64 = "eNpdjr2OwjAQhF8Fbe0EOwVFOiQqREnFicKJR44hsSP/cAXi3XH2upOm+mZmZ9+UxgmLpl4JsvCIOsMcM/XUye7QKNV08iplz7qRoCGEZ6L+503OcCu7PKPmrxN2F/1bI7rkKcQtRKcAsTtrD7oLmrW3RVuwA7+hVIYHxszkXKJLaywGfuQ8T02YX3+N7XilLqUCww9K2UhVVTexlqEyruzVfrWqZSRoDC/EfxazdoFxZWkfq6XP/fMFa8xTRg=="
        let compressed = try #require(Data(base64Encoded: base64))
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("gutenberg-zlib-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try compressed.write(to: directory.appendingPathComponent("index.json.zlib"))
        let manifest = GutenbergIndexManifest(
            schema: 1,
            version: "2026-11-20T00:00:00Z",
            index: "index.json.zlib",
            sha256: SHA256Hex.hex(compressed),
            bytes: compressed.count,
            bookCount: 1
        )
        try JSONEncoder().encode(manifest)
            .write(to: directory.appendingPathComponent("manifest.json"))

        let store = GutenbergIndexStore(baseURL: baseURL, storageDirectory: directory)
        await store.load()

        #expect(store.isAvailable)
        #expect(await store.search("law").map(\.id) == [1])
    }

    @Test @MainActor func storeSearchAppliesPreferredLanguages() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("gutenberg-index-language-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let encoded = try JSONEncoder().encode(makeLanguageIndex())
        let compressed = try (encoded as NSData).compressed(using: .zlib) as Data
        try compressed.write(to: directory.appendingPathComponent("index.json.zlib"))
        let manifest = GutenbergIndexManifest(
            schema: 1,
            version: "2026-11-20T00:00:00Z",
            index: "index.json.zlib",
            sha256: SHA256Hex.hex(compressed),
            bytes: compressed.count,
            bookCount: 5
        )
        try JSONEncoder().encode(manifest)
            .write(to: directory.appendingPathComponent("manifest.json"))

        let store = GutenbergIndexStore(baseURL: baseURL, storageDirectory: directory)
        await store.load()

        let preferred = await store.search("frankenstein", preferredLanguages: ["eng"])
        #expect(preferred.map(\.id) == [1, 2])
    }
}

// Serialized: the static URLProtocol below records process-wide request state.
@Suite(.serialized)
struct GutenbergIndexRefreshTests {
    final class MockMirrorServer: URLProtocol {
        private final class State: @unchecked Sendable {
            let lock = NSLock()
            var manifest: Data?
            var index: Data?
            var requests: [String] = []
            var userAgents: [String] = []
            var acceptEncodings: [String] = []
            var cachePolicies: [URLRequest.CachePolicy] = []
            var manifestFailures: Int = 0
            var delay: TimeInterval = 0
        }
        private static let state = State()

        static func reset(
            manifest: Data?,
            index: Data?,
            delay: TimeInterval = 0,
            manifestFailures: Int = 0
        ) {
            state.lock.lock()
            state.manifest = manifest
            state.index = index
            state.requests = []
            state.userAgents = []
            state.acceptEncodings = []
            state.cachePolicies = []
            state.manifestFailures = manifestFailures
            state.delay = delay
            state.lock.unlock()
        }

        static var requests: [String] {
            state.lock.lock(); defer { state.lock.unlock() }
            return state.requests
        }

        static var userAgents: [String] {
            state.lock.lock(); defer { state.lock.unlock() }
            return state.userAgents
        }

        static var acceptEncodings: [String] {
            state.lock.lock(); defer { state.lock.unlock() }
            return state.acceptEncodings
        }

        static var cachePolicies: [URLRequest.CachePolicy] {
            state.lock.lock(); defer { state.lock.unlock() }
            return state.cachePolicies
        }

        static var manifestRequests: Int {
            requests.filter { $0 == "manifest.json" }.count
        }

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}

        override func startLoading() {
            let name = request.url?.lastPathComponent ?? ""
            Self.state.lock.lock()
            Self.state.requests.append(name)
            Self.state.userAgents.append(request.value(forHTTPHeaderField: "User-Agent") ?? "")
            Self.state.acceptEncodings.append(request.value(forHTTPHeaderField: "Accept-Encoding") ?? "")
            Self.state.cachePolicies.append(request.cachePolicy)
            let manifest = Self.state.manifest
            let index = Self.state.index
            let delay = Self.state.delay
            var failManifest = false
            if name == "manifest.json", Self.state.manifestFailures > 0 {
                Self.state.manifestFailures -= 1
                failManifest = true
            }
            Self.state.lock.unlock()
            if delay > 0 { Thread.sleep(forTimeInterval: delay) }
            if failManifest {
                let response = HTTPURLResponse(
                    url: request.url!, statusCode: 503, httpVersion: "HTTP/1.1", headerFields: nil
                )!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocolDidFinishLoading(self)
                return
            }
            guard let payload = name == "manifest.json" ? manifest : index else {
                let response = HTTPURLResponse(
                    url: request.url!, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: nil
                )!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocolDidFinishLoading(self)
                return
            }
            let response = HTTPURLResponse(
                url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: payload)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    private let baseURL = URL(string: "https://mirror.test")!

    private func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockMirrorServer.self]
        return URLSession(configuration: configuration)
    }

    private func index(id: Int = 1, title: String = "The Law") -> GutenbergCatalogIndex {
        GutenbergCatalogIndex(
            schema: 1,
            generatedAt: "2026-11-20T00:00:00Z",
            books: [
                GutenbergCatalogIndexBook(
                    id: id,
                    title: title,
                    authors: ["Doe, Jane"],
                    languages: ["en"],
                    subjects: ["Jurisprudence"],
                    bookshelves: ["Law"],
                    issued: "2000-01-01",
                    epub: "books/\(id)/pg\(id).epub",
                    cover: "books/\(id)/pg\(id).cover.medium.jpg"
                )
            ]
        )
    }

    private func compressed(_ index: GutenbergCatalogIndex) throws -> Data {
        let encoded = try JSONEncoder().encode(index)
        return try (encoded as NSData).compressed(using: .zlib) as Data
    }

    private func manifest(
        indexName: String,
        compressed: Data,
        sha256: String? = nil,
        bytes: Int? = nil,
        bookCount: Int = 1
    ) throws -> Data {
        try JSONEncoder().encode(GutenbergIndexManifest(
            schema: 1,
            version: "2026-11-20T00:00:00Z",
            index: indexName,
            sha256: sha256 ?? SHA256Hex.hex(compressed),
            bytes: bytes ?? compressed.count,
            bookCount: bookCount
        ))
    }

    private func directory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("gutenberg-refresh-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    @Test @MainActor func loadRejectsACompressedIndexThatDoesNotMatchItsManifest() async throws {
        let directory = try directory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let payload = try compressed(index())
        let manifest = try manifest(
            indexName: "index.json.zlib",
            compressed: payload,
            sha256: String(repeating: "0", count: 64)
        )
        try payload.write(to: directory.appendingPathComponent("index.json.zlib"))
        try manifest.write(to: directory.appendingPathComponent("manifest.json"))

        let store = GutenbergIndexStore(
            baseURL: baseURL,
            session: session(),
            storageDirectory: directory
        )
        await store.load()

        #expect(!store.isAvailable)
        #expect(store.lastRefreshError != nil)
    }

    @Test @MainActor func prepareForSearchLoadsTheMirrorBeforeFallback() async throws {
        let directory = try directory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let payload = try compressed(index())
        MockMirrorServer.reset(
            manifest: try manifest(indexName: "index-abc.json.zlib", compressed: payload),
            index: payload
        )
        let store = GutenbergIndexStore(
            baseURL: baseURL,
            session: session(),
            storageDirectory: directory
        )

        await store.prepareForSearch()

        #expect(store.isAvailable)
        #expect(MockMirrorServer.requests == ["manifest.json", "index-abc.json.zlib"])
        #expect(MockMirrorServer.userAgents == [
            "Voxglass/1.1 (iOS; Read with AI)",
            "Voxglass/1.1 (iOS; Read with AI)"
        ])
        #expect(MockMirrorServer.acceptEncodings == ["identity", "identity"])
        #expect(MockMirrorServer.cachePolicies == [
            .reloadIgnoringLocalCacheData,
            .reloadRevalidatingCacheData
        ])
        let results = await store.search("law")
        #expect(results.first?.epubURL?.absoluteString == "https://mirror.test/gutenberg/books/1/pg1.epub")
        #expect(results.first?.coverURL?.absoluteString
            == "https://mirror.test/gutenberg/books/1/pg1.cover.medium.jpg")
    }

    @Test @MainActor func prepareForSearchUsesAValidCacheWithoutWaitingForTheNetwork() async throws {
        let directory = try directory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let payload = try compressed(index())
        try payload.write(to: directory.appendingPathComponent("index.json.zlib"))
        try manifest(indexName: "index.json.zlib", compressed: payload)
            .write(to: directory.appendingPathComponent("manifest.json"))
        MockMirrorServer.reset(manifest: nil, index: nil)

        let store = GutenbergIndexStore(
            baseURL: baseURL,
            session: session(),
            storageDirectory: directory
        )
        await store.prepareForSearch()

        #expect(store.isAvailable)
        #expect(MockMirrorServer.requests.isEmpty)
    }

    @Test @MainActor func prepareForSearchRetriesAFailedStartupRefresh() async throws {
        let directory = try directory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let payload = try compressed(index())
        MockMirrorServer.reset(
            manifest: try manifest(indexName: "index-abc.json.zlib", compressed: payload),
            index: payload,
            manifestFailures: 1
        )
        let store = GutenbergIndexStore(
            baseURL: baseURL,
            session: session(),
            storageDirectory: directory
        )

        await store.prepareForSearch()

        #expect(store.isAvailable)
        #expect(MockMirrorServer.requests.filter { $0 == "manifest.json" }.count >= 2)
    }

    @Test @MainActor func concurrentColdStartRefreshesShareOneManifestDownload() async throws {
        let directory = try directory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let payload = try compressed(index())
        MockMirrorServer.reset(
            manifest: try manifest(indexName: "index-abc.json.zlib", compressed: payload),
            index: payload,
            delay: 0.2
        )
        let store = GutenbergIndexStore(
            baseURL: baseURL,
            session: session(),
            storageDirectory: directory
        )

        let first = Task { @MainActor in await store.refreshIfNeeded() }
        let second = Task { @MainActor in await store.refreshIfNeeded() }
        await first.value
        await second.value

        #expect(MockMirrorServer.manifestRequests == 1)
        #expect(store.isAvailable)
    }

    @Test @MainActor func failedRemoteChecksumKeepsThePreviousIndexAndFiles() async throws {
        let directory = try directory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let original = try compressed(index())
        try original.write(to: directory.appendingPathComponent("index.json.zlib"))
        try manifest(indexName: "index.json.zlib", compressed: original)
            .write(to: directory.appendingPathComponent("manifest.json"))

        let store = GutenbergIndexStore(
            baseURL: baseURL,
            session: session(),
            storageDirectory: directory
        )
        await store.load()
        #expect(store.isAvailable)

        let replacement = try compressed(index(id: 2, title: "Replacement"))
        MockMirrorServer.reset(
            manifest: try manifest(
                indexName: "index-bad.json.zlib",
                compressed: replacement,
                sha256: String(repeating: "f", count: 64)
            ),
            index: replacement
        )

        await store.refreshIfNeeded()

        #expect(store.index?.books.first?.id == 1)
        #expect(store.manifest?.index == "index.json.zlib")
        #expect(store.lastRefreshError != nil)

        let reloaded = GutenbergIndexStore(
            baseURL: baseURL,
            session: session(),
            storageDirectory: directory
        )
        await reloaded.load()
        #expect(reloaded.index?.books.first?.id == 1)
    }

    @Test func discoverPreparesTheMirrorBeforeUsingTheLegacyFallback() throws {
        let text = try source("Voxglass/Features/Discover/DiscoverView.swift")
        let prepare = try #require(text.range(of: "await gutenbergIndex.prepareForSearch()"))
        let fallback = try #require(text.range(of: "GutenbergCatalogClient().search"))
        #expect(prepare.lowerBound < fallback.lowerBound)
        #expect(text.contains("await indexStore.refreshIfNeeded()"))
    }

    private func source(_ relativePath: String) throws -> String {
        var url = URL(fileURLWithPath: #filePath)
        while !FileManager.default.fileExists(atPath: url.appendingPathComponent("Package.swift").path) {
            url.deleteLastPathComponent()
        }
        return try String(contentsOf: url.appendingPathComponent(relativePath), encoding: .utf8)
    }
}
