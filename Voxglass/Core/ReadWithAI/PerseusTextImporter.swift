import Foundation

public struct PerseusParsedText: Equatable, Sendable {
    public struct Section: Equatable, Sendable {
        public var title: String
        public var text: String

        public init(title: String, text: String) {
            self.title = title
            self.text = text
        }
    }

    public var sections: [Section]
    public var skippedNotes: Int
    public var skippedDeletions: Int

    public init(
        sections: [Section],
        skippedNotes: Int = 0,
        skippedDeletions: Int = 0
    ) {
        self.sections = sections
        self.skippedNotes = skippedNotes
        self.skippedDeletions = skippedDeletions
    }
}

public enum PerseusTextImporter {
    public static func downloadAndPrepare(
        work: PerseusWork,
        session: URLSession = .shared
    ) async throws -> ReadWithAIImport {
        let data = try await PerseusClient(session: session).fetchTEI(for: work)
        return try prepare(work: work, teiData: data)
    }

    static func prepare(work: PerseusWork, teiData: Data) throws -> ReadWithAIImport {
        let parsed = try PerseusTEIParser.parse(teiData, fallbackTitle: work.title)
        guard !parsed.sections.isEmpty else { throw PerseusError.noReadableText }

        let root = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appendingPathComponent("ReadWithAI", isDirectory: true)
        let directory = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        var imports: [ReadWithAIChapterImport] = []
        for (index, section) in parsed.sections.enumerated() {
            let text = section.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let url = directory.appendingPathComponent(
                String(format: "chapter-%05d.voxtext", index)
            )
            try text.write(to: url, atomically: true, encoding: .utf8)
            imports.append(ReadWithAIChapterImport(
                title: section.title,
                textURL: url,
                estimatedDuration: ReadWithAIDurationEstimate.duration(
                    for: text,
                    language: work.language
                )
            ))
        }
        guard !imports.isEmpty else { throw PerseusError.noReadableText }

        return ReadWithAIImport(
            title: work.title,
            authors: [work.author],
            summary: attribution(work: work, parsed: parsed),
            sourceTitle: work.source,
            sourceURL: work.repositoryURL,
            stableIdentifier: "perseus-\(work.urn)",
            language: work.language,
            isPending: true,
            chapters: imports
        )
    }

    private static func attribution(
        work: PerseusWork,
        parsed: PerseusParsedText
    ) -> String {
        var lines = [
            String(
                localized: "\(work.source) — \(work.urn)",
                bundle: .module
            )
        ]
        if !work.editionLabel.isEmpty {
            lines.append(String(localized: "Edition: \(work.editionLabel)", bundle: .module))
        }
        lines.append(String(localized: "Author: \(work.author)", bundle: .module))
        if let wordCount = work.wordCount {
            lines.append(String(localized: "About \(wordCount) words.", bundle: .module))
        }
        lines.append(String(
            localized: "CC BY-SA 4.0 edition from \(work.repo). The underlying classical text is public domain.",
            bundle: .module
        ))
        lines.append(work.citation)
        lines.append(work.repositoryURL.absoluteString)
        lines.append(PerseusClient.licenceURL)
        if parsed.skippedNotes > 0 {
            lines.append(String(
                localized: "\(parsed.skippedNotes) editorial notes were omitted.",
                bundle: .module
            ))
        }
        return lines.joined(separator: "\n")
    }
}

enum PerseusTEIParser {
    static func parse(_ data: Data, fallbackTitle: String) throws -> PerseusParsedText {
        let delegate = PerseusXMLDelegate(fallbackTitle: fallbackTitle)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        guard parser.parse() else {
            throw PerseusError.noReadableText
        }
        let sections = delegate.finish()
        guard !sections.isEmpty else { throw PerseusError.noReadableText }
        return PerseusParsedText(
            sections: sections,
            skippedNotes: delegate.skippedNotes,
            skippedDeletions: delegate.skippedDeletions
        )
    }
}

private final class PerseusXMLDelegate: NSObject, XMLParserDelegate {
    private let fallbackTitle: String
    private var inEdition = false
    private var editionDepth = 0
    private var divDepth = 0
    private var chapterDepth = 0
    private var skipDepth = 0
    private var inHead = false
    private var headBuffer = ""
    private var chapterTitle = ""
    private var chapterNumber = ""
    private var current = ""
    private var sections: [PerseusParsedText.Section] = []
    private var sectionCounter = 0
    private var pendingChapter = false
    private var hasAnyText = false
    private(set) var skippedNotes = 0
    private(set) var skippedDeletions = 0

