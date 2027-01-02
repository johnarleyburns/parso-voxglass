import Combine
import Foundation
import Observation
import ParsoAudioStreaming
import SwiftUI
import VoxglassPortable

public extension Notification.Name {
    static let playbackAccessibilityAnnouncement = Notification.Name("VoxglassPlaybackAccessibilityAnnouncement")
    static let offlineBookDownloadCompleted = Notification.Name("VoxglassOfflineBookDownloadCompleted")
}

@MainActor
@Observable
public final class PlaybackCoordinator {
    public private(set) var currentSession: PlaybackSession?
    public var playbackError: String?

    /// `playbackError` under the chapter it happened in, for alerts.
    public var playbackErrorMessage: String? {
        guard let playbackError else { return nil }
        guard let session = currentSession else { return playbackError }
        let chapter = ChapterDisplayTitles.make(for: session.chapters)[session.chapter.id]?.compactLine
            ?? session.chapter.title
        return chapter.isEmpty ? playbackError : "\(chapter)\n\n\(playbackError)"
    }

    /// Selection-phase state. Tracked so the miniplayer can show preparing.
    public private(set) var playbackPhase: PlaybackPhase = .idle

    /// Live chapter-relative position (1 Hz). Tracked so the scrubber updates.
    public private(set) var playhead: TimeInterval = 0
    /// Live duration for the current chapter. Tracked for scrubber math.
    public private(set) var playheadDuration: TimeInterval?

    /// Current playback rate (P0-1). Tracked so the speed menu reflects it.
    public private(set) var playbackRate: Float = PlaybackRate.normal

    /// Sleep timer state (P0-2), mirrored from `sleepTimer` so the UI updates.
    public private(set) var sleepMode: SleepTimer.Mode = .off
    public private(set) var sleepRemaining: TimeInterval?
    /// Coarse minute-bucketed remaining sleep for CarPlay/coarse displays.
    public private(set) var sleepDisplayMinute: Int?

    /// Called after a playback position is persisted for a taste-meaningful
    /// reason (periodic tick, pause, lifecycle events, chapter changes, and any
    /// finished save — never a bare seek/skip). The recommendation layer uses
    /// the completion context to apply thresholded, delta-based profile updates.
    @ObservationIgnored public var onTasteSignal: ((PlaybackTasteSignal) -> Void)?
    /// Called when the last chapter plays through to its end. Marking a book
    /// finished by hand does not count.
    @ObservationIgnored public var onBookPlayedToEnd: (() -> Void)?
    /// Persists a duration the engine discovers while playing. Direct-library
    /// imports probe durations up front, but this repairs any chapter whose
    /// probe was unavailable and keeps the Chapters sheet filling in.
    @ObservationIgnored public var onChapterDurationResolved: (@MainActor (UUID, UUID, TimeInterval) async -> Void)?

    @ObservationIgnored public var bookmarkStore: BookmarkStore?

    /// Returns the count of live bookmarks for the current book, or nil when no
    /// store is present. Tracked so the UI can update instantly after an add.
    public private(set) var bookmarkCount: Int?

    /// Records wall-clock listened time (§5). Injected by `AppServices`. Logging is
    /// unconditional and on-device; viewing the stats is free like everything else.
    @ObservationIgnored public var listeningStatsStore: ListeningStatsStore?
    @ObservationIgnored private var listenedAccumulator: TimeInterval = 0
    @ObservationIgnored private var lastListenTick: Date?

    @ObservationIgnored private let engine: AudioEngine
    @ObservationIgnored private let sourceResolver: PlaybackSourceResolver
    @ObservationIgnored private let positionStore: PositionStore
    @ObservationIgnored private let cacheStore: SparseCacheStore
    @ObservationIgnored public var navigationHistory: NavigationHistoryStore
    @ObservationIgnored private let snapshotStore: LastPlaybackSnapshotStore
    @ObservationIgnored private let rateStore: PlaybackRateStore
    @ObservationIgnored private let sleepTimer: SleepTimer
    /// The brief pause before retrying a decoder failure. Kept injectable so
    /// recovery tests can control scheduling without relying on wall-clock time.
    @ObservationIgnored private let decodeRecoveryDelay: @Sendable () async throws -> Void
    @ObservationIgnored private var sleepTask: Task<Void, Never>?
    /// Duration of the sleep-timer fade-out; small in tests.
    @ObservationIgnored public var fadeOutDuration: TimeInterval = 5
    @ObservationIgnored private let eqSettings: EQSettingsStore
    @ObservationIgnored public let eqPresets: EQPresetStore
    @ObservationIgnored private var progressTask: Task<Void, Never>?
    @ObservationIgnored private var lastPeriodicSave = Date.distantPast
    @ObservationIgnored private var currentSessionUpdatedAt: Date?
    /// Limits automatic reloads for AVFoundation's transient "interrupted /
    /// action could not be completed" failures. A user-initiated play resets
    /// this budget; a failed retry falls through to the normal retryable error.
    @ObservationIgnored private var transientRecoveryAttempts = 0
    @ObservationIgnored private var isAutomaticTransientRecovery = false
    /// Where the last automatic reload happened. Playing past it proves the
    /// reload worked and renews the budget for the next outage.
    @ObservationIgnored private var transientRecoveryPosition: TimeInterval?

    /// Streamed audio has run dry and playback will continue by itself. The
    /// session still counts as playing: the listener's button must say Pause.
    public private(set) var isWaitingForAudio = false
    private var isPlayingOrWaiting: Bool { engine.isPlaying || isWaitingForAudio }

    /// Current one-second decode skip attempt, visible without a failure alert.
    /// Zero means the saved audio was dropped and is being downloaded again.
    public private(set) var decodeRecoveryAttempt: Int?
    @ObservationIgnored private var decodeRecoveryAttempts = 0
    @ObservationIgnored private var decodeRecoveryTask: Task<Void, Never>?
    @ObservationIgnored private var decodeRecoveryGeneration = 0
    @ObservationIgnored private var pendingDecodeFailure: AudioEngineIssue?
    @ObservationIgnored private var decodeRecoveryTarget: TimeInterval?
    /// The chapter already given a fresh download, so a recording that is itself
    /// damaged is not downloaded over and over.
    @ObservationIgnored private var freshCopyChapterID: UUID?

    private func cancelDecodeRecovery() {
        decodeRecoveryGeneration += 1
        decodeRecoveryTask?.cancel()
        decodeRecoveryTask = nil
        pendingDecodeFailure = nil
        decodeRecoveryAttempt = nil
        decodeRecoveryAttempts = 0
        decodeRecoveryTarget = nil
        freshCopyChapterID = nil
    }

    /// Last position observed from a healthy engine for the current chapter.
    /// AVPlayer can report zero or an invalid time while failing; retaining the
    /// last confirmed value prevents an error callback from replacing a useful
    /// savepoint with zero.
    @ObservationIgnored private var lastConfirmedPosition: ConfirmedPosition?

    private struct ConfirmedPosition {
        let bookID: UUID
        let chapterID: UUID
        let position: TimeInterval
    }

    /// Whether the engine currently has the presented session's chapter loaded.
    /// Launch restore is presentation-only (`restorePresentedSession` never
    /// touches the engine); the first play/seek entry point loads the engine
    /// lazily at `session.position` via `ensureEngineLoaded()`.
    @ObservationIgnored private var isEngineLoaded = false
    /// Guards against the 1 Hz progress loop overriding an explicit `isPlaying`
    /// toggle before the engine has caught up. Set after `engine.play()` + `mutateSession`;
    /// cleared on the next tick when the engine confirms play state.
    @ObservationIgnored private var suppressNextIsPlayingSync = false
    /// Whether audio was actually playing when the current audio interruption
    /// began. CarPlay navigation prompts, calls, and Siri all arrive as
    /// AVAudioSession interruptions; only the ones that interrupted active
    /// playback may resume automatically when the system says to.
    @ObservationIgnored private var wasPlayingWhenInterruptionBegan = false
    /// De-duplicates concurrent lazy loads (e.g. a double-tapped play button):
    /// every caller awaits the same in-flight load instead of issuing a second.
    @ObservationIgnored private var engineLoadTask: Task<Bool, Never>?

    /// A queued item-change callback may arrive before the end notification,
    /// or vice versa. Keep the pending transition explicit so the second event
    /// completes the same transition instead of starting another load.
    @ObservationIgnored private var pendingQueueItemChange = false
    @ObservationIgnored private var queueTransitionInFlightFor: UUID?

    /// Cancellation token for the active selection so stale requests cannot
    /// overwrite state.
    @ObservationIgnored private var selectionTask: Task<Void, Never>?
    /// Authoritative playback-ownership token. Bumped whenever a new explicit
    /// selection begins, playback pauses/stops, or the session is torn down.
    /// Every asynchronous start/resume/load captures it and revalidates after
    /// each suspension; `Task.isCancelled` alone can race with completion.
    @ObservationIgnored private var playbackGeneration: UInt64 = 0

    /// Generation under which the engine's current item finished loading.
    /// Engine-reported issues are only actionable while it matches the live
    /// generation; otherwise they describe a superseded item.
    @ObservationIgnored private var engineSettledGeneration: UInt64 = 0

    private func owns(_ generation: UInt64) -> Bool {
        generation == playbackGeneration
    }

    /// Invalidates every in-flight start/resume/load and returns the new token.
    @discardableResult
    private func invalidatePlaybackOwnership() -> UInt64 {
        playbackGeneration &+= 1
        // The progress loop is bound to the selection that created it.
        progressTask?.cancel()
        progressTask = nil
        engineLoadTask?.cancel()
        engineLoadTask = nil
        return playbackGeneration
    }

    /// Suppresses the history push for one navigation (used by undo).
    @ObservationIgnored private var suppressNextHistoryPush = false

    @ObservationIgnored private var silenceBoosted = false
    @ObservationIgnored private let isSkipSilenceEnabledKey = AppPreferencesStore.Keys.skipSilenceEnabled
    /// Preference seam for skip-silence, volume normalization, prefetch, and
    /// skip intervals. Tests inject `InMemoryDefaultsStore` so no coordinator
    /// test touches the real preferences domain.
    @ObservationIgnored private let defaults: any DefaultsStoring

    /// Tracks which book's artwork is currently published, so the cover is fetched
    /// once per session load — never per 1s tick — keyed by book id. The concrete
    /// lock-screen artwork lives in the platform `bridge`.
    @ObservationIgnored private var currentArtworkBookID: UUID?
    /// Fetches cover art as raw image bytes; injectable so tests can count fetches
    /// without network. The app injects a provider backed by `ArtworkService`.
    @ObservationIgnored public var artworkProvider: (@MainActor (URL) async -> Data?)?
    /// Synchronous, no-network lookup of an already-cached cover so a book switch
    /// shows the new book's cover immediately instead of a placeholder.
    @ObservationIgnored public var cachedArtworkProvider: (@MainActor (URL) -> Data?)?
    /// Bumped on every artwork selection so late completions can be discarded.
    @ObservationIgnored private var artworkGeneration = 0
    /// Repository-provided source classification, keyed by book id. Injected by
    /// the app; when nil, no chapter is ever treated as a damaged local import.
    @ObservationIgnored public var localSourceContextProvider: (@MainActor (UUID) async -> LocalSourceContext?)?
    @ObservationIgnored public var artworkConsumer: (@MainActor (UUID, Data) -> Void)?

    /// The platform boundary (Now Playing, remote commands, artwork, background
    /// tasks). Injected by the app; unit tests use `NoopPlaybackBridge`.
    @ObservationIgnored private let bridge: PlaybackPlatformBridge

    public init(
        engine: AudioEngine,
        positionStore: PositionStore,
        snapshotStore: LastPlaybackSnapshotStore? = nil,
        rateStore: PlaybackRateStore? = nil,
        sleepTimer: SleepTimer = SleepTimer(),
        cacheStore: SparseCacheStore = AudioCache.shared,
        bridge: PlaybackPlatformBridge? = nil,
        navigationHistoryStore: NavigationHistoryStore? = nil,
        sourceResolver: PlaybackSourceResolver = .system,
        decodeRecoveryDelay: @escaping @Sendable () async throws -> Void = {
            try await Task.sleep(for: .milliseconds(100))
        },
        defaults: any DefaultsStoring = UserDefaults.standard
    ) {
        self.engine = engine
        self.sourceResolver = sourceResolver
        self.positionStore = positionStore
        self.cacheStore = cacheStore
        self.snapshotStore = snapshotStore ?? LastPlaybackSnapshotStore(defaults: defaults)
        self.navigationHistory = navigationHistoryStore ?? NavigationHistoryStore(defaults: defaults)
        self.rateStore = rateStore ?? PlaybackRateStore(defaults: defaults)
        self.sleepTimer = sleepTimer
        self.decodeRecoveryDelay = decodeRecoveryDelay
        self.defaults = defaults
        self.eqSettings = EQSettingsStore(defaults: defaults)
        self.eqPresets = EQPresetStore(defaults: defaults)
        self.bridge = bridge ?? NoopPlaybackBridge()
        self.engine.onPlaybackEnded = { [weak self] in
            Task { @MainActor in
                await self?.advanceAfterChapterEnd()
            }
        }
        self.engine.onPlaybackIssue = { [weak self] issue in
            guard let self else { return }
            self.handleEngineIssue(issue, engineGeneration: self.engineSettledGeneration)
        }
        self.engine.onWaitingForAudio = { [weak self] waiting in
            guard let self, self.isWaitingForAudio != waiting else { return }
            self.isWaitingForAudio = waiting
            self.updateNowPlayingInfo()
        }
        self.engine.onItemChanged = { [weak self] in
            Task { @MainActor in
                await self?.handleItemChanged()
            }
        }
        self.engine.onSilenceChanged = { [weak self] isSilent in
            self?.handleSilenceChanged(isSilent)
        }
        sleepTimer.onFire = { [weak self] in
            self?.handleSleepTimerFired()
        }
        self.engine.configureAudioSession()
        self.bridge.onRemoteCommand = { [weak self] command in
            self?.handleRemoteCommand(command)
        }
        reconfigureSkipIntervals()
        restoreEQ()
    }

