import Foundation
import ParsoAudioStreaming
import VoxglassCore

@MainActor
final class AppServices: ObservableObject {
    static let shared = AppServices()

    let database: AppDatabase
    let libraryStore: LibraryStore
    let catalogStore: CatalogStore
    let gutenbergIndexStore: GutenbergIndexStore
    let wolneLekturyStore: WolneLekturyStore
    let liberLiberStore: LiberLiberStore
    let litteratureAudioStore: LitteratureAudioStore
    let aozoraBunkoStore: AozoraBunkoStore
    let projectBenYehudaStore: ProjectBenYehudaStore
    let kanripoStore: KanripoStore
    let ganjoorStore: GanjoorStore
    let perseusStore: PerseusStore
    let playbackCoordinator: PlaybackCoordinator
    /// The shared platform bridge; CarPlay review metadata routes through it.
    let playbackBridge: any PlaybackPlatformBridge
    let tasteProfileStore: TasteProfileStore
    let libraryRepository: LibraryRepository
    let homeRecommendationStore: HomeRecommendationStore
    let offlineDownloadManager: OfflineDownloadManager
    let listeningStatsStore: ListeningStatsStore
    let folderWatchService: FolderWatchService
    let playlistStore: PlaylistStore
    let libraryBackupService: LibraryBackupService
    /// Activates the phone side of the WatchConnectivity audio relay so the watch
    /// can pull chapters the phone already has cached. Held for the app lifetime.
    let phoneAudioRelay = PhoneAudioRelay.shared

    init() {
        let database = AppDatabase.makeApplicationDatabase()
        let libraryRepository = LibraryRepository(database: database)
        let playlistRepository = PlaylistRepository(database: database)
        let positionStore = SQLitePositionStore(database: database)
        let bookmarkStore = SQLiteBookmarkStore(database: database)
        let audioEngine = SwitchingAudioEngine(audio: AVPlayerAudioEngine(), speech: ReadWithAISpeechAudioEngine())
        let playbackBridge = SystemPlaybackBridge()
        let tasteProfileStore = TasteProfileStore(database: database)
        let listeningStatsStore = ListeningStatsStore(database: database)

        self.database = database
        self.libraryRepository = libraryRepository
        self.libraryStore = LibraryStore(repository: libraryRepository)
        self.catalogStore = CatalogStore()
        self.gutenbergIndexStore = GutenbergIndexStore(
            baseURL: URL(string: "https://gutenberg.parso.guru")!
        )
        self.wolneLekturyStore = WolneLekturyStore()
        self.liberLiberStore = LiberLiberStore()
        self.litteratureAudioStore = LitteratureAudioStore()
        self.aozoraBunkoStore = AozoraBunkoStore()
        self.projectBenYehudaStore = ProjectBenYehudaStore()
        self.kanripoStore = KanripoStore()
        self.ganjoorStore = GanjoorStore()
        self.perseusStore = PerseusStore()
        self.playbackBridge = playbackBridge
        self.playbackCoordinator = PlaybackCoordinator(
            engine: audioEngine,
            positionStore: positionStore,
            bridge: playbackBridge
        )
        playbackBridge.coordinator = self.playbackCoordinator
        self.playbackCoordinator.localSourceContextProvider = { [libraryRepository] bookID in
            await libraryRepository.localSourceContext(bookID: bookID)
        }
        self.playbackCoordinator.artworkProvider = { url in
            await ArtworkService.shared.image(for: url)?.pngData()
        }
        self.playbackCoordinator.cachedArtworkProvider = { url in
            ArtworkService.shared.cachedImage(for: url)?.pngData()
        }
        self.playbackCoordinator.artworkConsumer = { bookID, data in
            CoverThumbnailStore.save(imageData: data, bookID: bookID)
        }
        Task { await InternetArchiveCoverResolver.shared.setArtworkValidator(ArtworkService.shared) }
        let playlistStore = PlaylistStore(repository: playlistRepository)
        self.playlistStore = playlistStore
        self.tasteProfileStore = tasteProfileStore
        self.homeRecommendationStore = HomeRecommendationStore()
        self.offlineDownloadManager = OfflineDownloadManager(repository: libraryRepository)
        self.listeningStatsStore = listeningStatsStore
        self.folderWatchService = FolderWatchService(repository: libraryRepository)
        self.libraryBackupService = LibraryBackupService(database: database)
        self.playbackCoordinator.bookmarkStore = bookmarkStore
        homeRecommendationStore.configure(profileStore: tasteProfileStore, libraryStore: libraryStore)
        libraryStore.configure(playback: playbackCoordinator, offlineManager: offlineDownloadManager)
        playbackCoordinator.onChapterDurationResolved = { [weak self] bookID, chapterID, duration in
            await self?.libraryStore.recordResolvedChapterDuration(
                bookID: bookID,
                chapterID: chapterID,
                duration: duration
            )
        }
        libraryStore.onBookImported = { [weak self] _ in
            await self?.phoneAudioRelay.publishLibrarySnapshot()
        }
        phoneAudioRelay.configure(
            libraryStore: self.libraryStore,
            playbackCoordinator: self.playbackCoordinator,
            offlineManager: self.offlineDownloadManager
        )
        playbackCoordinator.listeningStatsStore = listeningStatsStore
        folderWatchService.configure(libraryStore: libraryStore)

        playbackCoordinator.onBookPlayedToEnd = {
            ReviewPromptPolicy().recordFinishedBook()
        }
        playbackCoordinator.onTasteSignal = { [weak self] signal in
            guard let self else { return }
            Task {
                await self.captureTasteSignal(signal)
                // Keep the typed watch projection close to the phone's durable
                // savepoint while the listener is actively playing.
                await self.phoneAudioRelay.publishTypedWatchProjection()
            }
        }
    }

