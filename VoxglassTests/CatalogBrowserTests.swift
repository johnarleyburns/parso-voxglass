import Foundation
import Testing
@testable import VoxglassCore

@Suite struct CatalogBrowserTests {
    private func wolne(_ title: String, _ author: String) -> MergedSearchCandidate {
        .wolneLektury(WolneLekturyBook(
            slug: title, title: title, author: author,
            detailsURL: URL(string: "https://wolnelektury.pl/katalog/lektura/x/")!
        ))
    }

    @Test func listsByAuthorSurnameThenTitle() {
        let ordered = CatalogBrowser.ordered(
            [
                wolne("Lalka", "Bolesław Prus"),
                wolne("Pan Tadeusz", "Adam Mickiewicz"),
                wolne("Dziady", "Adam Mickiewicz"),
                wolne("Lalka", "Bolesław Prus"),
                wolne("Quo vadis", "Henryk Sienkiewicz")
            ],
            preferredLanguages: []
        )
        #expect(ordered.map(\.title) == ["Dziady", "Pan Tadeusz", "Lalka", "Quo vadis"])
    }

    @Test func surnamesKeepTheirParticles() {
        #expect(CatalogBrowser.surnameFirst("Augusto De Angelis") == "De Angelis Augusto")
        #expect(CatalogBrowser.surnameFirst("Alfred de Musset") == "Musset Alfred de")
        #expect(CatalogBrowser.surnameFirst("Alexandre Dumas fils") == "Dumas Alexandre")
        #expect(CatalogBrowser.surnameFirst("Ahikar") == "Ahikar")
    }

    @Test func liberLiberUsesTheLetterTheSiteFilesAnAuthorUnder() {
        func key(_ author: String, _ path: String) -> String {
            CatalogBrowser.authorKey(.liberLiber(LiberLiberBook(
                id: path, title: "x", author: author,
                url: URL(string: "https://liberliber.it/autori/\(path)/x/")!, hasAudio: true
            )))
        }
        #expect(key("Arthur Conan Doyle", "autori-d/arthur-conan-doyle") == "Doyle Arthur Conan")
        #expect(key("Alexandre Dumas Pere", "autori-d/alexandre-dumas-pere") == "Dumas Pere Alexandre")
        #expect(key("Dante Alighieri", "autori-a/dante-alighieri") == "Alighieri Dante")
    }

    @Test func wholePerseusCatalogIsListedInTheChosenLanguage() throws {
        let works = try #require(PerseusClient.loadIndex()).works
        let all = CatalogBrowser.ordered(works.map { .perseus($0) }, preferredLanguages: [])
        #expect(all.count == Set(works.map(\.id)).count)
        let latin = CatalogBrowser.ordered(works.map { .perseus($0) }, preferredLanguages: ["lat"])
        #expect(!latin.isEmpty && latin.count < all.count)
        #expect(latin.allSatisfy { $0.languages.contains("lat") || $0.languages.contains("la") })
        let rows = CatalogBrowser.rows(all.prefix(CatalogBrowser.pageSize))
        #expect(rows.count == 50 && rows.allSatisfy(\.alternates.isEmpty))
    }

    @Test func liberLiberTitleIndexKeepsTextsInSiteOrder() {
        let html = """
        <li><em><a href="https://liberliber.it/autori/autori-b/giovanni-bertacchi/a-fior-di-silenzio/">A fior di silenzio</a></em>, di <a href="https://liberliber.it/autori/autori-b/giovanni-bertacchi/">Giovanni Bertacchi</a></li>
        <li><em><a href="https://liberliber.it/autori/autori-a/diego-angeli/a-parigi/">A Parigi</a></em>, di <a href="https://liberliber.it/autori/autori-a/diego-angeli/">Diego Angeli</a></li>
        <li><a href="https://liberliber.it/autori/autori-a/diego-angeli/a-parigi-audiolibro/">A Parigi [audiolibro]</a></li>
        <a href="https://liberliber.it/autori/autori-a/">A</a>
        """
        let books = LiberLiberClient.parseTitleIndexHTML(html)
        #expect(books.map(\.title) == ["A fior di silenzio", "A Parigi"])
        #expect(books.map(\.author) == ["Giovanni Bertacchi", "Diego Angeli"])
        #expect(books.allSatisfy { !$0.hasAudio })
    }

    @Test func liberLiberIndexWalksPagesThenLetters() {
        let first = LiberLiberBrowsePage.first
        #expect(first.path == "opere/libri/opere-a")
        #expect(first.nextInLetter.path == "opere/libri/opere-a/page/2")
        var page: LiberLiberBrowsePage? = first
        var letters = 0
        while let current = page { letters += 1; page = current.nextLetter }
        #expect(letters == 27)
        #expect(first.nextInLetter.nextLetter?.path == "opere/libri/opere-b")
    }

    @Test func gutenbergBrowseFiltersLanguageAndPutsUnknownAuthorsLast() {
        func book(_ id: Int, _ title: String, _ authors: [String], _ language: String = "en") -> GutenbergCatalogIndexBook {
            GutenbergCatalogIndexBook(
                id: id, title: title, authors: authors, languages: [language], subjects: [],
                bookshelves: [], issued: "", epub: "\(id).epub", cover: "\(id).jpg"
            )
        }
        let index = GutenbergCatalogIndex(schema: 1, generatedAt: "", books: [
            book(1, "Beowulf", []),
            book(2, "Emma", ["Austen, Jane, 1775-1817"]),
            book(3, "Faust", ["Goethe, Johann Wolfgang von"], "de"),
            book(4, "Persuasion", ["Austen, Jane, 1775-1817"]),
            book(5, "Little Women", ["Alcott, Louisa May"])
        ]).preparedForSearch()
        #expect(index.browse(preferredLanguages: ["eng"]).map(\.id) == [5, 2, 4, 1])
        #expect(index.browse(preferredLanguages: []).count == 5)
    }
}
