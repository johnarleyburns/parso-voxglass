import Foundation
import Testing

/// Field-test round 2: unboxed Continue Listening, the generated "Your reading"
/// blurb, iPad reading cards, On My Watch row cleanup, and the chapter/action
/// terminology fixes.
@Suite struct FieldTestRound2UIContractTests {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    private func block(in text: String, from startMarker: String, to endMarker: String) throws -> Substring {
        let start = try #require(text.range(of: startMarker))
        let end = try #require(text.range(of: endMarker, range: start.upperBound..<text.endIndex))
        return text[start.lowerBound..<end.lowerBound]
    }

    @Test func continueListeningIsUnboxedAndUsesShelfArtwork() throws {
        let listen = try source("Voxglass/Features/Listen/ListenView.swift")
        let card = try block(
            in: listen,
            from: "private func continueCard(",
            to: "private func continueNarrator("
        )

        #expect(card.contains("LayoutMetrics.shelfCoverSize"))
        #expect(card.contains(".padding(.trailing, 14)"))
        #expect(!card.contains("raisedSurface"))
        #expect(!card.contains(".padding(14)"))
    }

    @Test func yourReadingSectionSitsAboveThisWeekAndCanBeHidden() throws {
        let listen = try source("Voxglass/Features/Listen/ListenView.swift")
        let preferences = try source("Voxglass/Core/AppPreferencesStore.swift")
        let settings = try source("Voxglass/Features/Settings/SettingsView.swift")

        #expect(preferences.contains("showYourReading"))
        #expect(listen.contains("@AppStorage(AppPreferencesStore.Keys.showYourReading)"))
        #expect(listen.contains("if #available(iOS 27.0, *), showYourReading"))
        #expect(listen.contains("SectionTitle(title: \"Your reading\""))
        #expect(listen.contains("TypewriterText(text: yourReadingText)"))
        #expect(listen.contains(".lineLimit(4)"))
        #expect(listen.contains("showingYourReading = true"))
        #expect(listen.contains("Shows the full reading summary"))
        #expect(listen.contains("YourReadingGenerator.summary(for: context, timeout:"))
        #expect(settings.contains("Show Your Reading"))
        #expect(settings.contains("settings.showYourReading"))

        let body = try block(in: listen, from: "continueListening\n                yourReading", to: "jumpBackIn")
        #expect(body.contains("weekStrip"))
        #expect(body.range(of: "yourReading")!.lowerBound < body.range(of: "weekStrip")!.lowerBound)
    }

    @Test func typewriterIsAGenericReusableModule() throws {
        let typewriter = try source("Voxglass/DesignSystem/TypewriterText.swift")

        #expect(typewriter.contains("struct TypewriterText: View"))
        #expect(typewriter.contains("characterDelay"))
        #expect(typewriter.contains("accessibilityReduceMotion"))
        #expect(typewriter.contains(".task(id: text)"))
        #expect(typewriter.contains("accessibilityLabel(text)"))
    }

    @Test func foundationModelGeneratorIsAvailabilityGated() throws {
        let generator = try source("Voxglass/Features/Listen/YourReadingGenerator.swift")
        let workflow = try source(".github/workflows/ios.yml")

        #expect(generator.contains("#if canImport(FoundationModels)"))
        #expect(generator.contains("import FoundationModels"))
        #expect(generator.contains("SystemLanguageModel.default.availability"))
        #expect(generator.contains("LanguageModelSession("))
        #expect(generator.contains("@available(iOS 27.0, *)"))
        #expect(workflow.contains("runs-on: xcode-27"))
        #expect(workflow.contains("Xcode_27"))
    }

