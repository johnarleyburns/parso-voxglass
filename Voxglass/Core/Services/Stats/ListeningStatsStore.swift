import Foundation

/// Records and aggregates on-device listening events (§5). Events are logged for
/// **all** users (privacy-safe, local only, no telemetry), and viewing the stats
/// is free. `book_id` uses `ON DELETE SET NULL` so lifetime totals stay
/// correct after a book is removed.
@MainActor
public final class ListeningStatsStore: ObservableObject {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    // MARK: - Recording

    public func record(bookID: UUID?, seconds: Double, at date: Date = Date()) async {
        guard seconds > 0 else { return }
        do {
            try await database.prepare()
            try await database.execute("""
            INSERT INTO listening_events (id, book_id, seconds, occurred_at)
            VALUES (?, ?, ?, ?)
            """, [
                .string(UUID().uuidString),
                bookID.map { ModelMapping.databaseValue($0) } ?? .null,
                .double(seconds),
                .double(date.timeIntervalSince1970)
            ])
        } catch {
            // Stats are best-effort; never surface a logging failure to playback.
        }
    }

    // MARK: - Aggregates

    public func totalTime() async -> TimeInterval {
        (try? await scalar("SELECT COALESCE(SUM(seconds), 0) AS total FROM listening_events", column: "total")) ?? 0
    }

    /// Per-day totals for the last `days` days, keyed by the start of each day.
    public func dailyTotals(days: Int, calendar: Calendar = .current, now: Date = Date()) async -> [Date: TimeInterval] {
        let cutoff = calendar.startOfDay(for: now).addingTimeInterval(-Double(max(0, days - 1)) * 86_400)
        guard let rows = try? await query("""
        SELECT occurred_at, seconds FROM listening_events
        WHERE occurred_at >= ?
        """, [.double(cutoff.timeIntervalSince1970)]) else {
            return [:]
        }
        var totals: [Date: TimeInterval] = [:]
        for row in rows {
            guard let ts = row.double("occurred_at"), let secs = row.double("seconds") else { continue }
            let day = calendar.startOfDay(for: Date(timeIntervalSince1970: ts))
            totals[day, default: 0] += secs
        }
        return totals
    }

    public func currentStreak(calendar: Calendar = .current, now: Date = Date()) async -> Int {
        let totals = await dailyTotals(days: 400, calendar: calendar, now: now)
        return Self.currentStreak(dayTotals: totals, calendar: calendar, now: now)
    }

    public func topAuthors(limit: Int = 5) async -> [(term: String, seconds: TimeInterval)] {
        await topTerms(axis: "author", limit: limit)
    }

    public func topSubjects(limit: Int = 5) async -> [(term: String, seconds: TimeInterval)] {
        await topTerms(axis: "subject", limit: limit)
    }

    /// Listening stats should report real genres, not catalog plumbing tags
    /// such as "Librivox" or "Audiobooks". Map raw subject terms through the
    /// curated LibriVox/Gutenberg browse categories and combine their seconds.
    public func topGenres(limit: Int = 10) async -> [(term: String, seconds: TimeInterval)] {
        let raw = await topTerms(axis: "subject", limit: 500)
        return Self.canonicalGenres(from: raw, limit: limit)
    }

    public static func canonicalGenres(
        from terms: [(term: String, seconds: TimeInterval)],
        limit: Int = 10
    ) -> [(term: String, seconds: TimeInterval)] {
        var totals: [String: TimeInterval] = [:]
        for item in terms {
            guard let category = LibriVoxBrowseCategory.category(forSubjects: [item.term])
                ?? fallbackGenre(for: item.term) else { continue }
            totals[category.title, default: 0] += item.seconds
        }
        return totals
            .map { (term: $0.key, seconds: $0.value) }
            .sorted { $0.seconds > $1.seconds }
            .prefix(max(0, limit))
            .map { $0 }
    }

