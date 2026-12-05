import Foundation
import Testing
@testable import VoxglassCore

@Suite struct AozoraBunkoTests {
    private func work(
        id: String,
        title: String,
        titleReading: String,
        author: String = "夏目 漱石",
        authorReading: String = "なつめ そうせき",
        authorRomanized: String = "Natsume Soseki"
    ) -> AozoraBunkoWork {
        AozoraBunkoWork(
            workID: id,
            title: title,
            titleReading: titleReading,
            sortReading: titleReading,
            subtitle: "",
            subtitleReading: "",
            writingStyle: "新字新仮名",
            cardURL: URL(string: "https://www.aozora.gr.jp/cards/000148/card\(id).html")!,
            htmlURL: URL(string: "https://www.aozora.gr.jp/cards/000148/files/\(id)_1.html")!,
            contributors: [
                AozoraContributor(
                    name: author,
                    reading: authorReading,
                    romanized: authorRomanized,
                    role: AozoraContributor.authorRole
                )
            ]
        )
    }

    @Test func sourceOnlyEnablesForJapaneseOrAllLanguages() {
        #expect(AozoraBunkoSource.isEnabled(for: ["jpn"]))
        #expect(AozoraBunkoSource.isEnabled(for: []))
        #expect(!AozoraBunkoSource.isEnabled(for: ["eng"]))
        #expect(!AozoraBunkoSource.isEnabled(for: ["pol", "ita"]))
    }

    @Test func bundledIndexContainsEveryJapanPublicDomainMainServerWork() throws {
        let index = try #require(AozoraBunkoClient.loadIndex())
        #expect(index.rightsPolicy == "japan-public-domain")
        #expect(index.count == 17_345)
        #expect(index.works.count == 17_345)
        #expect(index.counts.totalWorks == 17_840)
        #expect(index.counts.japanPublicDomain == 17_352)
        #expect(index.counts.copyrightFlagged == 488)
        #expect(index.counts.translations == 741)
        #expect(index.works.allSatisfy { $0.languages == ["jpn"] })
        #expect(index.works.allSatisfy { $0.cardURL.host == "www.aozora.gr.jp" })
        #expect(index.works.allSatisfy { $0.htmlURL.host == "www.aozora.gr.jp" })
        #expect(Set(index.works.map(\.workID)).count == index.works.count)
        #expect(index.works.allSatisfy { !$0.authors.isEmpty })
        #expect(index.works.contains { !$0.translators.isEmpty })
    }

    @Test func searchFoldsKatakanaHiraganaAndAuthorReadings() {
        let works = [
            work(id: "000752", title: "坊っちゃん", titleReading: "ぼっちゃん"),
            work(id: "000753", title: "吾輩は猫である", titleReading: "わがはいはねこである")
        ]
        #expect(AozoraBunkoSearch.rank("坊っちゃん", in: works).first?.workID == "000752")
        #expect(AozoraBunkoSearch.rank("ぼっちゃん", in: works).first?.workID == "000752")
        #expect(AozoraBunkoSearch.rank("ボッチャン", in: works).first?.workID == "000752")
        #expect(AozoraBunkoSearch.rank("なつめそうせき", in: works).count == 2)
        #expect(AozoraBunkoSearch.rank("Natsume", in: works).count == 2)
        #expect(AozoraBunkoSearch.rank("吾輩", in: works).first?.workID == "000753")
        #expect(AozoraBunkoSearch.rank("zzzz", in: works).isEmpty)
    }

    @Test func bundledIndexFindsBotchanByKanaAndKanji() throws {
        let index = try #require(AozoraBunkoClient.loadIndex())
        #expect(AozoraBunkoSearch.rank("坊っちゃん", in: index.works).contains { $0.workID == "000752" })
        #expect(AozoraBunkoSearch.rank("ぼっちゃん", in: index.works).contains { $0.workID == "000752" })
        #expect(AozoraBunkoSearch.rank("ボッチャン", in: index.works).contains { $0.workID == "000752" })
        #expect(AozoraBunkoSearch.rank("なつめそうせき", in: index.works).contains { $0.workID == "000752" })
    }

