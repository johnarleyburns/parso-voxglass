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
