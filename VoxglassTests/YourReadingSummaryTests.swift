import Foundation
import Testing
@testable import VoxglassCore

@Suite struct YourReadingSummaryTests {
    @Test func noHistoryEncouragesARecommendation() {
        let context = YourReadingContext(
            recentBooks: [],
            recommendationTitles: ["Frankenstein"],
            hasLibrary: false
        )
        let text = YourReadingSummaryComposer.fallback(for: context)
        #expect(text.contains("Frankenstein"))
        #expect(text.count <= YourReadingSummaryComposer.maximumLength)
    }

    @Test func noHistoryAndNoRecommendationsStillReturnsAUsefulLine() {
        let text = YourReadingSummaryComposer.fallback(
            for: YourReadingContext(recentBooks: [], recommendationTitles: [], hasLibrary: false)
        )
        #expect(!text.isEmpty)
        #expect(text.contains("My Books"))
    }

    @Test func nearlyFinishedBookIsNamedWithProgress() {
        let context = YourReadingContext(
            recentBooks: [
                YourReadingBook(title: "Alice in Wonderland", author: "Lewis Carroll", progress: 0.87)
            ],
            isBeginningOfWeek: false,
            hasLibrary: true
        )
        let text = YourReadingSummaryComposer.fallback(for: context)
        #expect(text.contains("Alice in Wonderland"))
        #expect(text.contains("87%"))
        #expect(text.lowercased().contains("finish"))
    }

    @Test func beginningOfWeekFocusesOnAStartedBook() {
        let context = YourReadingContext(
            recentBooks: [
                YourReadingBook(title: "Moby-Dick", author: "Herman Melville", progress: 0.12)
            ],
            isBeginningOfWeek: true,
            hasLibrary: true
        )
        let text = YourReadingSummaryComposer.fallback(for: context)
        #expect(text.contains("Moby-Dick"))
        #expect(text.contains("started"))
    }

    @Test func finishedBookGetsANextBookNudge() {
        let context = YourReadingContext(
            recentBooks: [
                YourReadingBook(title: "Dracula", author: "Bram Stoker", progress: 1, isFinished: true)
            ],
            hasLibrary: true
        )
        let text = YourReadingSummaryComposer.fallback(for: context)
        #expect(text.contains("Dracula"))
        #expect(text.lowercased().contains("finished"))
    }

    @Test func sanitizerRemovesMarkdownAndCapsTheLength() {
        let long = String(repeating: "A very long sentence. ", count: 30)
        let cleaned = YourReadingSummaryComposer.sanitized("## **Bold**\n\n`code` \(long)")
        #expect(!cleaned.contains("#"))
        #expect(!cleaned.contains("*"))
        #expect(!cleaned.contains("`"))
        #expect(!cleaned.contains("\n"))
        #expect(cleaned.count <= YourReadingSummaryComposer.maximumLength)
        #expect(cleaned.hasSuffix("…"))
    }

    @Test func defaultTextIsTheFourLineFirstVisitMessage() {
        let text = YourReadingSummaryComposer.defaultText
        #expect(text.contains("Welcome to Voxglass"))
        #expect(text.contains("recommended"))
        #expect(text.count >= 300)
        #expect(text.count <= YourReadingSummaryComposer.maximumLength)
    }

    @Test func archiveAuthorSuffixIsRemovedFromSpokenTitles() {
        #expect(YourReadingSummaryComposer.displayTitle("Alice's Adventures in Wonderland, by Lewis Carroll") == "Alice's Adventures in Wonderland")
        #expect(YourReadingSummaryComposer.displayTitle("Moby-Dick") == "Moby-Dick")
    }

    @Test func promptDescribesTheWeeklyRules() {
        let context = YourReadingContext(
            recentBooks: [YourReadingBook(title: "Frankenstein", progress: 0.72)],
            recommendationTitles: ["Dracula"],
            isBeginningOfWeek: false,
            hasLibrary: true
        )
        let prompt = YourReadingSummaryComposer.prompt(for: context)
        #expect(prompt.contains("Frankenstein"))
        #expect(prompt.contains("72%"))
        #expect(prompt.contains("60%"))
        #expect(prompt.contains("four short sentences"))
    }
}
