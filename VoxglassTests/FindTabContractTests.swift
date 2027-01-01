import Foundation
import Testing

@Suite struct FindTabContractTests {
    @Test func findIsTrailingTab() throws {
        let root = try source("Voxglass/App/RootView.swift")
        let shell = try #require(root.range(of: "private var tabShell"))
        let body = String(root[shell.lowerBound...])
        let order = ["\"Listen\"", "\"My Books\"", "\"Find\""].compactMap { body.range(of: "Tab(\($0)")?.lowerBound }
        #expect(order.count == 3)
        #expect(order == order.sorted())
        #expect(root.contains("[.listen, .library, .find]"))
    }

    /// Owner request: one search, in Find, that shows the reader's own books
    /// apart from the catalog. My Books carries no search of its own.
    @Test func searchLivesInFindWithMyBooksAboveTheCatalog() throws {
        let library = try source("Voxglass/Features/Library/LibraryView.swift")
        for gone in ["searchText", "showSearch", "magnifyingglass", "TextField(\"\"", "library.booksSearch"] {
            #expect(!library.contains(gone), "My Books must not carry \(gone)")
        }

        let find = try source("Voxglass/Features/Discover/DiscoverView.swift")
        let content = try #require(find.components(separatedBy: "private var discoverContent").last)
        let myBooks = try #require(content.range(of: "myBooksResults\n"))
        let catalog = try #require(content.range(of: "catalogResults\n"))
        #expect(myBooks.lowerBound < catalog.lowerBound)
        #expect(find.contains("LibraryVoiceSearch.books(matching: catalogStore.query, in: libraryStore.books)"))
        #expect(find.contains("discover.myBooks"))
    }

    /// Owner request: choosing one catalog, or searching it with nothing typed,
    /// lists its books.
    @Test func anEmptySearchBrowsesTheChosenCatalog() throws {
        let find = try source("Voxglass/Features/Discover/DiscoverView.swift")
        #expect(find.contains("if sourceFilter.listsBooksWithoutQuery { await browseCatalog() }"))
        #expect(find.contains("if hasQuery || browses { Task { await runSearch() } }"))
        #expect(find.contains("browseMoreRow(shown: combinedResults.count)"))
        #expect(find.contains("browseMoreRow(shown: gutenbergResults.count)"))
    }

    @Test func legacyAndCurrentAliasesResolveToFind() throws {
        let root = try source("Voxglass/App/RootView.swift")
        #expect(root.contains("case \"find\", \"search\", \"explore\", \"browse\", \"discover\": self = .find"))
    }

    @Test func resultDestinationIsRegisteredInsideScreenContent() throws {
        let text = try source("Voxglass/Features/Discover/DiscoverView.swift")
        let body = try #require(text.range(of: "private var discoverContent"))
        let rest = String(text[body.lowerBound...])
        #expect(rest.contains(".navigationDestination(item: $selectedCatalogResult)"))
        #expect(!text.contains("playback.selectAndPlay"))
        #expect(text.contains("title: \"Find\""))
        #expect(!text.contains("title: \"Discover\""))
    }

    @Test func sourcePickerIsALeadingCatalogMenuWithAllFirst() throws {
        let text = try source("Voxglass/Features/Discover/DiscoverView.swift")
        #expect(text.contains("sourceFilter: FindSourceFilter = {"))
        #expect(text.contains("return .all"))
        #expect(!text.contains("BookScopeBar("))
        #expect(text.contains("headerLeadingContent: AnyView(discoverCatalogMenu)"))
        #expect(text.contains("private var discoverCatalogMenu"))
        #expect(text.contains("discover.sourceMenu"))
        #expect(text.contains("Image(systemName: \"books.vertical\")"))
        #expect(text.contains("Text(\"All\").tag(FindSourceFilter.all)"))
        #expect(text.contains("Text(\"LibriVox Collections\").tag(FindSourceFilter.collections)"))
        #expect(text.contains("Text(\"Wolne Lektury Audiobooks\").tag(FindSourceFilter.wolneAudiobooks)"))
        #expect(text.contains("Text(\"Wolne Lektury Books\").tag(FindSourceFilter.wolneText)"))
        #expect(text.contains("Text(\"Liber Liber Audiobooks\").tag(FindSourceFilter.liberLiberAudiobooks)"))
        #expect(text.contains("Text(\"Liber Liber Books\").tag(FindSourceFilter.liberLiberText)"))
        #expect(text.contains("Text(\"Litteratureaudio Audiobooks\").tag(FindSourceFilter.litteratureAudioAudiobooks)"))
        #expect(text.contains("Text(\"Aozora Bunko Books\").tag(FindSourceFilter.aozoraBunkoBooks)"))
        #expect(text.contains("Text(\"Project Ben-Yehuda Books\").tag(FindSourceFilter.projectBenYehudaBooks)"))
        #expect(text.contains("KanripoCopy.text(\"Kanripo Books\")"))
        #expect(text.contains("Text(\"Ganjoor Audiobooks\").tag(FindSourceFilter.ganjoorAudiobooks)"))
        #expect(text.contains("Text(\"Perseus Books\").tag(FindSourceFilter.perseusBooks)"))
        #expect(!text.contains("Litteratureaudio Books"))
        #expect(!text.contains("Aozora Bunko Audiobooks"))
        #expect(!text.contains("Project Ben-Yehuda Audiobooks"))
        #expect(!text.contains("Kanripo Audiobooks"))
        #expect(!text.contains("Perseus Audiobooks"))
        #expect(!text.contains("sourcePill"))

        let catalogMenu = try #require(text.range(of: "private var discoverCatalogMenu"))
        let trailing = try #require(text.range(of: "private var discoverHeaderActions"))
        #expect(catalogMenu.lowerBound < trailing.lowerBound)
        let trailingBody = String(text[trailing.lowerBound...])
        #expect(!trailingBody.contains("discover.sourceMenu"))
    }

