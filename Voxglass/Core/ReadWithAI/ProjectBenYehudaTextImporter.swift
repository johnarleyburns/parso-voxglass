import Foundation

public struct ProjectBenYehudaParsedText: Equatable, Sendable {
    public struct Section: Equatable, Sendable {
        public var title: String
        public var text: String

        public init(title: String, text: String) {
            self.title = title
            self.text = text
        }
    }

    public var sections: [Section]
    public var footnotesOmitted: Int
    public var imagesOmitted: Int
    public var tablesOmitted: Int

    public init(
        sections: [Section],
        footnotesOmitted: Int = 0,
        imagesOmitted: Int = 0,
        tablesOmitted: Int = 0
    ) {
        self.sections = sections
        self.footnotesOmitted = footnotesOmitted
        self.imagesOmitted = imagesOmitted
        self.tablesOmitted = tablesOmitted
    }
}

/// Fetches a Project Ben-Yehuda dump HTML work, converts it to plain
/// `.voxtext` chapters, and creates the same `ReadWithAIImport` used by the
/// other text libraries. Project Ben-Yehuda is text-only; playback is local
/// Hebrew system speech. Niqqud and RTL characters are preserved.
public enum ProjectBenYehudaTextImporter {
    public static func downloadAndPrepare(
        work: ProjectBenYehudaWork,
        session: URLSession = .shared
    ) async throws -> ReadWithAIImport {
        let data = try await ProjectBenYehudaClient(session: session).fetchHTML(for: work)
        return try prepare(work: work, htmlData: data)
    }

    static func prepare(
        work: ProjectBenYehudaWork,
        htmlData: Data
    ) throws -> ReadWithAIImport {
        let parsed = try ProjectBenYehudaHTMLParser.parse(htmlData, fallbackTitle: work.title)
        guard !parsed.sections.isEmpty else {
            throw ProjectBenYehudaError.noReadableText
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
                    language: "he"
                )
            ))
        }
        guard !chapters.isEmpty else {
            throw ProjectBenYehudaError.noReadableText
        }

        let authors = work.authors
        return ReadWithAIImport(
            title: work.displayTitle,
            authors: authors.isEmpty
                ? [String(localized: "Unknown author", bundle: .module)]
                : authors,
            summary: attribution(work: work, parsed: parsed),
            sourceTitle: "Project Ben-Yehuda",
            sourceURL: work.sourceURL,
            stableIdentifier: "benyehuda-\(work.workID)",
            language: "he",
            isPending: true,
            chapters: chapters
        )
    }

    private static func attribution(
        work: ProjectBenYehudaWork,
        parsed: ProjectBenYehudaParsedText
    ) -> String {
        var lines = [
            String(localized: "Project Ben-Yehuda (פרויקט בן־יהודה) — work \(work.workID)", bundle: .module)
        ]
        if !work.authors.isEmpty {
            let authors = work.authorLine
            lines.append(String(localized: "Author: \(authors)", bundle: .module))
        }
        if !work.translators.isEmpty {
            let translators = work.translatorLine
            lines.append(String(localized: "Translator: \(translators)", bundle: .module))
        }
        if !work.originalLanguage.isEmpty {
            lines.append(String(
                localized: "Original language: \(ReadWithAILanguage.displayName(for: work.originalLanguage))",
                bundle: .module
            ))
        }
        if !work.sourceEdition.isEmpty {
            lines.append(String(
                localized: "Source edition: \(work.sourceEdition)",
                bundle: .module
            ))
        }
        lines.append(String(
            localized: "Public domain in Israel. This edition is limited to works whose known contributors died by 1955.",
            bundle: .module
        ))
        lines.append(String(
            localized: "Text from the Project Ben-Yehuda \(ProjectBenYehudaIndexInfo.release) public-domain dump.",
            bundle: .module
        ))
        lines.append(work.sourceURL.absoluteString)
        lines.append(String(
            localized: "Text and metadata from Project Ben-Yehuda; attribution requested, not required.",
            bundle: .module
        ))
        if parsed.footnotesOmitted > 0 {
            lines.append(String(
                localized: "\(parsed.footnotesOmitted) footnotes were omitted from this text-only edition.",
                bundle: .module
            ))
        }
        if parsed.imagesOmitted > 0 {
            lines.append(String(
                localized: "Illustrations were omitted from this text-only edition.",
                bundle: .module
            ))
        }
        return lines.joined(separator: "\n")
    }
}

enum ProjectBenYehudaIndexInfo {
    static let release = "2026-03"
}

