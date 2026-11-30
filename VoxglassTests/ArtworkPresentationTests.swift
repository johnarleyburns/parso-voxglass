import Foundation
import Testing
@testable import VoxglassCore

@Suite struct ArtworkPresentationTests {
    @Test func exploreCollectionArtworkUsesCompactWideCards() throws {
        let discover = try source("Voxglass/Features/Discover/DiscoverView.swift")

        #expect(discover.contains("ExploreCollectionCard"))
        #expect(discover.contains(".frame(minHeight: 196)"))
        #expect(!discover.contains(".frame(height: 196)"), "Collection text must be allowed to grow with Dynamic Type")
        #expect(discover.contains("CollectionFan("))
        #expect(!(discover.contains(".frame(width: 190, height: 190)")))
    }

    @Test func bookCoverUsesSharedPostFrameClippingWrapper() throws {
        let artwork = try source("Voxglass/DesignSystem/BookArtworkView.swift")
        #expect(artwork.contains("CoverPlate("))

        let files = try swiftFiles(under: repoRoot.appendingPathComponent("Voxglass"))
        for file in files where relativePath(file) != "Voxglass/DesignSystem/BookArtworkView.swift" {
            let text = try String(contentsOf: file)
            #expect(!(text.contains("BookCoverView(")))  // \(relativePath(file)) should use BookArtworkView/SquareBookCoverView instead of framing BookCoverView directly
        }
    }

    @Test func sharedBookListRowArtworkFrameIsSquareAndStable() throws {
        let components = try source("Voxglass/DesignSystem/VoxglassComponents.swift")

        #expect(components.contains("CoverPlate(title: title, author: subtitle, coverURL: coverURL, size: 48"))
        #expect(components.contains("static let rowContentHeight: CGFloat = 72"))
    }

    @Test func sharedBookListRowHasBoundedContentAndLibraryReservesItsPopulatedHeight() throws {
        let components = try source("Voxglass/DesignSystem/VoxglassComponents.swift")

        // Keep a compact minimum while allowing populated narrator/watch
        // lines to grow; the list must reserve a matching scaled budget.
        #expect(components.contains("static let rowContentHeight: CGFloat = 72"))
        #expect(components.contains(".frame(minHeight: 72)"))

        // The library list reserves enough space for its populated multi-line
        // rows; the old fixed baseline was too short for narrator/status text.
        let library = try source("Voxglass/Features/Library/LibraryView.swift")
        #expect(library.contains("@ScaledMetric(relativeTo: .footnote) private var libraryRowMinimumHeight = BookListRow.libraryRowMinimumHeight"))
        #expect(library.contains("LayoutMetrics.isPad ? LayoutMetrics.largeListRowMinimumHeight : libraryRowMinimumHeight"))
        #expect(!library.contains(") * 104"))

    }

    @Test func artworkServiceKeepsLocalFileCoversOutOfTheEvictableBlobStore() throws {
        let service = try source("Voxglass/DesignSystem/ArtworkService.swift")

        // File URLs decode straight from disk into the memory cache only — no
        // blob-store write, no 14-day TTL, no IA placeholder heuristics.
        #expect(service.contains("if url.isFileURL"))
        #expect(service.contains("decodeFileImage(at: url)"))

        // Failures on local covers are never latched (they can succeed on a
        // later pass — container still settling, file being re-exported).
        let view = try source("Voxglass/DesignSystem/BookArtworkView.swift")
        #expect(view.contains("CoverPlate"))
    }

    @Test func verticalCatalogResultListsUseGroupedRows() throws {
        let discover = try source("Voxglass/Features/Discover/DiscoverView.swift")
        let search = try source("Voxglass/Features/Search/SearchView.swift")
        let discovery = try source("Voxglass/Features/Player/CatalogDiscoveryView.swift")

        for text in [discover, search, discovery] {
            #expect(text.contains("style: .grouped"))
            #expect(text.contains("VoxglassListDivider()"))
            #expect(text.contains(".raisedSurface()"))
            #expect(text.contains("Button {"))
            #expect(text.contains("Task { await presentResult(result) }"))
        }
    }

    @Test func remoteCatalogResultHandlersOpenPausedBookPreview() throws {
        let paths = [
            "Voxglass/Features/Discover/DiscoverView.swift",
            "Voxglass/Features/Search/SearchView.swift",
            "Voxglass/Features/Listen/ListenView.swift",
            "Voxglass/Features/Player/CatalogDiscoveryView.swift"
        ]

        for path in paths {
            let text = try source(path)
            if path == "Voxglass/Features/Discover/DiscoverView.swift" {
                #expect(text.contains("CatalogBookDestinationView"))
                #expect(text.contains("selectedCatalogResult = CatalogResultRoute(result: result)"))
                continue
            }
            #expect(text.contains("private func presentResult"))  // \(path)
            #expect(text.contains("resolveForNavigation(result, into: libraryStore)"))  // \(path)
            if path.hasSuffix("Listen/ListenView.swift") {
                // Listen's catalog shelf presents the pending preview as a
                // dismissable sheet instead of pushing a page with a back arrow.
                #expect(text.contains("previewBook = resolved"))  // \(path)
                #expect(text.contains(".sheet(item: $previewBook)"))  // \(path)
            } else {
                #expect(text.contains("selectedCatalogBookID = resolved.book.id"))  // \(path)
            }
            #expect(!(text.contains("await playback.present(imported)")))  // \(path)
            #expect(!text.contains("await playback.play(imported)"))  // \(path)
        }

        let settings = try source("Voxglass/Features/Settings/SettingsView.swift")
        #expect(settings.contains("await playback.present(imported)"))
        #expect(!(settings.contains("await playback.play(imported)")))
    }

