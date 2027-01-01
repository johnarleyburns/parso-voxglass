import Foundation
import Testing
@testable import VoxglassCore

@MainActor
@Suite struct PlaybackDecodeRecoveryTests {
    /// A manually released recovery delay. This lets a test place the book
    /// deletion precisely between recovery start and its deferred persistence
    /// attempt, rather than depending on a loaded CI runner to schedule a
    /// fixed-duration sleep in a particular order.
    private actor RecoveryDelayGate {
        private var isOpen = false
        private var sleepers: [CheckedContinuation<Void, Never>] = []
        private var arrivalWaiters: [CheckedContinuation<Void, Never>] = []

        func wait() async {
            guard !isOpen else { return }
            await withCheckedContinuation { continuation in
                sleepers.append(continuation)
                let waiters = arrivalWaiters
                arrivalWaiters.removeAll()
                waiters.forEach { $0.resume() }
            }
        }

        func waitUntilBlocked() async {
            guard sleepers.isEmpty else { return }
            await withCheckedContinuation { arrivalWaiters.append($0) }
        }

        func release() {
            isOpen = true
            let pending = sleepers
            sleepers.removeAll()
            pending.forEach { $0.resume() }
        }
    }

    private struct Harness {
        let engine: FakeAudioEngine
        let coordinator: PlaybackCoordinator
        let book: BookWithChapters
        let snapshot: LastPlaybackSnapshotStore
        let positions: SQLitePositionStore
    }

    private func makeHarness(
        offset: TimeInterval = 0,
        decodeRecoveryDelay: (@Sendable () async throws -> Void)? = nil
    ) async -> Harness {
        let id = UUID()
        let book = Book(id: id, title: "The Possessed", authors: ["Fyodor Dostoyevsky"], sourceID: UUID())
        let chapter = Chapter(bookID: id, title: "57 - The Fête", index: 56,
                              startTime: offset, duration: 1232,
                              localURL: URL(fileURLWithPath: "/tmp/possessed-57.mp3"))
        let engine = FakeAudioEngine()
        let db = AppDatabase.makeTemporaryDatabase(named: "decode-\(id)")
        try? await db.execute(
            "INSERT INTO sources (id, kind, title, created_at) VALUES (?, ?, ?, ?)",
            [.string(book.sourceID.uuidString), .string(SourceKind.localFiles.rawValue), .string("Local"), .double(0)]
        )
        try? await db.execute(
            "INSERT INTO books (id, title, authors_json, source_id, created_at, updated_at, is_favorite) VALUES (?, ?, ?, ?, ?, ?, ?)",
            [.string(id.uuidString), .string(book.title), .string("[]"), .string(book.sourceID.uuidString), .double(0), .double(0), .bool(false)]
        )
        try? await db.execute(
            "INSERT INTO chapters (id, book_id, title, sort_key, chapter_index, duration_seconds) VALUES (?, ?, ?, ?, ?, ?)",
            [.string(chapter.id.uuidString), .string(id.uuidString), .string(chapter.title), .string(chapter.sortKey), .int(56), .double(1232)]
        )
        let positions = SQLitePositionStore(database: db)
        let defaults = InMemoryDefaultsStore()
        let snapshot = LastPlaybackSnapshotStore(defaults: defaults)
        let coordinator: PlaybackCoordinator
        if let decodeRecoveryDelay {
            coordinator = PlaybackCoordinator(
                engine: engine,
                positionStore: positions,
                snapshotStore: snapshot,
                decodeRecoveryDelay: decodeRecoveryDelay,
                defaults: defaults
            )
        } else {
            coordinator = PlaybackCoordinator(engine: engine, positionStore: positions, snapshotStore: snapshot, defaults: defaults)
        }
        let bwc = BookWithChapters(book: book, chapters: [chapter])
        await coordinator.play(bwc)
        engine.currentTime = offset + 172
        await coordinator.tickProgress()
        return Harness(engine: engine, coordinator: coordinator, book: bwc, snapshot: snapshot, positions: positions)
    }

