import Foundation
import Testing
@testable import VoxglassCore

@Suite struct WolneLekturyTests {
    private func book(
        title: String = "Antymonachomachia",
        author: String = "Ignacy Krasicki",
        hasAudio: Bool = false
    ) -> WolneLekturyBook {
        WolneLekturyBook(
            slug: "antymonachomachia",
            title: title,
            author: author,
            genre: "poemat",
            epoch: "Oświecenie",
            kind: "Liryka",
            hasAudio: hasAudio,
            coverURL: URL(string: "https://wolnelektury.pl/media/book/cover/antymonachomachia.jpg"),
            detailsURL: URL(string: "https://wolnelektury.pl/katalog/lektura/antymonachomachia/")!
        )
    }

    @Test func sourceIsOnlyEnabledForPolishOrAllLanguages() {
        #expect(WolneLekturySource.isEnabled(for: ["pol"]))
        #expect(WolneLekturySource.isEnabled(for: []))
        #expect(!WolneLekturySource.isEnabled(for: ["eng"]))
        #expect(!WolneLekturySource.isEnabled(for: ["deu", "fre"]))
    }

    @Test func catalogueBookCarriesPolishMetadata() {
        let value = book()
        #expect(value.id == "wolne:antymonachomachia")
        #expect(ContentKey.book(forSourceURL: value.detailsURL, kind: .wolneLektury) == "wolne:antymonachomachia")
        #expect(value.languages == ["pl"])
        #expect(value.authorLine == "Ignacy Krasicki")
        #expect(value.mediaLabel == "Text")
    }

    @Test func detailDecodesNativeAudioChaptersAndEPUB() throws {
        let json = """
        {
          "title": "Antymonachomachia",
          "authors": [{"name": "Ignacy Krasicki"}],
          "media": [
            {"url": "https://example.test/01.mp3", "type": "mp3", "name": "01. Ignacy Krasicki, Antymonachomachia, Pieśń I", "artist": "Jan Kowalski"},
            {"url": "https://example.test/book.epub", "type": "audio.epub", "name": "Audio EPUB"}
          ],
          "epub": "https://example.test/text.epub",
          "simple_cover": "https://example.test/cover.jpg"
        }
        """
        let detail = try JSONDecoder().decode(WolneLekturyDetail.self, from: Data(json.utf8))
        #expect(detail.audioFiles.count == 1)
        #expect(detail.audioFiles[0].artist == "Jan Kowalski")
        #expect(detail.epubURL?.absoluteString == "https://example.test/text.epub")
        #expect(detail.coverURL?.absoluteString == "https://example.test/cover.jpg")
    }

    @Test func rankerKeepsWolneTextAsAnAlternateOfAHumanRecording() {
        let librivox = InternetArchiveSearchResult(
            identifier: "antymonachomachia_pn_librivox",
            title: "Antymonachomachia",
            creators: ["Ignacy Krasicki"],
            description: nil,
            collections: ["librivoxaudio"],
            downloads: 100,
            date: nil,
            languages: ["Polish"],
            subjects: []
        )
        let results = MergedSearchRanker().rank(
            query: "Antymonachomachia",
            libriVox: [librivox],
            gutenberg: [],
            wolneLektury: [book()],
            preferredLanguages: ["pol"]
        )
        #expect(results.count == 1)
        #expect(results[0].primary.isWolneLektury == false)
        #expect(results[0].alternates.contains { $0.isWolneLektury })

        let promoted = MergedSearchRanker.promotingWolne(in: results)
        #expect(promoted.count == 1)
        #expect(promoted[0].primary.isWolneLektury)
        #expect(promoted[0].alternates.contains { !$0.isWolneLektury })
    }

    @Test func rankerReturnsWolneWhenItIsTheOnlyMatch() {
        let results = MergedSearchRanker().rank(
            query: "Antymonachomachia",
            libriVox: [],
            gutenberg: [],
            wolneLektury: [book()],
            preferredLanguages: ["pol"]
        )
        #expect(results.count == 1)
        #expect(results[0].primary.isWolneLektury)
    }

