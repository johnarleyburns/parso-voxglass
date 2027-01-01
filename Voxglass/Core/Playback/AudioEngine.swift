import Foundation

/// The playback engine seam. Widened (Step 0 of the competitive gap plan) so
/// `PlaybackCoordinator` never has to downcast to the concrete
/// `AVPlayerAudioEngine`: every effect it needs — preload, cancel-preload,
/// prefetch, rate, volume, EQ, item-changed — is expressed here. This is what
/// makes speed, sleep timer, bookmarks, artwork, and skip intervals unit-testable
/// against a `FakeAudioEngine` with no AVFoundation and no simulator.
@MainActor
public protocol AudioEngine: AnyObject {
    var currentTime: TimeInterval { get }
    var duration: TimeInterval? { get }
    var isPlaying: Bool { get }
    /// True once an item is loaded and the engine reports a finite playback time.
    /// The anti-zero guard uses this to refuse persisting a bogus `0` in the
    /// window after `load()` and before the item is ready.
    var isReady: Bool { get }
    var rate: Float { get }                    // P0-1
    var volume: Float { get set }              // P0-2 fade-out
    var isEQEngaged: Bool { get }
    var onPlaybackEnded: (@MainActor () -> Void)? { get set }
    /// Reports a stall or unverified/failed playback event. Issues preserve the
    /// current chapter; only `onPlaybackEnded` may advance the queue.
    var onPlaybackIssue: (@MainActor (AudioEngineIssue) -> Void)? { get set }
    /// True when streamed audio has run dry and the engine is waiting to carry
    /// on by itself; false once it is playing, paused, or has given up.
    var onWaitingForAudio: (@MainActor (Bool) -> Void)? { get set }
    var onItemChanged: (@MainActor () -> Void)? { get set }
    var onSilenceChanged: (@MainActor (Bool) -> Void)? { get set }

    /// Whether a next chapter is currently queued behind the active item.
    /// PlaybackCoordinator uses this to wait for AVQueuePlayer's item-change
    /// callback instead of racing it with a second manual load.
    var hasPreloadedItem: Bool { get }
    /// True after the queued item has become the engine's current item. This
    /// remains explicit because AVFoundation can deliver the end notification
    /// before or after the KVO current-item notification.
    var isCurrentItemPreloaded: Bool { get }

    /// Playback position and reported duration of the item that most recently
    /// reached (or prematurely reported) its end, captured from the item itself
    /// at the moment of the end event. `nil` duration means the end could not be
    /// verified (e.g. a streaming item with an unknown duration). The coordinator
    /// uses these to reject a *spurious* item change — AVFoundation can emit
    /// `AVPlayerItemDidPlayToEndTime` early on some device/file combinations,
    /// which would otherwise skip the chapter the user was listening to.
    var lastEndPosition: TimeInterval { get }
    var lastEndDuration: TimeInterval? { get }
    /// True only when the most recent end event was verified against a finite
    /// duration. Queue item changes without this proof must not advance.
    var lastEndWasVerified: Bool { get }

    func configureAudioSession()
    /// `lease` (if any) is owned by the engine from the call onward: it is held
    /// for the lifetime of the loaded item and released when the item is
    /// replaced, the load fails, or `releasePlaybackLeases()` runs.
    func load(url: URL, startTime: TimeInterval, lease: PlaybackLease?) async throws
    func play()
    func pause()
    func seek(to position: TimeInterval) async
    func setRate(_ rate: Float)                // P0-1
    /// Selects the preference to use when this engine next speaks app-owned
    /// text. Media engines intentionally ignore it.
    func setReadWithAIVoicePreference(_ preference: ReadWithAIVoicePreference)
    /// The book's source language so speech can choose an installed voice for
    /// that language rather than the interface language.
    var readWithAILanguage: String? { get }
    func setReadWithAILanguage(_ language: String?)
    /// Replaces an active Read with AI utterance at its current position after
    /// a voice change. Returns false for non-speech engines.
    @discardableResult func restartReadWithAIVoice() -> Bool
    /// The engine owns `lease` whether or not the preload is accepted; it is
    /// released on `cancelPreload()`, when the item is replaced, or once the
    /// preloaded item is no longer queued.
    func preloadNext(url: URL, lease: PlaybackLease?)
    func cancelPreload()                        // sleep timer depends on this
    /// Releases the current and preload leases (stop / teardown).
    func releasePlaybackLeases()
    func prefetchIntoCache(urls: [URL])
    func setEQEngaged(_ engaged: Bool)
    func applyEQPreset(_ preset: EQPreset)
    func setEQGain(_ gain: Float, at band: Int)
    func setEQGains(_ gains: [Float])
}

