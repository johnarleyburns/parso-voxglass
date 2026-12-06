import Foundation
import VoxglassPortable

/// App-facing wrapper over the portable title predicate used by the DEBUG
/// screenshot readiness marker.
public enum ScreenshotReadiness {
    public static func matches(bookTitle: String?, expected: String?) -> Bool {
        ScreenshotTitleMatch.matches(bookTitle: bookTitle, expected: expected)
    }
}