    private static func fallbackGenre(for raw: String) -> LibriVoxBrowseCategory? {
        let term = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return nil }
        if term.contains("librivox") || term.contains("audiobook") || term.contains("audio book") {
            return nil
        }
        let synonyms: [(String, LibriVoxBrowseCategory)] = [
            ("literature", .generalFiction),
            ("literary", .generalFiction),
            ("science fiction", .scienceFiction),
            ("fiction", .generalFiction),
            ("novel", .generalFiction),
            ("short story", .shortStories),
            ("short stories", .shortStories),
            ("poem", .poetry),
            ("poetry", .poetry),
            ("play", .dramaPlays),
            ("drama", .dramaPlays),
            ("history", .history),
            ("biography", .biography),
            ("autobiography", .biography),
            ("memoir", .biography),
            ("science", .scienceNature),
            ("nature", .scienceNature),
            ("religion", .religion),
            ("scripture", .religion),
            ("essay", .essaysIdeas),
            ("criticism", .essaysIdeas),
            ("travel", .travel),
            ("exploration", .travel),
            ("romance", .romance),
            ("humour", .satireHumor),
            ("humor", .satireHumor),
            ("satire", .satireHumor),
            ("mystery", .mysteryCrime),
            ("detective", .mysteryCrime),
            ("crime", .mysteryCrime),
            ("horror", .horrorGothic),
            ("gothic", .horrorGothic),
            ("supernatural", .horrorGothic),
            ("fantasy", .fantasyMythology),
            ("mythology", .fantasyMythology),
            ("fairy tale", .fantasyMythology),
            ("folklore", .fantasyMythology),
            ("adventure", .adventure),
            ("western", .adventure),
            ("war", .warMilitary),
            ("military", .warMilitary),
            ("philosophy", .philosophyMind),
            ("psychology", .philosophyMind),
            ("ancient", .ancientWorld),
            ("classic", .ancientWorld),
            ("children", .generalFiction),
            ("young adult", .generalFiction)
        ]
        for (needle, category) in synonyms where term.contains(needle) {
            return category
        }
        return nil
    }

    private func topTerms(axis: String, limit: Int) async -> [(term: String, seconds: TimeInterval)] {
        guard let rows = try? await query("""
        SELECT bt.term AS term, SUM(le.seconds) AS total
        FROM listening_events le
        JOIN book_taste bt ON bt.book_id = le.book_id
        WHERE bt.axis = ? AND le.book_id IS NOT NULL
        GROUP BY bt.term
        ORDER BY total DESC
        LIMIT ?
        """, [.string(axis), .int(Int64(max(0, limit)))]) else {
            return []
        }
        return rows.compactMap { row in
            guard let term = row.string("term"), let total = row.double("total") else { return nil }
            return (term, total)
        }
    }

    // MARK: - Pure streak helper (testable)

    public static func currentStreak(dayTotals: [Date: TimeInterval], calendar: Calendar = .current, now: Date = Date()) -> Int {
        let activeDays = Set(
            dayTotals
                .filter { $0.value > 0 }
                .keys
                .map { calendar.startOfDay(for: $0) }
        )
        guard !activeDays.isEmpty else { return 0 }

        var cursor = calendar.startOfDay(for: now)
        // Allow the streak to count from yesterday if there's no listening yet today.
        if !activeDays.contains(cursor) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor),
                  activeDays.contains(yesterday) else {
                return 0
            }
            cursor = yesterday
        }

        var streak = 0
        while activeDays.contains(cursor) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return streak
    }

    // MARK: - Query helpers

    private func scalar(_ sql: String, _ bindings: [DatabaseValue] = [], column: String) async throws -> TimeInterval {
        try await database.prepare()
        let rows = try await database.query(sql, bindings)
        return rows.first?.double(column) ?? 0
    }

    private func query(_ sql: String, _ bindings: [DatabaseValue] = []) async throws -> [DatabaseRow] {
        try await database.prepare()
        return try await database.query(sql, bindings)
    }
}
