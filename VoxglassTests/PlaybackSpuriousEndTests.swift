import Testing
import Foundation
@testable import VoxglassCore

/// Consumer-playback regression suite: AVFoundation can report a premature
/// end-of-playback on some device/file combinations (e.g. a 20-minute chapter
/// "ending" at 5:00), which would otherwise skip to the next track. The engine
/// reports the ended item's position/duration (`lastEndPosition`/
/// `lastEndDuration`) and the coordinator must reject a spurious item change.
@MainActor
@Suite struct PlaybackSpuriousEndTests {

    private func makeBook(chapters: Int = 2) -> BookWithChapters {
        let bookID = UUID()
        let chs = (0..<chapters).map { index in
            Chapter(
                bookID: bookID, title: "Ch \(index)", index: index, duration: 100,
                localURL: URL(fileURLWithPath: "/tmp/\(bookID.uuidString)-\(index).mp3")
            )
        }
        let book = Book(id: bookID, title: "Possessed", authors: ["A"], sourceID: UUID())
        return BookWithChapters(book: book, chapters: chs)
    }

    private func makeCoordinator(seeding book: BookWithChapters? = nil) async -> (PlaybackCoordinator, FakeAudioEngine) {
        let db = AppDatabase.makeTemporaryDatabase(named: "spurious-end-\(UUID().uuidString)")
        if let book { await db.seedLibrary(for: book) }
        let engine = FakeAudioEngine()
        let coordinator = PlaybackCoordinator(
            engine: engine,
            positionStore: SQLitePositionStore(database: db),
            defaults: InMemoryDefaultsStore()
        )
        return (coordinator, engine)
    }

