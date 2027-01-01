import Foundation
@testable import VoxglassCore

/// Test double for `AudioEngine` (Step 0 of the competitive gap plan). Records an
/// ordered call log so speed, sleep timer, bookmark, and skip-interval decisions
/// can be asserted with no AVFoundation and no simulator. Tests can set
/// `currentTime`/`duration`/`isPlaying` directly and fire the engine callbacks
/// synchronously via `firePlaybackEnded()` / `fireItemChanged()`.
@MainActor
final class FakeAudioEngine: AudioEngine {
    enum Call: Equatable {
        case configureAudioSession
        case load(url: URL, startTime: TimeInterval)
        case play
        case pause
        case seek(TimeInterval)
        case setRate(Float)
        case preloadNext(url: URL)
        case cancelPreload
        case prefetchIntoCache(urls: [URL])
        case setEQEngaged(Bool)
        case applyEQPreset(gains: [Float])
        case setEQGain(gain: Float, band: Int)
        case setEQGains([Float])
        case setVolume(Float)
        case fireSilenceChanged(Bool)
    }

    private(set) var calls: [Call] = []
    /// Mirrors the real engines' lease ownership: one lease per loaded item.
    private(set) var currentLease: PlaybackLease?
    private(set) var preloadLease: PlaybackLease?

    var currentTime: TimeInterval = 0
    var duration: TimeInterval?
    var isPlaying: Bool = false
    var isReady: Bool = true
    /// Mimics an engine that still reports playing when `pause()` returns.
    var windsDownAfterPause = false
    private(set) var rate: Float = 1.0
    var isEQEngaged: Bool = false

    var volume: Float = 1.0 {
        didSet { calls.append(.setVolume(volume)) }
    }

    var onPlaybackEnded: (@MainActor () -> Void)?
    var onPlaybackIssue: (@MainActor (AudioEngineIssue) -> Void)?
    var onWaitingForAudio: (@MainActor (Bool) -> Void)?
    var onItemChanged: (@MainActor () -> Void)?
    var onSilenceChanged: (@MainActor (Bool) -> Void)?
    var hasPreloadedItem = false
    var isCurrentItemPreloaded = false

    /// Position and duration of the item whose end event was most recently seen.
    /// Defaults (`0`, `nil`) tell the coordinator that the end was genuine (or
    /// unverifiable), preserving existing behaviour unless a test explicitly
    /// simulates a spurious end.
    var lastEndPosition: TimeInterval = 0
    var lastEndDuration: TimeInterval?
    var lastEndWasVerified: Bool = true

    /// When set, the next `load` records the call and then throws (lazy-load
    /// failure path: the presented session must survive the error).
    var loadError: Error?

    /// When true, `load` will suspend until `resumeSuspendedLoad()` or
    /// `failSuspendedLoad(with:)` is called. Tests control completion order
    /// of concurrent loads to assert latest-request-wins semantics.
    var suspendLoads = false
    private var pendingLoadContinuations: [CheckedContinuation<Void, Error>] = []

    /// Resumes that arrived before the matching `load` reached its suspension
    /// point, consumed FIFO by the next suspending `load`.
    ///
    /// The resume helpers used to drop such a call on the floor. Tests reach
    /// the suspension point by sleeping (`drainMainQueue`), so on a loaded
    /// hosted runner the resume can land first — and a test that then does
    /// `await playTask.value` waits on a continuation nobody will ever resume,
    /// hanging the whole serial suite instead of failing.
    private var armedResumes: [Result<Void, Error>] = []

    /// Resume the oldest suspended load as a success.
    func resumeSuspendedLoad() {
        guard !pendingLoadContinuations.isEmpty else {
            armedResumes.append(.success(()))
            return
        }
        pendingLoadContinuations.removeFirst().resume()
    }

    /// Fail the oldest suspended load with the given error.
    func failSuspendedLoad(with error: Error) {
        guard !pendingLoadContinuations.isEmpty else {
            armedResumes.append(.failure(error))
            return
        }
        pendingLoadContinuations.removeFirst().resume(throwing: error)
    }

    /// Resolve all pending suspended loads as success.
    func resumeAllSuspendedLoads() {
        let all = pendingLoadContinuations
        pendingLoadContinuations.removeAll()
        for cont in all { cont.resume() }
        if all.isEmpty { armedResumes.append(.success(())) }
    }

    func configureAudioSession() { calls.append(.configureAudioSession) }

    func load(url: URL, startTime: TimeInterval, lease: PlaybackLease?) async throws {
        releasePlaybackLeases()
        currentLease = lease
        calls.append(.load(url: url, startTime: startTime))
        if suspendLoads {
            if armedResumes.isEmpty {
                try await withCheckedThrowingContinuation { cont in
                    pendingLoadContinuations.append(cont)
                }
            } else {
                try armedResumes.removeFirst().get()
            }
        }
        if let loadError { throw loadError }
        currentTime = startTime
    }

    func play() {
        calls.append(.play)
        isPlaying = true
    }

    func pause() {
        calls.append(.pause)
        if !windsDownAfterPause { isPlaying = false }
    }

    func seek(to position: TimeInterval) async {
        calls.append(.seek(position))
        currentTime = position
    }

    func setRate(_ rate: Float) {
        self.rate = rate
        calls.append(.setRate(rate))
    }

    func preloadNext(url: URL, lease: PlaybackLease?) {
        calls.append(.preloadNext(url: url))
        preloadLease?.release()
        preloadLease = lease
    }
    func cancelPreload() {
        calls.append(.cancelPreload)
        preloadLease?.release()
        preloadLease = nil
    }
    func releasePlaybackLeases() {
        currentLease?.release()
        currentLease = nil
        preloadLease?.release()
        preloadLease = nil
    }
    func prefetchIntoCache(urls: [URL]) { calls.append(.prefetchIntoCache(urls: urls)) }

    func setEQEngaged(_ engaged: Bool) {
        isEQEngaged = engaged
        calls.append(.setEQEngaged(engaged))
    }

    func applyEQPreset(_ preset: EQPreset) { calls.append(.applyEQPreset(gains: preset.floatGains)) }
    func setEQGain(_ gain: Float, at band: Int) { calls.append(.setEQGain(gain: gain, band: band)) }
    func setEQGains(_ gains: [Float]) { calls.append(.setEQGains(gains)) }

    // MARK: - Test helpers

    /// The engine callbacks are `@MainActor`; fire them synchronously in tests.
    func firePlaybackEnded() { onPlaybackEnded?() }
    func firePlaybackIssue(_ issue: AudioEngineIssue) { onPlaybackIssue?(issue) }
    func fireItemChanged() {
        if let next = preloadLease {
            currentLease?.release()
            currentLease = next
            preloadLease = nil
        }
        onItemChanged?()
    }

    func fireSilenceChanged(_ isSilent: Bool) {
        calls.append(.fireSilenceChanged(isSilent))
        onSilenceChanged?(isSilent)
    }

    func reset() { calls.removeAll() }

    /// All `.setRate` values in order.
    var rateCalls: [Float] {
        calls.compactMap { if case let .setRate(r) = $0 { return r } else { return nil } }
    }

    /// All `.load` calls in order.
    var loadCalls: [(url: URL, startTime: TimeInterval)] {
        calls.compactMap { if case let .load(url, startTime) = $0 { return (url, startTime) } else { return nil } }
    }

    var didCancelPreload: Bool { calls.contains(.cancelPreload) }

    func contains(_ call: Call) -> Bool { calls.contains(call) }
}
