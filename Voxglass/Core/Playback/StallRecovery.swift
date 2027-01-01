import Foundation

/// Waits for streamed audio to come back after it runs dry. A few seconds of
/// rebuffering is normal on a mobile connection, so this only gives up after a
/// full minute without sound.
@MainActor
public enum StallRecovery {
    public enum Outcome: Equatable, Sendable {
        case resumed
        /// Cancelled, or the stalled item is no longer the one playing.
        case abandoned
        case timedOut
    }

    public static let maximumChecks = 120
    private static let checksPerNudge = 10

    public static func wait(
        sleep: @MainActor () async throws -> Void = { try await Task.sleep(for: .milliseconds(500)) },
        isCurrent: @MainActor () -> Bool,
        isPlaying: @MainActor () -> Bool,
        nudge: @MainActor () -> Void
    ) async -> Outcome {
        for check in 0..<maximumChecks {
            do { try await sleep() } catch { return .abandoned }
            guard !Task.isCancelled, isCurrent() else { return .abandoned }
            if isPlaying() { return .resumed }
            if check.isMultiple(of: checksPerNudge) { nudge() }
        }
        return .timedOut
    }
}
