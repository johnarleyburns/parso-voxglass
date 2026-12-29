import Foundation
import Testing
@testable import VoxglassPortable

private struct FixedClock: Clock {
    let now: Date
}

struct ReviewPromptPolicyTests {
    private let day: TimeInterval = 86_400
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func policy(_ defaults: InMemoryDefaultsStore, daysLater: Double = 0) -> ReviewPromptPolicy {
        ReviewPromptPolicy(defaults: defaults, clock: FixedClock(now: start.addingTimeInterval(daysLater * day)))
    }

    @Test func neverAsksBeforeABookIsFinished() {
        #expect(!policy(InMemoryDefaultsStore()).consumePrompt(appVersion: "1.1.4"))
    }

    @Test func asksOnceAfterABookIsFinished() {
        let defaults = InMemoryDefaultsStore()
        policy(defaults).recordFinishedBook()

        #expect(policy(defaults).consumePrompt(appVersion: "1.1.4"))
        #expect(!policy(defaults).consumePrompt(appVersion: "1.1.4"))
    }

    @Test func finishedBookSurvivesUntilTheAppIsNextOpened() {
        let defaults = InMemoryDefaultsStore()
        policy(defaults).recordFinishedBook()

        #expect(policy(defaults, daysLater: 2).consumePrompt(appVersion: "1.1.4"))
    }

    @Test func staleFinishedBookNoLongerAsks() {
        let defaults = InMemoryDefaultsStore()
        policy(defaults).recordFinishedBook()

        #expect(!policy(defaults, daysLater: 8).consumePrompt(appVersion: "1.1.4"))
    }

    @Test func asksOnlyOncePerAppVersion() {
        let defaults = InMemoryDefaultsStore()
        policy(defaults).recordFinishedBook()
        #expect(policy(defaults).consumePrompt(appVersion: "1.1.4"))

        policy(defaults, daysLater: 200).recordFinishedBook()
        #expect(!policy(defaults, daysLater: 200).consumePrompt(appVersion: "1.1.4"))
    }

    @Test func waitsFourMonthsBeforeAskingAgainInANewVersion() {
        let defaults = InMemoryDefaultsStore()
        policy(defaults).recordFinishedBook()
        #expect(policy(defaults).consumePrompt(appVersion: "1.1.4"))

        policy(defaults, daysLater: 119).recordFinishedBook()
        #expect(!policy(defaults, daysLater: 119).consumePrompt(appVersion: "1.1.5"))

        policy(defaults, daysLater: 121).recordFinishedBook()
        #expect(policy(defaults, daysLater: 121).consumePrompt(appVersion: "1.1.5"))
    }
}
