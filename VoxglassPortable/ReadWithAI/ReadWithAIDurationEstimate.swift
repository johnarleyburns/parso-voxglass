import Foundation

/// A deterministic, on-device duration estimate for system-voice text
/// playback. Keeping it shared by import and playback ensures chapter and book
/// remaining-time displays agree with the speech engine's progress model.
public enum ReadWithAIDurationEstimate {
    public static let charactersPerSecondAtNormalRate = 14.0
    /// Japanese system voices speak substantially slower than Latin-script
    /// voices. Keep import estimates and playback progress on the same clock.
    public static let japaneseCharactersPerSecondAtNormalRate = 7.0

    public static func charactersPerSecond(rate: Float = 1, language: String? = nil) -> Double {
        let base = isJapanese(language)
            ? japaneseCharactersPerSecondAtNormalRate
            : charactersPerSecondAtNormalRate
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
        language?.lowercased().hasPrefix("ja") == true
    }
}
