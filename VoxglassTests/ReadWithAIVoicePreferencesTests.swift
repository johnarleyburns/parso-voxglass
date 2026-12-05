import Foundation
import Testing
@testable import VoxglassCore

@Suite
struct ReadWithAIVoicePreferencesTests {
    @Test func aBookVoiceIsDurableAndAlsoBecomesTheDefaultForNewBooks() throws {
        let defaults = InMemoryDefaultsStore()
        let book = UUID()
        let choice = ReadWithAIVoicePreference(identifier: "com.apple.voice.ava", name: "Ava", language: "en-US")

        ReadWithAIVoicePreferences.set(choice, for: book, in: defaults)

        #expect(ReadWithAIVoicePreferences.preference(for: book, in: defaults) == choice)
        #expect(ReadWithAIVoicePreferences.defaultPreference(in: defaults) == choice)
        #expect(defaults.string(forKey: AppPreferencesStore.Keys.readWithAIVoiceIdentifier) == choice.identifier)
    }

    @Test func eachBookKeepsItsOwnVoiceWhenTheDefaultChanges() throws {
        let defaults = InMemoryDefaultsStore()
        let first = UUID()
        let second = UUID()
        let ava = ReadWithAIVoicePreference(identifier: "ava", name: "Ava", language: "en-US")
        let samantha = ReadWithAIVoicePreference(identifier: "samantha", name: "Samantha", language: "en-US")

        ReadWithAIVoicePreferences.set(ava, for: first, in: defaults)
        ReadWithAIVoicePreferences.set(samantha, for: second, in: defaults)

        #expect(ReadWithAIVoicePreferences.preference(for: first, in: defaults) == ava)
        #expect(ReadWithAIVoicePreferences.preference(for: second, in: defaults) == samantha)
    }

    @Test func legacySingleVoiceSettingMigratesWithoutResettingToAutomatic() throws {
        let defaults = InMemoryDefaultsStore()
        defaults.set("com.apple.voice.ava", forKey: AppPreferencesStore.Keys.readWithAIVoiceIdentifier)

        #expect(ReadWithAIVoicePreferences.defaultPreference(in: defaults).identifier == "com.apple.voice.ava")
    }

    @Test func eachBookRemembersItsSourceLanguage() throws {
        let defaults = InMemoryDefaultsStore()
        let first = UUID()
        let second = UUID()

        ReadWithAIVoicePreferences.setLanguage("pl", for: first, in: defaults)
        ReadWithAIVoicePreferences.setLanguage("it-IT", for: second, in: defaults)

        #expect(ReadWithAIVoicePreferences.language(for: first, in: defaults) == "pl")
        #expect(ReadWithAIVoicePreferences.language(for: second, in: defaults) == "it-IT")
        #expect(ReadWithAIVoicePreferences.language(for: UUID(), in: defaults) == nil)

        ReadWithAIVoicePreferences.setLanguage(nil, for: first, in: defaults)
        #expect(ReadWithAIVoicePreferences.language(for: first, in: defaults) == nil)
    }
}
