import Foundation
import Testing

/// Guards the localization contract for every user-visible string catalog.
/// The catalogs are the source of truth for the app, Watch, and widget UI.
@Suite struct LocalizationCoverageTests {
    private static let locales = [
        "en-GB", "de", "fr", "es", "it", "pt-BR", "nl", "pl", "fi",
        "ru", "he", "el", "fa", "zh-Hans", "zh-Hant", "ja"
    ]

    private func catalogURLs() throws -> [URL] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try FileManager.default
            .subpathsOfDirectory(atPath: root.path)
            .filter { $0.hasSuffix(".xcstrings") }
            .map { root.appendingPathComponent($0) }
            .filter { !$0.pathComponents.contains(".build") }
    }

    private func hasTranslatedValue(_ localization: [String: Any]?) -> Bool {
        guard let localization else { return false }
        if let unit = localization["stringUnit"] as? [String: Any],
           unit["state"] as? String == "translated",
           let value = unit["value"] as? String,
           !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        if let set = localization["stringSet"] as? [String: Any],
           set["state"] as? String == "translated",
           let values = set["values"] as? [String],
           !values.isEmpty,
           values.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            return true
        }
        if let variations = localization["variations"] as? [String: Any] {
            for forms in variations.values {
                guard let forms = forms as? [String: Any] else { return false }
                for form in forms.values {
                    guard let form = form as? [String: Any],
                          let unit = form["stringUnit"] as? [String: Any],
                          unit["state"] as? String == "translated",
                          let value = unit["value"] as? String,
                          !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        return false
                    }
                }
            }
            return true
        }
        return false
    }

    @Test func everyUserVisibleStringHasAllTranslations() throws {
        for url in try catalogURLs() {
            let data = try Data(contentsOf: url)
            let object = try JSONSerialization.jsonObject(with: data)
            let payload = try #require(object as? [String: Any])
            let strings = try #require(payload["strings"] as? [String: Any])
            for (key, rawEntry) in strings {
                guard let entry = rawEntry as? [String: Any],
                      entry["shouldTranslate"] as? Bool != false,
                      entry["extractionState"] as? String != "stale",
                      !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      let localizations = entry["localizations"] as? [String: Any] else {
                    continue
                }
                for locale in Self.locales {
                    let localization = localizations[locale] as? [String: Any]
                    #expect(
                        hasTranslatedValue(localization),
                        "\(url.lastPathComponent): \(key) is missing a translated \(locale) value"
                    )
                }
            }
        }
    }
}