    @Test func gutenbergEpubDownloadUsesTheMirrorIdentityAndExplainsFailures() throws {
        let text = try source("Voxglass/Features/ReadWithAI/ReadWithAIImporter.swift")
        #expect(text.contains("Voxglass/1.1 (iOS; Read with AI)"))
        #expect(text.contains("case missingEpub"))
        #expect(text.contains("case downloadFailed"))
        #expect(text.contains("statusCode == 404"))
    }

    @Test func gutenbergCatalogFailureIsVisibleAndRetryable() throws {
        let text = try source("Voxglass/Features/Discover/DiscoverView.swift")
        #expect(text.contains("discover.gutenberg.unavailable"))
        #expect(text.contains("discover.gutenberg.retry"))
        #expect(text.contains("gutenbergIndex.lastRefreshError"))
        #expect(text.contains("refreshIfNeeded(force: true)"))
    }

    @Test func allSourceUsesTheMergedRanker() throws {
        let text = try source("Voxglass/Features/Discover/DiscoverView.swift")
        #expect(text.contains("case .combined:"))
        #expect(text.contains("MergedSearchRanker().rank("))
        #expect(text.contains("await store.searchLibriVox(term)"))
        #expect(text.contains("await searchGutenberg(term, searchID: searchID)"))
        #expect(text.contains("await searchLitteratureAudio(term, searchID: litteratureID)"))
        #expect(text.contains("await searchAozora(term, searchID: aozoraID)"))
        #expect(text.contains("await searchProjectBenYehuda(term, searchID: benYehudaID)"))
        #expect(text.contains("await searchKanripo(term, searchID: kanripoID)"))
        #expect(text.contains("await searchGanjoor(term, searchID: ganjoorID)"))
        #expect(text.contains("await searchPerseus(term, searchID: perseusID)"))
    }

    @Test func litteratureaudioIsDocumentedAndDisclosed() throws {
        let readme = try source("README.md")
        #expect(readme.contains("Litteratureaudio"))
        #expect(readme.contains("explicit CC/public-domain"))
        #expect(readme.contains("740"))
        #expect(readme.contains("Aozora Bunko"))
        #expect(readme.contains("17,345"))
        #expect(readme.contains("Project Ben-Yehuda"))
        #expect(readme.contains("22,993"))
        #expect(readme.contains("Kanripo"))
        #expect(readme.contains("Ganjoor"))
        #expect(readme.contains("Perseus"))
        let privacy = try source("docs/privacy.html")
        #expect(privacy.contains("Litteratureaudio"))
        #expect(privacy.contains("Aozora Bunko"))
        #expect(privacy.contains("Project Ben-Yehuda"))
        #expect(privacy.contains("Kanripo"))
        #expect(privacy.contains("Ganjoor"))
        #expect(privacy.contains("Perseus"))
        let settings = try source("Voxglass/Features/Settings/SettingsView.swift")
        #expect(settings.contains("Litteratureaudio"))
        #expect(settings.contains("Aozora Bunko"))
        #expect(settings.contains("Project Ben-Yehuda"))
        #expect(settings.contains("Kanripo"))
        #expect(settings.contains("Ganjoor"))
        #expect(settings.contains("Perseus"))
    }

    private func source(_ relativePath: String) throws -> String {
        var url = URL(fileURLWithPath: #filePath)
        while !FileManager.default.fileExists(atPath: url.appendingPathComponent("Package.swift").path) {
            url.deleteLastPathComponent()
        }
        return try String(contentsOf: url.appendingPathComponent(relativePath), encoding: .utf8)
    }
}