    func bootstrapOnce() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        await bootstrap()
    }

    private var didBootstrap = false

    func bootstrap() async {
        let diagnostics = LaunchDiagnostics.shared
        diagnostics.phase("library-refresh")
        await libraryStore.refresh()
        // Siri's spoken book names ("Play <book> in Voxglass") track the library.
        VoxglassIntentBridge.observeLibrary(libraryStore)
        await phoneAudioRelay.publishLibrarySnapshot()
        diagnostics.phase("playback-restore")
        await playbackCoordinator.reconcileSnapshots()
        await playbackCoordinator.restorePresentedSession(from: libraryStore.books)
        await phoneAudioRelay.publishLibrarySnapshot()

        // The first frame must not wait on cache eviction, migrations for
        // legacy metadata, folder audio probing, or archive.org. Those
        // operations are useful, but none is required to show the already
        // persisted library and restore the paused player.
        homeRecommendationStore.markEngineReady()
        diagnostics.markInteractive()

        // Deferred past scene creation and detached from the rest of deferred
        // bootstrap: a slow session daemon must not delay or block anything.
        Task { @MainActor [weak self] in
            guard let self else { return }
            diagnostics.noteOfflineSession("activating")
            let ready = await self.offlineDownloadManager.activateSession()
            diagnostics.noteOfflineSession(ready ? "ready" : "failed")
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            await self.finishDeferredBootstrap()
        }
    }

    private func finishDeferredBootstrap() async {
        let diagnostics = LaunchDiagnostics.shared
        diagnostics.beginDeferredWork()

        diagnostics.phase("cache-maintenance")
        await AudioCache.evictToCurrentBudget()
        await AudioCache.shared.garbageCollectStalePartials()

        diagnostics.phase("local-url-rebase")
        let rebased = await libraryRepository.rebaseStaleLocalURLsIfNeeded()
        if rebased > 0 {
            await libraryStore.refresh()
            await phoneAudioRelay.publishLibrarySnapshot()
        }

        diagnostics.phase("legacy-metadata")
        await libraryStore.backfillNarratorsIfNeeded()
        await libraryRepository.backfillContentKeysIfNeeded()
        let repairedIdentities = await libraryRepository.backfillRecordingIdentitiesIfNeeded()
        if repairedIdentities > 0 { await libraryStore.refresh() }
        await libraryRepository.backfillBookTasteIfNeeded()
        _ = await libraryRepository.resplitBookTasteSubjectsIfNeeded()
        await rebuildTasteHistory()

        diagnostics.phase("recommendations")
        homeRecommendationStore.markEngineReady()
        let selectedIDs = AppPreferencesStore.decodeCollectionIDs(
            UserDefaults.standard.string(forKey: AppPreferencesStore.Keys.selectedCollectionIDs) ?? ""
        )
        let selectedLanguages = AppPreferencesStore.decodeLanguages(
            UserDefaults.standard.string(forKey: AppPreferencesStore.Keys.selectedLanguages) ?? ""
        )
        await homeRecommendationStore.load(selectedCollectionIDs: selectedIDs, selectedLanguages: selectedLanguages)

        diagnostics.phase("offline-state")
        await offlineDownloadManager.refreshState(for: libraryStore.books)

        diagnostics.phase("folder-watch")
        await folderWatchService.rescanAll()

        diagnostics.finishDeferredWork()
    }

    private func captureTasteSignal(_ signal: PlaybackTasteSignal) async {
        guard let terms = try? await libraryRepository.fetchBookTasteTerms(for: signal.bookID),
              !terms.isEmpty else {
            return
        }
        let changed = await tasteProfileStore.applySignal(signal, terms: terms)
        if changed {
            await rebuildTasteHistory()
        }
    }

    private static let tasteHistoryRebuildVersionKey = "voxglass.tasteHistoryRebuiltVersion"

    private func rebuildTasteHistory() async {
        let selectedIDs = AppPreferencesStore.decodeCollectionIDs(
            UserDefaults.standard.string(forKey: AppPreferencesStore.Keys.selectedCollectionIDs) ?? ""
        )
        await tasteProfileStore.rebuildFromListeningHistory(
            version: TasteProfileStore.listeningHistoryRebuildVersion,
            selectedCollectionIDs: selectedIDs
        )
        UserDefaults.standard.set(
            TasteProfileStore.listeningHistoryRebuildVersion,
            forKey: Self.tasteHistoryRebuildVersionKey
        )
    }
}
import Foundation
import VoxglassCore

