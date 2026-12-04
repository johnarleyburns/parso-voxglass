import Foundation
import Testing
@testable import VoxglassCore

@Suite struct LiberLiberTests {
    private let searchHTML = """
    <article id="post-1">
      <h2 class="entry-title fusion-post-title"><a href="https://liberliber.it/autori/autori-m/alessandro-manzoni/i-promessi-sposi-audiolibro/">I promessi sposi [audiolibro]</a></h2>
    </article>
    <article id="post-2">
      <h2 class="entry-title fusion-post-title"><a href="https://liberliber.it/autori/autori-m/alessandro-manzoni/i-promessi-sposi/">I promessi sposi</a></h2>
    </article>
    """

    private let audioDetailHTML = """
    <html><head><title>I promessi sposi [audiolibro] – Liber Liber</title>
    <meta property="og:image" content="https://liberliber.it/cover.jpg"></head>
    <body>
    <a href="https://liberliber.eu/mediateca/audiolibri/m/manzoni/promessi/mp3/001.mp3">Capitolo I</a>
    <a href="https://liberliber.eu/mediateca/audiolibri/m/manzoni/promessi/mp3/002.mp3">Capitolo II</a>
    licenza: Creative Commons Attribuzione - Non commerciale - Condividi allo stesso modo 4.0 Internazionale
    data pubblicazione: 1 gennaio 2020
    </body></html>
    """

    private let textDetailHTML = """
    <html><head><title>I promessi sposi – Liber Liber</title></head>
    <body>
    <a href="https://liberliber.it/opere/download/?op=123&type=opera_url_epub">ePub</a>
    licenza: Pubblico dominio
    data pubblicazione: 1 gennaio 2020
    </body></html>
    """

    @Test func sourceOnlyEnablesForItalianOrAllLanguages() {
        #expect(LiberLiberSource.isEnabled(for: ["ita"]))
        #expect(LiberLiberSource.isEnabled(for: []))
        #expect(!LiberLiberSource.isEnabled(for: ["eng"]))
        #expect(!LiberLiberSource.isEnabled(for: ["pol", "deu"]))
    }

    @Test func searchParsesAudioAndTextAsSeparateStreams() {
        let results = LiberLiberClient.parseSearchHTML(searchHTML)
        #expect(results.count == 2)
        let audio = results.filter(\.hasAudio)
        let text = results.filter { !$0.hasAudio }
        #expect(audio.map(\.title) == ["I promessi sposi"])
        #expect(text.map(\.title) == ["I promessi sposi"])
        #expect(audio[0].authorLine == "Alessandro Manzoni")
        #expect(audio[0].url.absoluteString.hasSuffix("-audiolibro/") == true)
        #expect(text[0].url.absoluteString.hasSuffix("-audiolibro/") == false)
    }

    @Test func audioDetailExposesChaptersAndLicenceIndependentlyOfText() {
        let url = URL(string: "https://liberliber.it/autori/autori-m/alessandro-manzoni/i-promessi-sposi-audiolibro/")!
        let detail = LiberLiberClient.parseDetailHTML(audioDetailHTML, url: url)
        #expect(detail.audioFiles.count == 2)
        #expect(detail.audioFiles.first?.title == "Capitolo I")
        #expect(detail.epubURL == nil)
        #expect(detail.license?.contains("Non commerciale") == true)
        #expect(detail.coverURL?.absoluteString == "https://liberliber.it/cover.jpg")
    }

    @Test func textDetailExposesEPUBWithoutNeedingAudioIndex() {
        let url = URL(string: "https://liberliber.it/autori/autori-m/alessandro-manzoni/i-promessi-sposi/")!
        let detail = LiberLiberClient.parseDetailHTML(textDetailHTML, url: url)
        #expect(detail.audioFiles.isEmpty)
        #expect(detail.epubURL?.absoluteString.contains("opera_url_epub") == true)
        #expect(detail.license == "Pubblico dominio")
    }

    @Test func downloadWrapperResolvesToTheRealEPUBURL() {
        let html = #"<input type="hidden" value="https://www.liberliber.eu/mediateca/libri/m/manzoni/i_promessi_sposi/epub/manzoni_i_promessi_sposi.epub" />"#
        #expect(LiberLiberClient.parseEPUBDownloadHTML(html)?.absoluteString.hasSuffix(".epub") == true)
    }

    @Test func audioIndexDecodesAndSearchesLocally() throws {
        let json = """
        [{"id":"promessi-audiolibro","title":"I promessi sposi","author":"Alessandro Manzoni","url":"https://liberliber.it/autori/autori-m/alessandro-manzoni/i-promessi-sposi-audiolibro/","language":"it","hasAudio":true}]
        """
        let books = try #require(LiberLiberClient.decodeAudioIndex(Data(json.utf8)))
        #expect(books.count == 1)
        #expect(LiberLiberSearch.rank("Promessi", in: books).first?.title == "I promessi sposi")
        #expect(LiberLiberSearch.rank("Manzoni", in: books).first?.hasAudio == true)
    }

    @Test func rankerGroupsLiberLiberAudioWithLibriVoxRecording() {
        let liber = LiberLiberBook(
            id: "promessi-audiolibro",
            title: "I promessi sposi",
            author: "Alessandro Manzoni",
            url: URL(string: "https://liberliber.it/autori/autori-m/alessandro-manzoni/i-promessi-sposi-audiolibro/")!,
            hasAudio: true
        )
        let librivox = InternetArchiveSearchResult(
            identifier: "promessi_sposi_librivox",
            title: "I promessi sposi",
            creators: ["Alessandro Manzoni"],
            description: nil,
            collections: ["librivoxaudio"],
            downloads: 100,
            date: nil,
            languages: ["Italian"],
            subjects: []
        )
        let results = MergedSearchRanker().rank(
            query: "I promessi sposi",
            libriVox: [librivox],
            gutenberg: [],
            liberLiber: [liber],
            preferredLanguages: ["ita"]
        )
        #expect(results.count == 1)
        #expect(results[0].alternates.contains { $0.isLiberLiber })
    }

    @Test func sourceDestinationsKeepItalianStreamsSeparate() {
        #expect(FindSourceFilter.liberLiberAudiobooks.searchDestination(hasSelectedCollection: false) == .liberLiberAudiobooks)
        #expect(FindSourceFilter.liberLiberText.searchDestination(hasSelectedCollection: false) == .liberLiberText)
    }
}