enum ProjectBenYehudaHTMLParser {
    private struct Event {
        var level: Int?
        var text: String
    }

    private static let markerStart = "\u{E000}"
    private static let markerMiddle = "\u{E001}"
    private static let markerEnd = "\u{E002}"
    private static let maxSectionCharacters = 45_000

    static func parse(_ data: Data, fallbackTitle: String) throws -> ProjectBenYehudaParsedText {
        guard var html = decode(data) else {
            throw ProjectBenYehudaError.noReadableText
        }
        html = html.replacingOccurrences(of: "\u{FEFF}", with: "")
        html = html.replacingOccurrences(of: "<!--.*?-->", with: "", options: .regularExpression)
        html = removeElement(named: "head", from: html)
        html = removeElement(named: "script", from: html)
        html = removeElement(named: "style", from: html)
        html = removeBalancedDiv(className: "footnotes", from: html)

        let body = extractBody(from: html) ?? html
        var footnotesOmitted = count(of: "<sup", in: body)
        var imagesOmitted = count(of: "<img", in: body)
        let tablesOmitted = count(of: "<table", in: body)

        // The dump's footnote markers are <sup> references; the notes
        // themselves live in the dropped footnotes block.
        var prepared = body.replacingOccurrences(
            of: "<sup\\b[^>]*>.*?</sup>",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        prepared = prepared.replacingOccurrences(
            of: "<figure\\b[^>]*>.*?</figure>",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        prepared = prepared.replacingOccurrences(
            of: "<table\\b[^>]*>.*?</table>",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        prepared = prepared.replacingOccurrences(
            of: "<img\\b[^>]*>",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )

        // Turn headings into private-use markers before stripping tags.
        prepared = replaceHeadings(in: prepared, fallbackTitle: fallbackTitle)

        prepared = prepared.replacingOccurrences(
            of: "<br\\s*/?>",
            with: "\n",
            options: [.regularExpression, .caseInsensitive]
        )
        prepared = prepared.replacingOccurrences(
            of: "<li\\b[^>]*>",
            with: "\n• ",
            options: [.regularExpression, .caseInsensitive]
        )
        let blockEnds = ["</p>", "</blockquote>", "</li>", "</pre>", "</div>", "</h1>", "</tr>"]
        for tag in blockEnds {
            prepared = prepared.replacingOccurrences(
                of: tag,
                with: "\n\n",
                options: .caseInsensitive
            )
        }
        prepared = prepared.replacingOccurrences(
            of: "<hr\\b[^>]*>",
            with: "\n\n",
            options: [.regularExpression, .caseInsensitive]
        )
        prepared = prepared.replacingOccurrences(
            of: "<[^>]+>",
            with: "",
            options: .regularExpression
        )
        prepared = decodeEntities(prepared)
        prepared = cleanBody(prepared)

        let events = makeEvents(from: prepared)
        let sections = makeSections(
            events,
            fallbackTitle: fallbackTitle,
            maxCharacters: maxSectionCharacters
        )
        guard !sections.isEmpty else {
            throw ProjectBenYehudaError.noReadableText
        }
        // The counters are only used in the attribution copy; a rough count is
        // intentional so malformed markup cannot fail an import.
        footnotesOmitted = min(footnotesOmitted, 9_999)
        imagesOmitted = min(imagesOmitted, 9_999)
        return ProjectBenYehudaParsedText(
            sections: sections,
            footnotesOmitted: footnotesOmitted,
            imagesOmitted: imagesOmitted,
            tablesOmitted: tablesOmitted
        )
    }

    private static func decode(_ data: Data) -> String? {
        for encoding in [String.Encoding.utf8, String.Encoding(rawValue: 0x8000_0005)] {
            if let value = String(data: data, encoding: encoding) {
                return value
            }
        }
        return nil
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.lowercased().components(separatedBy: needle.lowercased()).count - 1
    }

    private static func extractBody(from html: String) -> String? {
        guard let start = html.range(of: "<body", options: [.backwards, .caseInsensitive]),
              let openEnd = html[start.lowerBound...].firstIndex(of: ">"),
              let close = html.range(
                  of: "</body>",
                  options: .caseInsensitive,
                  range: openEnd..<html.endIndex
              ) else {
            return nil
        }
        return String(html[html.index(after: openEnd)..<close.lowerBound])
    }

    private static func removeElement(named name: String, from html: String) -> String {
        let pattern = #"(?is)<\#(name)\b[^>]*>.*?</\#(name)\s*>"#
        return html.replacingOccurrences(
            of: pattern,
            with: "",
            options: .regularExpression
        )
    }

    private static func removeBalancedDiv(className: String, from html: String) -> String {
        let pattern = #"(?is)<div\b[^>]*class\s*=\s*["'][^"']*\b\#(className)\b[^"']*["'][^>]*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return html }
        var result = html
        while let match = regex.firstMatch(
            in: result,
            range: NSRange(result.startIndex..<result.endIndex, in: result)
        ), let openRange = Range(match.range, in: result) {
            var depth = 1
            var cursor = openRange.upperBound
            var end: String.Index?
            while cursor < result.endIndex {
                let open = result.range(of: "<div", options: .caseInsensitive, range: cursor..<result.endIndex)
                let close = result.range(of: "</div", options: .caseInsensitive, range: cursor..<result.endIndex)
                guard let close else { break }
                if let open, open.lowerBound < close.lowerBound {
                    depth += 1
                    cursor = open.upperBound
                } else {
                    depth -= 1
                    if depth == 0 {
                        end = close.upperBound
                        break
                    }
                    cursor = close.upperBound
                }
            }
            guard let end else { break }
            result.replaceSubrange(openRange.lowerBound..<end, with: "")
        }
        return result
    }

    private static func replaceHeadings(in html: String, fallbackTitle: String) -> String {
        let pattern = #"(?is)<h([1-6])\b[^>]*>(.*?)</h\1\s*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return html }
        let matches = regex.matches(
            in: html,
            range: NSRange(html.startIndex..<html.endIndex, in: html)
        )
        var result = html
        for match in matches.reversed() {
            guard let full = Range(match.range, in: result),
                  let levelRange = Range(match.range(at: 1), in: result),
                  let innerRange = Range(match.range(at: 2), in: result),
                  let level = Int(result[levelRange]) else { continue }
            var title = String(result[innerRange])
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            title = decodeEntities(String(title))
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedTitle = ProjectBenYehudaSearch.compact(title)
            let normalizedFallback = ProjectBenYehudaSearch.compact(fallbackTitle)
            if level == 1 || title.isEmpty || normalizedTitle == normalizedFallback {
                result.replaceSubrange(full, with: "\n\n")
                continue
            }
            let marker = "\n\n\(markerStart)\(level)\(markerMiddle)\(title)\(markerEnd)\n\n"
            result.replaceSubrange(full, with: marker)
        }
        return result
    }

    private static func cleanBody(_ raw: String) -> String {
        var text = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{200B}", with: "")
        text = text.replacingOccurrences(of: #"[ \t]+\n"#, with: "\n", options: .regularExpression)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            var value = String(line)
            value = value.replacingOccurrences(
                of: #"[ \t]+"#,
                with: " ",
                options: .regularExpression
            )
            return value.trimmingCharacters(in: .whitespaces)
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

    private static func makeEvents(from text: String) -> [Event] {
        let pattern = "\u{E000}([2-6])\u{E001}(.*?)\u{E002}"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else {
            return [Event(level: nil, text: text)]
        }
        let matches = regex.matches(
            in: text,
            range: NSRange(text.startIndex..<text.endIndex, in: text)
        )
        var events: [Event] = []
        var cursor = text.startIndex
        for match in matches {
            guard let full = Range(match.range, in: text),
                  let levelRange = Range(match.range(at: 1), in: text),
                  let titleRange = Range(match.range(at: 2), in: text),
                  let level = Int(text[levelRange]) else { continue }
            if cursor < full.lowerBound {
                let body = String(text[cursor..<full.lowerBound])
                if !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    events.append(Event(level: nil, text: body))
                }
            }
            events.append(Event(level: level, text: String(text[titleRange])))
            cursor = full.upperBound
        }
        if cursor < text.endIndex {
            let body = String(text[cursor...])
            if !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                events.append(Event(level: nil, text: body))
            }
        }
        return events
    }

    private static func makeSections(
        _ events: [Event],
        fallbackTitle: String,
        maxCharacters: Int
    ) -> [ProjectBenYehudaParsedText.Section] {
        var levelCounts: [Int: Int] = [:]
        for event in events {
            if let level = event.level {
                levelCounts[level, default: 0] += 1
            }
        }
        let splitLevel = levelCounts
            .filter { $0.value >= 2 }
            .sorted {
                if $0.value != $1.value { return $0.value > $1.value }
                return $0.key < $1.key
            }
            .first?.key

        guard let splitLevel else {
            let text = cleanBody(events.map(\.text).joined())
            guard !text.isEmpty else { return [] }
            return splitOversized(
                [ProjectBenYehudaParsedText.Section(title: fallbackTitle, text: text)],
                maxCharacters: maxCharacters
            )
        }

        var parents: [Int: String] = [:]
        var sections: [ProjectBenYehudaParsedText.Section] = []
        var currentTitle = ""
        var current = ""

        func title() -> String {
            (2...splitLevel)
                .compactMap { parents[$0] }
                .filter { !$0.isEmpty }
                .joined(separator: " / ")
        }

        func flush() {
            let text = cleanBody(current)
            guard !text.isEmpty else {
                current = ""
                return
            }
            sections.append(ProjectBenYehudaParsedText.Section(
                title: currentTitle.isEmpty ? fallbackTitle : currentTitle,
                text: text
            ))
            current = ""
        }

        for event in events {
            if let level = event.level {
                if level < splitLevel {
                    parents[level] = event.text
                } else if level == splitLevel {
                    flush()
                    parents[level] = event.text
                    currentTitle = title()
                } else {
                    current += "\n\(event.text)\n"
                }
            } else {
                current += event.text
            }
        }
        flush()

        guard !sections.isEmpty else { return [] }
        var counts: [String: Int] = [:]
        let unique = sections.map { section -> ProjectBenYehudaParsedText.Section in
            let count = (counts[section.title] ?? 0) + 1
            counts[section.title] = count
            return ProjectBenYehudaParsedText.Section(
                title: count == 1 ? section.title : "\(section.title) (\(count))",
                text: section.text
            )
        }
        return splitOversized(unique, maxCharacters: maxCharacters)
    }

    private static func splitOversized(
        _ sections: [ProjectBenYehudaParsedText.Section],
        maxCharacters: Int
    ) -> [ProjectBenYehudaParsedText.Section] {
        var result: [ProjectBenYehudaParsedText.Section] = []
        for section in sections {
            guard section.text.count > maxCharacters else {
                result.append(section)
                continue
            }
            let chunks = split(section.text, maxCharacters: maxCharacters)
            for (index, chunk) in chunks.enumerated() {
                result.append(ProjectBenYehudaParsedText.Section(
                    title: "\(section.title) (\(index + 1)/\(chunks.count))",
                    text: chunk
                ))
            }
        }
        return result
    }

    private static func split(_ text: String, maxCharacters: Int) -> [String] {
        var chunks: [String] = []
        var current = ""
        for paragraph in text.components(separatedBy: "\n\n") {
            if current.count + paragraph.count + 2 > maxCharacters, !current.isEmpty {
                chunks.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
                current = ""
            }
            if paragraph.count > maxCharacters {
                var start = paragraph.startIndex
                while start < paragraph.endIndex {
                    let end = paragraph.index(
                        start,
                        offsetBy: maxCharacters,
                        limitedBy: paragraph.endIndex
                    ) ?? paragraph.endIndex
                    let piece = String(paragraph[start..<end])
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !piece.isEmpty { chunks.append(piece) }
                    start = end
                }
            } else {
                current += (current.isEmpty ? "" : "\n\n") + paragraph
            }
        }
        if !current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            chunks.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return chunks
    }

    private static func decodeEntities(_ raw: String) -> String {
        var text = raw
        let named = [
            "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"",
            "&apos;": "'", "&#039;": "'", "&nbsp;": " ", "&mdash;": "—",
            "&ndash;": "–", "&hellip;": "…", "&laquo;": "«", "&raquo;": "»",
            "&ldquo;": "“", "&rdquo;": "”", "&lsquo;": "‘", "&rsquo;": "’",
            "&thinsp;": " ", "&ensp;": " ", "&emsp;": " "
        ]
        for (entity, value) in named {
            text = text.replacingOccurrences(of: entity, with: value)
        }
        let patterns = [
            (#"&#x([0-9A-Fa-f]+);"#, 16),
            (#"&#([0-9]+);"#, 10)
        ]
        for (pattern, radix) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let matches = regex.matches(
                in: text,
                range: NSRange(text.startIndex..<text.endIndex, in: text)
            )
            for match in matches.reversed() {
                guard let full = Range(match.range, in: text),
                      let valueRange = Range(match.range(at: 1), in: text),
                      let scalarValue = UInt32(text[valueRange], radix: radix),
                      let scalar = UnicodeScalar(scalarValue) else { continue }
                text.replaceSubrange(full, with: String(Character(scalar)))
            }
        }
        return text
    }
}
