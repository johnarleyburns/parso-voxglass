import Foundation
import Testing

/// Field-test round 3: the tonearm-style Continue Listening card, the four-line
/// reading blurb, mini-player suppression, phone shelf author space, and the
/// My Books toolbar/watch picker cleanup.
@Suite struct FieldTestRound3UIContractTests {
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

    @Test func continueListeningUsesTheTonearmResumePattern() throws {
        let listen = try source("Voxglass/Features/Listen/ListenView.swift")
        let card = try block(
            in: listen,
            from: "private func continueCard(",
            to: "private func continueProgress("
        )

        #expect(card.contains("Image(systemName: \"play.fill\")"))
        #expect(card.contains(".background(Palette.brass, in: Circle())"))
        #expect(card.contains("ProgressView(value: progress.fraction)"))
        #expect(card.contains("\\(progress.percent)% listened"))
        #expect(card.contains(".frame(maxWidth: .infinity, alignment: .leading)"))
        #expect(card.contains(".padding(.trailing, 14)"))
        #expect(!card.contains("chevron.right"))
        #expect(card.contains(".lineLimit(4)"))
    }

    @Test func yourReadingIsFourLinesAndOpensTheFullText() throws {
        let listen = try source("Voxglass/Features/Listen/ListenView.swift")
        let composer = try source("Voxglass/Core/Reading/YourReadingSummary.swift")

        #expect(listen.contains("showingYourReading = true"))
        #expect(listen.contains("TypewriterText(text: yourReadingText)"))
        #expect(listen.contains(".lineLimit(4)"))
        #expect(listen.contains("Shows the full reading summary"))
        #expect(listen.contains(".navigationTitle(\"Your reading\")"))
        #expect(composer.contains("maximumLength = 320"))
        #expect(composer.contains("four short sentences"))
    }

    @Test func miniPlayerIsSuppressedOnTheListenTab() throws {
        let root = try source("Voxglass/App/RootView.swift")
        let mini = try source("Voxglass/Features/Chrome/MiniPlayerAccessory.swift")

        #expect(root.contains("MiniPlayerBottomAccessory(isSuppressed: selectedTab == .listen)"))
        #expect(root.contains("MiniPlayerAccessory(isSuppressed: isSuppressed)"))
        #expect(mini.contains("var isSuppressed = false"))
        #expect(mini.contains("if !isSuppressed,"))
    }

    @Test func phoneShelfCardsReserveTwoAuthorRows() throws {
        let artwork = try source("Voxglass/DesignSystem/BookArtworkView.swift")

        #expect(artwork.contains("private var authorHeight: CGFloat = 48"))
        #expect(artwork.contains(".lineLimit(2)"))
        #expect(artwork.contains("cardWidth + 10 + resolvedTitleHeight + authorHeight"))
    }

    @Test func myBooksMovesAddToLeadingAndRemovesTheOverflowMenu() throws {
        let library = try source("Voxglass/Features/Library/LibraryView.swift")

        #expect(library.contains("headerLeadingContent: AnyView(libraryAddButton)"))
        #expect(library.contains("headerTrailingContent: onMyWatchOnly ? nil : AnyView(librarySearchButton)"))
        #expect(!library.contains("library.moreMenu"))
        #expect(!library.contains("Toggle(\"Favorites\""))
        #expect(!library.contains("Toggle(\"Downloaded\""))
        #expect(!library.contains("Toggle(\"Single narrator\""))
        #expect(!library.contains("Edit books"))
        #expect(!library.contains(".environment(\\.editMode"))
    }

    @Test func onMyWatchAddOffersAnEligibleBookPicker() throws {
        let library = try source("Voxglass/Features/Library/LibraryView.swift")

        #expect(library.contains("showingWatchBookPicker = true"))
        #expect(library.contains("WatchBookPickerSheet()"))
        #expect(library.contains("private struct WatchBookPickerSheet: View"))
        #expect(library.contains("transferBookToWatch(book, allowCellularOverride: false)"))
        #expect(library.contains("WatchDownloadEligibility.allowsTransfer("))
        #expect(library.contains("Download to Apple Watch on cellular data?"))
    }

    @Test func screenshotsDefaultToTheSiblingVoxglassFolder() throws {
        let script = try source("scripts/generate-app-store-screenshots.sh")
        let workflow = try source(".github/workflows/app-store-screenshots.yml")

        #expect(script.contains("$(cd \"$ROOT/..\" && pwd)/voxglass-screenshots"))
        #expect(script.contains("-name \"$prefix-*.png\""))
        #expect(workflow.contains("voxglass-screenshots"))
    }
}
