import Foundation
import ParsoAudioStreaming
import Testing
@testable import VoxglassCore

/// Owner report: a chapter streamed over 5G stopped at 8:33 with a failure.
/// The recording was fine, so the app must ride out the connection instead.
@MainActor
@Suite struct PlaybackStreamRecoveryTests {
    private struct Harness {
        let engine: FakeAudioEngine
        let coordinator: PlaybackCoordinator
        let store: SparseCacheStore
        let key: String
    }

    private actor EmptyPositionStore: PositionStore {
        func save(_ position: PlaybackPosition) async throws {}
        func position(for bookID: UUID, chapterID: UUID) async throws -> PlaybackPosition? { nil }
        func latestPosition() async throws -> PlaybackPosition? { nil }
        func latestPosition(forBookID bookID: UUID) async throws -> PlaybackPosition? { nil }
    }

    /// A streamed chapter playing at 513 s (8:33) with part of it cached.
    private func makeHarness(durable: Bool = false) async throws -> Harness {
        let id = UUID()
        let remote = try #require(URL(string: "https://archive.org/download/\(id.uuidString)/61.mp3"))
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("stream-\(id)")
        let store = SparseCacheStore(evictableRoot: base.appendingPathComponent("e"),
                                     durableRoot: base.appendingPathComponent("d"))
        let key = AudioCache.key(for: remote)
        await store.setContentLength(1_000, for: key)
        if durable { await store.setDurable(true, for: key) }
        try Data(count: 400).write(to: await store.fileURL(for: key))
        await store.recordWrite(range: 0..<400, for: key)

        let engine = FakeAudioEngine()
        let defaults = InMemoryDefaultsStore()
        let coordinator = PlaybackCoordinator(
            engine: engine,
            positionStore: EmptyPositionStore(),
            snapshotStore: LastPlaybackSnapshotStore(defaults: defaults),
            cacheStore: store,
            decodeRecoveryDelay: {},
            defaults: defaults
        )
        let chapter = Chapter(bookID: id, title: "61 - Chapter 32", index: 0, duration: 1561, remoteURL: remote)
        await coordinator.play(BookWithChapters(
            book: Book(id: id, title: "Commentaries", authors: ["A"], sourceID: UUID()),
            chapters: [chapter]
        ))
        engine.currentTime = 513
        await coordinator.tickProgress()
        return Harness(engine: engine, coordinator: coordinator, store: store, key: key)
    }