    @Test func lalkaIsFoundAndPromotedAcrossIndependentSources() {
        let lalka = WolneLekturyBook(
            slug: "lalka",
            title: "Lalka",
            author: "Bolesław Prus",
            hasAudio: true,
            detailsURL: URL(string: "https://wolnelektury.pl/katalog/lektura/lalka/")!
        )
        let librivox = InternetArchiveSearchResult(
            identifier: "lalka_tom1_librivox",
            title: "Lalka (tom 1)",
            creators: ["Bolesław Prus"],
            description: nil,
            collections: ["librivoxaudio"],
            downloads: 100,
            date: nil,
            languages: ["Polish"],
            subjects: []
        )
        let results = MergedSearchRanker().rank(
            query: "Lalka",
            libriVox: [librivox],
            gutenberg: [],
            wolneLektury: [lalka],
            preferredLanguages: ["pol"]
        )
        #expect(results.count == 1)
        #expect(results[0].alternates.contains { $0.isWolneLektury })
        #expect(MergedSearchRanker.promotingWolne(in: results).first?.primary.isWolneLektury == true)
    }

    @Test func wolneCatalogURLsAreAbsoluteAndUnambiguous() throws {
        let base = URL(string: "https://wolnelektury.pl/api/")!
        #expect(
            try WolneLekturyClient.endpointURL(path: "audiobooks/", baseURL: base).absoluteString
                == "https://wolnelektury.pl/api/audiobooks/?format=json"
        )
        #expect(
            try WolneLekturyClient.endpointURL(path: "books/lalka/", baseURL: base).absoluteString
                == "https://wolnelektury.pl/api/books/lalka/?format=json"
        )
    }

    @Test func wolneOnlyAudioAndTextDoNotNeedAnotherCatalogue() {
        // Real catalogue examples: this recording is not a LibriVox Polish
        // title, and this text is not a Gutenberg or LibriVox title either.
        let audio = WolneLekturyBook(
            slug: "lalbergo-delle-tre-rose-audiolibro",
            title: "L'albergo delle tre rose",
            author: "Augusto De Angelis",
            hasAudio: true,
            detailsURL: URL(string: "https://wolnelektury.pl/katalog/lektura/lalbergo-delle-tre-rose-audiolibro/")!
        )
        let text = WolneLekturyBook(
            slug: "obrachunki-fredrowskie",
            title: "Obrachunki fredrowskie",
            author: "Bolesław Prus",
            hasAudio: false,
            detailsURL: URL(string: "https://wolnelektury.pl/katalog/lektura/obrachunki-fredrowskie/")!
        )

        #expect(WolneLekturySearch.rank("albergo", in: [audio]).first?.hasAudio == true)
        #expect(WolneLekturySearch.rank("Obrachunki", in: [text]).first?.hasAudio == false)

        let audioResults = MergedSearchRanker().rank(
            query: "L'albergo delle tre rose",
            libriVox: [],
            gutenberg: [],
            wolneLektury: [audio],
            preferredLanguages: ["pol"]
        )
        #expect(audioResults.first?.primary.isWolneLektury == true)

        let textResults = MergedSearchRanker().rank(
            query: "Obrachunki fredrowskie",
            libriVox: [],
            gutenberg: [],
            wolneLektury: [text],
            preferredLanguages: ["pol"]
        )
        #expect(textResults.first?.primary.isWolneLektury == true)
    }

    @Test func localSearchMatchesPolishDiacriticsAndAuthors() {
        let lalka = WolneLekturyBook(
            slug: "lalka",
            title: "Lalka",
            author: "Bolesław Prus",
            hasAudio: true,
            detailsURL: URL(string: "https://wolnelektury.pl/katalog/lektura/lalka/")!
        )
        let books = [book(), lalka]
        #expect(WolneLekturySearch.rank("antymonachomachia", in: books).first?.slug == "antymonachomachia")
        #expect(WolneLekturySearch.rank("Boleslaw", in: books).first?.slug == "lalka")
        #expect(WolneLekturySearch.rank("   ", in: books).isEmpty)
    }
}

