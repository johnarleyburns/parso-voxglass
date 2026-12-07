import Foundation
import Testing

/// Field-test round 4: the blank accessory slot, stick-up shelf text, iPad
/// two-column grids, watch picker progress/retry, reader limits, and the
/// default reading copy / light-mode audit.
@Suite struct FieldTestRound4UIContractTests {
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

    @Test func miniPlayerUsesTheEnabledFlagToRemoveTheBlankSlot() throws {
        let root = try source("Voxglass/App/RootView.swift")
        #expect(root.contains("tabViewBottomAccessory(isEnabled: !isSuppressed)"))
        #expect(root.contains("MiniPlayerBottomAccessory(isSuppressed: selectedTab == .listen)"))
    }

    @Test func continueListeningSticksUpWithIpadDescription() throws {
        let listen = try source("Voxglass/Features/Listen/ListenView.swift")
        let card = try block(
            in: listen,
            from: "private func continueCard(",
            to: "private func continueProgress("
        )

        #expect(card.contains(".lineLimit(3)"))
        #expect(card.contains(".lineLimit(2)"))
        #expect(card.contains("if LayoutMetrics.isPad"))
        #expect(card.contains("let summary = book.book.summary"))
        #expect(card.contains(".lineLimit(6)"))
        #expect(!card.contains("frame(minHeight:"))
    }

    @Test func ipadShelvesUseOneRowAndEightLineDescriptions() throws {
        let listen = try source("Voxglass/Features/Listen/ListenView.swift")
        let artwork = try source("Voxglass/DesignSystem/BookArtworkView.swift")
        let metrics = try source("Voxglass/DesignSystem/LayoutMetrics.swift")

        #expect(listen.contains("LazyHStack(alignment: .top, spacing: 16)"))
        #expect(!listen.contains("LazyHGrid(rows: largeShelfRows"))
        #expect(artwork.contains("var descriptionLineLimit = 8"))
        #expect(artwork.contains(".lineLimit(descriptionLineLimit)"))
        #expect(metrics.contains("gridCardMinHeight: CGFloat { 220 }"))
        #expect(!listen.contains("height: LayoutMetrics.largeCardHeight"))
        #expect(listen.contains("LazyHStack(alignment: .top, spacing: 16)"))
    }

    @Test func ipadMyBooksAndFindUseTwoColumnGrids() throws {
        let library = try source("Voxglass/Features/Library/LibraryView.swift")
        let discover = try source("Voxglass/Features/Discover/DiscoverView.swift")

        #expect(library.contains("LazyVGrid("))
        #expect(library.contains("GridItem(.flexible(), spacing: 16)"))
        #expect(discover.contains("LazyVGrid(columns: discoverColumns"))
        #expect(discover.contains("private var discoverColumns: [GridItem]"))
        #expect(!library.contains("minHeight: LayoutMetrics.largeCardHeight"))
        #expect(!discover.contains("minHeight: LayoutMetrics.largeCardHeight"))
    }

    @Test func watchPickerShowsImmediateProgressAndKeepsTheSheetOpen() throws {
        let library = try source("Voxglass/Features/Library/LibraryView.swift")
        let picker = try block(
            in: library,
            from: "private struct WatchBookPickerSheet: View {",
            to: "private struct AddArchiveURLSheet: View {"
        )

        #expect(picker.contains("@State private var activeBookID: UUID?"))
        #expect(picker.contains("accessory: isActive ? .loading :"))
        #expect(picker.contains("progress: progressFraction(for: book)"))
        #expect(picker.contains("phoneAudioRelay.watchPreparationByBook[book.id]"))
        #expect(picker.contains("onChange(of: phoneAudioRelay.isTransferringToWatch)"))
        #expect(!picker.contains("case .started:\n            dismiss()"))
    }

    @Test func watchRetryIsLeadingAndUsesTheOptimisticDisplayState() throws {
        let library = try source("Voxglass/Features/Library/LibraryView.swift")
        let row = try block(
            in: library,
            from: "private func watchRow(",
            to: "private func watchPlaceholderBook("
        )

        #expect(row.contains("phoneAudioRelay.watchDisplayState(for:"))
        #expect(row.contains("Button(\"Try Again\")"))
        #expect(row.contains("Spacer(minLength: 0)"))
        #expect(!row.contains("Spacer()\n                    Button(\"Try Again\")"))
    }

