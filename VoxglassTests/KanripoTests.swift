import Foundation
import Testing
@testable import VoxglassCore

@Suite struct KanripoTests {
    private func work(
        id: String = "KR1a0002",
        title: String = "子夏易傳",
        simplified: String = "子夏易传",
        author: String = "卜商",
        authorSimplified: String = "卜商"
    ) -> KanripoWork {
        KanripoWork(
            workID: id,
            title: title,
            titleSimplified: simplified,
            sortTitle: title,
            authors: [author],
            authorsSimplified: [authorSimplified],
            contributors: [KanripoContributor(name: author, role: "撰", dynasty: "周", dates: nil)],
            dynasty: "周",
            category: "經部",
            subcategory: "易類",
            baseEdition: "WYG",
            baseEditionLabel: "Wenyuange Siku Quanshu (1782)",
            baseEditionSource: "baseedition",
            baseEditionConfidence: "high",
            mixedWitness: false,
            branch: "master",
            commit: String(repeating: "a", count: 40),
            repo: "kanripo/\(id)",
            sourceURL: URL(string: "https://github.com/kanripo/\(id)")!,
            readmeURL: URL(string: "https://raw.githubusercontent.com/kanripo/\(id)/\(String(repeating: "a", count: 40))/Readme.org")!,
            textBaseURL: URL(string: "https://raw.githubusercontent.com/kanripo/\(id)/\(String(repeating: "a", count: 40))/")!,
            extent: "11 卷",
            bookCount: 4,
            chapterCount: 12,
            fileCount: 12,
            characterCount: 66_606,
            punctuationDensity: 0,
            commentaryRatio: 0.04,
            lowPunctuation: true,
            rights: "cc-by-sa-4.0-premodern"
        )
    }

    @Test func sourceOnlyEnablesForChineseOrAllLanguages() {
        #expect(KanripoSource.isEnabled(for: ["zho"]))
        #expect(KanripoSource.isEnabled(for: []))
        #expect(!KanripoSource.isEnabled(for: ["eng"]))
        #expect(!KanripoSource.isEnabled(for: ["jpn", "heb"]))
    }

    @Test func bundledIndexContainsOnlyVettedWygWorks() throws {
        let index = try #require(KanripoClient.loadIndex())
        #expect(index.schema == 1)
        #expect(index.rightsPolicy == "cc-by-sa-4.0-premodern")
        #expect(index.count == index.works.count)
        #expect(index.count == 3_305)
        #expect(index.works.allSatisfy { $0.baseEdition == "WYG" })
        #expect(index.works.allSatisfy { !$0.workID.hasPrefix("KR6") })
        #expect(index.works.allSatisfy { $0.commit.count == 40 })
        #expect(index.works.allSatisfy { $0.sourceURL.host == "github.com" })
        #expect(Set(index.works.map(\.workID)).count == index.works.count)
        #expect(index.works.contains { $0.workID == "KR1a0002" })
        #expect(index.counts.wygCoreEntries == 3_464)
        #expect(index.counts.included == index.count)
    }

    @Test func searchFoldsTraditionalSimplifiedWidthAndAuthors() {
        let works = [
            work(),
            work(id: "KR2b0007", title: "資治通鑑", simplified: "资治通鉴", author: "司馬光", authorSimplified: "司马光")
        ]
        #expect(KanripoSearch.rank("子夏易傳", in: works).first?.workID == "KR1a0002")
        #expect(KanripoSearch.rank("子夏易传", in: works).first?.workID == "KR1a0002")
        #expect(KanripoSearch.rank("资治通鉴", in: works).first?.workID == "KR2b0007")
        #expect(KanripoSearch.rank("資治通鑑", in: works).first?.workID == "KR2b0007")
        #expect(KanripoSearch.rank("司马光", in: works).first?.workID == "KR2b0007")
        #expect(KanripoSearch.rank("司馬光", in: works).first?.workID == "KR2b0007")
        #expect(KanripoSearch.rank("經部", in: works).count == 2)
        #expect(KanripoSearch.rank("KR1a0002", in: works).first?.workID == "KR1a0002")
    }