    init(fallbackTitle: String) {
        self.fallbackTitle = fallbackTitle
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = elementName.lowercased()
        if name == "div" {
            let type = attributeDict["type"]?.lowercased()
            if type == "edition", !inEdition {
                inEdition = true
                editionDepth = 1
                divDepth = 1
                chapterDepth = 0
                pendingChapter = true
                chapterTitle = ""
                current = ""
                return
            }
            guard inEdition else { return }
            divDepth += 1
            if type == "textpart", divDepth == 2 {
                flush()
                chapterDepth = divDepth
                chapterTitle = ""
                chapterNumber = attributeDict["n"] ?? ""
                current = ""
                pendingChapter = true
            }
            return
        }
        guard inEdition else { return }
        switch name {
        case "note":
            skipDepth += 1
            skippedNotes += 1
        case "del":
            skipDepth += 1
            skippedDeletions += 1
        case "head":
            if skipDepth == 0 && !inHead {
                inHead = true
                headBuffer = ""
            }
        case "l", "lb":
            if skipDepth == 0 { current += "\n" }
        case "p":
            if skipDepth == 0 { current += "\n\n" }
        case "gap":
            if skipDepth == 0 { current += "…" }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard inEdition, skipDepth == 0 else { return }
        if inHead {
            headBuffer += string
        } else {
            current += string
            if !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                hasAnyText = true
            }
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let name = elementName.lowercased()
        guard inEdition else { return }
        switch name {
        case "note", "del":
            skipDepth = max(0, skipDepth - 1)
        case "head":
            guard inHead else { return }
            inHead = false
            let heading = cleanInline(headBuffer)
            if chapterTitle.isEmpty {
                chapterTitle = heading
            } else if !heading.isEmpty {
                current += "\n\n\(heading)\n"
            }
            pendingChapter = false
            headBuffer = ""
        case "div":
            if divDepth == chapterDepth, chapterDepth > 0 {
                flush()
                chapterDepth = 0
            }
            divDepth = max(0, divDepth - 1)
            if divDepth == 0 {
                inEdition = false
            }
        default:
            break
        }
    }

    func finish() -> [PerseusParsedText.Section] {
        flush()
        if sections.isEmpty, hasAnyText {
            let text = cleanBody(current)
            if !text.isEmpty {
                sections.append(.init(title: fallbackTitle, text: text))
            }
        }
        return sections
    }

    private func flush() {
        let text = cleanBody(current)
        current = ""
        guard !text.isEmpty else { return }
        sectionCounter += 1
        let title = chapterTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = title.isEmpty
            ? (chapterNumber.isEmpty ? "\(fallbackTitle) \(sectionCounter)" : chapterNumber)
            : title
        for section in splitOversized(title: resolved, text: text) {
            sections.append(section)
        }
        chapterTitle = ""
        chapterNumber = ""
        pendingChapter = false
    }

    private func splitOversized(title: String, text: String) -> [PerseusParsedText.Section] {
        let maxCharacters = 45_000
        guard text.count > maxCharacters else {
            return [.init(title: title, text: text)]
        }
        var chunks: [String] = []
        var buffer = ""
        for paragraph in text.components(separatedBy: "\n\n") {
            if buffer.count + paragraph.count + 2 > maxCharacters, !buffer.isEmpty {
                chunks.append(buffer)
                buffer = ""
            }
            if paragraph.count > maxCharacters {
                var start = paragraph.startIndex
                while start < paragraph.endIndex {
                    let end = paragraph.index(
                        start,
                        offsetBy: maxCharacters,
                        limitedBy: paragraph.endIndex
                    ) ?? paragraph.endIndex
                    chunks.append(String(paragraph[start..<end]))
                    start = end
                }
            } else {
                buffer += (buffer.isEmpty ? "" : "\n\n") + paragraph
            }
        }
        if !buffer.isEmpty { chunks.append(buffer) }
        return chunks.enumerated().map {
            .init(
                title: "\(title) (\($0.offset + 1)/\($0.element.count))",
                text: $0.element
            )
        }
    }

    private func cleanInline(_ raw: String) -> String {
        cleanBody(raw).replacingOccurrences(of: "\n", with: " ")
    }

    private func cleanBody(_ raw: String) -> String {
        let text = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map {
            String($0).trimmingCharacters(in: .whitespaces)
        }
        var result: [String] = []
        var blank = false
        for line in lines {
            if line.isEmpty {
                if !blank { result.append("") }
                blank = true
            } else {
                result.append(line)
                blank = false
            }
        }
        return result.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