    /// Launch restore as a *presentation* concern: rebuilds the paused session
    /// from persisted metadata (reconciled snapshot/SQLite position, resolved
    /// through `resolveResume`) without ever touching the audio engine or the
    /// network. The miniplayer is up the moment the library is loaded; the
    /// engine loads lazily on the first play press (`ensureEngineLoaded`).
    /// Nothing restorable is not an error — no banner, no session.
    public func restorePresentedSession(from books: [BookWithChapters]) async {
        // A user-initiated play always wins over a launch restore: never clobber
        // a session whose engine is already loaded or audibly playing.
        guard !isEngineLoaded, currentSession?.isPlaying != true else { return }
        let row = try? await positionStore.latestPosition()
        // Re-check after the suspension point: a user play may have landed
        // while the row was being read.
        guard !isEngineLoaded, currentSession?.isPlaying != true else { return }
        let latest = Self.preferredPosition(row: row ?? nil, snapshot: snapshotStore.latest())
        guard let latest,
              let book = books.first(where: { $0.book.id == latest.bookID }),
              let target = Self.resolveResume(chapters: book.chapters, saved: latest)
        else { return }
        applyStoredRate(forBookID: book.book.id)
        updateArtwork(for: book.book)
        playbackPhase = .paused
        currentSession = PlaybackSession(
            book: book.book,
            chapters: book.chapters,
            chapter: target.chapter,
            position: target.startTime,
            duration: (latest.chapterID == target.chapter.id ? latest.duration : nil)
                ?? target.chapter.duration,
            isPlaying: false
        )
        currentSessionUpdatedAt = latest.updatedAt
        if let currentSession { resetConfirmedPosition(for: currentSession) }
        isEngineLoaded = false
        updateNowPlayingInfo()
    }

    /// Loads the engine for the presented session at `session.position` if it
    /// is not already loaded. Concurrent callers share one in-flight load. On
    /// failure the session is retained (the miniplayer must not vanish) and
    /// `playbackError` is set so the user can retry.
    @discardableResult
    private func ensureEngineLoaded(generation: UInt64) async -> Bool {
        guard owns(generation) else { return false }
        if isEngineLoaded { return true }
        if let engineLoadTask {
            let loaded = await engineLoadTask.value
            return loaded && owns(generation)
        }
        let task = Task { @MainActor [weak self] in
            let loaded = await self?.loadEngineForPresentedSession(generation: generation) ?? false
            // Clear on completion, in the same main-actor turn that publishes
            // the failure, so an immediate retry never joins a finished task.
            self?.engineLoadTask = nil
            return loaded
        }
        engineLoadTask = task
        let loaded = await task.value
        return loaded && owns(generation)
    }

    private func loadEngineForPresentedSession(generation: UInt64) async -> Bool {
        guard owns(generation), let session = currentSession else { return false }
        guard let source = await playbackSource(for: session.chapter) else {
            guard owns(generation) else { return false }
            let failure = await playbackFailure(forUnplayable: session.chapter)
            guard owns(generation) else { return false }
            playbackError = failure.message
            playbackPhase = .failed(failure)
            return false
        }
        guard !Task.isCancelled, owns(generation) else { return false }
        do {
            configureReadWithAIVoice(for: session.book.id)
            // `session.position` is chapter-relative; for a single-file,
            // multi-chapter local book every chapter shares one URL, so the
            // real seek target within that file is the chapter's own
            // absolute offset plus the relative position (see the identical
            // `chapter.startTime +` in `loadChapter` and `selectAndPlay`'s
            // Task body below — this was the one call site missing it,
            // which always seeked to the start of the underlying file
            // instead of the resumed chapter).
            do {
                try await engine.load(url: source.url, startTime: session.chapter.startTime + session.position, lease: source.lease)
            } catch AudioEngineError.unplayableAudio where source.url.isFileURL && session.chapter.remoteURL != nil && session.chapter.remoteURL != source.url {
                // A fully downloaded chapter is a local cache file; the engine supplies its MIME type.
                // A truncated or corrupt completed cache entry must not make a
                // chapter permanently unplayable; stream the canonical URL instead.
                guard let remote = session.chapter.remoteURL else { throw AudioEngineError.unplayableAudio }
                try await engine.load(url: remote, startTime: session.chapter.startTime + session.position)
            }
            guard !Task.isCancelled, owns(generation),
                  currentSession?.book.id == session.book.id,
                  currentSession?.chapter.id == session.chapter.id else { return false }
            applyStoredRate(forBookID: session.book.id)
            guard decodeRecoveryTask == nil else { return false }
            isEngineLoaded = true
            engineSettledGeneration = playbackGeneration
            let bwc = BookWithChapters(book: session.book, chapters: session.chapters)
            prefetchNextChapter(from: bwc, currentChapter: session.chapter)
            await preloadImmediateNextChapter(in: session, generation: generation)
            return owns(generation)
        } catch {
            guard owns(generation) else { return false }
            if case .decodeFailed = AudioEngineIssue.playbackFailure(error, fallback: error.localizedDescription) {
                handleEngineIssue(.playbackFailure(error, fallback: error.localizedDescription))
                return false
            }
            playbackError = error.localizedDescription
            playbackPhase = .failed(PlaybackFailure(
                message: error.localizedDescription,
                isRetryable: true
            ))
            isEngineLoaded = false
            return false
        }
    }

    // MARK: - Selection (S1 — deterministic, latest-request-wins)

    /// Time-validation helper: rejects NaN, infinity, and negative values.
    private func validTime(_ value: TimeInterval?) -> TimeInterval? {
        guard let value,
              value.isFinite,
              value >= 0 else {
            return nil
        }
        return value
    }

    private struct PlaybackSource {
        let url: URL
        /// Non-nil for a security-scoped local file; ownership moves to the engine.
        let lease: PlaybackLease?
    }

    /// Local-only imports recover by reselecting the file; anything else keeps
    /// the generic message.
    private func playbackFailure(forUnplayable chapter: Chapter?) async -> PlaybackFailure {
        if let chapter, chapter.remoteURL == nil, chapter.localBookmark != nil || chapter.localURL != nil {
            return PlaybackFailure(message: LocalPlaybackUnavailable.message, isRetryable: false, needsReselect: true)
        }
        if let chapter {
            if await isUnboundLocalImport(chapter) {
                return PlaybackFailure(
                    message: LocalPlaybackUnavailable.reconnectMessage, isRetryable: false, needsReconnect: true
                )
            }
            return PlaybackFailure(message: LocalPlaybackUnavailable.remoteSourceMessage, isRetryable: false)
        }
        let message = AudioEngineError.missingPlayableURL.localizedDescription
        return PlaybackFailure(message: message, isRetryable: false)
    }

    /// True for a chapter of a local import that has no local binding, even if
    /// a legacy mislabeled remote placeholder is present. Remote books are
    /// never classified here.
    private func isUnboundLocalImport(_ chapter: Chapter) async -> Bool {
        guard chapter.localURL == nil, chapter.localBookmark == nil,
              let provider = localSourceContextProvider,
              let context = await provider(chapter.bookID) else { return false }
        return context.isLocalImport
    }

    /// Copies newly hydrated chapter durations into the live session without
    /// touching the engine or the current position. The remaining-time label
    /// and chapter list update in place.
    public func applyHydratedDurations(_ fresh: BookWithChapters) {
        guard let session = currentSession, session.book.id == fresh.book.id else { return }
        let durations = Dictionary(
            uniqueKeysWithValues: fresh.chapters.compactMap { chapter in
                chapter.duration.map { (chapter.id, $0) }
            }
        )
        guard !durations.isEmpty else { return }
        mutateSession { live in
            for index in live.chapters.indices {
                if live.chapters[index].duration == nil,
                   let duration = durations[live.chapters[index].id] {
                    live.chapters[index].duration = duration
                }
            }
            if live.duration == nil, let duration = durations[live.chapter.id] {
                live.duration = duration
            }
        }
    }

    /// Re-seats the active session on freshly repaired chapters. Only a
    /// not-yet-loaded session for the same book is touched, at the same
    /// chapter ID and chapter-relative position; playback stays paused until
    /// the user presses Play/Retry. Returns false (no change) otherwise, so a
    /// late repair completion never replaces an unrelated session.
    @discardableResult
    public func reloadSessionAfterRepair(_ fresh: BookWithChapters) -> Bool {
        guard let session = currentSession, session.book.id == fresh.book.id, !isEngineLoaded,
              let chapter = fresh.chapters.first(where: { $0.id == session.chapter.id }) else { return false }
        currentSession = PlaybackSession(
            book: fresh.book, chapters: fresh.chapters, chapter: chapter,
            position: session.position, duration: chapter.duration ?? session.duration, isPlaying: false
        )
        playbackError = nil
        playbackPhase = .paused
        return true
    }

    /// A playable URL for `chapter`, or nil for every local-only failure
    /// (stale, denied, missing, unreadable) so nothing reaches the engine.
    private func playbackSource(for chapter: Chapter) async -> PlaybackSource? {
        if await isUnboundLocalImport(chapter) { return nil }
        switch sourceResolver.resolve(chapter) {
        case .playableLocal(let url, let lease):
            return PlaybackSource(url: url, lease: lease)
        case .remoteFallback(let url):
            guard RemoteAudioURL.isCacheable(url) else { return PlaybackSource(url: url, lease: nil) }
            let key = AudioCache.key(for: url)
            if let cached = await cacheStore.completeFileURL(for: key) {
                return PlaybackSource(url: cached, lease: nil)
            }
            return PlaybackSource(url: url, lease: nil)
        case .staleBookmark, .scopeDenied, .missingFile, .unreadableFile:
            return nil
        }
    }

    /// Records the current session to the navigation history so accidental
    /// book/chapter switches can be undone. Called before every navigation.
    public func pushNavigationHistory() {
        guard !suppressNextHistoryPush else { suppressNextHistoryPush = false; return }
        guard let session = currentSession, isEngineLoaded else { return }
        let record = NavigationRecord(
            bookID: session.book.id,
            chapterID: session.chapter.id,
            position: relativeEngineTime(for: session),
            duration: session.duration,
            recordedAt: Date()
        )
        navigationHistory.push(record)
    }

