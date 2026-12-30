import Foundation
import Testing
@testable import VoxglassCore

@Suite struct GanjoorPerseusTests {
    @Test func ganjoorBundledIndexAndSearch() throws {
        let index = try #require(GanjoorClient.loadIndex())
        #expect(index.schema == 1)
        #expect(index.rightsPolicy == "ganjoor-recitation-free-commercial-attribution")
        #expect(index.count == 13_758)
        #expect(index.counts.recitations == 31_296)
        #expect(index.counts.poets == 95)
        #expect(index.poems.allSatisfy { !$0.recitations.isEmpty })
        let hafez = GanjoorSearch.rank("حافظ", in: index.poems)
        #expect(!hafez.isEmpty)
        #expect(hafez.contains { $0.poet.contains("حافظ") })
        #expect(GanjoorSearch.rank("سعدی", in: index.poems).contains { $0.poet.contains("سعدی") })
        #expect(GanjoorSearch.rank("zzzz", in: index.poems).isEmpty)
    }

    @Test func ganjoorSourceGateOnlyEnablesPersianOrAll() {
        #expect(GanjoorSource.isEnabled(for: ["fas"]))
        #expect(GanjoorSource.isEnabled(for: []))
        #expect(!GanjoorSource.isEnabled(for: ["eng", "lat"]))
    }

    @Test func perseusBundledIndexAndSearch() throws {
        let index = try #require(PerseusClient.loadIndex())
        #expect(index.schema == 1)
        #expect(index.rightsPolicy == "cc-by-sa-4.0")
        #expect(index.count == 2_081)
        #expect(index.counts.greek == 1_938)
        #expect(index.counts.latin == 143)
        #expect(index.works.allSatisfy { $0.language == "grc" || $0.language == "lat" })
        #expect(index.works.allSatisfy { $0.xmlURL.host == "raw.githubusercontent.com" })
        #expect(PerseusSearch.rank("Homer", in: index.works).contains { $0.author == "Homer" })
        #expect(PerseusSearch.rank("Vergil", in: index.works).contains { $0.author.contains("Vergil") })
        #expect(PerseusSource.isEnabled(for: ["lat"]))
        #expect(PerseusSource.isEnabled(for: ["grc"]))
        #expect(PerseusSource.isEnabled(for: []))
        #expect(!PerseusSource.isEnabled(for: ["eng", "fas"]))
    }

    @Test func perseusTEIParserSplitsBooksDropsNotesAndKeepsGreek() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <TEI xmlns="http://www.tei-c.org/ns/1.0">
          <teiHeader><fileDesc><titleStmt><title>Iliad</title></titleStmt></fileDesc></teiHeader>
          <text><body>
            <div type="edition" n="urn:cts:greekLit:tlg0012.tlg001.perseus-grc2">
              <div type="textpart" subtype="Book" n="1">
                <head>Book 1</head>
                <l>μῆνιν ἄειδε θεὰ Πηληϊάδεω Ἀχιλῆος</l>
                <note>editorial note</note>
                <l>οὐλομένην, ἣ μυρί᾽ Ἀχαιοῖς ἄλγε᾽ ἔθηκε</l>
              </div>
              <div type="textpart" subtype="Book" n="2">
                <head>Book 2</head>
                <l>ἄλλοι μέν ῥα θεοί τε καὶ ἀνέρες ἱπποκορυσταί</l>
              </div>
            </div>
          </body></text>
        </TEI>
        """
        let parsed = try PerseusTEIParser.parse(Data(xml.utf8), fallbackTitle: "Iliad")
        #expect(parsed.sections.count == 2)
        #expect(parsed.sections[0].title == "Book 1")
        #expect(parsed.sections[0].text.contains("μῆνιν"))
        #expect(!parsed.sections[0].text.contains("editorial note"))
        #expect(parsed.sections[1].title == "Book 2")
        #expect(parsed.skippedNotes == 1)
    }

    @Test func perseusIndexPointsAtTheRealRepositoryFiles() throws {
        let index = try #require(PerseusClient.loadIndex())
        for work in index.works {
            // Repository files are named after the whole work, such as tlg0012.tlg001.perseus-grc2.xml.
            let name = work.urn.split(separator: ":").last.map(String.init) ?? ""
            #expect(work.xmlURL.lastPathComponent == "\(name).xml")
        }
    }

    @Test func perseusImporterCreatesGreekReadWithAIChapters() throws {
        let xml = """
        <TEI xmlns="http://www.tei-c.org/ns/1.0"><text><body>
        <div type="edition"><div type="textpart" subtype="Book" n="1">
        <head>Book 1</head><l>μῆνιν ἄειδε θεά</l>
        </div></div></body></text></TEI>
        """
        let work = PerseusWork(
            source: "Perseus",
            urn: "urn:cts:greekLit:tlg0012.tlg001.perseus-grc2",
            title: "Iliad",
            author: "Homer",
            language: "grc",
            editionLabel: "Iliad",
            repo: "PerseusDL/canonical-greekLit",
            xmlURL: URL(string: "https://raw.githubusercontent.com/PerseusDL/canonical-greekLit/master/data/tlg0012/tlg001/tlg0012.tlg001.perseus-grc2.xml")!,
            scaifeURL: URL(string: "https://scaife.perseus.org/reader/urn:cts:greekLit:tlg0012.tlg001.perseus-grc2")!,
            wordCount: 100,
            rights: "cc-by-sa-4.0"
        )
        let request = try PerseusTextImporter.prepare(work: work, teiData: Data(xml.utf8))
        defer {
            if let first = request.chapters.first {
                try? FileManager.default.removeItem(at: first.textURL.deletingLastPathComponent())
            }
        }
        #expect(request.language == "grc")
        #expect(request.title == "Iliad")
        #expect(request.authors == ["Homer"])
        #expect(request.stableIdentifier == "perseus-urn:cts:greekLit:tlg0012.tlg001.perseus-grc2")
        #expect(request.chapters.count == 1)
        #expect(request.summary?.contains("CC BY-SA 4.0") == true)
        // Perseus asks for a citation, a link to its library and the GitHub source of each text.
        let source = "https://github.com/PerseusDL/canonical-greekLit/blob/master/data/tlg0012/tlg001/tlg0012.tlg001.perseus-grc2.xml"
        #expect(request.sourceURL?.absoluteString == source)
        #expect(request.summary?.contains(source) == true)
        #expect(request.summary?.contains("Homer. Iliad. Perseus Digital Library, Tufts University. http://www.perseus.tufts.edu/") == true)
        #expect(request.summary?.contains("scaife") == false)
    }
}