private let wolneBooksJSON = """
[{"slug":"lalka","title":"Lalka","author":"Bolesław Prus","genre":"powieść","epoch":"Pozytywizm","kind":"Epika","has_audio":true,"simple_thumb":"https://wolnelektury.pl/media/book/cover/lalka.jpg","url":"https://wolnelektury.pl/katalog/lektura/lalka/"}]
"""
private let wolneAudiobooksJSON = """
[{"slug":"lalka","title":"Lalka","author":"Bolesław Prus","genre":"powieść","epoch":"Pozytywizm","kind":"Epika","has_audio":true,"simple_thumb":"https://wolnelektury.pl/media/book/cover/lalka.jpg","url":"https://wolnelektury.pl/katalog/lektura/lalka/"}]
"""

@Suite(.serialized) @MainActor
struct WolneLekturyStreamTests {

    private func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [WolneURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private func store() -> WolneLekturyStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("wolne-tests-\(UUID().uuidString)", isDirectory: true)
        return WolneLekturyStore(
            client: WolneLekturyClient(
                session: session(),
                baseURL: URL(string: "https://wolne.test/api/")!
            ),
            storageDirectory: directory
        )
    }

    @Test func audiobookSearchIsIndependentOfTheBooksEndpoint() async {
        WolneURLProtocol.state.set { request in
            let path = request.url?.path ?? ""
            if path.contains("audiobooks") {
                return .success((200, Data(wolneAudiobooksJSON.utf8)))
            }
            return .success((500, Data()))
        }
        let store = store()
        await store.loadAudiobooksIfNeeded()
        #expect(store.audiobooks.map(\.slug) == ["lalka"])
        #expect(store.searchAudiobooks("Lalka").map(\.slug) == ["lalka"])
        #expect(store.audiobooksError == nil)
    }

    @Test func bookSearchIsIndependentOfTheAudiobooksEndpoint() async {
        WolneURLProtocol.state.set { request in
            let path = request.url?.path ?? ""
            if path.contains("books") && !path.contains("audiobooks") {
                return .success((200, Data(wolneBooksJSON.utf8)))
            }
            return .success((500, Data()))
        }
        let store = store()
        await store.loadBooksIfNeeded()
        #expect(store.books.map(\.slug) == ["lalka"])
        #expect(store.searchBooks("Lalka").map(\.slug) == ["lalka"])
        #expect(store.booksError == nil)
    }

    @Test func allSourceCombinesTheTwoIndependentStreams() async {
        WolneURLProtocol.state.set { request in
            let path = request.url?.path ?? ""
            let body = path.contains("audiobooks") ? wolneAudiobooksJSON : wolneBooksJSON
            return .success((200, Data(body.utf8)))
        }
        let store = store()
        await store.loadIfNeeded()
        #expect(store.books.count == 1)
        #expect(store.audiobooks.count == 1)
        #expect(store.search("Lalka").first?.hasAudio == true)
    }

    @Test func playerPageDurationsAreParsedForEachTrack() {
        let html = """
        <ul class="jp-playlist">
          <li data-mp3='https://example.test/001.mp3' data-ogg='https://example.test/001.ogg' data-duration="455.0">
            <span class="title">Pieśń pierwsza</span>
          </li>
          <li data-mp3='https://example.test/002.mp3' data-duration="444.5"></li>
        </ul>
        """
        let durations = WolneLekturyClient.parseChapterDurationsHTML(html)
        #expect(durations["https://example.test/001.mp3"] == 455.0)
        #expect(durations["https://example.test/002.mp3"] == 444.5)
    }

    @Test func sourceDestinationsKeepAudiobooksAndBooksSeparate() {
        #expect(FindSourceFilter.wolneAudiobooks.searchDestination(hasSelectedCollection: false) == .wolneAudiobooks)
        #expect(FindSourceFilter.wolneText.searchDestination(hasSelectedCollection: false) == .wolneText)
    }
}

final class WolneURLProtocolState: @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) -> Result<(Int, Data), Error>

    private let lock = NSLock()
    private var value: Handler?

    func set(_ handler: @escaping Handler) {
        lock.lock()
        value = handler
        lock.unlock()
    }

    func handler() -> Handler? {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

final class WolneURLProtocol: URLProtocol, @unchecked Sendable {
    static let state = WolneURLProtocolState()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.state.handler() else {
            client?.urlProtocol(self, didFailWithError: WolneLekturyError.invalidResponse)
            return
        }
        switch handler(request) {
        case .success(let (status, data)):
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        case .failure(let error):
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
