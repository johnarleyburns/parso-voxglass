import Foundation
import Testing
@testable import VoxglassCore

/// One-off corpus audit, not part of the normal test path.
///
/// CI sets `VOXGLASS_EPUB_CORPUS_DIR` to a directory produced by
/// `scripts/gutenberg-epub-corpus.py`. Without that environment variable this
/// test returns immediately, so ordinary `swift test` runs stay unchanged.
@Suite struct EPUBCorpusSampleTests {
    @Test func corpusExtractsAndImportsWithoutErrors() async throws {
        guard let corpusPath = ProcessInfo.processInfo.environment["VOXGLASS_EPUB_CORPUS_DIR"] else {
            return
        }
        let corpus = URL(fileURLWithPath: corpusPath, isDirectory: true)
        let files = try FileManager.default
            .contentsOfDirectory(at: corpus, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension.lowercased() == "epub" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !files.isEmpty else {
            Issue.record("No EPUBs found in \(corpus.path)")
            return
        }

        let workRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("epub-corpus-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workRoot) }

        let database = AppDatabase.makeTemporaryDatabase(named: "epub-corpus-\(UUID())")
        let repository = LibraryRepository(database: database)
        var failures: [String] = []
        var successes = 0

        for (offset, file) in files.enumerated() {
            do {
                let document = try await EPUBImporter().extract(from: file)
                let bookDirectory = workRoot.appendingPathComponent(
                    file.deletingPathExtension().lastPathComponent,
                    isDirectory: true
                )
                try FileManager.default.createDirectory(at: bookDirectory, withIntermediateDirectories: true)
                var chapters: [ReadWithAIChapterImport] = []
                for (index, section) in document.sections.enumerated() {
                    let text = section.blocks.map(\.text).joined(separator: "\n\n")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { continue }
                    let url = bookDirectory.appendingPathComponent(
                        String(format: "chapter-%05d.voxtext", index)
                    )
                    try text.write(to: url, atomically: true, encoding: .utf8)
                    let heading = section.heading?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    chapters.append(ReadWithAIChapterImport(
                        title: heading.isEmpty ? "Chapter \(chapters.count + 1)" : heading,
                        textURL: url,
                        estimatedDuration: ReadWithAIDurationEstimate.duration(for: text)
                    ))
                }

                // Mirrors ReadWithAIImporter.prepare's fallback for valid
                // EPUBs that expose no heading-delimited sections.
                if chapters.isEmpty {
                    let text = document.plainText.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else {
                        throw CorpusFailure("no readable text after extraction")
                    }
                    let url = bookDirectory.appendingPathComponent("chapter-00000.voxtext")
                    try text.write(to: url, atomically: true, encoding: .utf8)
                    chapters = [ReadWithAIChapterImport(
                        title: "Book",
                        textURL: url,
                        estimatedDuration: ReadWithAIDurationEstimate.duration(for: text)
                    )]
                }
                guard !chapters.isEmpty else {
                    throw CorpusFailure("no importable chapters")
                }

                let imported = try await repository.importReadWithAI(ReadWithAIImport(
                    title: file.deletingPathExtension().lastPathComponent,
                    authors: ["Project Gutenberg"],
                    sourceTitle: "Project Gutenberg",
                    stableIdentifier: "corpus-\(file.lastPathComponent)",
                    isPending: true,
                    chapters: chapters
                ))
                guard !imported.chapters.isEmpty else {
                    throw CorpusFailure("library import produced no chapters")
                }
                guard Set(imported.chapters.map(\.id)).count == imported.chapters.count else {
                    throw CorpusFailure("library import produced duplicate chapter ids")
                }
                successes += 1
            } catch {
                failures.append("\(file.lastPathComponent): \(error)")
            }
            try? FileManager.default.removeItem(
                at: workRoot.appendingPathComponent(file.deletingPathExtension().lastPathComponent)
            )
            if (offset + 1) % 25 == 0 || offset + 1 == files.count {
                print("EPUB corpus \(offset + 1)/\(files.count), failures=\(failures.count)", flush=True)
            }
        }

        let detail = failures.prefix(25).joined(separator: "\n")
        #expect(successes == files.count, "successes=\(successes) of \(files.count)")
        #expect(
            failures.isEmpty,
            "\(failures.count)/\(files.count) failed:\n\(detail)"
        )
    }
}

private struct CorpusFailure: Error, CustomStringConvertible {
    let message: String
    init(_ message: String) { self.message = message }
    var description: String { message }
}
