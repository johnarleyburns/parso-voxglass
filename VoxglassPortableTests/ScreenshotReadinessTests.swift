import Testing
@testable import VoxglassPortable

/// The App Store screenshot job waits for a readiness marker before capturing
/// Now Playing. The marker must only be written for the requested book: a
/// restored session or a fallback mini player used to satisfy the marker and
/// the capture then saved the wrong title.
struct ScreenshotReadinessTests {
    @Test func markerRequiresTheRequestedTitle() {
        #expect(ScreenshotTitleMatch.matches(bookTitle: "The Art of War",
                                            expected: "Art of War"))
        #expect(ScreenshotTitleMatch.matches(bookTitle: "Die Leiden des jungen Werther",
                                            expected: "Die Leiden des jungen Werther"))
    }

    @Test func markerRejectsADifferentOrMissingTitle() {
        #expect(!ScreenshotTitleMatch.matches(bookTitle: "Frankenstein; or, The Modern Prometheus",
                                             expected: "Art of War"))
        #expect(!ScreenshotTitleMatch.matches(bookTitle: nil, expected: "Art of War"))
        #expect(!ScreenshotTitleMatch.matches(bookTitle: "The Art of War", expected: ""))
        #expect(!ScreenshotTitleMatch.matches(bookTitle: "The Art of War", expected: "   "))
    }

    @Test func markerIgnoresCaseAndSurroundingWhitespace() {
        #expect(ScreenshotTitleMatch.matches(bookTitle: "  the ART of war  ",
                                            expected: " Art of War "))
    }
}
