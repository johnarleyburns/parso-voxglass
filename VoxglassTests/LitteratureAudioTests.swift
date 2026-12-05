import Foundation
import Testing
@testable import VoxglassCore

@Suite struct LitteratureAudioTests {
    private func book(
        postID: Int = 1,
        title: String = "Les Misérables",
        authors: [String] = ["Victor Hugo"],
        narrators: [String] = ["Alice"],
        licence: LitteratureAudioLicence = .by
    ) -> LitteratureAudioBook {
        LitteratureAudioBook(
            postID: postID,
            slug: "les-miserables",
            title: title,
            authors: authors,
            narrators: narrators,
            detailsURL: URL(string: "https://www.litteratureaudio.com/livre-audio-gratuit-mp3/les-miserables.html")!,
            durationSeconds: 7_200,
            trackCount: 2,
            licence: licence
        )
    }

    @Test func sourceOnlyEnablesForFrenchOrAllLanguages() {
        #expect(LitteratureAudioSource.isEnabled(for: ["fre"]))
        #expect(LitteratureAudioSource.isEnabled(for: []))
        #expect(!LitteratureAudioSource.isEnabled(for: ["eng"]))
        #expect(!LitteratureAudioSource.isEnabled(for: ["pol", "ita"]))
    }

    @Test func bundledIndexContainsOnlyLicensedFrenchWorks() throws {
        let index = try #require(LitteratureAudioClient.loadIndex())
        #expect(index.count == 740)
        #expect(index.books.count == 740)
        #expect(index.licencePolicy == "explicit-cc-or-public-domain-only")
        #expect(index.books.allSatisfy { $0.languages == ["fre"] })
        #expect(index.books.allSatisfy { $0.hasAudio })
        #expect(index.books.allSatisfy { $0.trackCount > 0 })
        #expect(index.books.allSatisfy { $0.licence.deedURL != nil })
        #expect(Set(index.books.map(\.licence)) == Set(LitteratureAudioLicence.allCases))
        #expect(index.books.allSatisfy { book in
            book.detailsURL.host?.hasSuffix("litteratureaudio.com") == true
        })
    }

    @Test func searchFoldsFrenchAccentsAndLigatures() {
        let works = [
            book(postID: 1, title: "Les Misérables", authors: ["Victor Hugo"], narrators: ["Alice"]),
            book(postID: 2, title: "Cœur de lion", authors: ["Anonyme"], narrators: ["Bob"]),
            book(postID: 3, title: "François le Champi", authors: ["George Sand"], narrators: ["Carol"])
        ]
        #expect(LitteratureAudioSearch.rank("miserables", in: works).first?.postID == 1)
        #expect(LitteratureAudioSearch.rank("coeur", in: works).first?.postID == 2)
        #expect(LitteratureAudioSearch.rank("francois", in: works).first?.postID == 3)
        #expect(LitteratureAudioSearch.rank("Victor Hugo", in: works).first?.postID == 1)
        #expect(LitteratureAudioSearch.rank("Alice", in: works).first?.postID == 1)
        #expect(LitteratureAudioSearch.rank("zzzz", in: works).isEmpty)
    }

    @Test func detailNormalizesPlaylistArraysAndSingleObjects() throws {
        let playlist = """
        [
          {"id":"10","title":"Chap 01","stream_url":"https://www.litteratureaudio.com/mp3/01.mp3","duration":"","user":"<span class=\\"voix\\">Alice</span>"},
          {"id":"11","title":"Chap 02","stream_url":"https://www.litteratureaudio.com/mp3/02.mp3","duration":"180000","user":"<span class=\\"voix\\">Bob</span>"}
        ]
        """
        let parsed = try LitteratureAudioClient.parseDetail(
            Data(playlist.utf8),
            totalDuration: 7_200
        )
        #expect(parsed.tracks.count == 2)
        #expect(parsed.tracks[0].title == "Chap 01")
        #expect(parsed.tracks[0].narrator == "Alice")
        #expect(parsed.tracks[0].duration == nil)
        #expect(parsed.tracks[1].duration == 180)
        #expect(parsed.totalDuration == 7_200)

        let single = """
        {"id":12,"title":"Le Joujou du pauvre","stream_url":"https://www.litteratureaudio.com/mp3/joujou.mp3","duration":"180000","user":"<span class=\\"voix\\">Harpo</span>"}
        """
        let singleDetail = try LitteratureAudioClient.parseDetail(Data(single.utf8))
        #expect(singleDetail.tracks.count == 1)
        #expect(singleDetail.tracks[0].duration == 180)
        #expect(singleDetail.tracks[0].narrator == "Harpo")
    }

    @Test func detailRejectsEmptyOrUntrustedStreams() {
        #expect(throws: LitteratureAudioError.self) {
            try LitteratureAudioClient.parseDetail(Data("[]".utf8))
        }
        let untrusted = """
        [{"id":"1","title":"Bad","stream_url":"https://example.com/track.mp3","duration":"1000"}]
        """
        #expect(throws: LitteratureAudioError.self) {
            try LitteratureAudioClient.parseDetail(Data(untrusted.utf8))
        }
    }

    @Test func rankerIncludesLitteratureAudioAndFiltersByLanguage() {
        let results = MergedSearchRanker().rank(
            query: "miserables",
            libriVox: [],
            gutenberg: [],
            litteratureAudio: [book()],
            preferredLanguages: ["fre"]
        )
        #expect(results.count == 1)
        #expect(results[0].primary.isLitteratureAudio)
        #expect(results[0].primary.languages == ["fre"])

        let excluded = MergedSearchRanker().rank(
            query: "miserables",
            libriVox: [],
            gutenberg: [],
            litteratureAudio: [book()],
            preferredLanguages: ["eng"]
        )
        #expect(excluded.isEmpty)
    }

    @Test func importCreatesOrdinaryChaptersWithLicenceAttribution() async throws {
        let database = AppDatabase.makeTemporaryDatabase(named: "litteratureaudio-\(UUID())")
        try await database.prepare()
        let repository = LibraryRepository(database: database)
        let catalogBook = book()
        let detail = LitteratureAudioDetail(
            tracks: [
                .init(
                    id: "10",
                    title: "Chap 01",
                    streamURL: URL(string: "https://www.litteratureaudio.com/mp3/01.mp3")!,
                    narrator: "Alice",
                    duration: 120
                ),
                .init(
                    id: "11",
                    title: "Chap 02",
                    streamURL: URL(string: "https://www.litteratureaudio.com/mp3/02.mp3")!,
                    narrator: "Bob",
                    duration: 180
                )
            ],
            totalDuration: 300
        )

        let imported = try await repository.importLitteratureAudio(catalogBook, detail: detail)
        #expect(imported.book.title == "Les Misérables")
        #expect(imported.chapters.count == 2)
        #expect(imported.chapters[0].remoteURL?.absoluteString.hasSuffix("/01.mp3") == true)
        #expect(imported.chapters[0].narrators == ["Alice"])
        #expect(imported.chapters[1].duration == 180)
        #expect(imported.book.narrators == ["Alice", "Bob"])
        #expect(imported.book.summary?.contains("Litteratureaudio.com") == true)
        #expect(imported.book.summary?.contains("CC BY 4.0") == true)

        let source = try #require(await repository.fetchSources().first)
        #expect(source.kind == .litteratureAudio)
        #expect(source.title == "Litteratureaudio")
    }
}
