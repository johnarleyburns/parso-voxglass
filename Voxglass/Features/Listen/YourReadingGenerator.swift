import Foundation
import VoxglassCore

#if canImport(FoundationModels)
import FoundationModels
#endif

/// Generates the short "Your reading" blurb with Apple's on-device Foundation
/// Model. `nil` means the model is unavailable, failed, or took longer than the
/// caller's timeout; the caller then shows the first-visit default copy.
enum YourReadingGenerator {
    @MainActor
    @available(iOS 27.0, *)
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability {
            return true
        }
        #endif
        return false
    }

    @MainActor
    @available(iOS 27.0, *)
    static func summary(
        for context: YourReadingContext,
        timeout: Duration = .seconds(7)
    ) async -> String? {
        guard isAvailable else { return nil }

        #if canImport(FoundationModels)
        return await withTaskGroup(of: String?.self) { group in
            group.addTask { @MainActor in
                do {
                    let session = LanguageModelSession(instructions: """
                        You write short, friendly reading summaries for Voxglass, an audiobook app. \
                        Keep the tone encouraging and specific. Never invent books or progress.
                        """)
                    let response = try await session.respond(
                        to: YourReadingSummaryComposer.prompt(for: context)
                    )
                    let cleaned = YourReadingSummaryComposer.sanitized(response.content)
                    return cleaned.isEmpty ? nil : cleaned
                } catch {
                    return nil
                }
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        #else
        return nil
        #endif
    }
}
