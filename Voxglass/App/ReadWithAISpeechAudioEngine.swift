import AVFoundation
import Foundation
import VoxglassCore
import os

/// AVSpeechSynthesizer-backed implementation of the existing playback seam.
/// `.voxtext` chapters are local, app-owned UTF-8 files; all other URLs remain
/// the responsibility of AVPlayerAudioEngine.
@MainActor
final class ReadWithAISpeechAudioEngine: NSObject, AudioEngine, @preconcurrency AVSpeechSynthesizerDelegate {
    private static let log = Logger(subsystem: "guru.parso.voxglass", category: "speech-audio")
    private let synthesizer = AVSpeechSynthesizer()
    private var text = ""
    private var utteranceStart = 0
    private var position: TimeInterval = 0
    private var estimatedDuration: TimeInterval?
    private var speaking = false
    private var activeRate: Float = 1
    private var activeVolume: Float = 1
    /// The concrete installed voice used to create the paused utterance.
    /// `AVSpeechSynthesizer.continueSpeaking()` cannot change this voice.
    private var activeVoiceIdentifier: String?
    /// Supplied by PlaybackCoordinator for the current book.  Keeping this on
    /// the engine means every newly-loaded chapter keeps that book's voice.
    private var preferredVoice = ReadWithAIVoicePreference.automatic
    /// The book's source language, used to choose an installed voice instead
    /// of falling back to the interface language.
    private var preferredLanguage: String? {
        didSet {
            // The reading pace depends on the language, so a language learned
            // after loading changes the length, and the time of the same place.
            guard oldValue != preferredLanguage, !text.isEmpty, estimatedDuration != nil else { return }
            let offset = Self.characterOffset(in: text, at: position, language: oldValue)
            estimatedDuration = ReadWithAIDurationEstimate.duration(for: text, language: preferredLanguage)
            position = Self.time(forCharacterOffset: offset, language: preferredLanguage)
        }
    }
    /// Delegate callbacks can arrive after `stopSpeaking(at: .immediate)`.
    /// Keep the exact utterance identity so a canceled voice never completes
    /// the newly-created voice's chapter.
    private var activeUtterance: AVSpeechUtterance?
    private var speechGeneration = 0

