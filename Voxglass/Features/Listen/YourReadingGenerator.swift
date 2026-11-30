import Foundation
import VoxglassCore

#if canImport(FoundationModels)
import FoundationModels
#endif

/// Generates the short "Your reading" blurb with Apple's on-device Foundation
/// Model. Every failure path falls back to the deterministic composer so the
/// section remains useful on devices where Apple Intelligence is unavailable.
enum YourReadingGenerator {
    @MainActor
    @available(iOS 27.0, *)
    static func summary(for context: YourReadingContext) async -> String {
        let fallback = YourReadingSummaryComposer.fallback(for: context)

        #if canImport(FoundationModels)
        guard case .available = SystemLanguageModel.default.availability else {
            return fallback
        }
        do {
            let session = LanguageModelSession(instructions: """
                You write short, friendly reading summaries for Voxglass, an audiobook app. \
                Keep the tone encouraging and specific. Never invent books or progress.
                """)
            let response = try await session.respond(to: YourReadingSummaryComposer.prompt(for: context))
            let cleaned = YourReadingSummaryComposer.sanitized(response.content)
            return cleaned.isEmpty ? fallback : cleaned
        } catch {
            return fallback
        }
        #else
        return fallback
        #endif
    }
}