public extension AudioEngine {
    func load(url: URL, startTime: TimeInterval) async throws {
        try await load(url: url, startTime: startTime, lease: nil)
    }
    func preloadNext(url: URL) { preloadNext(url: url, lease: nil) }
    func setReadWithAIVoicePreference(_ preference: ReadWithAIVoicePreference) {}
    var readWithAILanguage: String? { nil }
    func setReadWithAILanguage(_ language: String?) {}
    @discardableResult func restartReadWithAIVoice() -> Bool { false }
}

/// A playback-engine problem that must not be interpreted as chapter
/// completion. The app layer translates AVFoundation events into this small
/// platform-neutral vocabulary so the coordinator can preserve the savepoint
/// and expose a retry path without importing AVFoundation.
public enum AudioEngineIssue: Equatable, Sendable {
    case stalled
    case failed(String)
    /// The connection dropped or timed out; worth reloading at the same spot.
    case connectionFailed(String)
    /// A damaged or undecodable media packet; eligible for bounded forward recovery.
    case decodeFailed(String)
    case unverifiedEnd

    /// Preserves decode identity across localized descriptions and wrapped errors.
    public static func playbackFailure(_ error: Error?, fallback: String) -> AudioEngineIssue {
        guard let error else {
            return isDecodeDescription(fallback) ? .decodeFailed(fallback) : .failed(fallback)
        }
        var current = error as NSError
        for _ in 0..<8 {
            // AVError.Code.decodeFailed. Keep AVFoundation out of the core seam.
            if current.domain == "AVFoundationErrorDomain", current.code == -11821 {
                return .decodeFailed(error.localizedDescription)
            }
            // Some media servers and AVFoundation routes surface this as an
            // NSOSStatusErrorDomain (or another wrapped domain) while keeping
            // only the human-readable "Cannot Decode" reason. It represents
            // the same damaged-packet condition and must use the bounded
            // automatic recovery path rather than interrupting the listener.
            if isDecodeDescription(current.localizedDescription)
                || isDecodeDescription(current.userInfo[NSLocalizedFailureReasonErrorKey] as? String)
                || isDecodeDescription(current.userInfo[NSLocalizedDescriptionKey] as? String) {
                return .decodeFailed(error.localizedDescription)
            }
            guard let underlying = current.userInfo[NSUnderlyingErrorKey] as? NSError else { break }
            current = underlying
        }
        if isDecodeDescription(error.localizedDescription) {
            return .decodeFailed(error.localizedDescription)
        }
        return isConnectionFailure(error as NSError)
            ? .connectionFailed(error.localizedDescription)
            : .failed(error.localizedDescription)
    }

    /// AVFoundation wraps the loader's URL error, so look through the chain.
    /// Codes, not messages: the message is in the listener's language.
    private static func isConnectionFailure(_ error: NSError) -> Bool {
        let codes: Set<Int> = [
            NSURLErrorTimedOut, NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost,
            NSURLErrorNetworkConnectionLost, NSURLErrorDNSLookupFailed,
            NSURLErrorNotConnectedToInternet, NSURLErrorSecureConnectionFailed
        ]
        var current: NSError? = error
        for _ in 0..<8 {
            guard let candidate = current else { return false }
            if candidate.domain == NSURLErrorDomain, codes.contains(candidate.code) { return true }
            current = candidate.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return false
    }

    private static func isDecodeDescription(_ message: String?) -> Bool {
        let normalized = message?.localizedLowercase ?? ""
        return normalized.contains("cannot decode")
            || normalized.contains("decode failed")
            || normalized.contains("decoder failure")
    }

    public var userMessage: String {
        switch self {
        case .stalled:
            return String(localized: "Playback paused while the audio source was buffering.", bundle: .module)
        case .failed(let message), .connectionFailed(let message), .decodeFailed(let message):
            return message.isEmpty ? String(localized: "The audio could not continue playing.", bundle: .module) : message
        case .unverifiedEnd:
            return String(localized: "Playback stopped before the chapter end could be verified.", bundle: .module)
        }
    }
}

public enum AudioEngineError: Error, LocalizedError {
    case missingPlayableURL
    case unplayableAudio

    public var errorDescription: String? {
        switch self {
        case .missingPlayableURL:
            String(localized: "This chapter does not have a playable audio URL.", bundle: .module)
        case .unplayableAudio:
            String(localized: "This chapter's downloaded audio could not be opened.", bundle: .module)
        }
    }
}
