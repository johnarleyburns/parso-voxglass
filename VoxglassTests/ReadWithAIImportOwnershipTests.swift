import Foundation
import Testing
@testable import VoxglassCore

@Suite
struct ReadWithAIImportOwnershipTests {
    @Test func localReadWithAIImportIsImmediatelyVisibleInMyBooks() async throws {
        let database = AppDatabase.makeTemporaryDatabase(named: "read-ai-owned-\(UUID())")
        let repository = LibraryRepository(database: database)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let textURL = directory.appendingPathComponent("chapter.voxtext")
        try "A readable local PDF chapter.".write(to: textURL, atomically: true, encoding: .utf8)

        let text = "A readable local PDF chapter."
        let book = try await repository.importReadWithAI(ReadWithAIImport(
            title: "Local opinion", authors: [], sourceTitle: "Files",
            chapters: [ReadWithAIChapterImport(title: "Page 1", textURL: textURL)]
        ))

        #expect(!book.book.isPending)
        #expect(book.chapters.first?.duration == ReadWithAIDurationEstimate.duration(for: text))
        let library = try await repository.fetchLibrary()
        #expect(library.first(where: { $0.book.id == book.book.id })?.book.isPending == false)
    }

    @Test func reimportingAStaleGutenbergPreviewReplacesItsChapters() async throws {
        let database = AppDatabase.makeTemporaryDatabase(named: "read-ai-refresh-\(UUID())")
        let repository = LibraryRepository(database: database)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        func chapter(_ title: String, _ text: String) throws -> ReadWithAIChapterImport {
            let url = directory.appendingPathComponent("\(UUID()).voxtext")
            try text.write(to: url, atomically: true, encoding: .utf8)
            return ReadWithAIChapterImport(title: title, textURL: url)
        }

        let stale = try await repository.importReadWithAI(ReadWithAIImport(
            title: "Frankenstein",
            authors: ["Mary Shelley", "mary shelley"],
            sourceTitle: "Project Gutenberg",
            stableIdentifier: "gutenberg-84",
            isPending: true,
            chapters: [try chapter(
                "The Project Gutenberg eBook of Frankenstein",
                "Project Gutenberg header and license boilerplate."
            )]
        ))
        #expect(stale.book.authors == ["Mary Shelley"])

        let refreshed = try await repository.importReadWithAI(ReadWithAIImport(
            title: "Frankenstein",
            authors: ["Mary Shelley"],
            sourceTitle: "Project Gutenberg",
            stableIdentifier: "gutenberg-84",
            isPending: true,
            chapters: [
                try chapter("Chapter 1", "First chapter text."),
                try chapter("Chapter 2", "Second chapter text."),
                try chapter("Chapter 3", "Third chapter text.")
            ]
        ))

        #expect(refreshed.book.id == stale.book.id)
        #expect(refreshed.book.isPending)
        #expect(refreshed.chapters.map(\.title) == ["Chapter 1", "Chapter 2", "Chapter 3"])
        let stored = try await repository.bookWithChapters(forBookID: stale.book.id)
        #expect(stored?.chapters.map(\.title) == ["Chapter 1", "Chapter 2", "Chapter 3"])
    }

    @Test(arguments: ["china-and-the-manchus", "china-and-the-chinese"])
    func gilesGutenbergEpubsImportIntoTheLibrary(_ fixture: String) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let chapters = try await chapters(fromFixture: fixture, directory: directory)