#if DEBUG
@MainActor
extension AppServices {
    /// Debug-only screenshot corpus. Called only when the app is launched with
    /// `-VoxglassScreenshotSeed` by `scripts/generate-app-store-screenshots.sh`.
    func prepareScreenshotsIfRequested() async {
        guard ScreenshotAutomation.seedLibraryRequested else { return }
        if let languageID = ScreenshotAutomation.libraryLanguageID {
            UserDefaults.standard.set(
                languageID,
                forKey: AppPreferencesStore.Keys.selectedLanguages
            )
        }
        // The generated "Your reading" blurb is a long fallback paragraph when
        // the on-device model is unavailable, and the Listen card truncates it
        // mid-word. Every App Store/marketing capture omits that section so the
        // shot stays clean and no English paragraph can leak into a localized
        // capture or the Now Playing background.
        UserDefaults.standard.set(
            false,
            forKey: AppPreferencesStore.Keys.showYourReading
        )
        let marker = ScreenshotAutomation.seedMarkerURL
        try? FileManager.default.removeItem(at: marker)
        await seedScreenshotLibrary()
        try? Data("seeded".utf8).write(to: marker)
    }

    /// The App Store screenshot title match prefers a LibriVox recording so the
    /// Now Playing page has real chapter audio URLs.
    func screenshotBook(matching fragment: String) -> BookWithChapters? {
        let matches = libraryStore.books.filter {
            !$0.book.isPending && $0.book.title.localizedCaseInsensitiveContains(fragment)
        }
        return matches.first {
            libraryStore.source(for: $0.book)?.kind == .librivox
        } ?? matches.first
    }