    var onPlaybackEnded: (@MainActor () -> Void)?
    var onPlaybackIssue: (@MainActor (AudioEngineIssue) -> Void)?
    var onWaitingForAudio: (@MainActor (Bool) -> Void)?
    var onItemChanged: (@MainActor () -> Void)?
    var onSilenceChanged: (@MainActor (Bool) -> Void)?
    var currentTime: TimeInterval { position }
    var duration: TimeInterval? { estimatedDuration }
    var isPlaying: Bool { speaking }
    var isReady: Bool { !text.isEmpty }
    var rate: Float { activeRate }
    var volume: Float { get { activeVolume } set { activeVolume = newValue } }
    var isEQEngaged: Bool { false }
    var hasPreloadedItem: Bool { false }
    var isCurrentItemPreloaded: Bool { false }
    var lastEndPosition: TimeInterval = 0
    var lastEndDuration: TimeInterval?
    var lastEndWasVerified = false

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            // No options: `.playback` already supports AirPlay and Bluetooth,
            // and Apple documents the explicit options as valid only with
            // input categories. A rejected call would leave the default
            // category in place, which goes silent when the screen locks.
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
        } catch {
            // A route can briefly reject a category transition (notably while
            // Bluetooth or AirPlay is settling) even though the synthesizer is
            // able to keep speaking through the already-active session. This
            // is not a playback failure; reporting it used to show the
            // "Playback Interrupted" alert over successfully playing text.
            // AVPlayerAudioEngine follows the same recoverable-error policy.
            Self.log.error("Speech audio session configuration failed: \(error, privacy: .public)")
        }
    }

    func load(url: URL, startTime: TimeInterval, lease: PlaybackLease?) async throws {
        defer { lease?.release() }
        guard url.pathExtension == "voxtext" else { throw AudioEngineError.unplayableAudio }
        stopImmediately()
        estimatedDuration = nil
        text = try String(contentsOf: url, encoding: .utf8)
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw AudioEngineError.unplayableAudio }
        // First-preview imports can reach the engine before BookPageView has
        // persisted the per-book language. Detect it from the chapter itself
        // so the very first utterance already uses Kyoko for Japanese, the
        // Hebrew voice for Hebrew, and the matching voice for every language.
        if preferredLanguage == nil {
            preferredLanguage = ReadWithAILanguage.detect(in: text)
        }
        activeVoiceIdentifier = nil
        estimatedDuration = ReadWithAIDurationEstimate.duration(for: text, language: preferredLanguage)
        position = min(max(0, startTime), estimatedDuration ?? startTime)
        utteranceStart = Self.characterOffset(in: text, at: position, language: preferredLanguage)
        lastEndPosition = 0
        lastEndDuration = estimatedDuration
        lastEndWasVerified = false
    }

    func setReadWithAIVoicePreference(_ preference: ReadWithAIVoicePreference) {
        preferredVoice = preference
    }

    var readWithAILanguage: String? { preferredLanguage }

    func setReadWithAILanguage(_ language: String?) {
        preferredLanguage = language
    }

    /// Used when a view detects the book language after the engine has already
    /// loaded (for example an older import with no stored language).
    func adoptReadWithAILanguage(_ language: String?) {
        guard let language, !language.isEmpty else { return }
        preferredLanguage = language
    }

    /// A voice belongs to an utterance and cannot be altered in place. Pause
    /// first, discard that utterance, then create its remainder with the newly
    /// selected voice.  `position` is maintained from word callbacks, so the
    /// replacement starts at the same spoken location.
    @discardableResult
    func restartReadWithAIVoice() -> Bool {
        guard !text.isEmpty, synthesizer.isSpeaking else { return false }
        let offset = Self.characterOffset(in: text, at: position, language: preferredLanguage)
        _ = synthesizer.pauseSpeaking(at: .immediate)
        stopImmediately()
        speak(from: offset)
        return true
    }

    func play() {
        // A repeated Play (lock screen, headphones) must not queue the same
        // text a second time behind the utterance already being spoken.
        if speaking, activeUtterance != nil, synthesizer.isSpeaking, !synthesizer.isPaused { return }
        let selectedVoice = Self.resolvedVoice(for: preferredVoice, language: preferredLanguage)
        if synthesizer.isPaused {
            guard activeVoiceIdentifier == selectedVoice?.identifier else {
                // Resuming preserves AVSpeechSynthesizer's original utterance
                // (and thus its original voice). Recreate the remainder at the
                // current word boundary so a newly chosen voice takes effect
                // on the very next Play press.
                let offset = Self.characterOffset(in: text, at: position, language: preferredLanguage)
                stopImmediately()
                speak(from: offset, voice: selectedVoice)
                return
            }
            configureAudioSession()
            speaking = true
            if !synthesizer.continueSpeaking() {
                let offset = Self.characterOffset(in: text, at: position, language: preferredLanguage)
                stopImmediately()
                speak(from: offset, voice: selectedVoice)
            }
        } else {
            speak(from: utteranceStart, voice: selectedVoice)
        }
    }
    func pause() {
        // `.immediate`, and reported at once: waiting for a word boundary can
        // take a while in Chinese, and the lock screen is told the state right
        // after this call returns.
        speaking = false
        guard synthesizer.isSpeaking else { return }
        synthesizer.pauseSpeaking(at: .immediate)
    }
    func seek(to position: TimeInterval) async {
        self.position = min(max(0, position), estimatedDuration ?? position)
        utteranceStart = Self.characterOffset(in: text, at: self.position, language: preferredLanguage)
        let resume = speaking
        stopImmediately()
        if resume { speak(from: utteranceStart) }
    }
    func setRate(_ rate: Float) {
        activeRate = min(max(rate, 0.5), 2.0)
    }
    func preloadNext(url: URL, lease: PlaybackLease?) { lease?.release() }
    func cancelPreload() {}
    func releasePlaybackLeases() {}
    func prefetchIntoCache(urls: [URL]) {}
    func setEQEngaged(_ engaged: Bool) {}
    func applyEQPreset(_ preset: EQPreset) {}
    func setEQGain(_ gain: Float, at band: Int) {}
    func setEQGains(_ gains: [Float]) {}

    private func speak(from offset: Int, voice: AVSpeechSynthesisVoice? = nil) {
        guard !text.isEmpty else { return }
        configureAudioSession()
        speechGeneration &+= 1
        let range = text.index(text.startIndex, offsetBy: min(offset, text.count))..<text.endIndex
        let utterance = AVSpeechUtterance(string: String(text[range]))
        utterance.rate = Self.appleRate(for: activeRate)
        utterance.volume = activeVolume
        let resolvedVoice = voice ?? Self.resolvedVoice(for: preferredVoice, language: preferredLanguage)
        utterance.voice = resolvedVoice
        activeVoiceIdentifier = resolvedVoice?.identifier
        activeUtterance = utterance
        utteranceStart = offset
        speaking = true
        synthesizer.speak(utterance)
    }

    private func stopImmediately() {
        speechGeneration &+= 1
        activeUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        speaking = false
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        guard utterance === activeUtterance else { return }
        let offset = utteranceStart + characterRange.location
        let time = Self.time(forCharacterOffset: offset, language: preferredLanguage)
        position = min(time, estimatedDuration ?? time)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance) {
        guard utterance === activeUtterance else { return }
        speaking = false
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didContinue utterance: AVSpeechUtterance) {
        guard utterance === activeUtterance else { return }
        speaking = true
    }
    /// Our own stops clear `activeUtterance` first, so this is the system
    /// dropping the speech. Stop claiming to play, and keep the place.
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        guard utterance === activeUtterance else { return }
        activeUtterance = nil
        speaking = false
        utteranceStart = Self.characterOffset(in: text, at: position, language: preferredLanguage)
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        guard utterance === activeUtterance else { return }
        activeUtterance = nil
        speaking = false
        position = estimatedDuration ?? position
        lastEndPosition = position
        lastEndDuration = estimatedDuration
        lastEndWasVerified = estimatedDuration != nil
        onPlaybackEnded?()
    }

    private static func appleRate(for rate: Float) -> Float {
        AVSpeechUtteranceDefaultSpeechRate * min(max(rate, 0.5), 2.0)
    }

    /// Resolves the installed voice for the book's language. `Read with AI`
    /// must never silently read a Polish book with an English voice merely
    /// because English is the interface language.
    static func resolvedVoice(
        for preference: ReadWithAIVoicePreference,
        language: String? = nil
    ) -> AVSpeechSynthesisVoice? {
        ReadWithAIVoiceCatalog.bestVoice(for: language, preference: preference)
    }

    /// Displayed in Now Playing beside the selector. Keep this on the engine
    /// so the label describes the exact voice that new utterances receive.
    static var selectedVoiceDisplayName: String {
        voiceDisplayName(for: ReadWithAIVoicePreferences.defaultPreference())
    }

    static func voiceDisplayName(
        for preference: ReadWithAIVoicePreference,
        language: String? = nil
    ) -> String {
        ReadWithAIVoiceCatalog.displayName(for: preference, language: language)
    }
    // Positions are in normal-speed time, as AVPlayer reports them and as
    // chapter durations are stored. Scaling them by the speed made a slowed
    // chapter reach its "end" while text was still unread.
    private static func characterOffset(
        in text: String,
        at time: TimeInterval,
        language: String?
    ) -> Int {
        let cps = ReadWithAIDurationEstimate.charactersPerSecond(language: language)
        return min(text.count, max(0, Int((time * cps).rounded())))
    }

    private static func time(
        forCharacterOffset offset: Int,
        language: String?
    ) -> TimeInterval {
        let cps = ReadWithAIDurationEstimate.charactersPerSecond(language: language)
        return Double(offset) / cps
    }
}


