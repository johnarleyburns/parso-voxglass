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
        let epubURL = try #require(Bundle.module.url(
            forResource: fixture,
            withExtension: "epub",
            subdirectory: "EPUB"
        ))
        let document = try await EPUBImporter().extract(from: epubURL)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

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

        let database = AppDatabase.makeTemporaryDatabase(named: "read-ai-\(fixture)-\(UUID())")
        let repository = LibraryRepository(database: database)
        let book = try await repository.importReadWithAI(ReadWithAIImport(
            title: fixture,
            authors: ["Herbert Allen Giles"],
            sourceTitle: "Project Gutenberg",
            sourceURL: URL(string: "https://www.gutenberg.org/ebooks/\(fixture)"),
            stableIdentifier: "gutenberg-test-\(fixture)",
            isPending: true,
            chapters: chapters
        ))
        #expect(book.chapters.count >= 5)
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