    private func seedScreenshotLibrary() async {
        let client = InternetArchiveClient()
        if let languageID = ScreenshotAutomation.libraryLanguageID,
           let language = LibriVoxLanguage.all.first(where: { $0.id == languageID }) {
            await seedLocalizedScreenshotLibrary(client: client, language: language)
        } else {
            await seedEnglishScreenshotLibrary(client: client)
        }

        await libraryStore.refresh()
        await seedScreenshotProgress()
        await libraryStore.refresh()
        print("Screenshot seed: \(libraryStore.books.count) books ready")
    }

    private func seedEnglishScreenshotLibrary(client: InternetArchiveClient) async {
        let libriVoxIdentifiers = [
            "art_of_war_librivox",
            "alice_in_wonderland_librivox",
            "pride_and_prejudice_librivox",
            "moby_dick_librivox",
            "adventures_holmes",
            "dracula_librivox"
        ]
        for identifier in libriVoxIdentifiers {
            do {
                let metadata = try await client.metadata(for: identifier)
                _ = await libraryStore.importInternetArchiveItem(metadata, sourceKind: .librivox)
            } catch {
                print("Screenshot seed: LibriVox \(identifier) failed: \(error)")
            }
        }

        let gutenbergBooks: [(id: Int, title: String, authors: [String])] = [
            (11, "Alice's Adventures in Wonderland", ["Lewis Carroll"]),
            (84, "Frankenstein; or, The modern Prometheus", ["Mary Wollstonecraft Shelley"]),
            (1661, "The Adventures of Sherlock Holmes", ["Arthur Conan Doyle"]),
            (35, "The Time Machine", ["H. G. Wells"]),
            (174, "The Picture of Dorian Gray", ["Oscar Wilde"]),
            (55, "The Wonderful Wizard of Oz", ["L. Frank Baum"])
        ]
        for book in gutenbergBooks {
            guard let epubURL = URL(
                string: "https://gutenberg.parso.guru/gutenberg/books/\(book.id)/pg\(book.id).epub"
            ) else { continue }
            do {
                let request = try await ReadWithAIImporter.downloadAndPrepare(
                    epubURL: epubURL,
                    sourceTitle: "Project Gutenberg",
                    sourceURL: URL(string: "https://www.gutenberg.org/ebooks/\(book.id)"),
                    stableIdentifier: "screenshot-gutenberg-\(book.id)",
                    title: book.title,
                    authors: book.authors,
                    isPending: false
                )
                _ = await libraryStore.importReadWithAI(request)
            } catch {
                print("Screenshot seed: Gutenberg \(book.id) failed: \(error)")
            }
        }
    }

