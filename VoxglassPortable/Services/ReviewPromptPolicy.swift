import Foundation

/// Decides when the app may ask for an App Store rating.
///
/// The only trigger is a book played through to its end. That moment often
/// happens with the phone locked, so it is stored and used the next time the
/// app is open and quiet. Asking is limited to once per app version and once
/// every four months, on top of Apple's own yearly limit.
public struct ReviewPromptPolicy {
    private enum Key {
        static let finishedAt = "voxglass.reviewPrompt.finishedAt"
        static let lastAskedAt = "voxglass.reviewPrompt.lastAskedAt"
        static let lastAskedVersion = "voxglass.reviewPrompt.lastAskedVersion"
    }

    private static let finishedBookLifetime: TimeInterval = 7 * 86_400
    private static let minimumInterval: TimeInterval = 120 * 86_400

    private let defaults: any DefaultsStoring
    private let clock: any Clock

    public init(defaults: any DefaultsStoring = UserDefaults.standard, clock: any Clock = SystemClock()) {
        self.defaults = defaults
        self.clock = clock
    }

    public func recordFinishedBook() {
        defaults.set(clock.now.timeIntervalSince1970, forKey: Key.finishedAt)
    }

    /// Returns true when the app should ask now, and records that it did.
    public func consumePrompt(appVersion: String) -> Bool {
        let now = clock.now.timeIntervalSince1970
        guard let finishedAt = defaults.object(forKey: Key.finishedAt) as? Double else { return false }
        defaults.removeObject(forKey: Key.finishedAt)

        guard now - finishedAt <= Self.finishedBookLifetime,
              defaults.string(forKey: Key.lastAskedVersion) != appVersion else { return false }
        if let lastAskedAt = defaults.object(forKey: Key.lastAskedAt) as? Double,
           now - lastAskedAt < Self.minimumInterval {
            return false
        }

        defaults.set(now, forKey: Key.lastAskedAt)
        defaults.set(appVersion, forKey: Key.lastAskedVersion)
        return true
    }
}