/// Installed-voice selection for Read with AI. The book's own language is the
/// filter; the interface language is only a fallback when the book language is
/// unknown (for example a Files import with no `dc:language`).
@MainActor
enum ReadWithAIVoiceCatalog {
    static func voices(for language: String?) -> [AVSpeechSynthesisVoice] {
        let all = AVSpeechSynthesisVoice.speechVoices()
        if let language,
           ReadWithAILanguage.canonicalCode(language) != nil {
            return all
                .filter {
                    ReadWithAILanguage.matches(
                        bookLanguage: language,
                        voiceLanguage: $0.language
                    )
                }
                .sorted { ranked($0, $1, bookLanguage: language) }
        }

        let interfaceCode = Locale.autoupdatingCurrent.language.languageCode?.identifier
        return all
            .filter {
                ReadWithAILanguage.canonicalCode($0.language) == interfaceCode
            }
            .sorted { ranked($0, $1) }
    }

    /// The exact installed voice a new utterance should use. An explicit
    /// preference wins only when it belongs to the book's language; otherwise
    /// the best installed voice for that language takes over automatically.
    static func bestVoice(
        for language: String?,
        preference: ReadWithAIVoicePreference
    ) -> AVSpeechSynthesisVoice? {
        let code = ReadWithAILanguage.canonicalCode(language)

        // Unknown-language books keep the old behavior: an installed explicit
        // choice wins even when it is not in the interface language.
        if code == nil {
            let all = AVSpeechSynthesisVoice.speechVoices()
            if !preference.identifier.isEmpty,
               let selected = all.first(where: { $0.identifier == preference.identifier }) {
                return selected
            }
            if let name = preference.name,
               let selected = all.first(where: {
                   $0.name.caseInsensitiveCompare(name) == .orderedSame
                       && (preference.language == nil || $0.language == preference.language)
               }) {
                return selected
            }
        }

        let candidates = voices(for: language)
        guard !candidates.isEmpty else { return nil }

        if !preference.identifier.isEmpty,
           let selected = candidates.first(where: { $0.identifier == preference.identifier }) {
            return selected
        }
        if let name = preference.name,
           let selected = candidates.first(where: {
               $0.name.caseInsensitiveCompare(name) == .orderedSame
                   && (preference.language == nil || $0.language == preference.language)
           }) {
            return selected
        }

        let isEnglishDefault = code == nil || code == "en"
        if isEnglishDefault,
           let ava = candidates.first(where: {
               $0.name.caseInsensitiveCompare("Ava") == .orderedSame
           }) {
            return ava
        }
        // Arthur must never become the automatic fallback merely because its
        // opaque identifier sorts first. It remains selectable explicitly.
        if let first = candidates.first(where: {
            $0.name.caseInsensitiveCompare("Arthur") != .orderedSame
        }) {
            return first
        }
        return candidates.first
    }

