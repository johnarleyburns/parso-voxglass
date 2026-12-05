import Foundation

public struct AozoraParsedText: Equatable, Sendable {
    public struct Section: Equatable, Sendable {
        public var title: String
        public var text: String

        public init(title: String, text: String) {
            self.title = title
            self.text = text
        }
    }

    public var sections: [Section]
    public var bibliography: String?
    public var imagesOmitted: Int
    public var gaijiReplaced: Int

    public init(
        sections: [Section],
        bibliography: String? = nil,
        imagesOmitted: Int = 0,
        gaijiReplaced: Int = 0
    ) {
        self.sections = sections
        self.bibliography = bibliography
        self.imagesOmitted = imagesOmitted
        self.gaijiReplaced = gaijiReplaced
    }
}

/// Fetches an Aozora XHTML work, converts it to plain `.voxtext` chapters, and
/// creates the same `ReadWithAIImport` used by Project Gutenberg/Wolne/Liber
/// Liber text imports. Aozora is text-only; playback is local system speech.
public enum AozoraTextImporter {
    public static func downloadAndPrepare(
        work: AozoraBunkoWork,
        session: URLSession = .shared
    ) async throws -> ReadWithAIImport {
        let data = try await AozoraBunkoClient(session: session).fetchHTML(for: work)
        return try prepare(work: work, htmlData: data)
    }

    static func prepare(
        work: AozoraBunkoWork,
        htmlData: Data
    ) throws -> ReadWithAIImport {
        let parsed = try AozoraHTMLParser.parse(htmlData, fallbackTitle: work.title)
        guard !parsed.sections.isEmpty else {
            throw AozoraBunkoError.noReadableText
        }

        let root = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appendingPathComponent("ReadWithAI", isDirectory: true)
        let directory = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        var chapters: [ReadWithAIChapterImport] = []
        for (index, section) in parsed.sections.enumerated() {
            let text = section.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let url = directory.appendingPathComponent(
                String(format: "chapter-%05d.voxtext", index)
            )
            try text.write(to: url, atomically: true, encoding: .utf8)
            chapters.append(ReadWithAIChapterImport(
                title: section.title,
                textURL: url,
                estimatedDuration: ReadWithAIDurationEstimate.duration(
                    for: text,
                    language: "ja"
                )
            ))
        }
        guard !chapters.isEmpty else {
            throw AozoraBunkoError.noReadableText
        }

        let authors = work.authors.map(\.name)
        return ReadWithAIImport(
            title: work.displayTitle,
            authors: authors.isEmpty ? [String(localized: "Unknown author", bundle: .module)] : authors,
            summary: attribution(work: work, parsed: parsed),
            sourceTitle: "Aozora Bunko",
            sourceURL: work.cardURL,
            stableIdentifier: "aozora-\(work.workID)",
            language: "ja",
            isPending: true,
            chapters: chapters
        )
    }

    private static func attribution(
        work: AozoraBunkoWork,
        parsed: AozoraParsedText
    ) -> String {
        var lines = [
            String(localized: "Aozora Bunko (青空文庫) — work \(work.workID)", bundle: .module)
        ]
        if !work.authors.isEmpty {
            let authors = work.authors.map(\.name).joined(separator: "、")
            lines.append(String(
                localized: "Author: \(authors)",
                bundle: .module
            ))
        }
        if !work.translators.isEmpty {
            let translators = work.translatorLine
            lines.append(String(
                localized: "Translator: \(translators)",
                bundle: .module
            ))
        }
        if !work.writingStyle.isEmpty {
            lines.append(String(
                localized: "Text style: \(work.writingStyle)",
                bundle: .module
            ))
        }
        if let bibliography = parsed.bibliography, !bibliography.isEmpty {
            lines.append(String(
                localized: "Source edition: \(bibliography)",
                bundle: .module
            ))
        }
        lines.append(String(localized: "Public domain in Japan.", bundle: .module))
        lines.append(work.cardURL.absoluteString)
        lines.append(String(
            localized: "Bibliographic data from Aozora Bunko, CC BY 4.0.",
            bundle: .module
        ))
        if parsed.imagesOmitted > 0 {
            lines.append(String(
                localized: "Illustrations were omitted from this text-only edition.",
                bundle: .module
            ))
        }
        return lines.joined(separator: "\n")
    }
}

enum AozoraHTMLParser {
    private enum Event {
        case heading(level: Int, text: String)
        case text(String)
    }

    private static let cp932 = String.Encoding(rawValue: 0x8000_0632)