    private func waitUntil(_ predicate: () -> Bool) async {
        for _ in 0..<400 {
            if predicate() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        #expect(predicate())
    }

    @Test func skipsExactlyThreeSecondsBeforeAlerting() async {
        let h = await makeHarness()
        for attempt in 1...3 {
            h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
            #expect(h.coordinator.decodeRecoveryAttempt == attempt)
            #expect(h.coordinator.playbackError == nil)
            await waitUntil { h.engine.loadCalls.count == attempt + 1 && h.coordinator.playbackPhase == .playing }
            #expect(h.engine.loadCalls.last?.startTime == Double(172 + attempt))
            #expect(h.snapshot.position(forBookID: h.book.book.id)?.position == Double(172 + attempt))
        }
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        #expect(h.engine.loadCalls.count == 4)
        #expect(h.coordinator.playbackError == "Cannot Decode")
        #expect(!h.engine.isPlaying)
        #expect(h.coordinator.currentSession?.chapter.id == h.book.chapters[0].id)
        #expect(h.coordinator.currentSession?.position == 175)
        h.coordinator.pause()
    }

    @Test func reloadFailuresConsumeSameThreeAttemptBudget() async {
        let h = await makeHarness()
        h.engine.loadError = NSError(domain: "AVFoundationErrorDomain", code: -11821,
                                     userInfo: [NSLocalizedDescriptionKey: "Cannot Decode"])
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        await waitUntil { h.coordinator.playbackError != nil }
        #expect(h.engine.loadCalls.map(\.startTime) == [0, 173, 174, 175])
        #expect(h.coordinator.decodeRecoveryAttempt == nil)
        #expect(h.snapshot.position(forBookID: h.book.book.id)?.position == 175)
    }

    @Test func pauseCancelsPendingRecovery() async {
        let delay = RecoveryDelayGate()
        let h = await makeHarness(decodeRecoveryDelay: { await delay.wait() })
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        // Prove recovery is genuinely in-flight (blocked at the delay) before
        // cancelling, rather than hoping a fixed sleep raced it correctly.
        await delay.waitUntilBlocked()
        h.coordinator.pause()
        await delay.release()
        // cancelDecodeRecovery() runs synchronously inside pause(), so the
        // guard right after decodeRecoveryDelay() in the recovery task will
        // see the bumped generation; this only waits for that already-
        // resolved continuation to actually get scheduled and return.
        try? await Task.sleep(for: .milliseconds(20))
        #expect(h.engine.loadCalls.count == 1)
        #expect(!h.engine.isPlaying)
        #expect(h.coordinator.decodeRecoveryAttempt == nil)
        #expect(h.coordinator.playbackPhase == .paused)
    }

    @Test func seekCancelsPendingRecoveryAndKeepsUserPosition() async {
        let delay = RecoveryDelayGate()
        let h = await makeHarness(decodeRecoveryDelay: { await delay.wait() })
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        await delay.waitUntilBlocked()
        await h.coordinator.seek(to: 200)
        await delay.release()
        try? await Task.sleep(for: .milliseconds(20))
        #expect(h.engine.loadCalls.count == 1)
        #expect(h.coordinator.currentSession?.position == 200)
        #expect(h.snapshot.position(forBookID: h.book.book.id)?.position == 200)
    }

    @Test func sharedAssetAddsChapterOffset() async {
        let h = await makeHarness(offset: 1000)
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        await waitUntil { h.engine.loadCalls.count == 2 && h.engine.isPlaying }
        #expect(h.engine.loadCalls.last?.startTime == 1173)
        #expect(h.coordinator.currentSession?.position == 173)
        h.coordinator.pause()
    }

    @Test func healthyPlaybackResetsBudget() async {
        let h = await makeHarness()
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        await waitUntil { h.engine.loadCalls.count == 2 && h.engine.isPlaying }
        h.engine.currentTime = 176
        await h.coordinator.tickProgress()
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        #expect(h.coordinator.decodeRecoveryAttempt == 1)
        h.coordinator.pause()
    }

    @Test func unrelatedFailureDoesNotSkipAudio() async {
        let h = await makeHarness()
        h.engine.firePlaybackIssue(.failed("Network unavailable"))
        #expect(h.engine.loadCalls.count == 1)
        #expect(h.coordinator.playbackError == "Network unavailable")
        #expect(h.coordinator.currentSession?.position == 172)
    }

    @Test func notificationDuringReloadDoesNotResumeFailedItem() async {
        let h = await makeHarness()
        h.engine.suspendLoads = true
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        await waitUntil { h.engine.loadCalls.count == 2 }
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        h.engine.resumeSuspendedLoad()
        await waitUntil { h.engine.loadCalls.count == 3 }
        #expect(h.coordinator.decodeRecoveryAttempt == 2)
        #expect(!h.engine.isPlaying)
        h.coordinator.pause()
        h.engine.resumeSuspendedLoad()
    }

    @Test func pauseDuringSuspendedReloadNeverRestartsPlayback() async {
        let h = await makeHarness()
        h.engine.suspendLoads = true
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        await waitUntil { h.engine.loadCalls.count == 2 }
        h.coordinator.pause()
        h.engine.resumeSuspendedLoad()
        try? await Task.sleep(for: .milliseconds(30))
        #expect(!h.engine.isPlaying)
        #expect(h.coordinator.playbackPhase == .paused)
    }

    @Test func explicitRetrySupersedesPreparingRecovery() async {
        let h = await makeHarness()
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        h.coordinator.retryPlayback()
        await waitUntil { h.engine.loadCalls.count == 2 && h.engine.isPlaying }
        #expect(h.coordinator.decodeRecoveryAttempt == nil)
        #expect(h.engine.loadCalls.last?.startTime == 173)
        h.coordinator.pause()
    }

    @Test func decodeFailureDuringLazyLoadAlsoRecovers() async {
        let h = await makeHarness()
        await h.coordinator.present(h.book)
        h.engine.loadError = NSError(domain: "AVFoundationErrorDomain", code: -11821,
                                     userInfo: [NSLocalizedDescriptionKey: "Cannot Decode"])
        h.coordinator.togglePlayPause()
        await waitUntil { h.engine.loadCalls.count == 5 && h.coordinator.playbackError != nil }
        #expect(h.engine.loadCalls.map(\.startTime) == [0, 172, 173, 174, 175])
        #expect(h.coordinator.currentSession?.position == 175)
    }

    @Test func playButtonAfterExhaustionStartsFreshRecoveryBudget() async {
        let h = await makeHarness()
        h.engine.loadError = NSError(domain: "AVFoundationErrorDomain", code: -11821,
                                     userInfo: [NSLocalizedDescriptionKey: "Cannot Decode"])
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        await waitUntil { h.engine.loadCalls.count == 4 && h.coordinator.playbackError != nil }
        h.coordinator.togglePlayPause()
        await waitUntil { h.engine.loadCalls.count == 8 && h.coordinator.playbackError != nil }
        #expect(h.engine.loadCalls.last?.startTime == 178)
    }

    @Test func decodeClassifierUsesCodesIncludingWrappedLocalizedErrors() {
        let decode = NSError(domain: "AVFoundationErrorDomain", code: -11821,
                             userInfo: [NSLocalizedDescriptionKey: "Localized decoder failure"])
        let wrapped = NSError(domain: "wrapper", code: 1, userInfo: [NSUnderlyingErrorKey: decode])
        #expect(AudioEngineIssue.playbackFailure(decode, fallback: "fallback") == .decodeFailed("Localized decoder failure"))
        if case .decodeFailed = AudioEngineIssue.playbackFailure(wrapped, fallback: "fallback") {} else {
            Issue.record("Wrapped decoder error was not classified")
        }
        #expect(AudioEngineIssue.playbackFailure(URLError(.timedOut), fallback: "fallback") == .connectionFailed(URLError(.timedOut).localizedDescription))
    }

    @Test func decodeClassifierRecognizesCannotDecodeFromOtherErrorDomains() {
        let statusError = NSError(
            domain: "NSOSStatusErrorDomain",
            code: -12913,
            userInfo: [NSLocalizedDescriptionKey: "Cannot Decode"]
        )
        #expect(AudioEngineIssue.playbackFailure(statusError, fallback: "fallback") == .decodeFailed("Cannot Decode"))
        #expect(AudioEngineIssue.playbackFailure(nil, fallback: "Cannot Decode") == .decodeFailed("Cannot Decode"))
    }

    @Test func staleSessionAfterDeleteClearsOnlyMatchingStateWithoutUIError() async {
        let h = await makeHarness()
        let staleBook = h.book.book.id
        try? await h.positions.database_deleteBookForTests(staleBook)

        h.coordinator.pause()
        await waitUntil {
            h.coordinator.currentSession == nil && h.snapshot.position(forBookID: staleBook) == nil
        }

        #expect(h.coordinator.playbackError == nil)
        #expect(h.snapshot.position(forBookID: staleBook) == nil)
        #expect(h.coordinator.currentSession == nil)
        let rows = try? await h.positions.latestPosition(forBookID: staleBook)
        #expect(rows == nil || rows! == nil)
    }

    @Test func decodeRecoverySkipsDeletedRows() async throws {
        let delay = RecoveryDelayGate()
        let h = await makeHarness(decodeRecoveryDelay: { await delay.wait() })
        try await h.positions.database_deleteBookForTests(h.book.book.id)
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))