    /// Localized marketing screenshots must not contain English catalog
    /// pollution. Search LibriVox for the language, import only those results,
    /// and let the app's own language filter stay on that language.
    private func seedLocalizedScreenshotLibrary(
        client: InternetArchiveClient,
        language: LibriVoxLanguage
    ) async {
        let query = "collection:librivoxaudio AND (\(language.clause)) AND mediatype:audio"
        do {
            let results = try await client.searchAdvanced(
                query: query,
                rows: 12,
                sort: .popularity
            )
            for result in results {
                do {
                    let metadata = try await client.metadata(for: result.identifier)
                    _ = await libraryStore.importInternetArchiveItem(
                        metadata,
                        sourceKind: .librivox
                    )
                } catch {
                    print("Screenshot seed: localized LibriVox \(result.identifier) failed: \(error)")
                }
            }
        } catch {
            print("Screenshot seed: localized search for \(language.id) failed: \(error)")
        }

        // The Now Playing capture needs a deterministic title even when the
        // popularity search omits it. Import the known LibriVox recording used
        // by the German marketing listing.
        if language.id == "deu" {
            do {
                let metadata = try await client.metadata(for: "leiden_werther_librivox")
                _ = await libraryStore.importInternetArchiveItem(
                    metadata,
                    sourceKind: .librivox
                )
            } catch {
                print("Screenshot seed: German LibriVox leiden_werther failed: \(error)")
            }
        }

        // The Now Playing capture needs a deterministic Hebrew title even when
        // the popularity search omits it. Import the known LibriVox recording
        // used by the Hebrew marketing listing.
        if language.id == ProjectBenYehudaSource.languageID {
            do {
                let metadata = try await client.metadata(for: "loveofzion_1105_librivox")
                _ = await libraryStore.importInternetArchiveItem(
                    metadata,
                    sourceKind: .librivox
                )
            } catch {
                print("Screenshot seed: Hebrew LibriVox loveofzion failed: \(error)")
            }

            // Also import a vetted Project Ben-Yehuda work so Find and the
            // library can show the new Hebrew Read with AI source.
        }
        if language.id == "fas" {
            do {
                let metadata = try await client.metadata(for: "rubaiyat_bilingual_1207_librivox")
                _ = await libraryStore.importInternetArchiveItem(metadata, sourceKind: .librivox)
            } catch {
                print("Screenshot seed: Persian LibriVox rubaiyat failed: \(error)")
            }
            await ganjoorStore.loadIfNeeded()
            let hafezPoems = ganjoorStore.search("حافظ")
                .filter { !$0.recitations.isEmpty }
            let fallbackPoems = ganjoorStore.poems
                .filter { !$0.recitations.isEmpty }
            // The localized iPad My Books capture needs enough Persian cards
            // to fill the grid instead of leaving most of the page empty.
            for poem in (hafezPoems.isEmpty ? fallbackPoems : hafezPoems).prefix(8) {
                _ = await libraryStore.importGanjoorAudio(poem)
            }
        }
        if language.id == "zho" {
            // Chinese marketing screenshots need a deterministic LibriVox
            // title, plus a Kanripo work in My Books to show the new source.
            do {
                let metadata = try await client.metadata(for: "art_of_war_chinese_1506_librivox")
                _ = await libraryStore.importInternetArchiveItem(
                    metadata,
                    sourceKind: .librivox
                )
            } catch {
                print("Screenshot seed: Chinese LibriVox art_of_war failed: \(error)")
            }
            await kanripoStore.loadIfNeeded()
            if let work = kanripoStore.search("子夏易傳").first
                ?? kanripoStore.works.first {
                do {
                    let script: KanripoScript =
                        ScreenshotAutomation.language == "zh-Hans" ? .hans : .hant
                    var request = try await KanripoTextImporter.downloadAndPrepare(
                        work: work,
                        script: script
                    )
                    request.isPending = false
                    _ = await libraryStore.importReadWithAI(request)
                } catch {
                    print("Screenshot seed: Kanripo \(work.workID) failed: \(error)")
                }
            }
        }
        if language.id == ProjectBenYehudaSource.languageID {
            await projectBenYehudaStore.loadIfNeeded()
            if let work = projectBenYehudaStore.search("חצי-נחמה").first
                ?? projectBenYehudaStore.works.first {
                do {
                    var request = try await ProjectBenYehudaTextImporter.downloadAndPrepare(work: work)
                    request.isPending = false
                    _ = await libraryStore.importReadWithAI(request)
                } catch {
                    print("Screenshot seed: Project Ben-Yehuda \(work.workID) failed: \(error)")
                }
            }
        }
    }