        let database = AppDatabase.makeTemporaryDatabase(named: "read-ai-\(fixture)-\(UUID())")
        let repository = LibraryRepository(database: database)
        let book = try await repository.importReadWithAI(ReadWithAIImport(
            title: fixture,
            authors: ["Herbert Allen Giles"],
            sourceTitle: "Project Gutenberg",
            stableIdentifier: "gutenberg-test-\(fixture)",
            isPending: true,
            chapters: chapters
        ))
        #expect(book.chapters.count >= 5)
    }

    @Test(arguments: EPUBRandomSample.fixtures)
    func randomGutenbergSampleImportsIntoTheLibrary(_ fixture: String) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let chapters = try await chapters(fromFixture: fixture, directory: directory)
        #expect(!chapters.isEmpty)

        let database = AppDatabase.makeTemporaryDatabase(named: "read-ai-sample-\(fixture)-\(UUID())")
        let repository = LibraryRepository(database: database)
        let book = try await repository.importReadWithAI(ReadWithAIImport(
            title: fixture,
            authors: ["Project Gutenberg"],
            sourceTitle: "Project Gutenberg",
            stableIdentifier: "gutenberg-random-\(fixture)",
            isPending: true,
            chapters: chapters
        ))

        #expect(!book.chapters.isEmpty)
        #expect(book.chapters.allSatisfy { !$0.title.isEmpty })
        #expect(Set(book.chapters.map(\.id)).count == book.chapters.count)
    }

    @Test func reimportingGilesWithDuplicateHeadingsDoesNotCollide() async throws {
        let fixture = "china-and-the-chinese"
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let chapters = try await chapters(fromFixture: fixture, directory: directory)
        #expect(Set(chapters.map(\.title)).count < chapters.count)

        let database = AppDatabase.makeTemporaryDatabase(named: "read-ai-giles-refresh-\(UUID())")
        let repository = LibraryRepository(database: database)
        let first = try await repository.importReadWithAI(ReadWithAIImport(
            title: fixture,
            authors: ["Herbert Allen Giles"],
            sourceTitle: "Project Gutenberg",
            stableIdentifier: "gutenberg-test-\(fixture)",
            isPending: true,
            chapters: chapters
        ))

        // Force the refresh path while duplicate headings exist. Reusing one
        // existing chapter ID for both duplicates used to violate the chapters
        // primary key, which surfaced as the synthetic NSURLError -3000.
        let appendixURL = directory.appendingPathComponent("appendix.voxtext")
        try "Appendix text.".write(to: appendixURL, atomically: true, encoding: .utf8)
        let modified = chapters + [ReadWithAIChapterImport(title: "Appendix", textURL: appendixURL)]
        let refreshed = try await repository.importReadWithAI(ReadWithAIImport(
            title: fixture,
            authors: ["Herbert Allen Giles"],
            sourceTitle: "Project Gutenberg",
            stableIdentifier: "gutenberg-test-\(fixture)",
            isPending: true,
            chapters: modified
        ))

        #expect(refreshed.book.id == first.book.id)
        #expect(refreshed.chapters.count == modified.count)
        #expect(Set(refreshed.chapters.map(\.id)).count == refreshed.chapters.count)
    }

    @Test func reimportingGilesOverAUniqueOldHeadingDoesNotCollide() async throws {
        let fixture = "china-and-the-chinese"
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let chapters = try await chapters(fromFixture: fixture, directory: directory)
        let duplicate = try #require(
            Dictionary(grouping: chapters, by: \.title)
                .first { $0.value.count > 1 }
        )

        // The old broken copy had only one chapter with this heading, while
        // the corrected EPUB produces it twice. The old import path reused
        // that single ID for both, producing SQLite's
        // "UNIQUE constraint failed: chapters.id".
        let staleURL = directory.appendingPathComponent("stale.voxtext")
        try "Old heading text.".write(to: staleURL, atomically: true, encoding: .utf8)
        let database = AppDatabase.makeTemporaryDatabase(named: "read-ai-giles-unique-old-\(UUID())")
        let repository = LibraryRepository(database: database)
        let stale = try await repository.importReadWithAI(ReadWithAIImport(
            title: fixture,
            authors: ["Herbert Allen Giles"],
            sourceTitle: "Project Gutenberg",
            stableIdentifier: "gutenberg-test-\(fixture)",
            isPending: true,
            chapters: [ReadWithAIChapterImport(title: duplicate.key, textURL: staleURL)]
        ))

        let refreshed = try await repository.importReadWithAI(ReadWithAIImport(
            title: fixture,
            authors: ["Herbert Allen Giles"],
            sourceTitle: "Project Gutenberg",
            stableIdentifier: "gutenberg-test-\(fixture)",
            isPending: true,
            chapters: chapters
        ))

        #expect(refreshed.book.id == stale.book.id)
        #expect(refreshed.chapters.count == chapters.count)
        #expect(Set(refreshed.chapters.map(\.id)).count == refreshed.chapters.count)
    }

    private func chapters(
        fromFixture fixture: String,
        directory: URL
    ) async throws -> [ReadWithAIChapterImport] {
        let epubURL = try #require(Bundle.module.url(
            forResource: fixture,
            withExtension: "epub",
            subdirectory: "EPUB"
        ))
        let document = try await EPUBImporter().extract(from: epubURL)
        var chapters: [ReadWithAIChapterImport] = []
        for (index, section) in document.sections.enumerated() {
            let text = section.blocks.map(\.text).joined(separator: "\n\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let url = directory.appendingPathComponent(String(format: "chapter-%05d.voxtext", index))
            try text.write(to: url, atomically: true, encoding: .utf8)
            let heading = section.heading?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            chapters.append(ReadWithAIChapterImport(
                title: heading.isEmpty ? "Chapter \(chapters.count + 1)" : heading,
                textURL: url
            ))
        }
        // Mirrors ReadWithAIImporter.prepare's single-document fallback for
        // valid EPUBs that expose no heading-delimited sections.
        if chapters.isEmpty {
            let text = document.plainText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                let url = directory.appendingPathComponent("chapter-00000.voxtext")
                try text.write(to: url, atomically: true, encoding: .utf8)
                chapters = [ReadWithAIChapterImport(title: "Book", textURL: url)]
            }
        }
        return chapters
    }

    @Test func migrationRestoresHiddenLocalReadWithAIImportsOnly() async throws {
        let database = AppDatabase.makeTemporaryDatabase(named: "read-ai-repair-\(UUID())")
        try await database.prepare()
        let localSource = UUID()
        let remoteSource = UUID()
        let localBook = UUID()
        let remoteBook = UUID()
        for source in [(localSource, DatabaseValue.null), (remoteSource, DatabaseValue.string("https://www.gutenberg.org/ebooks/84"))] {
            try await database.execute(
                "INSERT INTO sources (id, kind, title, url, created_at) VALUES (?, 'readWithAI', 'Read with AI', ?, 0)",
                [.string(source.0.uuidString), source.1]
            )
        }
        for book in [(localBook, localSource), (remoteBook, remoteSource)] {
            try await database.execute(
                "INSERT INTO books (id, title, authors_json, source_id, created_at, updated_at, is_favorite, is_pending) VALUES (?, 'Book', '[]', ?, 0, 0, 0, 1)",
                [.string(book.0.uuidString), .string(book.1.uuidString)]
            )
        }
        try await database.execute("DELETE FROM schema_migrations WHERE id = 17", [])
        try await database.migrate()

        let rows = try await database.query("SELECT id, is_pending FROM books ORDER BY id", [])
        let pendingByID = Dictionary(uniqueKeysWithValues: rows.compactMap { row in
            row.string("id").map { ($0, row.bool("is_pending") ?? true) }
        })
        #expect(pendingByID[localBook.uuidString] == false)
        #expect(pendingByID[remoteBook.uuidString] == true)
    }
}