    /// Polls the MainActor call log until `predicate` holds or the budget expires,
    /// letting the fire-and-forget `handleItemChanged` Task complete.
    private func waitUntil(_ predicate: @escaping () -> Bool) async {
        for _ in 0..<200 {
            if predicate() { return }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    @Test func onlyTheLastChapterReportsTheBookPlayedToEnd() async {
        let book = makeBook()
        let (coordinator, engine) = await makeCoordinator(seeding: book)
        var completions = 0
        coordinator.onBookPlayedToEnd = { completions += 1 }

        await coordinator.play(book)
        engine.lastEndWasVerified = true
        engine.firePlaybackEnded()
        await waitUntil { coordinator.currentSession?.chapter.id == book.chapters[1].id }
        #expect(completions == 0)

        await coordinator.play(book, chapter: book.chapters.last)
        engine.firePlaybackEnded()
        await waitUntil { completions == 1 }
        #expect(completions == 1)
    }

    @Test func spuriousItemChangeRevertsToCurrentChapter() async {
        let book = makeBook()
        let (coordinator, engine) = await makeCoordinator(seeding: book)
        await coordinator.play(book)

        let firstChapter = book.chapters[0]
        #expect(coordinator.currentSession?.chapter.id == firstChapter.id)

        // The engine saw an end at 60s of a 100s chapter — nowhere near the
        // real end. The queue advanced anyway (AVQueuePlayer glitch): the
        // coordinator must revert to the chapter the user was listening to.
        engine.currentTime = 60
        engine.duration = 100
        engine.isPlaying = true
        engine.lastEndPosition = 60
        engine.lastEndDuration = 100

        engine.fireItemChanged()
        await waitUntil {
            engine.loadCalls.last?.startTime == 60
        }

        #expect(coordinator.currentSession?.chapter.id == firstChapter.id)
        #expect(engine.loadCalls.last?.url == firstChapter.localURL)
        #expect(engine.loadCalls.last?.startTime == 60)
    }

    @Test func genuineItemChangeAdvancesToNextChapter() async {
        let book = makeBook()
        let (coordinator, engine) = await makeCoordinator(seeding: book)
        await coordinator.play(book)

        // A real end: position == duration.
        engine.currentTime = 100
        engine.duration = 100
        engine.isPlaying = true
        engine.lastEndPosition = 100
        engine.lastEndDuration = 100

        engine.fireItemChanged()
        await waitUntil {
            coordinator.currentSession?.chapter.id == book.chapters[1].id
        }

        #expect(coordinator.currentSession?.chapter.id == book.chapters[1].id)
    }

    @Test func manualChapterAdvancePublishesFreshTimingAndContinuesProgress() async {
        let bookID = UUID()
        let first = Chapter(
            bookID: bookID, title: "First", index: 0, duration: 120,
            localURL: URL(fileURLWithPath: "/tmp/\(bookID.uuidString)-first.voxtext")
        )
        let second = Chapter(
            bookID: bookID, title: "Second", index: 1, duration: 45,
            localURL: URL(fileURLWithPath: "/tmp/\(bookID.uuidString)-second.voxtext")
        )
        let book = BookWithChapters(
            book: Book(id: bookID, title: "Imported PDF", authors: [], sourceID: UUID()),
            chapters: [first, second]
        )
        let (coordinator, engine) = await makeCoordinator(seeding: book)
        engine.duration = 120
        await coordinator.play(book)

        engine.currentTime = 120
        engine.lastEndPosition = 120
        engine.lastEndDuration = 120
        engine.lastEndWasVerified = true
        engine.firePlaybackEnded()
        await waitUntil { coordinator.currentSession?.chapter.id == second.id }

        #expect(coordinator.playhead == 0)
        #expect(coordinator.playheadDuration == 45)

        engine.currentTime = 12
        engine.isPlaying = true
        // `loadChapter` invalidates the prior generation. Its replacement
        // progress task must own the new generation and update the scrubber.
        await waitUntil { coordinator.playhead == 12 }
        #expect(coordinator.playhead == 12)
    }

    @Test func unverifiedEndDoesNotAdvance() async {
        let book = makeBook()
        let (coordinator, engine) = await makeCoordinator(seeding: book)
        await coordinator.play(book)

        // Unknown duration (e.g. streaming) cannot prove that the chapter
        // finished. A queue callback must not advance the chapter.
        engine.currentTime = 0
        engine.duration = nil
        engine.isPlaying = true
        engine.lastEndPosition = 0
        engine.lastEndDuration = nil
        engine.lastEndWasVerified = false

        engine.fireItemChanged()
        await waitUntil { coordinator.playbackPhase == .playing }

        #expect(coordinator.currentSession?.chapter.id == book.chapters[0].id)
    }

    @Test func endCallbackAfterQueueSwitchCompletesPendingTransition() async {
        let book = makeBook()
        let (coordinator, engine) = await makeCoordinator(seeding: book)
        await coordinator.play(book)

        // Model AVQueuePlayer switching currentItem before the end
        // notification's task runs. The first callback must wait; the later
        // verified end must complete the same transition.
        engine.hasPreloadedItem = true
        engine.isCurrentItemPreloaded = true
        engine.lastEndWasVerified = false
        engine.lastEndPosition = 0
        engine.lastEndDuration = nil
        engine.fireItemChanged()
        try? await Task.sleep(nanoseconds: 20_000_000)

        engine.hasPreloadedItem = false
        engine.lastEndWasVerified = true
        engine.lastEndPosition = 100
        engine.lastEndDuration = 100
        engine.firePlaybackEnded()
        await waitUntil {
            coordinator.currentSession?.chapter.id == book.chapters[1].id
        }

        #expect(coordinator.currentSession?.chapter.id == book.chapters[1].id)
        #expect(engine.loadCalls.count == 1) // initial load only; no queue replacement
    }

    @Test func equalDurationChaptersNeverTriggerASecondManualLoad() async {
        let book = makeBook()
        let (coordinator, engine) = await makeCoordinator(seeding: book)
        await coordinator.play(book)
        engine.reset()

        // Equal durations are normal for LibriVox chapters. A verified end
        // with the next item still queued must wait for the queue transition,
        // not manually replace the item.
        engine.hasPreloadedItem = true
        engine.lastEndWasVerified = true
        engine.lastEndPosition = 100
        engine.lastEndDuration = 100
        engine.firePlaybackEnded()
        try? await Task.sleep(nanoseconds: 20_000_000)

        #expect(coordinator.currentSession?.chapter.id == book.chapters[0].id)
        #expect(engine.loadCalls.isEmpty)

        engine.hasPreloadedItem = false
        engine.isCurrentItemPreloaded = true
        engine.fireItemChanged()
        await waitUntil {
            coordinator.currentSession?.chapter.id == book.chapters[1].id
        }

        #expect(coordinator.currentSession?.chapter.id == book.chapters[1].id)
        #expect(engine.loadCalls.isEmpty)
    }
}