    @Test func settingsSectionsCollapseByDefault() throws {
        let settings = try source("Voxglass/Features/Settings/SettingsView.swift")

        for (title, identifier) in [
            ("Apple Watch", "settings.watch"),
            ("Audio", "settings.audio"),
            ("Insights", "settings.insights"),
            ("Local Files", "settings.localFiles"),
            ("Library", "settings.library"),
            ("About", "settings.about"),
            ("Reading", "settings.reading")
        ] {
            #expect(
                settings.contains("CollapsibleSettingsSection(title: \"\(title)\"")
                    && settings.contains("identifier: \"\(identifier)\"")
                    && settings.contains("surfacesContent: true"),
                "\(title) should be a collapsed-by-default section"
            )
        }
        #expect(settings.contains("initiallyExpanded: Bool = false"))
    }

    @Test func inlineChaptersAreGoneButTheToolbarSheetRemains() throws {
        let page = try source("Voxglass/Features/Player/BookPageView.swift")

        #expect(!page.contains("chapterList(resolved)"))
        #expect(!page.contains("VoxglassGroupedSection(title: \"Chapters\")"))
        #expect(page.contains("Button { showingChapters = true }"))
        #expect(page.contains("ChaptersView(book: resolved, showingNowPlaying: $showingNowPlaying)"))
    }

    @Test func watchActionsUseDownloadTerminologyAndInstalledCopy() throws {
        let overflow = try source("Voxglass/Features/Player/BookPageOverflowSheet.swift")

        #expect(overflow.contains("title: \"Download to Apple Watch\""))
        #expect(overflow.contains("title: \"Book on Apple Watch\""))
        #expect(!overflow.contains("title: \"Send to Apple Watch\""))
        #expect(!overflow.contains("detail: phoneAudioRelay.watchBookStatus"))
        #expect(overflow.contains("Download to Apple Watch on cellular data?"))
        #expect(overflow.contains("Download now on cellular"))
        #expect(overflow.contains("Couldn't Download to Apple Watch"))
    }

    @Test func onMyWatchRowsOnlyShowNonInstalledStatuses() throws {
        let library = try source("Voxglass/Features/Library/LibraryView.swift")
        let row = try block(in: library, from: "private func watchRow(", to: "private func watchPlaceholderBook(")

        #expect(row.contains("metadata: watchStatusLine(state)"))
        #expect(!row.contains("String(localized: \"On My Watch\")"))
        #expect(!row.contains(".padding(14)"))
        #expect(!row.contains("raisedSurface()"))
        #expect(row.contains("case .available:"))
        #expect(row.contains("return nil"))
        #expect(row.contains("case .failed:"))
        #expect(row.contains("Download failed"))
        #expect(row.contains("Waiting to send to Apple Watch"))
        #expect(library.contains(".swipeActions(edge: .trailing"))
        #expect(library.contains("allowsFullSwipe: false"))
    }

    @Test func ipadUsesLargerCardsAndOneShelfRow() throws {
        let listen = try source("Voxglass/Features/Listen/ListenView.swift")
        let library = try source("Voxglass/Features/Library/LibraryView.swift")
        let discover = try source("Voxglass/Features/Discover/DiscoverView.swift")
        let metrics = try source("Voxglass/DesignSystem/LayoutMetrics.swift")
        let artwork = try source("Voxglass/DesignSystem/BookArtworkView.swift")

        #expect(metrics.contains("static var isPad"))
        #expect(metrics.contains("shelfCoverSize"))
        #expect(artwork.contains("struct LargeBookCard: View"))
        #expect(artwork.contains("description: String?"))

        #expect(listen.contains("LargeBookCard("))
        #expect(listen.contains("LazyHStack(alignment: .top, spacing: 16)"))
        #expect(!listen.contains("LazyHGrid(rows: largeShelfRows"))
        #expect(listen.contains("LayoutMetrics.isPad"))
        #expect(library.contains("LargeBookCard("))
        #expect(library.contains("LayoutMetrics.isPad"))
        #expect(discover.contains("LargeBookCard("))
        #expect(discover.contains("LayoutMetrics.isPad"))
    }
}