    private func waitUntil(_ predicate: () -> Bool) async {
        for _ in 0..<600 {
            if predicate() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        #expect(predicate())
    }

    // MARK: - Slow connection

    @Test func stallIsWaitedOutForAMinute() async {
        var checks = 0
        let outcome = await StallRecovery.wait(
            sleep: { checks += 1 }, isCurrent: { true }, isPlaying: { checks == 90 }, nudge: {})
        #expect(outcome == .resumed)
        #expect(checks == 90)

        var nudges = 0
        let silent = await StallRecovery.wait(
            sleep: {}, isCurrent: { true }, isPlaying: { false }, nudge: { nudges += 1 })
        #expect(silent == .timedOut)
        #expect(nudges == 12)
    }

    @Test func stallRecoveryStopsWhenPausedOrReplaced() async {
        var nudges = 0
        #expect(await StallRecovery.wait(
            sleep: { throw CancellationError() }, isCurrent: { true }, isPlaying: { false },
            nudge: { nudges += 1 }) == .abandoned)
        #expect(await StallRecovery.wait(
            sleep: {}, isCurrent: { false }, isPlaying: { false }, nudge: { nudges += 1 }) == .abandoned)
        #expect(nudges == 0)
    }

    @Test func waitingKeepsTheSessionPlayingAndCanBePaused() async throws {
        let h = try await makeHarness()
        h.engine.isPlaying = false
        h.engine.onWaitingForAudio?(true)
        await h.coordinator.tickProgress()
        await h.coordinator.tickProgress()
        #expect(h.coordinator.isWaitingForAudio)
        #expect(h.coordinator.currentSession?.isPlaying == true)
        #expect(h.coordinator.playbackPhase == .playing)
        #expect(h.coordinator.playbackError == nil)

        h.coordinator.togglePlayPause()
        #expect(h.engine.calls.last == .pause)
        #expect(h.coordinator.playbackPhase == .paused)
        #expect(h.coordinator.currentSession?.isPlaying == false)
    }

    // MARK: - Dropped connection

    @Test func droppedConnectionReloadsAndPlaybackRenewsTheBudget() async throws {
        let h = try await makeHarness()
        for reload in 1...2 {
            h.engine.firePlaybackIssue(.connectionFailed("offline"))
            #expect(h.coordinator.playbackError == nil)
            await waitUntil { h.engine.loadCalls.count == reload + 1 && h.coordinator.playbackPhase == .playing }
        }
        // Playing on past the failure proves the connection is back.
        h.engine.currentTime = 520
        await h.coordinator.tickProgress()
        h.engine.firePlaybackIssue(.connectionFailed("offline"))
        await waitUntil { h.engine.loadCalls.count == 4 && h.coordinator.playbackPhase == .playing }

        h.engine.firePlaybackIssue(.connectionFailed("offline"))
        await waitUntil { h.engine.loadCalls.count == 5 && h.coordinator.playbackPhase == .playing }
        h.engine.firePlaybackIssue(.connectionFailed("offline"))
        #expect(h.coordinator.playbackError == "offline")
        #expect(h.engine.loadCalls.count == 5)
    }

    @Test func connectionFailuresAreRecognisedByCodeInAnyLanguage() {
        let wrapped = NSError(domain: "AVFoundationErrorDomain", code: -11800, userInfo: [
            NSLocalizedDescriptionKey: "Der Vorgang konnte nicht abgeschlossen werden",
            NSUnderlyingErrorKey: NSError(domain: NSURLErrorDomain, code: NSURLErrorNetworkConnectionLost)
        ])
        #expect(AudioEngineIssue.playbackFailure(wrapped, fallback: "x")
            == .connectionFailed("Der Vorgang konnte nicht abgeschlossen werden"))
        let missing = NSError(domain: NSURLErrorDomain, code: NSURLErrorFileDoesNotExist,
                              userInfo: [NSLocalizedDescriptionKey: "gone"])
        #expect(AudioEngineIssue.playbackFailure(missing, fallback: "x") == .failed("gone"))
    }

    // MARK: - Damaged saved audio

    @Test func damagedStreamedCopyIsDownloadedAgainWithoutSkipping() async throws {
        let h = try await makeHarness()
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        #expect(h.coordinator.decodeRecoveryAttempt == 0)
        await waitUntil { h.engine.loadCalls.count == 2 && h.coordinator.playbackPhase == .playing }
        #expect(h.engine.loadCalls.last?.startTime == 513)
        #expect(await h.store.cachedContiguousBytes(for: h.key, from: 0) == 0)

        // Still undecodable with a fresh copy: the recording itself is bad.
        await h.store.setContentLength(1_000, for: h.key)
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        #expect(h.coordinator.decodeRecoveryAttempt == 1)
        await waitUntil { h.engine.loadCalls.count == 3 && h.coordinator.playbackPhase == .playing }
        #expect(h.engine.loadCalls.last?.startTime == 514)
        h.coordinator.pause()
    }

    @Test func offlineDownloadIsNeverDropped() async throws {
        let h = try await makeHarness(durable: true)
        h.engine.firePlaybackIssue(.decodeFailed("Cannot Decode"))
        await waitUntil { h.engine.loadCalls.count == 2 && h.coordinator.playbackPhase == .playing }
        #expect(h.engine.loadCalls.last?.startTime == 514)
        #expect(await h.store.cachedContiguousBytes(for: h.key, from: 0) == 400)
        h.coordinator.pause()
    }
}