    @Test func parserKeepsRubyBaseDropsNotesAndImages() throws {
        let html = """
        <html><body>
        <div class="metadata"><h1>坊っちゃん</h1></div>
        <div class="main_text">
        <div><h4 class="naka-midashi">一</h4></div>
        <br />
        　<ruby><rb>親譲</rb><rp>（</rp><rt>おやゆず</rt><rp>）</rp></ruby>りの<ruby><rb>無鉄砲</rb><rp>（</rp><rt>むてっぽう</rt><rp>）</rp></ruby>で。
        <span class="notes">［＃改ページ］</span>
        つづき<img class="gaiji" alt="※(「てへん＋劣」)" /><img class="illustration" alt="挿絵１" />
        <div><h4>二</h4></div>
        <br />二つ目の章。
        </div>
        <div class="bibliographical_information">底本：テスト出版社　1992年</div>
        </body></html>
        """
        let parsed = try AozoraHTMLParser.parse(Data(html.utf8), fallbackTitle: "坊っちゃん")
        print("Aozora parser sections:", parsed.sections.map { "\($0.title):\($0.text.prefix(40))" })
        #expect(parsed.sections.map(\.title) == ["一", "二"])
        #expect(parsed.sections.first?.text.contains("親譲り") == true)
        #expect(parsed.sections.first?.text.contains("おやゆず") == false)
        #expect(parsed.sections.first?.text.contains("［＃") == false)
        #expect(parsed.sections.first?.text.contains("※") == true)
        #expect(parsed.imagesOmitted == 1)
        #expect(parsed.gaijiReplaced == 1)
        #expect(parsed.bibliography?.contains("テスト出版社") == true)
    }

    @Test func parserPrefixesParentHeadingForNestedSections() throws {
        let html = """
        <html><body><div class="main_text">
        <h3>先生と私</h3>
        <h4>一</h4><br />本文一
        <h4>二</h4><br />本文二
        <h3>両親と私</h3>
        <h4>一</h4><br />本文三
        </div></body></html>
        """
        let parsed = try AozoraHTMLParser.parse(Data(html.utf8), fallbackTitle: "こころ")
        #expect(parsed.sections.map(\.title) == ["先生と私 一", "先生と私 二", "両親と私 一"])
        #expect(parsed.sections[0].text == "本文一")
        #expect(parsed.sections[2].text == "本文三")
    }

    @Test func importerCreatesJapaneseReadWithAIChapters() throws {
        let html = """
        <html><body><div class="main_text">
        <h4>一</h4><br />最初の章です。
        <h4>二</h4><br />二番目の章です。
        </div><div class="bibliographical_information">底本：テスト出版社</div></body></html>
        """
        let sample = work(id: "000752", title: "坊っちゃん", titleReading: "ぼっちゃん")
        let request = try AozoraTextImporter.prepare(work: sample, htmlData: Data(html.utf8))
        defer {
            if let first = request.chapters.first {
                try? FileManager.default.removeItem(at: first.textURL.deletingLastPathComponent())
            }
        }
        #expect(request.title == "坊っちゃん")
        #expect(request.authors == ["夏目 漱石"])
        #expect(request.language == "ja")
        #expect(request.stableIdentifier == "aozora-000752")
        #expect(request.sourceTitle == "Aozora Bunko")
        #expect(request.sourceURL == sample.cardURL)
        #expect(request.chapters.count == 2)
        #expect(request.chapters[0].title == "一")
        #expect(request.summary?.contains("Public domain in Japan") == true)
        #expect(request.summary?.contains("Source edition: 底本：テスト出版社") == true)
        let text = try String(contentsOf: request.chapters[0].textURL, encoding: .utf8)
        #expect(text.contains("最初の章"))
    }

    @Test func rankerIncludesAozoraAndFiltersByLanguage() {
        let results = MergedSearchRanker().rank(
            query: "坊っちゃん",
            libriVox: [],
            gutenberg: [],
            aozoraBunko: [work(id: "000752", title: "坊っちゃん", titleReading: "ぼっちゃん")],
            preferredLanguages: ["jpn"]
        )
        #expect(results.count == 1)
        #expect(results[0].primary.isAozoraBunko)
        #expect(results[0].primary.languages == ["jpn"])

        let excluded = MergedSearchRanker().rank(
            query: "坊っちゃん",
            libriVox: [],
            gutenberg: [],
            aozoraBunko: [work(id: "000752", title: "坊っちゃん", titleReading: "ぼっちゃん")],
            preferredLanguages: ["eng"]
        )
        #expect(excluded.isEmpty)
    }

    @Test func japaneseSpeechEstimateUsesSlowerClock() {
        let text = String(repeating: "あ", count: 700)
        let latin = ReadWithAIDurationEstimate.duration(for: text)
        let japanese = ReadWithAIDurationEstimate.duration(for: text, language: "ja")
        #expect(abs(latin - 50) < 0.01)
        #expect(abs(japanese - 100) < 0.01)
    }
}