    @Test func attentionCopyAndNotReachableDuringTransferAreGone() throws {
        let settings = try source("Voxglass/Features/Settings/SettingsView.swift")
        let relay = try source("Voxglass/App/PhoneAudioRelay.swift")

        #expect(!settings.contains("Sync needs attention"))
        #expect(relay.contains("if isTransferringToWatch || isPreparingWatchAudio || activeWatchTransferBookID != nil"))
        #expect(relay.contains("return String(localized: \"Downloading to Apple Watch…\")"))
        #expect(settings.contains("func watchDisplayState(for id: UUID)"))
    }

    @Test func readersAreLimitedToTwoRows() throws {
        let page = try source("Voxglass/Features/Player/BookPageView.swift")
        let narrators = try block(
            in: page,
            from: "private func narratorsLink(",
            to: "@ViewBuilder\n    private func chapterLine("
        )
        #expect(narrators.contains(".lineLimit(2)"))
        #expect(!narrators.contains(".lineLimit(3)"))
        #expect(narrators.contains(".multilineTextAlignment(.center)"))
    }

    @Test func lightAndDarkModeAreHonoredOnThePlayer() throws {
        let page = try source("Voxglass/Features/Player/BookPageView.swift")
        let background = try source("Voxglass/DesignSystem/ArtworkAmbientBackground.swift")

        #expect(!page.contains(".preferredColorScheme(.dark)"))
        #expect(!page.contains("Color.white"))
        #expect(background.contains("@Environment(\\.colorScheme)"))
        #expect(background.contains("mesh.opacity(0.55)"))
        #expect(background.contains("mix = isLight ? 0.82 : 0.66"))
    }

    @Test func listeningStatsShowsTenAuthorsAndCanonicalGenres() throws {
        let view = try source("Voxglass/Features/Stats/ListeningStatsView.swift")
        let store = try source("Voxglass/Core/Services/Stats/ListeningStatsStore.swift")

        #expect(view.contains("topAuthors(limit: 10)"))
        #expect(view.contains("topGenres(limit: 10)"))
        #expect(view.contains("if !topGenres.isEmpty"))
        #expect(store.contains("canonicalGenres"))
        #expect(store.contains("topGenres(limit: Int = 10)"))
        #expect(store.contains("term.contains(\"librivox\")"))
        #expect(store.contains("term.contains(\"audiobook\")"))
    }

    @Test func purchaseScreenshotHookIsWired() throws {
        let app = try source("Voxglass/App/VoxglassApp.swift")
        let settings = try source("Voxglass/Features/Settings/SettingsView.swift")
        let script = try source("scripts/generate-app-store-screenshots.sh")

        #expect(app.contains("purchaseRequested"))
        #expect(settings.contains("ScreenshotAutomation.purchaseRequested"))
        #expect(settings.contains("PurchaseConfirmationSheet"))
        #expect(settings.contains("purchase.continue"))
        #expect(script.contains("-VoxglassScreenshotPurchase 1"))
        #expect(script.contains("\"purchase\""))
    }

    @Test func nowPlayingScreenshotWaitsForPresentedSheet() throws {
        let app = try source("Voxglass/App/VoxglassApp.swift")
        let page = try source("Voxglass/Features/Player/BookPageView.swift")
        let script = try source("scripts/generate-app-store-screenshots.sh")
        let capture = try block(
            in: script,
            from: "capture_ios_when_ready() {",
            to: "seed_ios() {"
        )

        #expect(app.contains("VoxglassScreenshotNowPlayingReady"))
        #expect(app.contains("writeNowPlayingReadyMarker()"))
        #expect(page.contains("ScreenshotAutomation.writeNowPlayingReadyMarker()"))
        #expect(page.contains("presentationContext == .nowPlayingSheet"))
        #expect(script.contains("VoxglassScreenshotNowPlayingReady"))
        #expect(capture.contains("while [ ! -f \"$marker_path\" ]"))
        #expect(script.contains("capture_ios_when_ready \"$udid\" \"$capture_prefix\" \"now-playing\""))
    }