    static func parse(_ data: Data, fallbackTitle: String) throws -> AozoraParsedText {
        guard var html = decode(data) else {
            throw AozoraBunkoError.noReadableText
        }
        html = html.replacingOccurrences(of: "\u{FEFF}", with: "")
        html = html.replacingOccurrences(
            of: "<!--.*?-->",
            with: "",
            options: .regularExpression
        )
        html = removeElement(named: "head", from: html)
        html = removeElement(named: "script", from: html)
        html = removeElement(named: "style", from: html)

        let bibliography = extractSection(
            className: "bibliographical_information",
            from: html,
            endMarkers: ["</body>"]
        ).map(plainText)
        let main = extractSection(
            className: "main_text",
            from: html,
            endMarkers: [
                "<div class=\"bibliographical_information\"",
                "<div class='bibliographical_information'",
                "<div class=\"after_text\"",
                "<div class='after_text'",
                "</body>"
            ]
        ) ?? extractElement(named: "body", from: html) ?? html

        let (events, imagesOmitted, gaijiReplaced) = tokenize(main)
        let sections = makeSections(events, fallbackTitle: fallbackTitle)
        guard !sections.isEmpty else {
            throw AozoraBunkoError.noReadableText
        }
        return AozoraParsedText(
            sections: sections,
            bibliography: bibliography,
            imagesOmitted: imagesOmitted,
            gaijiReplaced: gaijiReplaced
        )
    }

    private static func decode(_ data: Data) -> String? {
        for encoding in [String.Encoding.utf8, cp932, .shiftJIS] {
            if let value = String(data: data, encoding: encoding) {
                return value
            }
        }
        return nil
    }

    private static func removeElement(named name: String, from html: String) -> String {
        let pattern = #"(?is)<\#(name)\b[^>]*>.*?</\#(name)\s*>"#
        return html.replacingOccurrences(
            of: pattern,
            with: "",
            options: .regularExpression
        )
    }

