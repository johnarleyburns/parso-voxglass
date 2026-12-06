import Foundation
import Testing
@testable import VoxglassCore

@Suite struct ProjectBenYehudaTests {
    private func work(
        id: String,
        title: String,
        author: String = "אחד העם",
        translator: String? = nil,
        deathYear: Int = 1927
    ) -> ProjectBenYehudaWork {
        ProjectBenYehudaWork(
            workID: id,
            title: title,
            authors: [author],
            translators: translator.map { [$0] } ?? [],
            originalLanguage: translator == nil ? "" : "ru",
            genre: "prose",
            sourceEdition: "וורשא: הוצאתテスト",
            htmlPath: "/p23/m\(id).html",
            sourceURL: URL(string: "https://benyehuda.org/read/\(id)")!,
            textURL: URL(string: "https://raw.githubusercontent.com/projectbenyehuda/public_domain_dump/2026-03/html/p23/m\(id).html")!,
            maxContributorDeathYear: deathYear
        )
    }

    @Test func sourceOnlyEnablesForHebrewOrAllLanguages() {
        #expect(ProjectBenYehudaSource.isEnabled(for: ["heb"]))
        #expect(ProjectBenYehudaSource.isEnabled(for: []))
        #expect(!ProjectBenYehudaSource.isEnabled(for: ["eng"]))
        #expect(!ProjectBenYehudaSource.isEnabled(for: ["pol", "jpn"]))
    }

    @Test func bundledIndexContainsVettedWorksAndExcludesKnownRestrictedIDs() throws {
        let index = try #require(ProjectBenYehudaClient.loadIndex())
        #expect(index.rightsPolicy == "pd-israel-life70-vetted")
        #expect(index.sourceRelease == "2026-03")
        #expect(index.count == 22_993)
        #expect(index.works.count == 22_993)
        #expect(index.counts.dumpWorks == 26_455)
        #expect(index.counts.sitePublicDomain == 26_766)
        #expect(index.counts.permissionOnlyExcluded == 11)
        #expect(index.counts.unverifiedExcluded == 15)
        #expect(index.counts.eligible == 22_993)
        #expect(index.counts.translations > 1_400)
        #expect(index.works.allSatisfy { $0.languages == ["heb"] })
        #expect(index.works.allSatisfy { $0.maxContributorDeathYear <= 1955 })
        #expect(index.works.allSatisfy { $0.sourceURL.host == "benyehuda.org" })
        #expect(index.works.allSatisfy { !$0.authors.isEmpty })
        #expect(Set(index.works.map(\.workID)).count == index.works.count)
        let excluded: Set<String> = [
            "3826", "4145", "4469", "4793", "5169", "5489", "5811", "6133",
            "6525", "61319", "61511",
            "466", "4823", "4913", "23747", "23748", "23749", "23750",
            "23751", "23752", "41704", "42097", "58780", "58781", "58782", "59338"
        ]
        #expect(index.works.allSatisfy { !excluded.contains($0.workID) })
        #expect(index.works.contains { !$0.translators.isEmpty })
    }

    @Test func bundledIndexFindsHalfComfort() throws {
        let index = try #require(ProjectBenYehudaClient.loadIndex())
        let results = ProjectBenYehudaSearch.rank("חצי", in: index.works)
        #expect(results.contains { $0.workID == "10" })
        #expect(ProjectBenYehudaSearch.rank("חצי-נחמה", in: index.works).first?.workID == "10")
        #expect(ProjectBenYehudaSearch.rank("אחד העם", in: index.works, limit: 500).contains { $0.workID == "10" })
    }

    @Test func searchFoldsNiqqudAuthorAndWorkID() {
        let works = [
            work(id: "10", title: "חצי-נחמה"),
            work(id: "37328", title: "\"אָכֵן נִבְדָּלְנוּ!\"", author: "הנס כריסטיאן אנדרסן", translator: "דוד פרישמן")
        ]
        #expect(ProjectBenYehudaSearch.rank("חצי", in: works).first?.workID == "10")
        #expect(ProjectBenYehudaSearch.rank("חצי-נחמה", in: works).first?.workID == "10")
        #expect(ProjectBenYehudaSearch.rank("אחד העם", in: works).first?.workID == "10")
        #expect(ProjectBenYehudaSearch.rank("אחדהעם", in: works).first?.workID == "10")
        #expect(ProjectBenYehudaSearch.rank("הנס כריסטיאן אנדרסן", in: works).first?.workID == "37328")
        #expect(ProjectBenYehudaSearch.rank("אכן נבדלנו", in: works).first?.workID == "37328")
        #expect(ProjectBenYehudaSearch.rank("דוד פרישמן", in: works).first?.workID == "37328")
        #expect(ProjectBenYehudaSearch.rank("10", in: works).first?.workID == "10")
        #expect(ProjectBenYehudaSearch.rank("zzzz", in: works).isEmpty)
    }

