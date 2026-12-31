import Foundation
#if canImport(NaturalLanguage)
import NaturalLanguage
#endif

/// Language resolution shared by Read with AI imports, the per-book voice
/// picker, and the speech engine. EPUB `dc:language` values can be full
/// BCP-47 tags (`pl-PL`), ISO 639-2 codes (`pol`), or English names
/// (`Polish`); AVSpeechSynthesisVoice.language is normally BCP-47. Compare a
/// canonical primary subtag so all three agree.
public enum ReadWithAILanguage {
    public enum ChineseScript: String, Sendable {
        case hans = "Hans"
        case hant = "Hant"
    }

    /// Codes that identify "unknown" and should not trigger voice gating.
    private static let noSpecificLanguage: Set<String> = ["und", "mul", "unknown", "zxx"]

    /// Alternate primary subtags used by archive.org, EPUB, or iOS voices.
    private static let aliases: [String: String] = [
        "iw": "he",
        "in": "id",
        "ji": "yi",
        "jw": "jv",
        "mo": "ro",
        "sh": "sr",
        "tl": "fil",
        "nb": "no",
        "nn": "no",
        "cmn": "zh",
        "zho": "zh",
        "chi": "zh",
        "deu": "de",
        "ger": "de",
        "fre": "fr",
        "fra": "fr",
        "spa": "es",
        "por": "pt",
        "ita": "it",
        "rus": "ru",
        "jpn": "ja",
        "pol": "pl",
        "nld": "nl",
        "dut": "nl",
        "fin": "fi",
        "swe": "sv",
        "dan": "da",
        "nor": "no",
        "heb": "he",
        "ell": "el",
        "gre": "el",
        "ces": "cs",
        "cze": "cs",
        "hrv": "hr",
        "srp": "sr",
        "ukr": "uk",
        "bul": "bg",
        "ron": "ro",
        "rum": "ro",
        "hun": "hu",
        "cat": "ca",
        "lat": "la",
        "tgl": "fil",
        "ara": "ar",
        "hin": "hi",
        "tam": "ta",
        "gle": "ga",
        "yue": "yue",
        "urd": "ur",
        "mri": "mi",
        "mao": "mi",
        "lav": "lv",
        "ind": "id",
        "ltz": "lb",
        "fas": "fa",
        "per": "fa",
        "jav": "jv",
        "ceb": "ceb",
        "tel": "te",
        "mkd": "mk",
        "mac": "mk",
        "kor": "ko",
        "grc": "grc",
        "ang": "ang",
        "enm": "enm",
        "chu": "cu",
        "epo": "eo",
        "luo": "luo"
    ]

    /// Languages without an Apple system voice, and the modern voice that
    /// reads them: Greek for Ancient Greek, Italian for Latin.
    private static let standInVoiceLanguages = ["grc": "el", "la": "it"]

    /// The language of the system voice that should read a book, for choosing
    /// a voice and for telling the reader which one to download.
    public static func voiceLanguage(for bookLanguage: String?) -> String? {
        canonicalCode(bookLanguage).flatMap { standInVoiceLanguages[$0] } ?? bookLanguage
    }

    /// The canonical BCP-47 primary subtag used for matching, or nil when the
    /// input is empty or explicitly unknown/multilingual.
    public static func canonicalCode(_ raw: String?) -> String? {
        guard var value = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !value.isEmpty else { return nil }

        value = value.replacingOccurrences(of: "_", with: "-")
        // Some catalogues append a qualifier after a semicolon or comma.
        if let separator = value.firstIndex(where: { $0 == ";" || $0 == "," }) {
            value = String(value[..<separator]).trimmingCharacters(in: .whitespaces)
        }
        guard !value.isEmpty else { return nil }

        let primary = value.split(separator: "-").first.map(String.init) ?? value
        if noSpecificLanguage.contains(primary) { return nil }

        // Full language names ("Polish", "italiano") are rare but appear in
        // hand-built catalogues. Match the LibriVox table first, then fall
        // through to the subtag aliases.
        if let entry = LibriVoxLanguage.all.first(where: { language in
            language.id.caseInsensitiveCompare(primary) == .orderedSame
                || language.languageCode.caseInsensitiveCompare(primary) == .orderedSame
                || language.tokens.contains(where: { $0.caseInsensitiveCompare(value) == .orderedSame })
        }) {
            return aliases[entry.languageCode] ?? entry.languageCode
        }

        return aliases[primary] ?? primary
    }

    /// The written standard of a Chinese language tag. Apple voices use
    /// region tags (`zh-CN`, `zh-TW`, `zh-HK`) rather than script subtags, so
    /// both forms need to map to the same script.
    public static func chineseScript(for raw: String?) -> ChineseScript? {
        guard var value = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !value.isEmpty else { return nil }
        value = value.replacingOccurrences(of: "_", with: "-")
        if value.contains("hant") || value.hasSuffix("-tw")
            || value.hasSuffix("-hk") || value.hasSuffix("-mo") {
            return .hant
        }
        if value.contains("hans") || value.hasSuffix("-cn")
            || value.hasSuffix("-sg") {
            return .hans
        }
        return nil
    }

    /// Whether an installed voice language can read text in `bookLanguage`.
    /// A missing book language is intentionally permissive so callers keep the
    /// existing interface-language default instead of gating playback.
    public static func matches(bookLanguage: String?, voiceLanguage: String) -> Bool {
        guard let book = canonicalCode(bookLanguage) else { return true }
        let voice = canonicalCode(voiceLanguage)
        guard voice == book || voice == canonicalCode(self.voiceLanguage(for: book)) else { return false }
        // Chinese Simplified and Traditional are the same primary language but
        // different written standards. Do not silently read a Traditional book
        // with a mainland Simplified voice or vice versa.
        if book == "zh",
           let bookScript = chineseScript(for: bookLanguage),
           let voiceScript = chineseScript(for: voiceLanguage),
           bookScript != voiceScript {
            return false
        }
        return true
    }

    /// A human-readable language name for alert copy and voice rows.
    public static func displayName(for raw: String, locale: Locale = .current) -> String {
        let code = canonicalCode(raw) ?? raw
        if code == "zh", let script = chineseScript(for: raw) {
            let base = locale.localizedString(forLanguageCode: code)
                ?? Locale(identifier: "en").localizedString(forLanguageCode: code)
                ?? "Chinese"
            let suffix = script == .hans
                ? NSLocalizedString("Simplified", tableName: "Kanripo", bundle: .module, comment: "")
                : NSLocalizedString("Traditional", tableName: "Kanripo", bundle: .module, comment: "")
            return "\(base) (\(suffix))"
        }
        return locale.localizedString(forLanguageCode: code)
            ?? Locale(identifier: "en").localizedString(forLanguageCode: code)
            ?? raw
    }

    #if canImport(NaturalLanguage)
    /// Best-effort source-language detection for books imported before the
    /// per-book language was persisted. Conservative: short or ambiguous
    /// samples return nil rather than selecting the wrong voice.
    public static func detect(in text: String) -> String? {
        let sample = String(text.prefix(4_000))
        guard sample.count >= 120 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        guard let (language, confidence) = recognizer
            .languageHypotheses(withMaximum: 1)
            .first,
            confidence >= 0.5 else { return nil }
        return canonicalCode(language.rawValue)
    }
    #else
    public static func detect(in text: String) -> String? { nil }
    #endif
}
