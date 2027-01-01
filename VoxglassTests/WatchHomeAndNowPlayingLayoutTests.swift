import Foundation
import Testing

@Suite struct WatchHomeAndNowPlayingLayoutTests {
    @Test func nowPlayingShowsTheChapterUnderOneCompactNarratorRow() throws {
        let page = try source("Voxglass/Features/Player/BookPageView.swift")
        let compact = try block(
            in: page,
            from: "private func nowPlayingNarratorLine(",
            to: "private func narratorsLink("
        )
        #expect(compact.contains(".lineLimit(1)"))
        #expect(compact.contains("nowPlayingNarratorText(resolved)"))
        #expect(page.contains("if presentationContext != .nowPlayingSheet {"))
        #expect(page.contains("nowPlayingNarratorLine(resolved)"))
        // Owner request: Now Playing names the chapter in every presentation.
        let metadata = try block(in: page, from: "private func metadataSection(", to: "private func authorLinks(")
        #expect(metadata.contains("                }\n            }\n            chapterLine(resolved)\n"))
    }

    @Test func nowPlayingCoverIsHeightCappedOnPhone() throws {
        let page = try source("Voxglass/Features/Player/BookPageView.swift")
        #expect(page.contains("availableHeight: viewport.size.height"))
        #expect(page.contains("availableHeight * 0.38"))
        #expect(page.contains("presentationContext == .nowPlayingSheet && availableWidth < 600"))
    }

    @Test func watchHomeHeroMatchesLibraryArtworkAndUsesSmallType() throws {
        let watch = try source("VoxglassWatch/WatchLibraryView.swift")
        let hero = try block(in: watch, from: "private func heroCard(", to: "// MARK: Empty (H3)")
        #expect(hero.contains("WatchCoverTile(artworkKey: book.artworkKey, width: 24)"))
        #expect(hero.contains(".font(.caption2.weight(.semibold))"))
        #expect(hero.contains(".lineLimit(2)"))
        #expect(hero.contains("frame(width: 28, height: 28)"))
        #expect(hero.contains(".frame(width: 44, height: 44)"))
        #expect(hero.contains(".frame(minHeight: 76, alignment: .leading)"))
        #expect(watch.contains("Text(book.title).font(.caption.weight(.medium)).lineLimit(2)"))
    }

    @Test func watchHomeNeverSaysSyncNeedsAttention() throws {
        let watch = try source("VoxglassWatch/WatchLibraryView.swift")
        let session = try source("VoxglassWatch/WatchSessionAdapter.swift")
        #expect(!watch.contains("Sync needs attention"))
        #expect(!session.contains("Sync needs attention"))
        #expect(watch.contains("String(localized: \"iPhone connected\")"))
        #expect(watch.contains("String(localized: \"iPhone not connected\")"))
        #expect(session.contains("Tap Sync to try again"))
    }

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    private func block(in text: String, from start: String, to end: String) throws -> String {
        let startRange = try #require(text.range(of: start))
        let endRange = try #require(text.range(of: end, range: startRange.upperBound..<text.endIndex))
        return String(text[startRange.lowerBound..<endRange.lowerBound])
    }
}
