import Foundation
import Testing
@testable import VoxglassCore

@Suite
struct EPUBImporterFixtureTests {
    @Test(arguments: [
        "pride-and-prejudice", // romance / social fiction — Gutenberg #1342
        "frankenstein",         // gothic horror — Gutenberg #84
        "moby-dick",            // adventure — Gutenberg #2701
        "sherlock-holmes",      // detective fiction — Gutenberg #1661
        "us-constitution",      // primary legal text — Gutenberg #5
        "federalist-papers",    // legal / political nonfiction — Gutenberg #1404
        "origin-of-species",    // scientific nonfiction — Gutenberg #1228
        "calculus-made-easy"    // technical mathematics — Gutenberg #33283
    ])
    func extractsReadableTextFromBundledPopularGutenbergEPUB(_ fixture: String) async throws {
        let url = try #require(Bundle.module.url(forResource: fixture, withExtension: "epub", subdirectory: "EPUB"))
        let document = try await EPUBImporter().extract(from: url)

        #expect(!document.sections.isEmpty, "\(fixture) should produce one or more spine sections")
        #expect(document.plainText.trimmingCharacters(in: .whitespacesAndNewlines).count > 1_000,
                "\(fixture) should produce substantial readable text")
    }

    @Test(arguments: EPUBRandomSample.fixtures)
    func randomGutenbergSampleExtractsReadableText(_ fixture: String) async throws {
        let url = try #require(Bundle.module.url(
            forResource: fixture,
            withExtension: "epub",
            subdirectory: "EPUB"
        ))
        let document = try await EPUBImporter().extract(from: url)

        #expect(document.plainText.trimmingCharacters(in: .whitespacesAndNewlines).count > 1_000)
    }

    @Test(arguments: ["china-and-the-manchus", "china-and-the-chinese"])
    func gilesGutenbergEpubsAreNotTreatedAsEmpty(_ fixture: String) async throws {
        let url = try #require(Bundle.module.url(
            forResource: fixture,
            withExtension: "epub",
            subdirectory: "EPUB"
        ))
        let document = try await EPUBImporter().extract(from: url)
        #expect(document.sections.count >= 5)
        #expect(document.plainText.count > 10_000)
    }

    @Test func mirrorGutenbergEpubKeepsEverySpineChapter() async throws {
        let url = try #require(Bundle.module.url(
            forResource: "frankenstein-mirror",
            withExtension: "epub",
            subdirectory: "EPUB"
        ))
        let document = try await EPUBImporter().extract(from: url)

        #expect(document.sections.count > 10)
        #expect(document.sections.allSatisfy {
            !($0.heading ?? "").localizedCaseInsensitiveContains("project gutenberg")
        })
    }

    @Test func singleSpineEpubSplitsAtChapterHeadings() async throws {
        let url = try #require(Bundle.module.url(
            forResource: "single-spine-multi-chapter",
            withExtension: "epub",
            subdirectory: "EPUB"
        ))
        let document = try await EPUBImporter().extract(from: url)

        #expect(document.sections.compactMap(\.heading) == ["Chapter 1", "Chapter 2", "Chapter 3"])
    }

    /// Liber Liber EPUBs sometimes bundle a print-resolution scan or other
    /// media larger than the per-entry import cap. The text spine must remain
    /// importable, and only an attempt to read the oversized entry should fail.
    @Test func oversizedUnusedEntryDoesNotBlockTheTextSpine() async throws {
        let url = try #require(Bundle.module.url(
            forResource: "liber-liber-style-oversized-asset",
            withExtension: "epub",
            subdirectory: "EPUB"
        ))
        let zip = try ZipReader(contentsOf: url)
        let huge = try #require(zip.entry(named: "OEBPS/huge.bin"))

        do {
            _ = try zip.read(huge)
            Issue.record("Reading the oversized entry should still be rejected")
        } catch {
            #expect(error is ZipReaderError)
        }

        let document = try await EPUBImporter().extract(from: url)
        #expect(document.language == "it")
        #expect(document.plainText.contains("enorme"))
        #expect(document.plainText.contains("si legge"))
    }
}