    /// Undoes the most recent navigation by restoring the previous session.
    /// Returns true if there was a session to restore.
    @discardableResult
    public func undoLastNavigation(from books: [BookWithChapters]) -> Bool {
        guard let record = navigationHistory.pop(),
              let book = books.first(where: { $0.book.id == record.bookID }),
              let chapter = book.chapters.first(where: { $0.id == record.chapterID })
                  ?? book.chapters.first else { return false }
        suppressNextHistoryPush = true
        selectAndPlay(book, chapter: chapter)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            await self?.seek(to: record.position)
        }
        return true
    }

    /// Synchronous entry point that owns cancellation. This is the recommended
    /// call site for all new selection callers (book tap, chapter pick, etc.).
    public func selectAndPlay(
        _ book: BookWithChapters,
        chapter requestedChapter: Chapter? = nil
    ) {
        let wasRecovering = decodeRecoveryTask != nil
        cancelDecodeRecovery()
        pushNavigationHistory()
        if !wasRecovering && isPreparingSameSelection(book: book, chapter: requestedChapter) {
            return
        }

        selectionTask?.cancel()
        let generation = invalidatePlaybackOwnership()

        selectionTask = Task { [weak self] in
            await self?.performSelection(book, chapter: requestedChapter, generation: generation)
        }
    }

    private func isPreparingSameSelection(
        book: BookWithChapters,
        chapter requestedChapter: Chapter?
    ) -> Bool {
        guard playbackPhase == .preparing,
              let session = currentSession,
              session.book.id == book.book.id else { return false }
        if let requestedChapter {
            return session.chapter.id == requestedChapter.id
        }
        return true
    }

    /// The async body of a selection. Resolves position, publishes the preparing
    /// session immediately, then loads the engine with request-token checks.
    private func performSelection(
        _ book: BookWithChapters,
        chapter requestedChapter: Chapter?,
        generation: UInt64
    ) async {
        // 1. Resolve chapter + position synchronously where possible.
        let startTime: TimeInterval
        let savedDuration: TimeInterval?
        var targetChapter: Chapter

        if let requestedChapter {
            targetChapter = requestedChapter
            let row = try? await positionStore.position(
                for: book.book.id, chapterID: requestedChapter.id
            )
            guard !Task.isCancelled, owns(generation) else { return }
            let snapshot = snapshotStore.position(forBookID: book.book.id)
                .flatMap { $0.chapterID == requestedChapter.id ? $0 : nil }
            let saved = Self.preferredPosition(row: row ?? nil, snapshot: snapshot)
            guard let target = Self.resolveResume(
                chapters: [requestedChapter], saved: saved
            ) else { return }
            startTime = target.startTime
            savedDuration = saved?.chapterID == target.chapter.id ? saved?.duration : nil
        } else {
            targetChapter = book.chapters.first!
            let row = try? await positionStore.latestPosition(forBookID: book.book.id)
            guard !Task.isCancelled, owns(generation) else { return }
            let saved = Self.preferredPosition(
                row: row ?? nil,
                snapshot: snapshotStore.position(forBookID: book.book.id)
            )
            guard let target = Self.resolveResume(
                chapters: book.chapters, saved: saved
            ) else { return }
            targetChapter = target.chapter
            startTime = target.startTime
            savedDuration = saved?.chapterID == target.chapter.id ? saved?.duration : nil
        }

        // Recheck after potentially async position lookup.
        guard !Task.isCancelled, owns(generation) else { return }

        // 2. Publish preparing session *before* engine load.
        // The chapter's own known duration always wins over a saved value —
        // `savedDuration` exists for remote per-file chapters whose duration
        // isn't known until the file is actually probed; a local chapter's
        // duration is already authoritative (parsed from the chapter-marker
        // file), so trusting a stale saved value over it risked showing the
        // wrong chapter's remaining time after a race between overlapping
        // navigation/save operations.
        let duration = validTime(targetChapter.duration ?? savedDuration)
        await prepareForPausedPresentation()
        guard !Task.isCancelled, owns(generation) else { return }
        applyStoredRate(forBookID: book.book.id)
        updateArtwork(for: book.book)
        currentSession = PlaybackSession(
            book: book.book,
            chapters: book.chapters,
            chapter: targetChapter,
            position: startTime,
            duration: duration,
            isPlaying: false
        )
        currentSessionUpdatedAt = Date()
        if let currentSession { resetConfirmedPosition(for: currentSession) }
        playbackError = nil
        playbackPhase = .preparing

        // 3. Load the engine.
        guard let source = await playbackSource(for: targetChapter) else {
            guard owns(generation) else { return }
            let failure = await playbackFailure(forUnplayable: targetChapter)
            playbackError = failure.message
            playbackPhase = .failed(failure)
            return
        }

        do {
            configureReadWithAIVoice(for: book.book.id)
            try await engine.load(url: source.url, startTime: targetChapter.startTime + startTime, lease: source.lease)
            guard !Task.isCancelled, owns(generation) else { return }
            guard decodeRecoveryTask == nil else { return }
            isEngineLoaded = true
            engineSettledGeneration = playbackGeneration
            applyStoredRate(forBookID: book.book.id)
            engine.play()

            guard !Task.isCancelled, owns(generation) else { return }
            mutateSession {
                $0.isPlaying = true
                if !usesSharedAudioAsset(in: book, for: targetChapter),
                   let engDuration = validTime(engine.duration) {
                    $0.duration = engDuration
                }
            }
            playhead = max(0, (validTime(engine.currentTime) ?? targetChapter.startTime + startTime) - targetChapter.startTime)
            // `duration` is the value available before the engine opened the
            // item.  Text chapters discover their duration during `load`, so
            // retaining a saved duration here can make a newly opened chapter
            // appear complete until the first progress tick.
            playheadDuration = currentSession.flatMap(\.duration) ?? validTime(engine.duration)
            playbackPhase = .playing
            startProgressLoop()
            updateNowPlayingInfo()
            prefetchNextChapter(from: book, currentChapter: targetChapter)
            let nextIndex = chapterIndex(in: book, for: targetChapter) + 1
            if !usesSharedAudioAsset(in: book, for: targetChapter),
               book.chapters.indices.contains(nextIndex),
               let nextURL = await playbackSource(for: book.chapters[nextIndex]),
               owns(generation) {
                engine.preloadNext(url: nextURL.url, lease: nextURL.lease)
            }
        } catch is CancellationError {
            return
        } catch {
            guard owns(generation) else { return }
            if case .decodeFailed = AudioEngineIssue.playbackFailure(error, fallback: error.localizedDescription) {
                handleEngineIssue(.playbackFailure(error, fallback: error.localizedDescription))
                return
            }
            playbackError = error.localizedDescription
            playbackPhase = .failed(PlaybackFailure(
                message: error.localizedDescription,
                isRetryable: true
            ))
            isEngineLoaded = false
        }
    }

    /// Replays every UserDefaults snapshot into SQLite (launch reconcile). LWW on
    /// `updatedAt`, with the durable-store tie-break: for the same (book, chapter)
    /// a snapshot more than 2 s ahead of the row wins even when the row's
    /// timestamp is newer — a lost SQLite write is exactly what this defends
    /// against. FK failures (book since deleted) are skipped silently.
    public func reconcileSnapshots() async {
        for snapshot in snapshotStore.all() {
            do {
                let row = try await positionStore.position(
                    for: snapshot.bookID, chapterID: snapshot.chapterID
                )
                if Self.snapshotWins(row: row, snapshot: snapshot) {
                    try await positionStore.save(snapshot)
                }
            } catch {
                _ = handleStalePositionWrite(error, snapshot)
                continue
            }
        }
    }

    /// Classifies a position-write failure. For a stale (book, chapter) reference
    /// it clears only the matching snapshot and, if the live session references
    /// those exact IDs, tears it down silently. Returns false for any other error
    /// so callers keep surfacing it.
    @discardableResult
    private func handleStalePositionWrite(_ error: Error, _ position: PlaybackPosition) -> Bool {
        guard let stale = error as? StalePlaybackReferenceError else { return false }
        if let snapshot = snapshotStore.position(forBookID: stale.bookID),
           snapshot.chapterID == stale.chapterID {
            snapshotStore.clear(bookID: stale.bookID)
        }
        if let session = currentSession,
           session.book.id == stale.bookID,
           session.chapter.id == stale.chapterID {
            stopPlayback(forDeletedBook: stale.bookID)
            playbackError = nil
        }
        return true
    }

    /// Whether `remote` represents the same or greater progress through
    /// `chapters` as `local`, for the same book — chapter order first,
    /// position within the chapter as the tie-break (mirrors `snapshotWins`'s
    /// epsilon). A sync "touch" that bumps an old chapter's row's timestamp
    /// must never be mistaken for forward progress. When the two positions
    /// are for different books, or either chapter can't be resolved in
    /// `chapters`, this returns `true` and defers entirely to the caller's
    /// own (e.g. timestamp-based) policy.
    public static func hasProgressAtLeast(
        _ remote: PlaybackPosition,
        asFarAs local: PlaybackPosition,
        chapters: [Chapter]
    ) -> Bool {
        BookProgressResolver.compare(remote, to: local, in: chapters) != .behind
    }

    /// Pure tie-break between a SQLite row and a UserDefaults snapshot for the
    /// same (book, chapter): the snapshot wins on newer timestamp, or whenever it
    /// is more than 2 s ahead of the row.
    public static func snapshotWins(row: PlaybackPosition?, snapshot: PlaybackPosition) -> Bool {
        guard let row else { return true }
        if snapshot.updatedAt > row.updatedAt { return true }
        return snapshot.position > row.position + 2
    }

    /// Merges the SQLite row and the snapshot for restore/resume: same
    /// (book, chapter) uses the tie-break; otherwise the newer of the two.
    public static func preferredPosition(
        row: PlaybackPosition?,
        snapshot: PlaybackPosition?
    ) -> PlaybackPosition? {
        switch (row, snapshot) {
        case (nil, nil): return nil
        case (let row?, nil): return row
        case (nil, let snapshot?): return snapshot
        case (let row?, let snapshot?):
            if row.bookID == snapshot.bookID && row.chapterID == snapshot.chapterID {
                return Self.snapshotWins(row: row, snapshot: snapshot) ? snapshot : row
            }
            return snapshot.updatedAt > row.updatedAt ? snapshot : row
        }
    }

    /// The phone's furthest valid saved point for a book: every durable row,
    /// the in-process snapshot, and an optional live point, merged by book order.
    public func effectiveFurthestSavedPosition(
        for book: BookWithChapters,
        including live: PlaybackPosition? = nil
    ) async -> PlaybackPosition? {
        let stored = (try? await positionStore.positions(forBookID: book.book.id)) ?? []
        let candidates = stored + [snapshotStore.position(forBookID: book.book.id), live].compactMap { $0 }
        return BookProgressResolver.furthest(candidates, in: book.chapters)
    }

    public func present(_ book: BookWithChapters, chapter requestedChapter: Chapter? = nil) async {
        pushNavigationHistory()
        guard let target = await presentationTarget(for: book, chapter: requestedChapter) else { return }

        await prepareForPausedPresentation()
        applyStoredRate(forBookID: book.book.id)
        updateArtwork(for: book.book)
        playbackError = nil
        playbackPhase = .paused
        currentSession = PlaybackSession(
            book: book.book,
            chapters: book.chapters,
            chapter: target.chapter,
            position: target.startTime,
            duration: target.chapter.duration ?? target.savedDuration,
            isPlaying: false
        )
        currentSessionUpdatedAt = Date()
        if let currentSession { resetConfirmedPosition(for: currentSession) }
        // A presented session is intentionally unloaded until the user taps
        // Play. Its scrubber must still show this chapter's saved offset, not
        // the globally published position/duration from the book that was
        // playing immediately beforehand. This was especially visible for
        // Read with AI PDFs as a false 100% progress bar before first play.
        playhead = target.startTime
        playheadDuration = validTime(target.chapter.duration ?? target.savedDuration)
        isEngineLoaded = false
        updateNowPlayingInfo()
    }

    public func play(_ book: BookWithChapters, chapter requestedChapter: Chapter? = nil) async {
        cancelDecodeRecovery()
        let generation = invalidatePlaybackOwnership()
        if !isAutomaticTransientRecovery {
            transientRecoveryAttempts = 0
            transientRecoveryPosition = nil
        }
        guard let target = await presentationTarget(for: book, chapter: requestedChapter),
              owns(generation) else { return }
        let chapter = target.chapter
        let startTime = target.startTime

        // Publish preparing session *before* engine load.
        await prepareForPausedPresentation()
        guard !Task.isCancelled, owns(generation) else { return }
        applyStoredRate(forBookID: book.book.id)
        updateArtwork(for: book.book)
        playbackError = nil
        playbackPhase = .preparing
        currentSession = PlaybackSession(
            book: book.book,
            chapters: book.chapters,
            chapter: chapter,
            position: startTime,
            duration: chapter.duration ?? target.savedDuration,
            isPlaying: false
        )
        currentSessionUpdatedAt = Date()
        if let currentSession { resetConfirmedPosition(for: currentSession) }
        playhead = startTime
        playheadDuration = validTime(chapter.duration ?? target.savedDuration)

        guard let source = await playbackSource(for: chapter) else {
            guard owns(generation) else { return }
            let failure = await playbackFailure(forUnplayable: chapter)
            guard owns(generation) else { return }
            playbackError = failure.message
            playbackPhase = .failed(failure)
            return
        }

        do {
            configureReadWithAIVoice(for: book.book.id)
            // `startTime` here is chapter-relative (see the identical
            // comment in `loadEngineForPresentedSession`) — this call site
            // (direct chapter-tap, `ChaptersView`) was missing the
            // `chapter.startTime +` every other `engine.load` call already
            // has, so tapping any chapter but the first in a single-file
            // local book always seeked to the start of the underlying file.
            try await engine.load(url: source.url, startTime: chapter.startTime + startTime, lease: source.lease)
            guard !Task.isCancelled, owns(generation) else { return }
            guard decodeRecoveryTask == nil else { return }
            isEngineLoaded = true
            engineSettledGeneration = playbackGeneration
            applyStoredRate(forBookID: book.book.id)
            engine.play()

            mutateSession {
                $0.isPlaying = true
                if !usesSharedAudioAsset(in: book, for: chapter),
                   let engDuration = validTime(engine.duration) {
                    $0.duration = engDuration
                }
            }
            if let currentSession {
                playhead = relativeEngineTime(for: currentSession)
            } else {
                playhead = startTime
            }
            playheadDuration = validTime(chapter.duration) ?? validTime(engine.duration)
            playbackPhase = .playing

            startProgressLoop()
            updateNowPlayingInfo()

            // Warm the streaming cache for the next chapter in the background
            prefetchNextChapter(from: book, currentChapter: chapter)

            // Preload the next chapter for near-gapless
            let nextIndex = chapterIndex(in: book, for: chapter) + 1
            if !usesSharedAudioAsset(in: book, for: chapter),
               book.chapters.indices.contains(nextIndex),
               let nextURL = await playbackSource(for: book.chapters[nextIndex]),
               owns(generation) {
                engine.preloadNext(url: nextURL.url, lease: nextURL.lease)
            }
        } catch is CancellationError {
            return
        } catch {
            guard owns(generation) else { return }
            isEngineLoaded = false
            if case .decodeFailed = AudioEngineIssue.playbackFailure(error, fallback: error.localizedDescription) {
                handleEngineIssue(.playbackFailure(error, fallback: error.localizedDescription))
                return
            }
            playbackError = error.localizedDescription
            playbackPhase = .failed(PlaybackFailure(
                message: error.localizedDescription,
                isRetryable: true
            ))
        }
    }

    private struct PresentationTarget {
        let chapter: Chapter
        let startTime: TimeInterval
        let savedDuration: TimeInterval?
    }

    private func presentationTarget(
        for book: BookWithChapters,
        chapter requestedChapter: Chapter?
    ) async -> PresentationTarget? {
        if let requestedChapter {
            let row = try? await positionStore.position(for: book.book.id, chapterID: requestedChapter.id)
            let snapshot = snapshotStore.position(forBookID: book.book.id)
                .flatMap { $0.chapterID == requestedChapter.id ? $0 : nil }
            let saved = Self.preferredPosition(row: row ?? nil, snapshot: snapshot)
            guard let target = Self.resolveResume(chapters: [requestedChapter], saved: saved) else { return nil }
            return PresentationTarget(
                chapter: target.chapter,
                startTime: target.startTime,
                savedDuration: saved?.chapterID == target.chapter.id ? saved?.duration : nil
            )
        }

        let row = try? await positionStore.latestPosition(forBookID: book.book.id)
        let saved = Self.preferredPosition(
            row: row ?? nil,
            snapshot: snapshotStore.position(forBookID: book.book.id)
        )
        guard let target = Self.resolveResume(chapters: book.chapters, saved: saved) else { return nil }
        return PresentationTarget(
            chapter: target.chapter,
            startTime: target.startTime,
            savedDuration: saved?.chapterID == target.chapter.id ? saved?.duration : nil
        )
    }

    private func prepareForPausedPresentation() async {
        cancelDecodeRecovery()
        engineLoadTask?.cancel()
        engineLoadTask = nil
        progressTask?.cancel()
        progressTask = nil
        resetSilenceBoost()

        if let bookID = currentSession?.book.id {
            flushListening(bookID: bookID)
        }
        lastListenTick = nil

        if isEngineLoaded {
            saveCurrentSnapshot()
            if isPlayingOrWaiting {
                engine.pause()
            }
            await persistCurrentPosition(reason: .pause)
        } else if isPlayingOrWaiting {
            engine.pause()
        }

        isEngineLoaded = false
    }

    private func chapterIndex(in book: BookWithChapters, for chapter: Chapter) -> Int {
        book.chapters.firstIndex { $0.id == chapter.id } ?? 0
    }

    private func relativeEngineTime(for session: PlaybackSession) -> TimeInterval {
        max(0, (validTime(engine.currentTime) ?? session.position) - session.chapter.startTime)
    }

    private func usesSharedAudioAsset(in book: BookWithChapters, for chapter: Chapter) -> Bool {
        guard let currentURL = chapter.resolvedPlayableURL() else { return false }
        return book.chapters.contains { candidate in
            candidate.id != chapter.id && candidate.resolvedPlayableURL() == currentURL
        }
    }

    // MARK: - Resume resolution (Phase 1, FREE)

    /// The chapter + offset a book should resume at. Pure result type so the
    /// resolver can be unit-tested with zero I/O (cf. `startDecision`).
    public struct ResumeTarget: Equatable {
        public let chapter: Chapter
        public let startTime: TimeInterval
    }

    /// Pure resume resolver. Given a book's chapters and the last saved position,
    /// decides which chapter to open and at what offset. Never touches the engine
    /// or the store, so every rule is directly assertable.
    public static func resolveResume(
        chapters: [Chapter],
        saved: PlaybackPosition?,
        startFloor: TimeInterval = 5,
        endEpsilon: TimeInterval = 5
    ) -> ResumeTarget? {
        guard let first = chapters.first else { return nil }

        guard let saved,
              let savedIndex = chapters.firstIndex(where: { $0.id == saved.chapterID }) else {
            return ResumeTarget(chapter: first, startTime: 0)
        }

        let chapter = chapters[savedIndex]
        let duration = saved.duration ?? chapter.duration
        let isFinished = saved.isFinished
            || (duration.map { $0 > 0 && saved.position >= $0 - endEpsilon } ?? false)

        if isFinished {
            let nextIndex = savedIndex + 1
            if chapters.indices.contains(nextIndex) {
                return ResumeTarget(chapter: chapters[nextIndex], startTime: 0)
            }
            return ResumeTarget(chapter: first, startTime: 0)
        }

        if saved.position < startFloor {
            return ResumeTarget(chapter: chapter, startTime: 0)
        }

        return ResumeTarget(chapter: chapter, startTime: saved.position)
    }

    /// Marks every chapter in a book finished or unfinished for accessibility
    /// actions and other system surfaces that cannot present the player first.
    public func setBookFinished(_ book: BookWithChapters, finished: Bool) async {
        for chapter in book.chapters {
            let existing: PlaybackPosition? = try? await positionStore.position(for: book.book.id, chapterID: chapter.id)
            guard finished || existing != nil else { continue }
            let updated = PlaybackPosition(
                id: existing?.id ?? UUID(),
                bookID: book.book.id,
                chapterID: chapter.id,
                position: finished ? (existing?.duration ?? chapter.duration ?? 0) : (existing?.position ?? 0),
                duration: existing?.duration ?? chapter.duration,
                updatedAt: Date(),
                isFinished: finished
            )
            do { try await positionStore.save(updated) } catch { handleStalePositionWrite(error, updated) }
        }
    }

    /// Starts the already-presented session without resolving a new saved position.
    /// Safe for CarPlay, lock-screen, and intent "play" commands: if playback is
    /// already active, this is a no-op rather than a pause toggle.
    public func resumeCurrentSession() {
        guard currentSession != nil, !isPlayingOrWaiting else { return }
        resume()
    }

    public func togglePlayPause() {
        if decodeRecoveryTask != nil { pause(); return }
        if case .failed = playbackPhase { cancelDecodeRecovery() }
        guard currentSession != nil else { return }
        if isPlayingOrWaiting {
            pause()
            return
        }
        let generation = playbackGeneration
        Task { @MainActor in
            playbackPhase = .preparing
            guard await ensureEngineLoaded(generation: generation), owns(generation) else { return }
            engine.play()
            mutateSession { $0.isPlaying = true }
            suppressNextIsPlayingSync = true
            playbackPhase = .playing
            startProgressLoop()
            updateNowPlayingInfo()
        }
    }

    /// Retries the current chapter at the last confirmed position after a
    /// stream/decode failure. The snapshot is written before the new load so a
    /// second failure or process termination still has the same recovery point.
    public func retryPlayback() {
        guard let session = currentSession else { return }
        let book = BookWithChapters(book: session.book, chapters: session.chapters)
        let chapter = session.chapter
        let position = confirmedPosition(for: session)
        snapshotStore.save(PlaybackPosition(
            bookID: session.book.id,
            chapterID: chapter.id,
            position: position,
            duration: session.duration,
            updatedAt: Date(),
            isFinished: false
        ))
        selectAndPlay(book, chapter: chapter)
    }

    public func pause() {
        cancelDecodeRecovery()
        // An explicit pause supersedes any automatic resume the interruption
        // system might request when its notification ends.
        wasPlayingWhenInterruptionBegan = false
        invalidatePlaybackOwnership()
        guard currentSession != nil else { return }
        if let bookID = currentSession?.book.id {
            flushListening(bookID: bookID)
        }
        lastListenTick = nil
        resetSilenceBoost()
        saveCurrentSnapshot()
        engine.pause()
        mutateSession {
            if isEngineLoaded, engine.isReady {
                $0.position = relativeEngineTime(for: $0)
            }
            $0.isPlaying = false
        }
        playbackPhase = .paused
        bridge.runWithBackgroundTask { [weak self] in
            await self?.persistCurrentPosition(reason: .pause)
        }
        updateNowPlayingInfo(paused: true)
    }

    /// Applies both halves of a book's Read with AI voice choice. The
    /// preference is device-local; the language ensures an automatic choice
    /// matches the book instead of the interface language.
    private func configureReadWithAIVoice(for bookID: UUID) {
        engine.setReadWithAIVoicePreference(ReadWithAIVoicePreferences.preference(for: bookID))
        engine.setReadWithAILanguage(ReadWithAIVoicePreferences.language(for: bookID))
    }

    /// Persists a language discovered after import and updates the active
    /// engine. When narration is already running, the remainder is recreated
    /// with the matching voice instead of waiting for the next book open.
    public func adoptReadWithAILanguage(_ language: String, for bookID: UUID) {
        guard ReadWithAIVoicePreferences.language(for: bookID) == nil else { return }
        let loadedLanguage = engine.readWithAILanguage.flatMap(ReadWithAILanguage.canonicalCode)
        let adoptedLanguage = ReadWithAILanguage.canonicalCode(language)
        ReadWithAIVoicePreferences.setLanguage(language, for: bookID)
        guard currentSession?.book.id == bookID,
              loadedLanguage != adoptedLanguage else { return }
        selectReadWithAIVoice(ReadWithAIVoicePreferences.preference(for: bookID), for: bookID)
    }

    public func selectReadWithAIVoice(_ preference: ReadWithAIVoicePreference, for bookID: UUID) {
        ReadWithAIVoicePreferences.set(preference, for: bookID)
        guard currentSession?.book.id == bookID else { return }

        let wasPlaying = engine.isPlaying
        if wasPlaying { pause() }
        engine.setReadWithAIVoicePreference(preference)
        engine.setReadWithAILanguage(ReadWithAIVoicePreferences.language(for: bookID))
        guard wasPlaying, engine.restartReadWithAIVoice() else { return }

        mutateSession {
            $0.position = relativeEngineTime(for: $0)
            $0.isPlaying = true
        }
        suppressNextIsPlayingSync = true
        playbackPhase = .playing
        startProgressLoop()
        updateNowPlayingInfo()
    }

    public func seek(to position: TimeInterval) async {
        cancelDecodeRecovery()
        guard let session = currentSession else { return }
        resetSilenceBoost()

        let duration =
            validTime(playheadDuration) ??
            validTime(engine.duration) ??
            validTime(session.duration)

        let clamped = PlaybackMath.clampedPosition(
            validTime(position) ?? 0,
            duration: duration
        )

        // Publish optimistic playhead before the async engine seek.
        playhead = clamped
        playheadDuration = duration

        if isEngineLoaded {
            await engine.seek(to: session.chapter.startTime + clamped)
        }
        // While unloaded, mutating the session is enough: the lazy engine load
        // starts from `session.position`, so the new offset is picked up there.
        mutateSession {
            $0.position = clamped
            $0.duration = $0.duration
        }
        lastConfirmedPosition = ConfirmedPosition(
            bookID: session.book.id,
            chapterID: session.chapter.id,
            position: clamped
        )
        await persistCurrentPosition(reason: .seek)
        updateNowPlayingInfoIfNeeded(force: true)
    }

    public func skip(by delta: TimeInterval) async {
        guard let session = currentSession else { return }
        let base: TimeInterval = isEngineLoaded
            ? relativeEngineTime(for: session)
            : session.position
        await seek(to: base + delta)
    }

    public func skipToNextChapter() async {
        cancelDecodeRecovery()
        guard let session = currentSession else { return }
        await persistCurrentPosition(reason: .skip)

        let nextIndex = session.chapterIndex + 1
        guard session.chapters.indices.contains(nextIndex) else { return }

        pushNavigationHistory()
        engine.cancelPreload()

        await loadChapter(session.chapters[nextIndex], in: session, startTime: 0, shouldPlay: isPlayingOrWaiting)

        // Set up preload for the chapter after next
        let afterNextIndex = nextIndex + 1
        if session.chapters.indices.contains(afterNextIndex),
           let afterNextURL = await playbackSource(for: session.chapters[afterNextIndex]) {
            engine.preloadNext(url: afterNextURL.url, lease: afterNextURL.lease)
        }
    }

    public func skipToPreviousChapter() async {
        cancelDecodeRecovery()
        guard let session = currentSession else { return }
        if session.position > 8 {
            await seek(to: 0)
            return
        }

        pushNavigationHistory()
        await persistCurrentPosition(reason: .skip)
        let previousIndex = session.chapterIndex - 1
        guard session.chapters.indices.contains(previousIndex) else { return }
        await loadChapter(session.chapters[previousIndex], in: session, startTime: 0, shouldPlay: isPlayingOrWaiting)
    }

    // MARK: - Skip silence (P2-2, Pro)

    private var isSkipSilenceEnabled: Bool {
        defaults.bool(forKey: isSkipSilenceEnabledKey)
    }

    private var isVolumeNormalizationEnabled: Bool {
        defaults.object(forKey: AppPreferencesStore.Keys.volumeNormalizationEnabled) != nil
            ? defaults.bool(forKey: AppPreferencesStore.Keys.volumeNormalizationEnabled)
            : true
    }

    public func setVolumeNormalizationEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: AppPreferencesStore.Keys.volumeNormalizationEnabled)
    }

    private func handleSilenceChanged(_ isSilent: Bool) {
        guard isSkipSilenceEnabled else { return }
        if isSilent && !silenceBoosted {
            silenceBoosted = true
            let boost = min(playbackRate * 1.5, PlaybackRate.maximum)
            engine.setRate(boost)
        } else if !isSilent && silenceBoosted {
            silenceBoosted = false
            engine.setRate(playbackRate)
        }
    }

    private func resetSilenceBoost() {
        silenceBoosted = false
    }

    public func handleScenePhase(_ phase: ScenePhase) {
        if phase == .background {
            if let bookID = currentSession?.book.id {
                flushListening(bookID: bookID)
            }
            lastListenTick = nil
            bridge.runWithBackgroundTask { [weak self] in
                await self?.persistCurrentPosition(reason: .background)
            }
        }
    }

    /// Releases every security-scoped lease the engine holds. Call when the
    /// coordinator is being discarded; `deinit` cannot reach the main-actor engine.
    public func teardown() {
        invalidatePlaybackOwnership()
        selectionTask?.cancel()
        progressTask?.cancel()
        progressTask = nil
        sleepTask?.cancel()
        sleepTask = nil
        engine.pause()
        engine.releasePlaybackLeases()
        isEngineLoaded = false
    }

    /// Stops and tears down the current session when its book is deleted (§6),
    /// and clears the restore snapshot so it can't resurface on next launch.
    public func stopPlayback(forDeletedBook bookID: UUID) {
        guard currentSession?.book.id == bookID else { return }
        cancelDecodeRecovery()
        invalidatePlaybackOwnership()
        selectionTask?.cancel()
        flushListening(bookID: bookID)
        lastListenTick = nil
        resetSilenceBoost()
        engine.pause()
        engine.releasePlaybackLeases()
        progressTask?.cancel()
        progressTask = nil
        currentSession = nil
        isEngineLoaded = false
        playbackPhase = .idle
        currentArtworkBookID = nil
        bridge.setArtwork(nil)
        snapshotStore.clear(bookID: bookID)
        updateNowPlayingInfo()
    }

    // MARK: - Playback speed (P0-1, FREE)

    /// Applies the per-book stored rate to the engine and publishes it. Called
    /// after every `engine.load(...)` and on gapless advance.
    private func applyStoredRate(forBookID bookID: UUID) {
        let rate = rateStore.rate(forBookID: bookID)
        playbackRate = rate
        engine.setRate(rate)
    }

    /// Sets the playback rate for the current book (0.5–3.5×) and remembers it.
    public func setPlaybackRate(_ rate: Float) {
        let clamped = PlaybackRate.clamp(rate)
        playbackRate = clamped
        resetSilenceBoost()
        engine.setRate(clamped)
        if let bookID = currentSession?.book.id {
            rateStore.setRate(clamped, forBookID: bookID)
        }
        updateNowPlayingInfo()
    }

    // MARK: - Skip intervals (P1-1, FREE)

    /// Symbol-backed skip values (back/forward). The SF-Symbol *names* for these
    /// live in the app layer (`SkipSymbol`), since resolving them needs UIKit.
    public static let allowedSkipBackValues: [Int] = [10, 15, 30, 45, 60]
    public static let allowedSkipForwardValues: [Int] = [15, 30, 45, 60, 90]

    /// The stored skip-backward interval (seconds), defaulting to 15.
    public var resolvedSkipBackwardInterval: Int {
        let v = defaults.object(forKey: AppPreferencesStore.Keys.skipBackInterval) != nil
            ? defaults.integer(forKey: AppPreferencesStore.Keys.skipBackInterval)
            : 15
        return v > 0 ? v : 15
    }

    /// The stored skip-forward interval (seconds), defaulting to 30.
    public var resolvedSkipForwardInterval: Int {
        let v = defaults.object(forKey: AppPreferencesStore.Keys.skipForwardInterval) != nil
            ? defaults.integer(forKey: AppPreferencesStore.Keys.skipForwardInterval)
            : 30
        return v > 0 ? v : 30
    }

    /// Re-reads the stored skip values and pushes them to the platform bridge so
    /// the lock-screen skip intervals change immediately without re-registration.
    public func reconfigureSkipIntervals() {
        bridge.setSkipIntervals(
            backward: resolvedSkipBackwardInterval,
            forward: resolvedSkipForwardInterval
        )
    }

    // MARK: - Lock-screen artwork (P0-4, FREE)

    /// Populates `currentArtwork` once per book. Sets a bundled fallback
    /// immediately (so the lock screen is never blank), then, if the book has a
    /// cover URL, fetches the real cover once and re-emits the Now Playing dict.
    /// Never fetches per tick — `updateNowPlayingInfo()` only reads the cache.
    private func updateArtwork(for book: Book) {
        guard currentArtworkBookID != book.id else { return }
        currentArtworkBookID = book.id
        artworkGeneration += 1
        let generation = artworkGeneration
        // Drop the previous book's image right away; a cached cover (below) or the
        // neutral fallback replaces it, never the old book's cover.
        bridge.setArtwork(nil)

        guard let coverURL = book.coverURL else { return }
        if let cached = cachedArtworkProvider?(coverURL) {
            bridge.setArtwork(cached)
            artworkConsumer?(book.id, cached)
            return
        }
        guard let provider = artworkProvider else { return }
        Task { [weak self] in
            let data = await provider(coverURL)
            guard let self, let data,
                  self.currentArtworkBookID == book.id,
                  self.artworkGeneration == generation else { return }
            self.artworkConsumer?(book.id, data)
            self.bridge.setArtwork(data)
            self.updateNowPlayingInfo()
        }
    }

    // MARK: - Sleep timer (P0-2, FREE)

    /// Arms/cancels the sleep timer. End-of-chapter immediately cancels the
    /// gapless preload so `AVQueuePlayer` cannot advance past the current chapter;
    /// cancelling end-of-chapter re-arms the preload.
    public func setSleepTimer(_ mode: SleepTimer.Mode) {
        let wasEndOfChapter = sleepTimer.mode == .endOfChapter
        sleepTimer.arm(mode)
        sleepMode = mode
        sleepRemaining = sleepTimer.remaining
        updateSleepDisplayMinute()
        let announcement: String
        switch mode {
        case .off:
            announcement = String(localized: "Sleep timer off", bundle: .module)
        case .endOfChapter:
            announcement = String(localized: "Sleep timer set to end of chapter", bundle: .module)
        case .duration(let interval):
            announcement = String(localized: "Sleep timer set for \(Int(interval / 60)) minutes", bundle: .module)
        }
        NotificationCenter.default.post(name: .playbackAccessibilityAnnouncement, object: announcement)

        switch mode {
        case .endOfChapter:
            engine.cancelPreload()
            stopSleepTask()
        case .duration:
            startSleepTask()
        case .off:
            stopSleepTask()
            if wasEndOfChapter, let session = currentSession {
                Task { [weak self] in
                    await self?.preloadImmediateNextChapter(in: session, generation: self?.playbackGeneration ?? 0)
                }
            }
        }
    }

    private func startSleepTask() {
        sleepTask?.cancel()
        sleepTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(0.5))
                guard let self else { return }
                self.sleepTimer.tick()
                self.sleepRemaining = self.sleepTimer.remaining
                self.updateSleepDisplayMinute()
            }
        }
    }

    private func stopSleepTask() {
        sleepTask?.cancel()
        sleepTask = nil
    }

    private func handleSleepTimerFired() {
        sleepMode = .off
        sleepRemaining = nil
        sleepDisplayMinute = nil
        stopSleepTask()
        NotificationCenter.default.post(
            name: .playbackAccessibilityAnnouncement,
            object: String(localized: "Sleep timer ended. Playback paused.", bundle: .module)
        )
        Task { @MainActor in await fadeOutAndPause() }
    }

    /// Bucket the raw 2 Hz `sleepRemaining` into a coarse minute value so
    /// CarPlay and other coarse display consumers don't invalidate at 2 Hz.
    private func updateSleepDisplayMinute() {
        let newMinute = sleepRemaining.map {
            Int(ceil(max($0, 0) / 60))
        }
        if sleepDisplayMinute != newMinute {
            sleepDisplayMinute = newMinute
        }
    }

    /// Ramps volume to 0, pauses, then restores volume to 1.0 (or the next play
    /// is silent). Internal so the effectful shell is directly testable.
    public func fadeOutAndPause() async {
        let steps = 10
        resetSilenceBoost()
        let startVolume = engine.volume
        for step in 1...steps {
            engine.volume = startVolume * Float(steps - step) / Float(steps)
            try? await Task.sleep(for: .seconds(fadeOutDuration / Double(steps)))
        }
        pause()
        engine.volume = 1.0
    }

    private func preloadImmediateNextChapter(in session: PlaybackSession, generation: UInt64) async {
        let nextIndex = session.chapterIndex + 1
        guard session.chapters.indices.contains(nextIndex),
              let source = await playbackSource(for: session.chapters[nextIndex]),
              owns(generation) else { return }
        engine.preloadNext(url: source.url, lease: source.lease)
    }

    // MARK: - Bookmarks

    /// The chapter id of the current session, or `nil`.
    public var currentChapterID: UUID? { currentSession?.chapter.id }

    /// Adds a bookmark at the current position and published the count.
    public func addBookmark(note: String? = nil) {
        guard let store = bookmarkStore, let session = currentSession else { return }
        let pos = isEngineLoaded ? relativeEngineTime(for: session) : session.position
        let bookmark = Bookmark(
            bookID: session.book.id, chapterID: session.chapter.id,
            position: pos, note: note, createdAt: Date(), updatedAt: Date()
        )
        Task {
            let saved = try? await store.add(bookmark)
            if let saved {
                await refreshBookmarkCount(for: session.book.id)
            }
        }
    }

    /// Jumps to a bookmark's position, loading a different chapter if needed.
    public func jump(to bookmark: Bookmark) async {
        guard let session = currentSession, session.book.id == bookmark.bookID else { return }
        if bookmark.chapterID == session.chapter.id {
            await seek(to: bookmark.position)
            if !isPlayingOrWaiting { togglePlayPause() }
        } else if let chapter = session.chapters.first(where: { $0.id == bookmark.chapterID }) {
            await loadChapter(chapter, in: session, startTime: bookmark.position, shouldPlay: true)
        }
    }

    public func refreshBookmarkCount(for bookID: UUID) async {
        guard let store = bookmarkStore else { return }
        let all = (try? await store.bookmarks(forBookID: bookID)) ?? []
        bookmarkCount = all.isEmpty ? nil : all.count
    }

    // MARK: - Equalizer (Pro, §2)

    /// The user's persisted preference, independent of which engine is active.
    /// `SwitchingAudioEngine` swaps to the speech engine for Read with AI, and
    /// that engine reports EQ as unsupported; reading `engine.isEQEngaged`
    /// made the switch flip back to Off after Done.
    public var isEQEngaged: Bool {
        eqSettings.isEngaged
    }

    public var eqGains: [Float] {
        eqSettings.gains
    }

    public func setEQEngaged(_ engaged: Bool) {
        engine.setEQEngaged(engaged)
        eqSettings.isEngaged = engaged
    }

    public func applyEQPreset(_ preset: EQPreset) {
        engine.applyEQPreset(preset)
        eqSettings.gains = preset.floatGains
    }

    public func setEQGain(_ gain: Float, at band: Int) {
        engine.setEQGain(gain, at: band)
        var gains = eqSettings.gains
        guard band >= 0, band < gains.count else { return }
        gains[band] = gain
        eqSettings.gains = gains
    }

    /// Re-applies persisted gains + engaged-state on launch so the equalizer
    /// survives relaunch. The engine's desired-engaged flag is set now (before any
    /// track loads) so `load(...)` re-attaches the tap automatically.
    private func restoreEQ() {
        engine.setEQGains(eqSettings.gains)
        if eqSettings.isEngaged {
            engine.setEQEngaged(true)
        }
    }

    private func prefetchNextChapter(from book: BookWithChapters, currentChapter: Chapter) {
        prefetchUpcomingChapters(from: book, currentChapter: currentChapter)
    }

    /// Sentinel depth meaning "the rest of the book".
    public static let wholeBookPrefetchDepth = 999

    /// Pure resolution of prefetch depth (§3, decision D7): cellular
    /// (when Wi-Fi-only is on) clamps to 1 so near-gapless is never broken; on
    /// Wi-Fi honors the stored depth.
    public static func resolvedPrefetchDepth(stored: Int, isCellular: Bool, wifiOnly: Bool) -> Int {
        if wifiOnly && isCellular { return 1 }
        return max(1, stored)
    }

    private var storedPrefetchDepth: Int {
        let raw = defaults.integer(forKey: AppPreferencesStore.Keys.prefetchDepth)
        return raw <= 0 ? 1 : raw
    }

    private var prefetchWifiOnly: Bool {
        defaults.object(forKey: AppPreferencesStore.Keys.prefetchWifiOnly) == nil
            ? true
            : defaults.bool(forKey: AppPreferencesStore.Keys.prefetchWifiOnly)
    }

    private func prefetchUpcomingChapters(from book: BookWithChapters, currentChapter: Chapter) {
        guard let currentIndex = book.chapters.firstIndex(where: { $0.id == currentChapter.id }) else { return }

        let depth = Self.resolvedPrefetchDepth(
            stored: storedPrefetchDepth,
            isCellular: NetworkMonitor.shared.isCellular,
            wifiOnly: prefetchWifiOnly
        )

        var urls: [URL] = []
        var index = currentIndex + 1
        while urls.count < depth && book.chapters.indices.contains(index) {
            let chapter = book.chapters[index]
            if let url = chapter.remoteURL,
               chapter.localURL == nil,
               RemoteAudioURL.isCacheable(url) {
                urls.append(url)
            }
            index += 1
        }
        guard !urls.isEmpty else { return }
        engine.prefetchIntoCache(urls: urls)
    }

    private func loadChapter(_ chapter: Chapter, in session: PlaybackSession, startTime: TimeInterval, shouldPlay: Bool) async {
        cancelDecodeRecovery()
        let generation = invalidatePlaybackOwnership()
        guard let source = await playbackSource(for: chapter), owns(generation) else { return }
        let newSession = PlaybackSession(
            book: session.book,
            chapters: session.chapters,
            chapter: chapter,
            position: startTime,
            duration: chapter.duration ?? engine.duration,
            isPlaying: shouldPlay
        )
        currentSession = newSession
        resetConfirmedPosition(for: newSession)
        playhead = startTime
        isEngineLoaded = false
        do {
            resetSilenceBoost()
            configureReadWithAIVoice(for: session.book.id)
            try await engine.load(url: source.url, startTime: chapter.startTime + startTime, lease: source.lease)
            guard owns(generation), decodeRecoveryTask == nil else { return }
            isEngineLoaded = true
            engineSettledGeneration = playbackGeneration
            applyStoredRate(forBookID: session.book.id)
            if shouldPlay {
                engine.play()
            }
            mutateSession {
                $0.duration = chapter.duration ?? engine.duration
            }
            // Loading the next chapter creates a new playback generation.
            // The previous 1 Hz task deliberately ignores that generation, so
            // it cannot update this chapter.  Publish its fresh timing state
            // and start a task owned by the new generation; otherwise speech
            // continues while the scrubber remains at 0:00.
            if let currentSession {
                playhead = relativeEngineTime(for: currentSession)
                playheadDuration = validTime(currentSession.duration) ?? validTime(engine.duration)
            } else {
                playhead = startTime
                playheadDuration = validTime(engine.duration)
            }
            playbackPhase = shouldPlay ? .playing : .paused
            // A durable row for the just-started chapter. `persistCurrentPosition`
            // would drop this write behind the anti-zero guard (the engine just
            // loaded and reports ~0), leaving the previous chapter as the newest
            // row — a force quit here would restore the wrong chapter (RC4).
            await persistChapterStart(newSession)
            if shouldPlay {
                startProgressLoop()
            }
            updateNowPlayingInfo()

            let nextIndex = chapterIndex(in: BookWithChapters(book: session.book, chapters: session.chapters), for: chapter) + 1
            if !usesSharedAudioAsset(in: BookWithChapters(book: session.book, chapters: session.chapters), for: chapter),
               session.chapters.indices.contains(nextIndex),
               let nextURL = await playbackSource(for: session.chapters[nextIndex]),
               owns(generation) {
                engine.preloadNext(url: nextURL.url, lease: nextURL.lease)
            }
        } catch {
            guard owns(generation) else { return }
            isEngineLoaded = false
            if case .decodeFailed = AudioEngineIssue.playbackFailure(error, fallback: error.localizedDescription) {
                handleEngineIssue(.playbackFailure(error, fallback: error.localizedDescription))
                return
            }
            playbackError = error.localizedDescription
        }
    }

    /// Durably records the presented chapter at its start offset (0 for a
    /// chapter boundary, the jump target for bookmarks), bypassing the anti-zero
    /// guard: a genuine 0 for a fresh chapter start is exactly what makes this
    /// chapter the `latestPosition()` winner on the next launch. Never emits a
    /// taste signal — starting a chapter says nothing about taste yet.
    private func persistChapterStart(_ session: PlaybackSession) async {
        let start = PlaybackPosition(
            bookID: session.book.id,
            chapterID: session.chapter.id,
            position: max(0, session.position),
            duration: session.duration,
            updatedAt: Date(),
            isFinished: false
        )
        snapshotStore.save(start)
        do {
            try await positionStore.save(start)
        } catch {
            if handleStalePositionWrite(error, start) { return }
        }
        currentSessionUpdatedAt = start.updatedAt
    }

    private func handleItemChanged() async {
        guard decodeRecoveryTask == nil else { return }
        guard let session = currentSession else { return }
        resetSilenceBoost()
        if engine.isCurrentItemPreloaded {
            pendingQueueItemChange = true
        }

        // AVQueuePlayer can advance to the preloaded item even when the current
        // item did not genuinely end — AVFoundation sometimes reports a
        // premature end-of-playback on device (§consumer playback). If the last
        // end the engine saw was nowhere near the chapter's duration, treat the
        // change as spurious and revert to the chapter the session was on so the
        // user's place is not lost.
        if let endDuration = engine.lastEndDuration,
           endDuration.isFinite,
           endDuration > 0,
           engine.lastEndPosition.isFinite,
           engine.lastEndPosition < endDuration - 0.75 {
            pendingQueueItemChange = false
            await loadChapter(
                session.chapter,
                in: session,
                startTime: max(0, engine.lastEndPosition - session.chapter.startTime),
                shouldPlay: engine.isPlaying
            )
            return
        }

        // A queue change without a verified end (especially an unknown-duration
        // stream) is not permission to advance. The engine has already reported
        // the issue and preserved the current savepoint.
        guard engine.lastEndWasVerified else { return }

        // End and current-item callbacks can both arrive for the same queued
        // transition. Only the first verified handler may mutate the session.
        guard queueTransitionInFlightFor != session.chapter.id else { return }
        queueTransitionInFlightFor = session.chapter.id
        defer {
            if queueTransitionInFlightFor == session.chapter.id {
                queueTransitionInFlightFor = nil
            }
            pendingQueueItemChange = false
        }

        let nextIndex = session.chapterIndex + 1
        guard session.chapters.indices.contains(nextIndex) else {
            updateNowPlayingInfo()
            return
        }
        let nextChapter = session.chapters[nextIndex]

        // Save position for previous chapter as finished
        await persistCurrentPosition(reason: .chapterChange, finished: true)

        // Update session to the new chapter
        let newSession = PlaybackSession(
            book: session.book,
            chapters: session.chapters,
            chapter: nextChapter,
            position: 0,
            duration: nextChapter.duration ?? engine.duration,
            isPlaying: engine.isPlaying
        )
        currentSession = newSession
        resetConfirmedPosition(for: newSession)
        // Durable row for the new chapter right away: the anti-zero guard drops
        // periodic/snapshot writes for the first seconds after an auto-advance,
        // so without this a force quit at the boundary restores the *finished*
        // previous chapter (RC4).
        await persistChapterStart(newSession)
        // Re-assert the rate: `defaultRate` carries across the gapless advance, but
        // re-asserting keeps `playbackRate` and Now Playing correct (idempotent).
        applyStoredRate(forBookID: session.book.id)
        startProgressLoop()
        updateNowPlayingInfo()

        // Warm the streaming cache for the chapter after next
        prefetchNextChapter(from: BookWithChapters(book: session.book, chapters: session.chapters),
                            currentChapter: nextChapter)
        // Preload the chapter after next for near-gapless
        await preloadChapterAfter(nextChapter, in: session)
    }

    private func preloadChapterAfter(_ chapter: Chapter, in session: PlaybackSession) async {
        let nextIndex = session.chapterIndex + 2
        guard session.chapters.indices.contains(nextIndex) else { return }
        let afterNext = session.chapters[nextIndex]
        guard let source = await playbackSource(for: afterNext) else { return }
        engine.preloadNext(url: source.url, lease: source.lease)
    }

    private func advanceAfterChapterEnd() async {
        guard decodeRecoveryTask == nil else { return }
        guard let session = currentSession else { return }
        mutateSession {
            $0.position = $0.duration ?? engine.currentTime
            $0.isPlaying = false
        }

        // Sleep timer set to "end of chapter": stop here — do not roll into the
        // next chapter. The preload was already cancelled when it was armed.
        if sleepTimer.mode == .endOfChapter {
            engine.pause()
            await persistCurrentPosition(reason: .chapterChange, finished: true)
            sleepTimer.cancel()
            sleepMode = .off
            sleepRemaining = nil
            updateNowPlayingInfo()
            return
        }

        let nextIndex = session.chapterIndex + 1
        guard session.chapters.indices.contains(nextIndex) else {
            await persistCurrentPosition(reason: .chapterChange, finished: true)
            updateNowPlayingInfo()
            onBookPlayedToEnd?()
            return
        }

        // If the next item is already preloaded in AVQueuePlayer, it will auto-advance.
        // The handleItemChanged callback will update the session. Just persist position.
        await persistCurrentPosition(reason: .chapterChange, finished: true)

        // The current-item callback and the end callback are independently
        // scheduled by AVFoundation. If the current-item callback arrived
        // first but was waiting for end verification, complete it now. If the
        // queue has not switched yet, leave the queued item in place and let
        // its current-item callback finish the transition.
        if engine.isCurrentItemPreloaded {
            if pendingQueueItemChange {
                await handleItemChanged()
            }
            return
        }
        if engine.hasPreloadedItem {
            return
        }

        // Fallback: if preloading didn't happen, do a manual load
        let nextChapter = session.chapters[nextIndex]
        guard await playbackSource(for: nextChapter) != nil else {
            updateNowPlayingInfo()
            return
        }

        // Check if engine has already moved to the next item. Do not compare
        // durations: separate LibriVox chapters often have equal durations,
        // and that comparison races AVQueuePlayer into a second load.
        if usesSharedAudioAsset(in: BookWithChapters(book: session.book, chapters: session.chapters), for: session.chapter)
            || (!engine.hasPreloadedItem && !engine.isCurrentItemPreloaded) {
            // Engine hasn't advanced - manually load
            await loadChapter(nextChapter, in: session, startTime: 0, shouldPlay: true)
        }
    }

    private func startProgressLoop() {
        progressTask?.cancel()
        let generation = playbackGeneration
        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                // A cancelled sleep throws into `try?` — without this check the
                // dying task would fire one phantom tick, clobbering the fresh
                // chapter-start row at every gapless advance (RC4).
                guard !Task.isCancelled else { return }
                await self?.tickProgress(generation: generation)
            }
        }
    }

    /// `generation` is the ownership token the calling loop was created under;
    /// a superseded tick must not mutate the newer session.
    func tickProgress(generation: UInt64? = nil) async {
        guard let session = currentSession else { return }
        let generation = generation ?? playbackGeneration
        guard owns(generation) else { return }

        accumulateListening()
        if let target = decodeRecoveryTarget, engine.isPlaying,
           relativeEngineTime(for: session) >= target + 2 {
            // A successful load alone is not proof: the decoder may fail again
            // before consuming a packet. Reset only after real forward playback.
            decodeRecoveryAttempts = 0
            decodeRecoveryTarget = nil
        }
        if let position = transientRecoveryPosition, engine.isPlaying,
           relativeEngineTime(for: session) >= position + 2 {
            transientRecoveryAttempts = 0
            transientRecoveryPosition = nil
        }

        let livePosition = relativeEngineTime(for: session)

        if livePosition.isFinite, livePosition > 0 {
            lastConfirmedPosition = ConfirmedPosition(
                bookID: session.book.id,
                chapterID: session.chapter.id,
                position: livePosition
            )
        }

        let engineDuration = validTime(engine.duration)
        if let engineDuration, session.duration == nil,
           !usesSharedAudioAsset(
               in: BookWithChapters(book: session.book, chapters: session.chapters),
               for: session.chapter
           ) {
            mutateSession { $0.duration = engineDuration }
            await onChapterDurationResolved?(
                session.book.id,
                session.chapter.id,
                engineDuration
            )
        }
        // A text chapter's stored length is only an estimate, and may have been
        // made without knowing the language. The speech engine has the text.
        let isSpokenText = session.chapter.localURL?.pathExtension.lowercased() == "voxtext"
        if isSpokenText, isEngineLoaded, let engineDuration,
           abs(engineDuration - (session.duration ?? 0)) > 1 {
            mutateSession { $0.duration = engineDuration }
        }
        let liveDuration = validTime(currentSession?.duration) ?? engineDuration

        if playhead != livePosition {
            playhead = livePosition
        }

        if playheadDuration != liveDuration {
            playheadDuration = liveDuration
        }

        let liveIsPlaying = isPlayingOrWaiting
        let durationChanged = false

        // Speech reports its own end. Judging it by an estimated length would
        // cut off text that has not been read yet.
        if engine.isPlaying, !isSpokenText,
           let chapterDuration = session.duration,
           livePosition >= chapterDuration - 0.25 {
            guard owns(generation) else { return }
            await advanceAfterChapterEnd()
            return
        }

        if session.isPlaying != liveIsPlaying || durationChanged {
            if suppressNextIsPlayingSync && !liveIsPlaying {
                suppressNextIsPlayingSync = false
            } else {
                mutateSession {
                    $0.isPlaying = liveIsPlaying

                    if let engineDuration, session.duration == nil {
                        $0.duration = engineDuration
                    }
                }

                playbackPhase = liveIsPlaying ? .playing : .paused
                suppressNextIsPlayingSync = false
            }
        }

        saveCurrentSnapshot()

        if engine.isPlaying,
           Date().timeIntervalSince(lastPeriodicSave) >= 5 {
            await persistCurrentPosition(reason: .periodic)
        }
        guard owns(generation) else { return }

        updateNowPlayingInfoIfNeeded()
    }

    // MARK: - Duration comparison

    /// Avoids exact floating-point comparison for duration changes.
    private func materiallyDifferent(
        _ lhs: TimeInterval?,
        _ rhs: TimeInterval?,
        tolerance: TimeInterval = 0.25
    ) -> Bool {
        switch (lhs, rhs) {
        case let (lhs?, rhs?):
            return abs(lhs - rhs) > tolerance
        case (nil, nil):
            return false
        default:
            return true
        }
    }

    private func accumulateListening() {
        guard engine.isPlaying, let session = currentSession else {
            lastListenTick = nil
            return
        }
        // Records wall-clock seconds on purpose — do NOT scale by playback rate.
        // "How long you listened" is wall-clock time regardless of speed.
        let now = Date()
        if let last = lastListenTick {
            let elapsed = min(now.timeIntervalSince(last), 2)
            if elapsed > 0 {
                listenedAccumulator += elapsed
            }
        }
        lastListenTick = now

        if listenedAccumulator >= 30 {
            flushListening(bookID: session.book.id)
        }
    }

    private func flushListening(bookID: UUID) {
        let seconds = listenedAccumulator
        listenedAccumulator = 0
        guard seconds > 0, let store = listeningStatsStore else { return }
        Task {
            await store.record(bookID: bookID, seconds: seconds)
        }
    }

    private func persistCurrentPosition(reason: PositionPersistReason, finished: Bool = false) async {
        guard let session = currentSession else { return }

        // While the engine is unloaded (presented-only session), the session is
        // the source of truth. Only an explicit seek writes in that state — the
        // other reasons cannot produce a meaningful position while unloaded.
        let position = isEngineLoaded ? relativeEngineTime(for: session) : session.position

        // Anti-zero guard (Phase 1, problem 3): never write a bogus position over a
        // good row in the window after load() and before the item is ready. A
        // finish write is exempt (it deliberately records the chapter end), as is
        // an explicit seek (the user chose that position, including 0).
        if !finished, reason != .seek, (!isEngineLoaded || !engine.isReady || position <= 0) {
            return
        }

        let playbackPosition = PlaybackPosition(
            bookID: session.book.id,
            chapterID: session.chapter.id,
            position: position,
            duration: session.duration,
            updatedAt: Date(),
            isFinished: finished
        )
        snapshotStore.save(playbackPosition)
        do {
            try await positionStore.save(playbackPosition)
            currentSessionUpdatedAt = playbackPosition.updatedAt
            if reason == .periodic {
                lastPeriodicSave = Date()
            }
            if finished || (reason != .seek && reason != .skip) {
                onTasteSignal?(PlaybackTasteSignal(
                    bookID: session.book.id,
                    isFavorite: session.book.isFavorite,
                    position: playbackPosition.position,
                    duration: playbackPosition.duration,
                    isFinished: finished
                ))
            }
        } catch {
            if !handleStalePositionWrite(error, playbackPosition) {
                playbackError = error.localizedDescription
            }
        }
    }

    /// Stores a checkpoint received from a paired companion without starting
    /// phone playback. This is deliberately on the coordinator so companion
    /// handoffs use the same SQLite, snapshot, and cloud-sync path as iPhone
    /// and CarPlay playback.
    @discardableResult
    public func persistExternalPlaybackCheckpoint(
        _ checkpoint: PlaybackPosition,
        chapters: [Chapter]? = nil
    ) async -> Bool {
        guard checkpoint.position.isFinite, checkpoint.position >= 0,
              checkpoint.duration.map({ $0.isFinite && $0 >= 0 }) ?? true else { return false }
        // Never let a delayed Watch transfer move an actively playing iPhone
        // session backwards. The currently audible device owns the position.
        if currentSession?.isPlaying == true { return false }
        // Authoritative chapter order is required; fail closed without it.
        let orderedChapters = chapters
            ?? (currentSession?.book.id == checkpoint.bookID ? currentSession?.chapters : nil)
        guard let orderedChapters,
              orderedChapters.contains(where: { $0.id == checkpoint.chapterID }) else { return false }
        do {
            // Known chapter ordering beats timestamps: an earlier Watch point
            // is rejected even when newer than the phone's furthest point.
            if let furthest = try await furthestSavedPosition(forBookID: checkpoint.bookID, chapters: orderedChapters) {
                if !Self.hasProgressAtLeast(checkpoint, asFarAs: furthest, chapters: orderedChapters) {
                    return false
                }
                // Same chapter and indeterminate (within tolerance): LWW by timestamp.
                if furthest.chapterID == checkpoint.chapterID,
                   checkpoint.position <= furthest.position + 2,
                   furthest.updatedAt > checkpoint.updatedAt {
                    return false
                }
            }
            snapshotStore.save(checkpoint)
            try await positionStore.save(checkpoint)
            if let session = currentSession,
               session.book.id == checkpoint.bookID,
               session.chapter.id == checkpoint.chapterID,
               !session.isPlaying {
                mutateSession { value in
                    value.position = checkpoint.position
                    value.duration = checkpoint.duration ?? value.duration
                }
                playhead = checkpoint.position
                playheadDuration = checkpoint.duration ?? playheadDuration
            }
            return true
        } catch {
            if !handleStalePositionWrite(error, checkpoint) { playbackError = error.localizedDescription }
            return false
        }
    }

    /// The furthest saved point for a book, by chapter order then offset.
    private func furthestSavedPosition(forBookID bookID: UUID, chapters: [Chapter]) async throws -> PlaybackPosition? {
        var best: (index: Int, position: PlaybackPosition)?
        for (index, chapter) in chapters.enumerated() {
            guard let saved = try await positionStore.position(for: bookID, chapterID: chapter.id) else { continue }
            if let current = best,
               current.index > index || (current.index == index && current.position.position >= saved.position) {
                continue
            }
            best = (index, saved)
        }
        return best?.position
    }

    /// Takes a point-in-time copy of the live playhead.  This deliberately
    /// does not read the engine again after an async hop: route changes can
    /// cause AVFoundation to transiently expose an earlier seek time.
    private func currentHandoffCheckpoint() -> PlaybackPosition? {
        guard let session = currentSession else { return nil }
        let position = isEngineLoaded ? relativeEngineTime(for: session) : session.position
        guard position.isFinite, position > 0 else { return nil }

        let checkpoint = PlaybackPosition(
            bookID: session.book.id,
            chapterID: session.chapter.id,
            position: position,
            duration: session.duration,
            updatedAt: Date(),
            isFinished: false
        )
        // This synchronous write survives a process termination while the
        // background-task-protected SQLite write below is still in flight.
        snapshotStore.save(checkpoint)
        return checkpoint
    }

    private func persistHandoffCheckpoint(_ checkpoint: PlaybackPosition) async {
        do {
            try await positionStore.save(checkpoint)
            if currentSession?.book.id == checkpoint.bookID,
               currentSession?.chapter.id == checkpoint.chapterID {
                currentSessionUpdatedAt = checkpoint.updatedAt
            }
        } catch {
            if !handleStalePositionWrite(error, checkpoint) {
                playbackError = error.localizedDescription
            }
        }
    }

    private func saveCurrentSnapshot() {
        guard let session = currentSession else { return }
        // Same anti-zero guard: the 1 Hz snapshot must not clobber a good slot with
        // a not-ready 0 — and an unloaded engine has nothing meaningful to say.
        guard isEngineLoaded, engine.isReady, engine.currentTime > session.chapter.startTime else { return }
        snapshotStore.save(PlaybackPosition(
            bookID: session.book.id,
            chapterID: session.chapter.id,
            position: relativeEngineTime(for: session),
            duration: session.duration,
            updatedAt: Date(),
            isFinished: false
        ))
    }

    private func handleEngineIssue(_ issue: AudioEngineIssue, engineGeneration: UInt64? = nil) {
        guard let session = currentSession else { return }
        if let engineGeneration, !owns(engineGeneration) { return }
        if case .decodeFailed = issue {
            if decodeRecoveryTask != nil {
                pendingDecodeFailure = issue
                return
            }
            // The saved copy may be what is damaged. Fetch the audio again
            // before giving up any of it.
            if freshCopyChapterID != session.chapter.id, let key = streamedCopyKey(for: session.chapter) {
                freshCopyChapterID = session.chapter.id
                startDecodeRecovery(issue, session: session, droppingCopy: key)
                return
            }
            if decodeRecoveryAttempts < 3 {
                startDecodeRecovery(issue, session: session)
                return
            }
        }

        if isTransientPlaybackFailure(issue), transientRecoveryAttempts < 2 {
            transientRecoveryAttempts += 1
            let position = confirmedPosition(for: session)
            transientRecoveryPosition = position
            let book = BookWithChapters(book: session.book, chapters: session.chapters)
            let chapter = session.chapter
            mutateSession {
                $0.position = position
                $0.isPlaying = false
            }
            if position > 0 {
                snapshotStore.save(PlaybackPosition(
                    bookID: session.book.id,
                    chapterID: session.chapter.id,
                    position: position,
                    duration: session.duration,
                    updatedAt: Date(),
                    isFinished: false
                ))
            }
            engine.pause()
            progressTask?.cancel()
            progressTask = nil
            isEngineLoaded = false
            playbackPhase = .preparing
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                guard let self,
                      self.currentSession?.book.id == book.book.id,
                      self.currentSession?.chapter.id == chapter.id else { return }
                self.isAutomaticTransientRecovery = true
                await self.play(book, chapter: chapter)
                self.isAutomaticTransientRecovery = false
            }
            return
        }

        let position = confirmedPosition(for: session)
        mutateSession {
            $0.position = position
            $0.isPlaying = false
        }
        if position > 0 {
            let savepoint = PlaybackPosition(
                bookID: session.book.id,
                chapterID: session.chapter.id,
                position: position,
                duration: session.duration,
                updatedAt: Date(),
                isFinished: false
            )
            // This synchronous UserDefaults write is the crash-safe first half
            // of the recovery save. SQLite is flushed immediately afterward.
            snapshotStore.save(savepoint)
            Task { [weak self] in
                guard let self else { return }
                do { try await self.positionStore.save(savepoint) } catch {
                    self.handleStalePositionWrite(error, savepoint)
                }
            }
        }

        engine.pause()
        progressTask?.cancel()
        progressTask = nil
        isEngineLoaded = false
        decodeRecoveryTask?.cancel()
        decodeRecoveryTask = nil
        decodeRecoveryAttempt = nil
        pendingDecodeFailure = nil
        playbackError = issue.userMessage
        playbackPhase = .failed(PlaybackFailure(message: issue.userMessage, isRetryable: true))
        updateNowPlayingInfo()
    }

    private func streamedCopyKey(for chapter: Chapter) -> String? {
        guard let url = chapter.remoteURL, RemoteAudioURL.isCacheable(url) else { return nil }
        return AudioCache.key(for: url)
    }

    /// Reloads after a decode failure: at the same spot with a fresh download
    /// when `damagedCopy` names a streamed file, otherwise one second further on.
    private func startDecodeRecovery(
        _ issue: AudioEngineIssue, session: PlaybackSession, droppingCopy damagedCopy: String? = nil
    ) {
        if damagedCopy == nil { decodeRecoveryAttempts += 1 }
        decodeRecoveryAttempt = damagedCopy == nil ? decodeRecoveryAttempts : 0
        let position = confirmedPosition(for: session) + (damagedCopy == nil ? 1 : 0)
        decodeRecoveryTarget = position
        playhead = position
        mutateSession {
            $0.position = position
            $0.isPlaying = false
        }
        resetConfirmedPosition(for: currentSession ?? session)
        let savepoint = PlaybackPosition(
            bookID: session.book.id, chapterID: session.chapter.id,
            position: position, duration: session.duration,
            updatedAt: Date(), isFinished: false
        )
        // Persist the skipped position before replacing the failed item. Reload
        // from this exact point, never through resume logic (which can rewind).
        snapshotStore.save(savepoint)
        engine.pause()
        engine.cancelPreload()
        progressTask?.cancel()
        progressTask = nil
        isEngineLoaded = false
        playbackError = nil
        playbackPhase = .preparing
        updateNowPlayingInfo()
        let generation = decodeRecoveryGeneration
        decodeRecoveryTask = Task { @MainActor [weak self] in
            guard let self else { return }
            if let damagedCopy, await !self.cacheStore.discardStreamedCopy(for: damagedCopy) {
                // Nothing to drop (an offline download or local file): skip ahead.
                guard !Task.isCancelled, self.decodeRecoveryGeneration == generation,
                      let session = self.currentSession else { return }
                self.pendingDecodeFailure = nil
                self.startDecodeRecovery(issue, session: session)
                return
            }
            do {
                try await self.decodeRecoveryDelay()
                guard !Task.isCancelled, self.decodeRecoveryGeneration == generation,
                      self.currentSession?.chapter.id == session.chapter.id else { return }
                do {
                    try await self.positionStore.save(savepoint)
                } catch {
                    // Deleted rows: abandon recovery rather than reload them.
                    if self.handleStalePositionWrite(error, savepoint) { return }
                    throw error
                }
                guard !Task.isCancelled, self.decodeRecoveryGeneration == generation else { return }
                guard let source = await self.playbackSource(for: session.chapter) else {
                    throw AudioEngineError.missingPlayableURL
                }
                guard !Task.isCancelled, self.decodeRecoveryGeneration == generation else { return }
                self.configureReadWithAIVoice(for: session.book.id)
                try await self.engine.load(url: source.url, startTime: session.chapter.startTime + position, lease: source.lease)
                guard !Task.isCancelled, self.decodeRecoveryGeneration == generation else { return }
                self.decodeRecoveryTask = nil
                self.decodeRecoveryAttempt = nil
                if let failure = self.pendingDecodeFailure {
                    self.pendingDecodeFailure = nil
                    self.handleEngineIssue(failure)
                    return
                }
                self.isEngineLoaded = true
                engineSettledGeneration = self.playbackGeneration
                self.applyStoredRate(forBookID: session.book.id)
                self.engine.play()
                self.mutateSession { $0.isPlaying = true }
                self.playbackPhase = .playing
                self.startProgressLoop()
                self.updateNowPlayingInfo()
                if let current = self.currentSession {
                    await self.preloadImmediateNextChapter(in: current, generation: self.playbackGeneration)
                }
            } catch {
                guard !Task.isCancelled, self.decodeRecoveryGeneration == generation else { return }
                self.decodeRecoveryTask = nil
                self.decodeRecoveryAttempt = nil
                self.pendingDecodeFailure = nil
                self.handleEngineIssue(.playbackFailure(error, fallback: issue.userMessage))
            }
        }
    }

    private func isTransientPlaybackFailure(_ issue: AudioEngineIssue) -> Bool {
        if case .connectionFailed = issue { return true }
        guard case .failed(let message) = issue else { return false }
        let normalized = message.localizedLowercase
        return normalized.contains("interrupted")
            || normalized.contains("action could not be completed")
    }

    private func confirmedPosition(for session: PlaybackSession) -> TimeInterval {
        let live = isEngineLoaded ? relativeEngineTime(for: session) : 0
        let remembered = lastConfirmedPosition.map {
            $0.bookID == session.book.id && $0.chapterID == session.chapter.id ? $0.position : 0
        } ?? 0
        return max(0, live, remembered, session.position, playhead)
    }

    private func resetConfirmedPosition(for session: PlaybackSession) {
        lastConfirmedPosition = ConfirmedPosition(
            bookID: session.book.id,
            chapterID: session.chapter.id,
            position: max(0, session.position)
        )
    }

    private func mutateSession(_ mutation: (inout PlaybackSession) -> Void) {
        guard var session = currentSession else { return }
        mutation(&session)
        currentSession = session
    }

    // MARK: - Remote commands (routed through the platform bridge)

    /// Handles a remote/lock-screen command forwarded by the platform bridge.
    private func handleRemoteCommand(_ command: PlaybackRemoteCommand) {
        switch command {
        case .play:
            resume()
        case .pause:
            pause()
        case .togglePlayPause:
            togglePlayPause()
        case .skipForward:
            let seconds = resolvedSkipForwardInterval
            Task { await skip(by: TimeInterval(seconds)) }
        case .skipBackward:
            let seconds = resolvedSkipBackwardInterval
            Task { await skip(by: -TimeInterval(seconds)) }
        case .nextChapter:
            Task { await skipToNextChapter() }
        case .previousChapter:
            Task { await skipToPreviousChapter() }
        case .seek(let position):
            Task { await seek(to: position) }
        case .setRate(let rate):
            setPlaybackRate(rate)
        }
    }

    /// Resumes playback (remote/lock-screen/CarPlay "play"): lazily loads the
    /// engine when the session is presented-only (a CarPlay cold launch must
    /// work headless), starts the engine, marks the session playing, restarts
    /// the progress loop, and refreshes Now Playing.
    private func resume() {
        guard decodeRecoveryTask == nil else { return }
        if case .failed = playbackPhase { cancelDecodeRecovery() }
        guard currentSession != nil else { return }
        let generation = playbackGeneration
        Task { @MainActor in
            playbackPhase = .preparing
            guard await ensureEngineLoaded(generation: generation), owns(generation) else { return }
            engine.play()
            mutateSession { $0.isPlaying = true }
            suppressNextIsPlayingSync = true
            playbackPhase = .playing
            startProgressLoop()
            updateNowPlayingInfo()
        }
    }

    // MARK: - App lifecycle hooks (called by the platform bridge)

    /// The last synchronous main-thread moment before background/kill — persist a
    /// SIGKILL-surviving snapshot. No async hop on purpose.
    public func handleWillResignActive() {
        saveCurrentSnapshot()
    }

    /// On entering the background (or terminating): the snapshot write is
    /// synchronous, and the SQLite flush is wrapped in a background-task assertion
    /// (via the bridge) so the enqueued write still runs if the OS kills the app.
    public func handleWillBackgroundOrTerminate() {
        checkpointCurrentPositionForHandoff()
    }

    /// Creates a durable, exact resume point before an external playback
    /// surface (CarPlay, a route change, or app backgrounding) can alter the
    /// audio engine.  In particular, do this *before* reactivating an audio
    /// route: AVFoundation can briefly report the item's old seek time while a
    /// route is being rebuilt.
    public func checkpointCurrentPositionForHandoff() {
        guard let checkpoint = currentHandoffCheckpoint() else { return }
        bridge.runWithBackgroundTask { [weak self] in
            await self?.persistHandoffCheckpoint(checkpoint)
        }
    }

    // MARK: - Audio interruptions & route changes (called by the platform bridge)

    /// An audio interruption began (call, Siri, another app, or a CarPlay
    /// navigation prompt). Pause and persist, remembering whether playback was
    /// active so an interruption that merely paused us can be resumed.
    public func handleAudioInterruptionBegan() {
        wasPlayingWhenInterruptionBegan = isPlayingOrWaiting
        invalidatePlaybackOwnership()
        saveCurrentSnapshot()
        engine.pause()
        mutateSession {
            if isEngineLoaded, engine.isReady {
                $0.position = relativeEngineTime(for: $0)
            }
            $0.isPlaying = false
        }
        bridge.runWithBackgroundTask { [weak self] in
            await self?.persistCurrentPosition(reason: .interruption)
            guard let self else { return }
            self.updateNowPlayingInfo(paused: self.currentSession?.isPlaying != true)
        }
    }

    /// Resumes only when the interruption actually stopped active playback and
    /// the system's `.shouldResume` hint says it is safe to take the audio
    /// session back. Calls, Siri, and CarPlay navigation prompts all use this
    /// path; an interruption that arrived while already paused never starts
    /// audio on its own.
    public func handleAudioInterruptionEnded(shouldResume: Bool) {
        let resume = wasPlayingWhenInterruptionBegan && shouldResume
        wasPlayingWhenInterruptionBegan = false
        if resume && !engine.isPlaying {
            resumeCurrentSession()
        } else {
            updateNowPlayingInfo()
        }
    }

    /// Preserve the playhead on route changes without restarting audio. The
    /// session's playing flag can lag behind an OS pause or a lost audio route.
    public func handleAudioRouteChanged() {
        checkpointCurrentPositionForHandoff()
        updateNowPlayingInfo()
    }

    /// `paused` overrides the engine, which may still be winding down when a
    /// pause is published. Nothing corrects the lock screen afterwards.
    private func updateNowPlayingInfo(paused: Bool = false) {
        guard let session = currentSession else {
            bridge.updateLockScreen(nowPlaying: nil)
            return
        }
        let currentTime = isEngineLoaded ? relativeEngineTime(for: session) : session.position
        let isPlaying = !paused && isEngineLoaded && engine.isPlaying
        // While unloaded, the engine reports 0/paused; the session is the truth,
        // so the lock screen matches the miniplayer.
        let info = Self.nowPlayingInfo(
            session: session,
            currentTime: currentTime,
            duration: session.duration,
            rate: engine.rate,
            isPlaying: isPlaying
        )
        bridge.updateLockScreen(nowPlaying: info)
    }

    /// Tick-side variant: avoids rebuilding when identity, rate, and rate-based
    /// state haven't changed. The system extrapolates elapsed time from position
    /// plus playback rate for display.
    @ObservationIgnored private var lastNowPlayingBookID: UUID?
    @ObservationIgnored private var lastNowPlayingChapterID: UUID?
    @ObservationIgnored private var lastNowPlayingIsPlaying: Bool?
    @ObservationIgnored private var lastNowPlayingRate: Float?

    private func updateNowPlayingInfoIfNeeded(force: Bool = false) {
        guard let session = currentSession else {
            bridge.updateLockScreen(nowPlaying: nil)
            lastNowPlayingBookID = nil
            lastNowPlayingChapterID = nil
            lastNowPlayingIsPlaying = nil
            lastNowPlayingRate = nil
            return
        }

        let bookID = session.book.id
        let chapterID = session.chapter.id
        let isPlaying = isEngineLoaded && engine.isPlaying
        let rate = engine.rate

        guard force ||
              lastNowPlayingBookID != bookID ||
              lastNowPlayingChapterID != chapterID ||
              lastNowPlayingIsPlaying != isPlaying ||
              lastNowPlayingRate != rate else {
            // Identity, playback state, and rate unchanged — system extrapolates.
            return
        }

        lastNowPlayingBookID = bookID
        lastNowPlayingChapterID = chapterID
        lastNowPlayingIsPlaying = isPlaying
        lastNowPlayingRate = rate

        let currentTime = isEngineLoaded ? relativeEngineTime(for: session) : session.position
        let info = Self.nowPlayingInfo(
            session: session,
            currentTime: currentTime,
            duration: session.duration,
            rate: engine.rate,
            isPlaying: isPlaying
        )
        bridge.updateLockScreen(nowPlaying: info)
    }

    /// Pure builder for the Now Playing payload (Step 0b). Keeping it a plain
    /// `NowPlayingInfo` value (no MediaPlayer types) makes the lock-screen payload
    /// directly assertable and host-testable. The app's bridge maps it to
    /// `MPNowPlayingInfoCenter`. `reportedRate` is 0 when paused so the system
    /// stops advancing the scrubber; `defaultRate` carries the book's rate.
    ///
    /// The title uses the same parsed, front-loaded chapter line as CarPlay so
    /// the car's single-line Now Playing title spends its width on the chapter
    /// locator and name instead of redundant source prefixes.
    public nonisolated static func nowPlayingInfo(
        session: PlaybackSession,
        currentTime: TimeInterval,
        duration: TimeInterval?,
        rate: Float,
        isPlaying: Bool
    ) -> NowPlayingInfo {
        let chapterDisplay = ChapterDisplayTitles.make(for: session.chapters)[session.chapter.id]
        return NowPlayingInfo(
            title: chapterDisplay?.compactLine ?? session.chapter.title,
            albumTitle: session.book.title,
            artist: session.book.authorLine,
            elapsed: currentTime,
            duration: duration,
            reportedRate: isPlaying ? Double(rate) : 0.0,
            defaultRate: Double(rate)
        )
    }

    deinit {
        progressTask?.cancel()
        sleepTask?.cancel()
    }
}

private enum PositionPersistReason {
    case periodic
    case pause
    case seek
    case skip
    case chapterChange
    case background
    case interruption
    case routeChange
}