    @Test func parserKeepsRTLTextDropsFootnotesAndSplitsHeadings() throws {
        let html = """
        <!DOCTYPE html><html><body dir='rtl'><div dir="rtl">
        <!DOCTYPE html>
        <html><head><title>חצי-נחמה</title></head><body>
        <p><a href="#fn:1" class="footnote"><sup>1</sup></a></p>
        <h2>פרק א</h2>
        <p>שלום <strong>עולם</strong>.</p>
        <div class="footnotes"><hr /><ol><li id="fn:1">הערת שוליים</li></ol></div>
        <h2>פרק ב</h2>
        <p>טקסט שני.</p>
        </body></html>
        </div></body></html>
        """
        let parsed = try ProjectBenYehudaHTMLParser.parse(
            Data(html.utf8),
            fallbackTitle: "חצי-נחמה"
        )
        #expect(parsed.sections.map(\.title) == ["פרק א", "פרק ב"])
        #expect(parsed.sections[0].text.contains("שלום עולם"))
        #expect(!parsed.sections[0].text.contains("הערת שוליים"))
        #expect(!parsed.sections[0].text.contains("1"))
        #expect(parsed.footnotesOmitted == 1)
    }

    @Test func importerCreatesHebrewReadWithAIChapters() throws {
        let html = """
        <html><body><h2>א</h2><p>שלום עולם.</p><h2>ב</h2><p>עוד טקסט.</p></body></html>
        """
        let sample = work(id: "10", title: "חצי-נחמה")
        let request = try ProjectBenYehudaTextImporter.prepare(
            work: sample,
            htmlData: Data(html.utf8)
        )
        defer {
            if let first = request.chapters.first {
                try? FileManager.default.removeItem(at: first.textURL.deletingLastPathComponent())
            }
        }
        #expect(request.title == "חצי-נחמה")
        #expect(request.authors == ["אחד העם"])
        #expect(request.language == "he")
        #expect(request.stableIdentifier == "benyehuda-10")
        #expect(request.sourceTitle == "Project Ben-Yehuda")
        #expect(request.sourceURL == sample.sourceURL)
        #expect(request.chapters.count == 2)
        #expect(request.chapters[0].title == "א")
        #expect(request.summary?.contains("Public domain in Israel") == true)
        #expect(request.summary?.contains("Project Ben-Yehuda") == true)
        let text = try String(contentsOf: request.chapters[0].textURL, encoding: .utf8)
        #expect(text.contains("שלום עולם"))
    }

    @Test func rankerIncludesBenYehudaAndFiltersByLanguage() {
        let results = MergedSearchRanker().rank(
            query: "חצי",
            libriVox: [],
            gutenberg: [],
            projectBenYehuda: [work(id: "10", title: "חצי-נחמה")],
            preferredLanguages: ["heb"]
        )
        #expect(results.count == 1)
        #expect(results[0].primary.isProjectBenYehuda)
        #expect(results[0].primary.languages == ["heb"])

        let excluded = MergedSearchRanker().rank(
            query: "חצי",
            libriVox: [],
            gutenberg: [],
            projectBenYehuda: [work(id: "10", title: "חצי-נחמה")],
            preferredLanguages: ["eng"]
        )
        #expect(excluded.isEmpty)
    }

    @Test func hebrewSpeechEstimateUsesSlowerClock() {
        let text = String(repeating: "א", count: 1_200)
        let latin = ReadWithAIDurationEstimate.duration(for: text)
        let hebrew = ReadWithAIDurationEstimate.duration(for: text, language: "he")
        #expect(abs(latin - (1_200.0 / 14.0)) < 0.01)
        #expect(abs(hebrew - 100) < 0.01)
        #expect(ReadWithAIDurationEstimate.isHebrew("heb"))
        #expect(ReadWithAIDurationEstimate.isHebrew("he-IL"))
    }

    @Test func primaryLanguageListIncludesCoreLanguages() {
        let ids = LibriVoxLanguage.primary(preferredLanguages: ["en-US"]).map(\.id)
        #expect(ids == ["eng", "deu", "fre", "spa", "ita", "por", "nld", "pol", "fin", "jpn", "zho", "heb", "fas", "lat", "grc"])
        #expect(!ids.contains("rus"))
        #expect(ids.contains("fas"))
        #expect(ids.contains("lat"))
        #expect(ids.contains("grc"))
        #expect(LibriVoxLanguage.primary(preferredLanguages: ["he-IL"]).map(\.id).contains("heb"))
        #expect(LibriVoxLanguage.primary(preferredLanguages: ["ru-RU"]).map(\.id).contains("rus"))
    }
}