    @Test func supporterBadgeUsesSmallerCaptionText() throws {
        let listen = try source("Voxglass/Features/Listen/ListenView.swift")
        let badge = try block(
            in: listen,
            from: "private var supporterBadge: some View {",
            to: "private var settingsButton: some View {"
        )
        #expect(badge.contains(".voxFont(.caption2, weight: .bold)"))
        #expect(badge.contains(".voxFont(.caption2, weight: .semibold)"))
        #expect(!badge.contains("LibraryScreenTypography.card"))
    }

    @Test func yourReadingReservesFourLinesFromTheFirstFrame() throws {
        let listen = try source("Voxglass/Features/Listen/ListenView.swift")
        #expect(listen.contains("@ScaledMetric(relativeTo: .subheadline) private var yourReadingLineHeight"))
        #expect(listen.contains("yourReadingLineHeight * 4"))
        #expect(listen.contains(".frame(height: yourReadingLineHeight * 4 + 4"))
    }

    @Test func onMyWatchUsesNativeGlassSwipeAndTheOpenAppTip() throws {
        let library = try source("Voxglass/Features/Library/LibraryView.swift")
        #expect(library.contains(".swipeActions(edge: .trailing"))
        #expect(library.contains("allowsFullSwipe: false"))
        #expect(library.contains("Label(\"Delete\", systemImage: \"trash\")"))
        #expect(library.contains("Keep the Voxglass app open on your watch to speed up the transfer."))
        #expect(library.contains("library.watchAppOpenTip"))
        #expect(!library.contains("SwipeToRemoveRow"))
    }

    @Test func addToLibraryToastOmitsTheLongTitle() throws {
        let page = try source("Voxglass/Features/Player/BookPageView.swift")
        #expect(page.contains("Book added to My Books"))
        #expect(!page.contains("Added to My Books as"))
    }

    @Test func libraryLookupsAreIndexedForDenseSurfaces() throws {
        let store = try source("Voxglass/Core/Library/LibraryStore.swift")
        #expect(store.contains("sourceByID[book.sourceID]"))
        #expect(store.contains("ownedBookByID[bookID]"))
    }

    @Test func screenshotMatrixIncludesLightAndDarkWatchAndCarPlay() throws {
        let script = try source("scripts/generate-app-store-screenshots.sh")
        let workflow = try source(".github/workflows/app-store-screenshots.yml")
        for mode in ["watch-light", "watch-dark", "carplay-light", "carplay-dark"] {
            #expect(script.contains(mode))
            #expect(workflow.contains(mode))
        }
    }

    @Test func overflowWatchDownloadShowsImmediateProgress() throws {
        let sheet = try source("Voxglass/Features/Player/BookPageOverflowSheet.swift")
        #expect(sheet.contains("watchDisplayState(for: book.book.id)"))
        #expect(sheet.contains("Downloading to Apple Watch…"))
        #expect(sheet.contains("nowplaying.watchDownloading"))
        #expect(sheet.contains("ProgressView()"))
    }

    @Test func nowPlayingCoverUsesAvailableWidthAndUpscales() throws {
        let page = try source("Voxglass/Features/Player/BookPageView.swift")
        #expect(page.contains("availableWidth: max(0, viewport.size.width - 48)"))
        #expect(page.contains("base * 2"))
        #expect(page.contains("min(target, 240)"))
    }

    @Test func defaultReadingCopyIsDelayedUntilAIUnavailableOrTimesOut() throws {
        let listen = try source("Voxglass/Features/Listen/ListenView.swift")
        let composer = try source("Voxglass/Core/Reading/YourReadingSummary.swift")
        let generator = try source("Voxglass/Features/Listen/YourReadingGenerator.swift")

        #expect(composer.contains("defaultText"))
        #expect(composer.contains("Welcome to Voxglass"))
        #expect(composer.contains("maximumLength = 420"))
        #expect(generator.contains("withTaskGroup"))
        #expect(generator.contains("Task.sleep(for: timeout)"))
        #expect(listen.contains("YourReadingGenerator.isAvailable"))
        #expect(listen.contains("YourReadingSummaryComposer.defaultText"))
        #expect(!listen.contains("yourReadingText = YourReadingSummaryComposer.fallback"))
    }
}
