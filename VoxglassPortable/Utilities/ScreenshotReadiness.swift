import Foundation

/// Debug-only screenshot automation support (the app checks launch arguments
/// before using it). Kept in the portable module so the title predicate is
/// covered by the host test suite.
public enum ScreenshotTitleMatch {
    /// True only when the book on screen is the title the capture requested.
    /// The Now Playing readiness marker uses this so a restored or fallback
    /// session cannot make the screenshot job save the wrong book.
    public static func matches(bookTitle: String?, expected: String?) -> Bool {
        guard let title = bookTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty,
              let expected = expected?.trimmingCharacters(in: .whitespacesAndNewlines),
              !expected.isEmpty else { return false }
        return title.range(of: expected, options: .caseInsensitive) != nil
    }
}
