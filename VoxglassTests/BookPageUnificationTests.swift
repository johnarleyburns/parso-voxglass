import Foundation
import Testing
@testable import VoxglassCore

@Suite struct BookPageUnificationTests {
    @Test func legacyDetailAndNowPlayingViewsAreGone() throws {
        let files = try swiftFiles(under: repoRoot.appendingPathComponent("Voxglass"))

        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(!(text.contains("struct NowPlayingView")))  // \(path) should not contain struct NowPlayingView
            #expect(!(text.contains("struct BookDetailView")))  // \(path) should not contain struct BookDetailView
            #expect(!(text.contains("BookDetailView(book:")))  // \(path) should not contain BookDetailView(book:
        }
    }

    @Test func explicitBookSelectionsRouteThroughSelectAndPlay() throws {
        let paths = [
            "Voxglass/Features/Player/BookPageView.swift",
            "Voxglass/Features/Listen/ListenView.swift",
            "Voxglass/Features/Library/LibraryView.swift",
            "Voxglass/Features/Library/PlaylistsView.swift",
            "Voxglass/Features/Library/BookRelatedViews.swift"
        ]
        for path in paths {
            let text = try source(path)
            #expect(!text.contains("await playback.play("))  // \(path) must use selectAndPlay for book selections
            #expect(text.contains("playback.selectAndPlay("))
        }
        let page = try source("Voxglass/Features/Player/BookPageView.swift")
        // Explicit chapter picks live in the Chapters sheet now; the inline
        // preview was removed.
        let chapters = try source("Voxglass/Features/Library/BookRelatedViews.swift")
        #expect(chapters.contains("playback.selectAndPlay(currentBook, chapter: chapter)"))
        #expect(page.contains("ChaptersView(book: resolved, showingNowPlaying: $showingNowPlaying)"))
    }

    @Test func bookPageKeepsAccessibilityIdentifiers() throws {
        let page = try source("Voxglass/Features/Player/BookPageView.swift")
        let actionRow = try source("Voxglass/Features/Player/BookPageActionRow.swift")
        let overflow = try source("Voxglass/Features/Player/BookPageOverflowSheet.swift")

        let identifiers = [
            "nowplaying.speed",
            "nowplaying.sleepTimer",
            "nowplaying.bookmark",
            "nowplaying.download",
            "nowplaying.eq"
        ]

        for id in identifiers {
            let found = page.contains(id) || actionRow.contains(id) || overflow.contains(id)
            #expect(found)  // \(id) must be present in BookPageView, BookPageActionRow, or BookPageOverflowSheet
        }
    }

    @Test func bookPageExposesAirPlay() throws {
        let button = try source("Voxglass/Features/Player/RoutePickerButton.swift")
        let actionRow = try source("Voxglass/Features/Player/BookPageActionRow.swift")

        #expect(button.contains("AVRoutePickerView"))  // RoutePickerButton must wrap AVRoutePickerView
        #expect(actionRow.contains("RoutePickerButton"))  // Action row must reference RoutePickerButton
    }

    @Test func actionRowUsesIconsNotFullWidthButtons() throws {
        let actionRow = try source("Voxglass/Features/Player/BookPageActionRow.swift")

        #expect(!(actionRow.contains("SecondaryActionButton")))  // Action row must not contain SecondaryActionButton
        #expect(!(actionRow.contains("PrimaryActionButton")))  // Action row must not contain PrimaryActionButton
        #expect(!(actionRow.contains(".frame(height: 46)")))  // Action row must not use 46pt button height
    }

    @Test func descriptionIsClampedWithShowMore() throws {
        let page = try source("Voxglass/Features/Player/BookPageView.swift")

        #expect(page.contains("lineLimit(isDescriptionExpanded ? nil : 1)"))  // Description must be clamped with show more
        #expect(page.contains("Show more"))  // BookPageView must contain Show more
    }

    @Test func nowPlayingToolbarUsesBookIconNotInfo() throws {
        let page = try source("Voxglass/Features/Player/BookPageView.swift")

        #expect(!(page.contains("Image(systemName: \"info\")")))  // The Book Details button must not use the info icon
        #expect(page.contains("Image(systemName: \"book\")"))  // It must use the book icon instead
    }

    @Test func previewingBookStaysPlayableAndIsTitledPreview() throws {
        let page = try source("Voxglass/Features/Player/BookPageView.swift")

        #expect(page.contains("resolved.book.isPending ? String(localized: \"Preview\")"))
        // Preview must expose the transport, scrubber, and the Chapters toolbar
        // sheet; it previously hid all of them and left a metadata-only dead end.
        #expect(!page.contains("if !resolved.book.isPending {"))
        #expect(page.contains("showingChapters = true"))
        #expect(page.contains("ChaptersView(book: resolved"))
        #expect(!page.contains("chapterList(resolved)"))
        #expect(page.contains("addToMyBooksButton"))
        #expect(page.contains("bookpage.addToLibrary"))
        #expect(page.contains("bookpage.toast"))
        #expect(page.contains("Book added to My Books"))
        #expect(page.contains("await libraryStore.confirmAddToLibrary(bookID)"))
        // No separate Previewing/In My Books label: the preview is the same
        // page as the owned book, only the title and Add action differ.
        #expect(!page.contains("previewStateLabel"))
    }

    @Test func playerOverflowIsTheActionsMenu() throws {
        let sheet = try source("Voxglass/Features/Player/BookPageOverflowSheet.swift")

        #expect(sheet.contains("audioOnly ? String(localized: \"Actions\")"))
        let audioStart = try #require(sheet.range(of: "if audioOnly {"))
        let elseRange = try #require(sheet.range(of: "} else {", range: audioStart.upperBound..<sheet.endIndex))
        let audioBody = sheet[audioStart.upperBound..<elseRange.lowerBound]
        #expect(audioBody.contains("audioSection"))
        #expect(audioBody.contains("thisBookSection"))
        #expect(audioBody.contains("manageSection"))
        #expect(!audioBody.contains("detailsSection"))
        #expect(!audioBody.contains("discoverSection"))
        #expect(sheet.contains("Section(\"This book\")"))
        #expect(sheet.contains("Section(\"Manage\")"))
    }

    @Test func equalizerStatusUsesPersistedPreference() throws {
        let coordinator = try source("Voxglass/Core/Playback/PlaybackCoordinator.swift")
        let start = try #require(coordinator.range(of: "public var isEQEngaged: Bool {"))
        let end = try #require(coordinator.range(
            of: "public var eqGains: [Float] {",
            range: start.upperBound..<coordinator.endIndex
        ))
        let body = coordinator[start.lowerBound..<end.lowerBound]
        #expect(body.contains("eqSettings.isEngaged"))
        #expect(!body.contains("engine.isEQEngaged"))
    }

    @Test func libraryShelfOrderIsInProgressJustAddedWatchFinished() throws {
        let library = try source("Voxglass/Features/Library/LibraryView.swift")
        let inProgress = try #require(library.range(of: "shelfOption(\"In Progress\""))
        let justAdded = try #require(library.range(of: "shelfOption(\"Just Added\""))
        let onWatch = try #require(library.range(of: "shelfOption(\"On My Watch\""))
        let finished = try #require(library.range(of: "shelfOption(\"Finished\""))

        #expect(inProgress.lowerBound < justAdded.lowerBound)
        #expect(justAdded.lowerBound < onWatch.lowerBound)
        #expect(onWatch.lowerBound < finished.lowerBound)
    }

    @Test func readByAIWatchInfoIsAnAlertingRow() throws {
        let actionRow = try source("Voxglass/Features/Player/BookPageActionRow.swift")
        let sheet = try source("Voxglass/Features/Player/BookPageOverflowSheet.swift")

        #expect(actionRow.contains("ReadByAIWatchInfoButton(showsRow: true, action: onReadByAIWatchInfo)"))
        #expect(sheet.contains("showingReadByAIWatchInfo = true"))
        #expect(sheet.contains("Read by AI isn't supported on Apple Watch yet."))
        #expect(sheet.contains("It will be supported in a future release."))
    }

    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func source(_ relativePath: String) throws -> String {
        try String(contentsOf: repoRoot.appendingPathComponent(relativePath), encoding: .utf8)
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

@Suite struct BookPageWatchDownloadContractTests {
    private func read(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func actionRowNeverCallsTransportDirectly() throws {
        let row = try read("Voxglass/Features/Player/BookPageActionRow.swift")
        #expect(!row.contains("transferBookToWatch("))
        #expect(!row.contains("requestWatchDownload()"))
        #expect(!row.contains("nowplaying.watchDownload"))
    }

    @Test func overflowSheetOwnsTheSingleBookQuickAction() throws {
        let overflow = try read("Voxglass/Features/Player/BookPageOverflowSheet.swift")
        #expect(overflow.contains("transferBookToWatch("))
        // Installed books show a status row; removal lives on On My Watch.
        #expect(!overflow.contains("removeBookFromWatch("))
        #expect(overflow.contains("Book on Apple Watch"))
        #expect(overflow.contains("nowplaying.watchDownload"))
        // The old removed helper name must not return.
        #expect(!overflow.contains("requestWatchDownload()"))
    }

    @Test func settingsStatusSectionDelegatesRetryToTheRelay() throws {
        let page = try read("Voxglass/Features/Player/BookPageView.swift")
        #expect(!page.contains("transferBookToWatch("))
        let sync = try read("Voxglass/Features/Settings/SettingsView.swift")
        #expect(!sync.contains("transferBookToWatch("))
        #expect(sync.contains("retryFailedWatchTransfers()"))
        #expect(!sync.contains("Sync selected books?"))
        #expect(!sync.contains("startSync(allowCellular: true)"))
        let relay = try read("Voxglass/App/PhoneAudioRelay.swift")
        #expect(relay.contains("case .needsCellularConfirmation:"))
        #expect(relay.contains("case .failed(let message):"))
    }

}

@Suite struct WatchPreparationProgressContractTests {
    private func read(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func relayPublishesPerBookPreparationBeforeAwaitingDownload() throws {
        let relay = try read("Voxglass/App/PhoneAudioRelay.swift")
        #expect(relay.contains("case downloadingOnPhone(progress: Double)"))
        #expect(relay.contains("case preparingAudio"))
        #expect(relay.contains("watchPreparationByBook: [UUID: PhoneWatchPreparationState]"))
        let start = try #require(relay.range(of: "watchPreparationByBook[book.book.id] = .downloadingOnPhone(progress: 0)"))
        let await_ = try #require(relay.range(of: "await offlineManager.makeAvailableOffline("))
        #expect(start.lowerBound < await_.lowerBound)
        #expect(relay.contains("watchPreparationByBook[book.book.id] = .downloadingOnPhone(progress: min(max(progress, 0), 1))"))
        #expect(relay.contains("watchPreparationByBook[book.book.id] = .preparingAudio"))
        // Cleared on every exit (success, failure, cancellation) and only for the selected book.
        #expect(relay.contains("watchPreparationByBook[preparingBookID] = nil"))
        #expect(!relay.contains("watchPreparationByBook = [:]"))
    }

    @Test func localBookSkipsPhoneDownloadState() throws {
        let relay = try read("Voxglass/App/PhoneAudioRelay.swift")
        let guardRange = try #require(relay.range(of: "if needsPhoneDownload, offlineManager.state(for: book.book.id) != .cached {"))
        let download = try #require(relay.range(of: ".downloadingOnPhone(progress: 0)"))
        #expect(guardRange.lowerBound < download.lowerBound)
    }

    @Test func bookQuickActionAvoidsPerBookPreparationText() throws {
        let overflow = try read("Voxglass/Features/Player/BookPageOverflowSheet.swift")
        // The quick action is a clean Download/installed row now; live
        // transfer states live on My Books → On My Watch.
        #expect(!overflow.contains("watchBookStatus(for: book.book.id)"))
        #expect(overflow.contains("title: \"Book on Apple Watch\""))
        let settings = try read("Voxglass/Features/Settings/SettingsView.swift")
        #expect(settings.contains("watchPreparationByBook[id]"))
        #expect(settings.contains("case .downloadingOnPhone(let fraction):"))
        #expect(settings.contains("case .preparingAudio:"))
    }
}
