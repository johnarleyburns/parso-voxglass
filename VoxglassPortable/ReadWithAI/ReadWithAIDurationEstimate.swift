import Foundation

/// A deterministic, on-device duration estimate for system-voice text
/// playback. Keeping it shared by import and playback ensures chapter and book
/// remaining-time displays agree with the speech engine's progress model.
public enum ReadWithAIDurationEstimate {
    public static let charactersPerSecondAtNormalRate = 14.0
    /// Japanese system voices speak substantially slower than Latin-script
    /// voices. Keep import estimates and playback progress on the same clock.
    public static let japaneseCharactersPerSecondAtNormalRate = 7.0
    /// Hebrew system voices speak more slowly than the English default.
    /// Keep import estimates and playback progress on the same clock.
    public static let hebrewCharactersPerSecondAtNormalRate = 12.0

    public static func charactersPerSecond(rate: Float = 1, language: String? = nil) -> Double {
        let base: Double
        if isJapanese(language) {
            base = japaneseCharactersPerSecondAtNormalRate
        } else if isHebrew(language) {
            base = hebrewCharactersPerSecondAtNormalRate
        } else {
            base = charactersPerSecondAtNormalRate
        }
        return base * Double(min(max(rate, 0.5), 2.0))
    }

    public static func duration(
        for text: String,
        rate: Float = 1,
        language: String? = nil
    ) -> TimeInterval {
        Double(text.count) / charactersPerSecond(rate: rate, language: language)
    }

    public static func isJapanese(_ language: String?) -> Bool {
        let code = language?.lowercased() ?? ""
        return code == "jpn" || code.hasPrefix("ja")
    }

    public static func isHebrew(_ language: String?) -> Bool {
        let code = language?.lowercased() ?? ""
        return code.hasPrefix("he") || code.hasPrefix("iw") || code.hasPrefix("heb")
    }
}
