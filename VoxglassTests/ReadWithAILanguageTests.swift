import Testing
@testable import VoxglassCore

@Suite struct ReadWithAILanguageTests {
    @Test func canonicalizesEPUBArchiveAndVoiceLanguageForms() {
        #expect(ReadWithAILanguage.canonicalCode("pl-PL") == "pl")
        #expect(ReadWithAILanguage.canonicalCode("pol") == "pl")
        #expect(ReadWithAILanguage.canonicalCode("Polish") == "pl")
        #expect(ReadWithAILanguage.canonicalCode("it-IT") == "it")
        #expect(ReadWithAILanguage.canonicalCode("ita") == "it")
        #expect(ReadWithAILanguage.canonicalCode("deu") == "de")
        #expect(ReadWithAILanguage.canonicalCode("nb-NO") == "no")
        #expect(ReadWithAILanguage.canonicalCode("zh-Hans") == "zh")
        #expect(ReadWithAILanguage.canonicalCode("fil-PH") == "fil")
        #expect(ReadWithAILanguage.canonicalCode("tgl") == "fil")
        #expect(ReadWithAILanguage.canonicalCode("jpn") == "ja")
        #expect(ReadWithAILanguage.canonicalCode("Japanese") == "ja")
        #expect(ReadWithAILanguage.canonicalCode("ja-JP") == "ja")
        #expect(ReadWithAILanguage.canonicalCode("heb") == "he")
        #expect(ReadWithAILanguage.canonicalCode("Hebrew") == "he")
        #expect(ReadWithAILanguage.canonicalCode("he-IL") == "he")
        #expect(ReadWithAILanguage.canonicalCode("und") == nil)
        #expect(ReadWithAILanguage.canonicalCode("mul") == nil)
        #expect(ReadWithAILanguage.canonicalCode("  ") == nil)
    }

    @Test func matchesRegionalVoicesToTheirBookLanguage() {
        #expect(ReadWithAILanguage.matches(bookLanguage: "pl", voiceLanguage: "pl-PL"))
        #expect(ReadWithAILanguage.matches(bookLanguage: "pol", voiceLanguage: "pl-PL"))
        #expect(ReadWithAILanguage.matches(bookLanguage: "pt-BR", voiceLanguage: "pt-PT"))
        #expect(!ReadWithAILanguage.matches(bookLanguage: "pl", voiceLanguage: "en-US"))
        #expect(!ReadWithAILanguage.matches(bookLanguage: "it", voiceLanguage: "en-GB"))
        // Unknown/multilingual books keep the caller's existing default voice.
        #expect(ReadWithAILanguage.matches(bookLanguage: nil, voiceLanguage: "en-US"))
        #expect(ReadWithAILanguage.matches(bookLanguage: "und", voiceLanguage: "en-US"))
    }

    @Test func detectionRecognizesPolishProse() {
        let polish = """
        W początkach waszego rodu, gdy jeszcze mieszkał w lasach i puszczach, \
        nie było między wami ani książąt, ani kasztelanów, jeno prości rycerze. \
        Lecz gdy się rozrodzili i wzmogli w bogactwa, poczęli sięgać po dostojeństwa.
        """
        #expect(ReadWithAILanguage.detect(in: polish) == "pl")
    }
}