    @Test func catalogResultRowsUseNavigationAccessoryWithCompactRecordingMetadata() throws {
        let search = try source("Voxglass/Features/Search/SearchView.swift")

        #expect(search.contains("accessory: isLoading ? .loading : .navigation"))
        #expect(search.contains("result.recordingDetailsLine"))
        #expect(search.contains("isInMyBooks ? \"\\(Self.ownedLabel) · \\(result.recordingDetailsLine)\""))
        let discover = try source("Voxglass/Features/Discover/DiscoverView.swift")
        #expect(discover.contains("InternetArchiveResultRow("))
        #expect(discover.contains("isInMyBooks: libraryStore.cachedOwnedBook(for: result) != nil"))
        #expect(search.contains("result.recordingDetailsLine"))
        #expect(!(search.contains("IADateFormatting.humanReadable(result.date)")))
        #expect(!(search.contains("Recorded \\(date)")))
        #expect(!(search.contains("isPlaying ? .loading : .play")))
    }

    @Test func localBookRowsDoNotShowLibraryMetadataDetailLine() throws {
        let components = try source("Voxglass/DesignSystem/VoxglassComponents.swift")

        #expect(components.contains("struct CompactBookRowView: View"))
        #expect(components.contains("metadata: metadata"))
        #expect(!(components.contains("metadata: book.libraryDetailLine")))
    }

    @Test func bookDetailHeaderShowsNarratorLineNearTop() throws {
        let detail = try source("Voxglass/Features/Player/BookPageView.swift")

        #expect(detail.contains("if let narratorLine = resolved.book.narratorLine"))
        #expect(detail.contains("narratorsLink(resolved, narratorLine: narratorLine)"))
        #expect(detail.contains("chapterLine(resolved)"))
        #expect((try #require(detail.range(of: "narratorsLink(resolved, narratorLine: narratorLine)")?.lowerBound)) < (try #require(detail.range(of: "chapterLine(resolved)")?.lowerBound)))
    }

    @Test func listeningStatsLockIsReservedInsideDisclosureRow() throws {
        let settings = try source("Voxglass/Features/Settings/SettingsView.swift")

        let statsRange = try #require(settings.range(of: "private struct ListeningStatsRow"))
        let nextRange = try #require(settings.range(of: "private struct FolderWatchRow"))
        let statsBlock = String(settings[statsRange.lowerBound..<nextRange.lowerBound])
        #expect(!(statsBlock.contains("ProLockBadge")))
        #expect(!(statsBlock.contains("ProFeature")))
        #expect(!(statsBlock.contains("showsLock")))
    }

    @Test func everyExploreCollectionHasBundledAsset() {
        let assetCatalog = repoRoot.appendingPathComponent("Voxglass/Resources/Assets.xcassets", isDirectory: true)
        // Per-language Great Books variants share the "collection-great-books" artwork.
        let shareGreatBooksArtwork: Set<String> = [
            "great-books-spa", "great-books-deu", "great-books-ita", "great-books-grc"
        ]

        for collection in IACollectionStore.collections(for: []) {
            if shareGreatBooksArtwork.contains(collection.id) {
                #expect(collection.assetName == "collection-great-books")
            } else {
                let expected = "collection-\(collection.id)"
                #expect(collection.assetName == expected)

                let imageset = assetCatalog.appendingPathComponent("\(expected).imageset", isDirectory: true)
                let contents = imageset.appendingPathComponent("Contents.json")
                #expect(FileManager.default.fileExists(atPath: contents.path))  // \(expected) is missing Contents.json

                let imageExists = ["jpg", "jpeg", "png"].contains { ext in
                    FileManager.default.fileExists(atPath: imageset.appendingPathComponent("\(expected).\(ext)").path)
                }
                #expect(imageExists)  // \(expected) is missing an image file
            }
        }
    }

    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ relativePath: String) throws -> String {
        try String(contentsOf: repoRoot.appendingPathComponent(relativePath))
    }

    private func swiftFiles(under directory: URL) throws -> [URL] {
        let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        var result: [URL] = []
        while let file = enumerator?.nextObject() as? URL {
            guard file.pathExtension == "swift" else { continue }
            let values = try file.resourceValues(forKeys: [.isRegularFileKey])
            if values.isRegularFile == true {
                result.append(file)
            }
        }
        return result
    }

    private func relativePath(_ url: URL) -> String {
        url.path.replacingOccurrences(of: repoRoot.path + "/", with: "")
    }
}