    @Test func parserStripsMandokuAndSplitsAnchoredToc() throws {
        let readme = """
        #+TITLE: 子夏易傳 / WYG
        目次
        - [[file:KR1a0002_001.txt::001-1a][子夏易傳 卷一]]
        - [[file:KR1a0002_002.txt::002-1a][子夏易傳 卷二]]
        """
        let first = """
        # -*- mode: mandoku-view; -*-
        #+PROPERTY: BASEEDITION WYG
        <pb:KR1a0002_WYG_001-1a>¶
        欽定四庫全書¶
        　子夏易傳卷一¶
        乾元亨利貞¶
        (乾下/乾上)¶
        <pb:KR1a0002_WYG_001-1b>¶
        萬物資始¶
        """
        let second = """
        <pb:KR1a0002_WYG_002-1a>¶
        卷二正文¶
        """
        let parsed = try KanripoTextParser.parse(
            readme: readme,
            chapters: [
                "KR1a0002_001.txt": Data(first.utf8),
                "KR1a0002_002.txt": Data(second.utf8)
            ],
            fallbackTitle: "子夏易傳"
        )
        #expect(parsed.sections.count == 2)
        #expect(parsed.sections[0].title.contains("卷一"))
        #expect(parsed.sections[0].text.contains("乾元亨利貞"))
        #expect(!parsed.sections[0].text.contains("¶"))
        #expect(!parsed.sections[0].text.contains("#+"))
        #expect(!parsed.sections[0].text.contains("<pb:"))
        #expect(!parsed.sections[0].text.contains("乾下/乾上"))
        #expect(parsed.commentaryOmitted > 0)
        #expect(parsed.lowPunctuation)
        #expect(parsed.pageCount >= 2)
    }

    @Test func importerCreatesChineseReadWithAIChapters() throws {
        let readme = """
        #+TITLE: 子夏易傳 / WYG
        - [[file:KR1a0002_001.txt::001-1a][子夏易傳 卷一]]
        """
        let chapter = """
        #+PROPERTY: BASEEDITION WYG
        <pb:KR1a0002_WYG_001-1a>¶
        乾元亨利貞¶
        """
        let sample = work()
        let request = try KanripoTextImporter.prepare(
            work: sample,
            readme: Data(readme.utf8),
            chapters: ["KR1a0002_001.txt": Data(chapter.utf8)],
            script: .hans
        )
        defer {
            if let first = request.chapters.first {
                try? FileManager.default.removeItem(at: first.textURL.deletingLastPathComponent())
            }
        }
        #expect(request.title == "子夏易传")
        #expect(request.authors == ["卜商"])
        #expect(request.language == "zh-Hans")
        #expect(request.stableIdentifier == "kanripo-KR1a0002")
        #expect(request.sourceTitle == "Kanripo")
        #expect(request.summary?.contains("Kanripo") == true)
        #expect(request.summary?.contains("CC BY-SA 4.0") == true)
        #expect(request.chapters.count == 1)
        let text = try String(contentsOf: request.chapters[0].textURL, encoding: .utf8)
        print("KANRIPO IMPORTER TEXT:", text)
        #expect(text.contains("乾元亨利贞"))
    }

    @Test func rankerIncludesKanripoAndFiltersByChinese() {
        let results = MergedSearchRanker().rank(
            query: "子夏",
            libriVox: [],
            gutenberg: [],
            kanripo: [work()],
            preferredLanguages: ["zho"]
        )
        #expect(results.count == 1)
        #expect(results[0].primary.isKanripo)
        #expect(results[0].primary.languages == ["zho"])

        let excluded = MergedSearchRanker().rank(
            query: "子夏",
            libriVox: [],
            gutenberg: [],
            kanripo: [work()],
            preferredLanguages: ["eng"]
        )
        #expect(excluded.isEmpty)
    }

    @Test func chineseSpeechEstimateUsesSlowerClock() {
        let text = String(repeating: "字", count: 450)
        let latin = ReadWithAIDurationEstimate.duration(for: text)
        let chinese = ReadWithAIDurationEstimate.duration(for: text, language: "zh-Hans")
        #expect(abs(latin - (450.0 / 14.0)) < 0.01)
        #expect(abs(chinese - 100) < 0.01)
        #expect(ReadWithAIDurationEstimate.isChinese("zho"))
        #expect(ReadWithAIDurationEstimate.isChinese("zh-Hant"))
    }

    @Test func chineseVoiceMatchingRejectsCrossScript() {
        #expect(ReadWithAILanguage.matches(bookLanguage: "zh-Hans", voiceLanguage: "zh-CN"))
        #expect(ReadWithAILanguage.matches(bookLanguage: "zh-Hans", voiceLanguage: "zh-SG"))
        #expect(!ReadWithAILanguage.matches(bookLanguage: "zh-Hans", voiceLanguage: "zh-TW"))
        #expect(ReadWithAILanguage.matches(bookLanguage: "zh-Hant", voiceLanguage: "zh-TW"))
        #expect(ReadWithAILanguage.matches(bookLanguage: "zh-Hant", voiceLanguage: "zh-HK"))
        #expect(!ReadWithAILanguage.matches(bookLanguage: "zh-Hant", voiceLanguage: "zh-CN"))
        #expect(ReadWithAILanguage.chineseScript(for: "zh-Hans") == .hans)
        #expect(ReadWithAILanguage.chineseScript(for: "zh-TW") == .hant)
    }
}