    private func seedScreenshotProgress() async {
        let positionStore = SQLitePositionStore(database: database)
        let seeds: [(title: String, chapterIndex: Int, position: TimeInterval, minutesAgo: Int)]
        if ScreenshotAutomation.libraryLanguageID == nil {
            seeds = [
                // The App Store and homepage Now Playing screenshots feature the
                // LibriVox Art of War recording, so keep it at the top of the
                // Continue Listening shelf with a real in-progress position.
                ("Art of War", 0, 300, 5),
                ("Alice", 0, 720, 15),
                ("Pride and Prejudice", 1, 540, 60),
                ("Moby Dick", 2, 600, 120),
                ("Frankenstein", 3, 120, 180),
                ("Sherlock", 3, 900, 240),
                ("Time Machine", 1, 180, 300),
                ("Dracula", 0, 420, 360)
            ]
        } else {
            // Seed the localized marketing title first, then enough other
            // localized books to populate Continue Listening and My Books.
            let nowPlaying = ScreenshotAutomation.nowPlayingTitle ?? ""
            let seeded = libraryStore.books
                .filter { !$0.book.isPending }
                .prefix(8)
                .map(\.book.title)
            seeds = Array(Set([nowPlaying] + seeded)).map { title in
                (title, 0, 300, title == nowPlaying ? 5 : 20)
            }
        }

        for seed in seeds {
            guard let book = screenshotBook(matching: seed.title) else { continue }
            let chapters = book.chapters.naturallySorted()
            guard !chapters.isEmpty else { continue }
            let chapter = chapters[min(seed.chapterIndex, chapters.count - 1)]
            try? await positionStore.save(PlaybackPosition(
                bookID: book.book.id,
                chapterID: chapter.id,
                position: seed.position,
                duration: chapter.duration,
                updatedAt: Date().addingTimeInterval(-Double(seed.minutesAgo) * 60),
                isFinished: false
            ))
        }
    }
}
#endif

#if DEBUG
@MainActor
extension AppServices {
    /// DEBUG-only snapshot used by the CarPlay screenshot preview. It uses the
    /// same pure `CarPlayMenuBuilder` the real CarPlay scene uses, with the
    /// screenshot-seeded library as its data source.
    func carPlayScreenshotState() -> CarPlayState {
        let lastPlayedByID: [UUID: Date] = Dictionary(
            uniqueKeysWithValues: libraryStore.recentlyPlayed.enumerated().map { index, book in
                (book.book.id, Date(timeIntervalSinceNow: -Double(index)))
            }
        )
        return CarPlayState(
            books: libraryStore.books.map { carPlayScreenshotBook($0, lastPlayedAt: lastPlayedByID[$0.book.id]) },
            recentlyPlayed: libraryStore.recentlyPlayed.map {
                carPlayScreenshotBook($0, lastPlayedAt: lastPlayedByID[$0.book.id])
            },
            hasCurrentSession: playbackCoordinator.currentSession != nil,
            currentBookID: playbackCoordinator.currentSession?.book.id,
            searchTemplateSupported: CarPlaySearchAvailability.templateSupported,
            keyboardLimited: false
        )
    }

    private func carPlayScreenshotBook(_ book: BookWithChapters, lastPlayedAt: Date?) -> CarPlayBookSnapshot {
        let download: CarPlayDownloadState
        switch offlineDownloadManager.state(for: book.book.id) {
        case .cached: download = .downloaded
        case .downloading(let fraction): download = .downloading(fraction)
        case .notCached, .failed: download = .notDownloaded
        }

        var progress: CarPlayProgress?
        if let session = playbackCoordinator.currentSession, session.book.id == book.book.id {
            progress = CarPlayProgress(
                chapterIndex: session.chapterIndex,
                chapterCount: session.chapters.count,
                chapterTitle: session.chapter.title,
                position: session.position,
                chapterDuration: session.duration,
                bookRemaining: session.bookRemaining,
                isFinished: false
            )
        } else if let saved = libraryStore.progressByBook[book.book.id] {
            let chapters = book.chapters.naturallySorted()
            progress = CarPlayProgress.derive(
                cumulativePosition: saved.lastPosition,
                isFinished: saved.isFinished,
                chapterTitles: chapters.map(\.title),
                chapterDurations: chapters.map(\.duration)
            )
        }

        return CarPlayBookSnapshot(
            id: book.book.id,
            title: book.book.title,
            authorLine: book.book.authorLine,
            authors: book.book.authors,
            narrators: book.book.narrators,
            coverURL: book.book.coverURL,
            chapterCount: book.chapters.count,
            isFavorite: book.book.isFavorite,
            lastPlayedAt: lastPlayedAt,
            progress: progress,
            download: download
        )
    }
}
#endif