    private static func extractElement(named name: String, from html: String) -> String? {
        let pattern = #"(?is)<\#(name)\b[^>]*>(.*?)</\#(name)\s*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                  in: html,
                  range: NSRange(html.startIndex..<html.endIndex, in: html)
              ),
              let range = Range(match.range(at: 1), in: html) else {
            return nil
        }
        return String(html[range])
    }

    private static func extractSection(
        className: String,
        from html: String,
        endMarkers: [String]
    ) -> String? {
        let pattern = #"(?is)<div\b[^>]*class\s*=\s*["'][^"']*\b\#(className)\b[^"']*["'][^>]*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                  in: html,
                  range: NSRange(html.startIndex..<html.endIndex, in: html)
              ),
              let openRange = Range(match.range, in: html) else {
            return nil
        }
        var end = html.endIndex
        for marker in endMarkers {
            if let range = html.range(
                of: marker,
                options: [.caseInsensitive],
                range: openRange.upperBound..<html.endIndex
            ), range.lowerBound < end {
                end = range.lowerBound
            }
        }
        return String(html[openRange.upperBound..<end])
    }

    private static func tokenize(_ html: String) -> ([Event], Int, Int) {
        var events: [Event] = []
        var pending = ""
        var headingLevel: Int?
        var headingText = ""
        var rubyDepth = 0
        var noteDepth = 0
        var noteText = ""
        var imagesOmitted = 0
        var gaijiReplaced = 0

        func appendText(_ raw: String) {
            let text = decodeEntities(raw)
            guard !text.isEmpty else { return }
            if rubyDepth > 0 { return }
            if noteDepth > 0 {
                noteText += text
                return
            }
            if headingLevel != nil {
                headingText += text
            } else {
                pending += text
            }
        }

        func flushPending() {
            guard !pending.isEmpty else { return }
            events.append(.text(pending))
            pending = ""
        }

        var cursor = html.startIndex
        while let open = html[cursor...].firstIndex(of: "<") {
            appendText(String(html[cursor..<open]))
            guard let close = html[open...].firstIndex(of: ">") else { break }
            let rawTag = String(html[html.index(after: open)..<close])
            let tag = rawTag.trimmingCharacters(in: .whitespacesAndNewlines)
            let isClosing = tag.hasPrefix("/")
            let body = isClosing ? String(tag.dropFirst()) : tag
            let name = body
                .split(whereSeparator: { $0.isWhitespace || $0 == "/" })
                .first
                .map(String.init)?
                .lowercased() ?? ""
            let lowered = body.lowercased()

            if name == "span" {
                if noteDepth > 0 {
                    if isClosing {
                        noteDepth -= 1
                        if noteDepth == 0 {
                            if noteText.contains("改ページ") {
                                pending += "\n\n"
                            }
                            noteText = ""
                        }
                    } else if lowered.contains("notes") {
                        noteDepth += 1
                    } else {
                        noteDepth += 1
                    }
                } else if !isClosing, lowered.contains("notes") {
                    noteDepth = 1
                    noteText = ""
                }
            } else if noteDepth > 0 {
                // Drop markup inside an editorial note.
            } else if name == "rt" || name == "rp" {
                rubyDepth += isClosing ? -1 : 1
                rubyDepth = max(0, rubyDepth)
            } else if name == "h3" || name == "h4" || name == "h5" {
                if isClosing {
                    if let level = headingLevel {
                        let text = cleanHeading(headingText)
                        if !text.isEmpty {
                            events.append(.heading(level: level, text: text))
                        }
                        headingLevel = nil
                        headingText = ""
                    }
                } else if headingLevel == nil {
                    flushPending()
                    headingLevel = Int(name.dropFirst())
                    headingText = ""
                }
            } else if name == "br" {
                if headingLevel != nil {
                    headingText += " "
                } else {
                    pending += "\n"
                }
            } else if name == "img" {
                if lowered.contains("gaiji") {
                    pending += "※"
                    gaijiReplaced += 1
                } else if lowered.contains("illustration") {
                    imagesOmitted += 1
                }
            } else if name == "p" || name == "div" {
                if isClosing {
                    pending += "\n"
                }
            }

            cursor = html.index(after: close)
        }
        appendText(String(html[cursor...]))
        if let level = headingLevel {
            let text = cleanHeading(headingText)
            if !text.isEmpty {
                events.append(.heading(level: level, text: text))
            }
        }
        flushPending()
        return (events, imagesOmitted, gaijiReplaced)
    }

    private static func makeSections(_ events: [Event], fallbackTitle: String) -> [AozoraParsedText.Section] {
        let levels = events.compactMap { event -> Int? in
            if case .heading(let level, _) = event { return level }
            return nil
        }
        guard let splitLevel = levels.max() else {
            let text = cleanBody(events.compactMap { event -> String? in
                if case .text(let value) = event { return value }
                return nil
            }.joined())
            return text.isEmpty ? [] : [.init(title: fallbackTitle, text: text)]
        }

        var headings: [Int: String] = [:]
        var sections: [AozoraParsedText.Section] = []
        var current = ""
        var currentTitle = ""

        func flush() {
            let text = cleanBody(current)
            if !text.isEmpty {
                sections.append(.init(
                    title: currentTitle.isEmpty ? fallbackTitle : currentTitle,
                    text: text
                ))
            }
            current = ""
        }

        func title() -> String {
            (3...splitLevel)
                .compactMap { headings[$0] }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
        }

        for event in events {
            switch event {
            case .heading(let level, let text):
                if level == splitLevel {
                    flush()
                    headings[level] = text
                    currentTitle = title()
                } else if level < splitLevel {
                    headings[level] = text
                } else {
                    current += "\n\(text)\n"
                }
            case .text(let value):
                current += value
            }
        }
        flush()

        guard !sections.isEmpty else { return [] }
        var counts: [String: Int] = [:]
        return sections.map { section in
            let count = (counts[section.title] ?? 0) + 1
            counts[section.title] = count
            return AozoraParsedText.Section(
                title: count == 1 ? section.title : "\(section.title)（\(count)）",
                text: section.text
            )
        }
    }

    private static func cleanHeading(_ text: String) -> String {
        cleanBody(text).replacingOccurrences(of: "\n", with: " ")
    }

    private static func cleanBody(_ raw: String) -> String {
        var text = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        text = text.replacingOccurrences(
            of: #"［＃[^］]*改ページ[^］]*］"#,
            with: "\n\n",
            options: .regularExpression
        )
        text = text.replacingOccurrences(
            of: #"［＃[^］]*］"#,
            with: "",
            options: .regularExpression
        )
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            String(line).trimmingCharacters(in: .whitespacesAndNewlines)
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

    private static func plainText(_ html: String) -> String {
        cleanBody(
            decodeEntities(
                html.replacingOccurrences(
                    of: #"<[^>]+>"#,
                    with: " ",
                    options: .regularExpression
                )
            )
        )
    }

    private static func decodeEntities(_ raw: String) -> String {
        var text = raw
        let named = [
            "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"",
            "&apos;": "'", "&#039;": "'", "&nbsp;": " ", "&mdash;": "—",
            "&ndash;": "–", "&hellip;": "…", "&laquo;": "«", "&raquo;": "»",
            "&ldquo;": "“", "&rdquo;": "”", "&lsquo;": "‘", "&rsquo;": "’"
        ]
        for (entity, value) in named {
            text = text.replacingOccurrences(of: entity, with: value)
        }
        let patterns = [
            #"&#x([0-9A-Fa-f]+);"#,
            #"&#([0-9]+);"#
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let matches = regex.matches(
                in: text,
                range: NSRange(text.startIndex..<text.endIndex, in: text)
            )
            for match in matches.reversed() {
                guard let full = Range(match.range, in: text),
                      let valueRange = Range(match.range(at: 1), in: text),
                      let scalarValue = UInt32(text[valueRange], radix: pattern.contains("x") ? 16 : 10),
                      let scalar = UnicodeScalar(scalarValue) else { continue }
                text.replaceSubrange(full, with: String(Character(scalar)))
            }
        }
        return text
    }
}
