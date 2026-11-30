import Foundation

/// One book considered by the weekly "Your reading" blurb.
public struct YourReadingBook: Equatable, Sendable {
    public var title: String
    public var author: String?
    /// 0...1 completion fraction.
    public var progress: Double
    public var isFinished: Bool

    public init(title: String, author: String? = nil, progress: Double = 0, isFinished: Bool = false) {
        self.title = title
        self.author = author
        self.progress = progress
        self.isFinished = isFinished
    }
}

/// The small, on-device snapshot used to prompt Apple Foundation Models. It is
/// intentionally free of view and persistence types so it can be tested on the
/// host and reused by any reading surface.
public struct YourReadingContext: Equatable, Sendable {
    public var recentBooks: [YourReadingBook]
    public var recommendationTitles: [String]
    public var isBeginningOfWeek: Bool
    public var hasLibrary: Bool

    public init(
        recentBooks: [YourReadingBook],
        recommendationTitles: [String] = [],
        isBeginningOfWeek: Bool = false,
        hasLibrary: Bool = false
    ) {
        self.recentBooks = recentBooks
        self.recommendationTitles = recommendationTitles
        self.isBeginningOfWeek = isBeginningOfWeek
        self.hasLibrary = hasLibrary
    }
}

/// Pure prompt and fallback composition for "Your reading". The Foundation
/// Models session lives in the app target; this type stays deterministic and
/// host-testable.
public enum YourReadingSummaryComposer {
    public static let maximumLength = 420

    /// The default non-AI copy. It is intentionally a welcoming first-visit
    /// nudge rather than a data-driven summary, and is long enough to fill the
    /// four-line surface on a phone.
    public static let defaultText = sanitized("""
        Welcome to Voxglass. Start with one of the recommended books below, or open My Books and choose something that catches your eye. Listen for a few minutes each day, and this space will become your weekly reading summary, with the books you have started and the ones you are close to finishing. Every feature is free, and your progress stays on this device.
        """)

    public static func fallback(for context: YourReadingContext) -> String {
        if context.recentBooks.isEmpty {
            if let recommendation = context.recommendationTitles.first, !recommendation.isEmpty {
                return sanitized("A new week is a good time to start. Try “\(displayTitle(recommendation))” or another recommended book.")
            }
            if context.hasLibrary {
                return sanitized("Pick a book from My Books and your weekly reading summary will appear here.")
            }
            return sanitized("Start a book from My Books and your weekly reading summary will appear here.")
        }

        if let nearlyDone = context.recentBooks
            .filter({ !$0.isFinished && $0.progress >= 0.6 })
            .max(by: { $0.progress < $1.progress }) {
            let percent = Int((min(max(nearlyDone.progress, 0), 1) * 100).rounded())
            return sanitized("You're \(percent)% through “\(displayTitle(nearlyDone.title))”. A few more chapters will finish it.")
        }

        if let finished = context.recentBooks.first(where: \.isFinished) {
            return sanitized("You finished “\(displayTitle(finished.title))” this week. Ready for the next one?")
        }

        if context.isBeginningOfWeek {
            let title = displayTitle(context.recentBooks[0].title)
            return sanitized("You've started “\(title)”. Keep the momentum going this week.")
        }

        let titles = context.recentBooks.prefix(2).map { "“\(displayTitle($0.title))”" }
        if titles.count == 2 {
            return sanitized("This week you listened to \(titles[0]) and \(titles[1]). Pick up where you left off.")
        }
        return sanitized("This week you listened to \(titles[0]). Pick up where you left off.")
    }

    /// Archive titles often arrive as "Title, by Author". Keep the summary
    /// conversational instead of repeating the author credit inside the title.
    public static func displayTitle(_ title: String) -> String {
        guard let range = title.range(of: ", by ", options: .backwards) else {
            return title
        }
        let trimmed = String(title[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? title : trimmed
    }

    public static func prompt(for context: YourReadingContext) -> String {
        var lines: [String] = [
            "Write a warm, concise reading nudge for an audiobook app.",
            "Return plain text only. No markdown, bullets, emoji, or surrounding quotation marks.",
            "Write at most four short sentences and \(maximumLength) characters.",
            "Mention book titles exactly as written.",
            context.isBeginningOfWeek
                ? "It is the beginning of the week, so focus on books the listener has already started."
                : "Summarize what the listener read during the past week.",
            "If a book is at least 60% complete, encourage finishing it by name.",
            "If there is no listening history, encourage trying one of the recommended books.",
            ""
        ]

        if context.recentBooks.isEmpty {
            lines.append("Listening history: none.")
            if !context.recommendationTitles.isEmpty {
                lines.append("Recommended books: \(context.recommendationTitles.prefix(4).joined(separator: "; ")).")
            }
        } else {
            lines.append("Listening history:")
            for book in context.recentBooks.prefix(6) {
                let percent = Int((min(max(book.progress, 0), 1) * 100).rounded())
                let author = book.author.map { " by \($0)" } ?? ""
                let finished = book.isFinished ? " (finished)" : ""
                lines.append("- “\(displayTitle(book.title))”\(author): \(percent)% complete\(finished).")
            }
            if !context.recommendationTitles.isEmpty {
                lines.append("Also recommended: \(context.recommendationTitles.prefix(3).joined(separator: "; ")).")
            }
        }

        lines.append("Return only the blurb.")
        return lines.joined(separator: "\n")
    }

    /// Normalizes model output so it fits a two-line label: strip markdown and
    /// line breaks, collapse whitespace, and cap the length.
    public static func sanitized(_ text: String) -> String {
        let stripped = text
            .replacingOccurrences(of: "*", with: "")
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
        let collapsed = stripped
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        let trimmed = collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maximumLength else { return trimmed }
        let end = trimmed.index(trimmed.startIndex, offsetBy: maximumLength - 1)
        return String(trimmed[..<end]).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }
}