        // Recovery saves the crash-safe checkpoint synchronously, then stops at
        // the injected gate before its database write. This proves that the
        // cleanup below is caused by stale-row handling, not test timing.
        #expect(h.snapshot.position(forBookID: h.book.book.id)?.position == 173)
        await delay.waitUntilBlocked()
        await delay.release()
        await waitUntil {
            h.coordinator.currentSession == nil
                && h.snapshot.position(forBookID: h.book.book.id) == nil
                && h.coordinator.decodeRecoveryAttempt == nil
        }
        #expect(h.engine.loadCalls.count == 1)
        #expect(h.coordinator.playbackError == nil)
        #expect(h.snapshot.position(forBookID: h.book.book.id) == nil)
    }

    @Test func reconcileSkipsOrphanSnapshotsAndKeepsValidOnes() async {
        let h = await makeHarness()
        let orphan = PlaybackPosition(bookID: UUID(), chapterID: UUID(), position: 10, updatedAt: Date())
        h.snapshot.save(orphan)
        await h.coordinator.reconcileSnapshots()
        #expect(h.snapshot.position(forBookID: orphan.bookID) == nil)
        #expect(h.snapshot.position(forBookID: h.book.book.id) != nil)
    }

    @Test func nonForeignKeyFailuresStayObservable() {
        let error = DatabaseError.stepFailed("disk I/O error")
        #expect(!(error is StalePlaybackReferenceError))
        #expect(error.localizedDescription.contains("disk I/O error"))
    }
}

extension SQLitePositionStore {
    func database_deleteBookForTests(_ id: UUID) async throws {
        try await databaseForTests.execute("DELETE FROM books WHERE id = ?", [.string(id.uuidString)])
    }
}