    static func hasInstalledVoice(for language: String?) -> Bool {
        guard let language,
              ReadWithAILanguage.canonicalCode(language) != nil else {
            return true
        }
        return !voices(for: language).isEmpty
    }

    static func displayName(
        for preference: ReadWithAIVoicePreference,
        language: String?
    ) -> String {
        bestVoice(for: language, preference: preference)?.name ?? "System Default"
    }

    private static func ranked(
        _ lhs: AVSpeechSynthesisVoice,
        _ rhs: AVSpeechSynthesisVoice,
        bookLanguage: String? = nil
    ) -> Bool {
        let lhsQuality = qualityScore(lhs)
        let rhsQuality = qualityScore(rhs)
        if lhsQuality != rhsQuality { return lhsQuality > rhsQuality }

        if let bookLanguage,
           let script = ReadWithAILanguage.chineseScript(for: bookLanguage) {
            let lhsScore = chineseVoiceScore(lhs.language, script: script)
            let rhsScore = chineseVoiceScore(rhs.language, script: script)
            if lhsScore != rhsScore { return lhsScore > rhsScore }
        }

        let currentLocale = Locale.autoupdatingCurrent.identifier
        let lhsExact = lhs.language == currentLocale
        let rhsExact = rhs.language == currentLocale
        if lhsExact != rhsExact { return lhsExact }

        return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }

    private static func chineseVoiceScore(
        _ language: String,
        script: ReadWithAILanguage.ChineseScript
    ) -> Int {
        let value = language.lowercased()
        switch script {
        case .hans:
            if value == "zh-cn" || value == "zh_cn" { return 4 }
            if value == "zh-sg" || value == "zh_sg" { return 3 }
        case .hant:
            if value == "zh-tw" || value == "zh_tw" { return 4 }
            if value == "zh-hk" || value == "zh_hk" { return 3 }
        }
        if value == "zh" { return 1 }
        return 0
    }

    private static func qualityScore(_ voice: AVSpeechSynthesisVoice) -> Int {
        switch voice.quality {
        case .premium: 3
        case .enhanced: 2
        default: 1
        }
    }
}
