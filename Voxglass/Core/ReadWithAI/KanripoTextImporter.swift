import Foundation

public struct KanripoParsedText: Equatable, Sendable {
    public struct Section: Equatable, Sendable {
        public var title: String
        public var text: String

        public init(title: String, text: String) {
            self.title = title
            self.text = text
        }
    }

    public var sections: [Section]
    public var commentaryOmitted: Int
    public var pageCount: Int
    public var punctuationDensity: Double
    public var lowPunctuation: Bool
    public var mixedWitness: Bool

    public init(
        sections: [Section],
        commentaryOmitted: Int = 0,
        pageCount: Int = 0,
        punctuationDensity: Double = 0,
        lowPunctuation: Bool = false,
        mixedWitness: Bool = false
    ) {
        self.sections = sections
        self.commentaryOmitted = commentaryOmitted
        self.pageCount = pageCount
        self.punctuationDensity = punctuationDensity
        self.lowPunctuation = lowPunctuation
        self.mixedWitness = mixedWitness
    }
}

/// Downloads a Kanripo work and converts its Mandoku/Org text into local
/// `.voxtext` chapters. The ZIP path is primary; a raw Readme + per-chapter
/// download is the fallback. Kanripo is text-only; playback uses local Chinese
/// system speech.
public enum KanripoTextImporter {
    public static func downloadAndPrepare(
        work: KanripoWork,
        script: KanripoScript = .preferred(),
        session: URLSession = .shared
    ) async throws -> ReadWithAIImport {
        let client = KanripoClient(session: session)
        var archiveError: Error?
        do {
            let archive = try await client.downloadArchive(for: work)
            defer { try? FileManager.default.removeItem(at: archive) }
            return try prepare(work: work, archiveURL: archive, script: script)
        } catch {
            archiveError = error
        }

        do {
            let readme = try await client.fetchReadme(for: work)
            let links = KanripoReadme.parse(String(decoding: readme, as: UTF8.self))
            guard !links.links.isEmpty else { throw KanripoError.noTableOfContents }
            var chapters: [String: Data] = [:]
            for file in Set(links.links.map(\.file)) {
                if let data = try? await client.fetchChapter(for: work, file: file) {
                    chapters[file] = data
                }
            }
            guard !chapters.isEmpty else { throw KanripoError.noReadableText }
            return try prepare(
                work: work,
                readme: readme,
                chapters: chapters,
                script: script
            )
        } catch {
            throw archiveError ?? error
        }
    }

    static func prepare(
        work: KanripoWork,
        archiveURL: URL,
        script: KanripoScript
    ) throws -> ReadWithAIImport {
        let zip = try ZipReader(contentsOf: archiveURL)
        guard let readmeEntry = zip.fileNames.first(where: {
            $0 == "Readme.org" || $0.hasSuffix("/Readme.org")
        }) else {
            throw KanripoError.noTableOfContents
        }
        let readme = try zip.read(zip.entry(named: readmeEntry)!)
        var chapters: [String: Data] = [:]
        for name in zip.fileNames where name.lowercased().hasSuffix(".txt") {
            guard let entry = zip.entry(named: name) else { continue }
            let basename = URL(fileURLWithPath: name).lastPathComponent
            chapters[basename] = try zip.read(entry)
        }
        guard !chapters.isEmpty else { throw KanripoError.noReadableText }
        return try prepare(work: work, readme: readme, chapters: chapters, script: script)
    }

    static func prepare(
        work: KanripoWork,
        readme: Data,
        chapters: [String: Data],
        script: KanripoScript
    ) throws -> ReadWithAIImport {
        let parsed = try KanripoTextParser.parse(
            readme: String(decoding: readme, as: UTF8.self),
            chapters: chapters,
            fallbackTitle: work.displayTitle(script: script)
        )
        guard !parsed.sections.isEmpty else {
            throw KanripoError.noReadableText
        }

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
            let sourceText = section.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !sourceText.isEmpty else { continue }
            let text = script == .hans ? script.convert(sourceText) : sourceText
            let title = script == .hans
                ? script.convert(section.title)
                : section.title
            let url = directory.appendingPathComponent(
                String(format: "chapter-%05d.voxtext", index)
            )
            try text.write(to: url, atomically: true, encoding: .utf8)
            imports.append(ReadWithAIChapterImport(
                title: title,
                textURL: url,
                estimatedDuration: ReadWithAIDurationEstimate.duration(
                    for: text,
                    language: script.languageTag
                )
            ))
        }
        guard !imports.isEmpty else {
            throw KanripoError.noReadableText
        }

        return ReadWithAIImport(
            title: work.displayTitle(script: script),
            authors: work.displayAuthors(script: script),
            summary: attribution(work: work, parsed: parsed, script: script),
            sourceTitle: "Kanripo",
            sourceURL: work.sourceURL,
            stableIdentifier: "kanripo-\(work.workID)",
            language: script.languageTag,
            isPending: true,
            chapters: imports
        )
    }

    private static func attribution(
        work: KanripoWork,
        parsed: KanripoParsedText,
        script: KanripoScript
    ) -> String {
        let title = script == .hans ? work.titleSimplified : work.title
        var lines = [
            String(format: KanripoText.text("Kanseki Repository (Kanripo) — work %@"), work.workID)
        ]
        lines.append(String(format: KanripoText.text("Source title: %@"), title))
        if !work.authors.isEmpty {
            let authors = work.displayAuthors(script: script).joined(separator: " · ")
            lines.append(String(format: KanripoText.text("Author: %@"), authors))
        }
        if let dynasty = work.dynasty, !dynasty.isEmpty {
            lines.append(String(format: KanripoText.text("Dynasty: %@"), dynasty))
        }
        lines.append(String(
            format: KanripoText.text("Edition: %@ — %@"),
            work.baseEdition,
            work.baseEditionLabel
        ))
        if !work.category.isEmpty {
            let category = work.subcategory.isEmpty
                ? work.category
                : "\(work.category) · \(work.subcategory)"
            lines.append(String(format: KanripoText.text("Category: %@"), category))
        }
        if let extent = work.extent, !extent.isEmpty {
            lines.append(String(format: KanripoText.text("Extent: %@"), extent))
        }
        lines.append(KanripoText.text("Premodern Chinese text. The Kanripo transcription is licensed CC BY-SA 4.0."))
        lines.append(KanripoText.text("Main text only; interlinear commentary omitted where present."))
        if parsed.lowPunctuation {
            lines.append(KanripoText.text("This is an unpunctuated WYG edition; Read with AI may pause less naturally."))
        }
        if parsed.mixedWitness {
            lines.append(KanripoText.text("This WYG edition contains some secondary SBCK witness markers."))
        }
        if parsed.commentaryOmitted > 0 {
            lines.append(String(
                format: KanripoText.text("%ld commentary blocks were omitted for narration."),
                parsed.commentaryOmitted
            ))
        }
        lines.append(work.sourceURL.absoluteString)
        lines.append(KanripoClient.licenseURL)
        return lines.joined(separator: "\n")
    }
}

extension KanripoClient {
    public static let licenseURL = "https://creativecommons.org/licenses/by-sa/4.0/"
}

struct KanripoReadme {
    struct Link: Sendable {
        var file: String
        var anchor: String?
        var label: String
    }

    var title: String
    var links: [Link]

    static let linkPattern = #"\[\[file:([^:\]]+)(?:::([^\]]*))?\]\[([^\]]*)\]\]"#
    static let namedPattern = #"\[\[file:([^:\]]+)\]\]"#

    static func parse(_ text: String) -> KanripoReadme {
        var title = ""
        for line in text.split(whereSeparator: \.isNewline) where String(line).uppercased().hasPrefix("#+TITLE:") {
            title = line.split(separator: ":", maxSplits: 1).last?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            break
        }
        var links: [Link] = []
        if let regex = try? NSRegularExpression(pattern: linkPattern) {
            let matches = regex.matches(
                in: text,
                range: NSRange(text.startIndex..<text.endIndex, in: text)
            )
            for match in matches {
                guard let fileRange = Range(match.range(at: 1), in: text),
                      let labelRange = Range(match.range(at: 3), in: text) else { continue }
                let anchor = Range(match.range(at: 2), in: text).map { String(text[$0]) }
                links.append(Link(
                    file: String(text[fileRange]),
                    anchor: anchor?.isEmpty == false ? anchor : nil,
                    label: String(text[labelRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                ))
            }
        }
        if links.isEmpty, let regex = try? NSRegularExpression(pattern: namedPattern) {
            let matches = regex.matches(
                in: text,
                range: NSRange(text.startIndex..<text.endIndex, in: text)
            )
            for match in matches {
                guard let fileRange = Range(match.range(at: 1), in: text) else { continue }
                let file = String(text[fileRange])
                links.append(Link(
                    file: file,
                    anchor: nil,
                    label: URL(fileURLWithPath: file).deletingPathExtension().lastPathComponent
                ))
            }
        }
        return KanripoReadme(title: title, links: links)
    }
}

enum KanripoTextParser {
    private static let marker = #"<(?:pb|md):[^>]+>"#
    private static let maxSectionCharacters = 45_000
    private static let chinesePunctuation: Set<Character> = Set("，。；：！？、「」『』（）〈〉《》…—·")

    static func parse(
        readme: String,
        chapters: [String: Data],
        fallbackTitle: String
    ) throws -> KanripoParsedText {
        let table = KanripoReadme.parse(readme)
        let orderedFiles = chapters.keys.sorted { lhs, rhs in
            lhs.localizedStandardCompare(rhs) == .orderedAscending
        }
        let links = table.links.isEmpty
            ? orderedFiles.map { KanripoReadme.Link(file: $0, anchor: nil, label: name(for: $0)) }
            : table.links
        guard !links.isEmpty else { throw KanripoError.noTableOfContents }

        var sections: [KanripoParsedText.Section] = []
        var commentaryOmitted = 0
        var pageCount = 0
        var totalText = ""
        var mixedWitness = false

        var linksByFile: [(String, [KanripoReadme.Link])] = []
        for link in links {
            if let index = linksByFile.firstIndex(where: { $0.0 == link.file }) {
                linksByFile[index].1.append(link)
            } else {
                linksByFile.append((link.file, [link]))
            }
        }

        for (file, fileLinks) in linksByFile {
            guard let data = chapters[file] else { continue }
            let raw = String(decoding: data, as: UTF8.self)
            pageCount += raw.components(separatedBy: "<pb:").count - 1
            pageCount += raw.components(separatedBy: "<md:").count - 1
            if raw.contains("_WYG_") && raw.contains("_SBCK_") {
                mixedWitness = true
            }
            let fileSections = split(
                file: file,
                raw: raw,
                links: fileLinks,
                fallbackTitle: fallbackTitle
            )
            for section in fileSections {
                let cleaned = clean(
                    section.text,
                    omitCommentary: true
                )
                commentaryOmitted += cleaned.commentary
                let text = cleaned.text
                guard !text.isEmpty else { continue }
                let title = uniqueTitle(
                    cleanTitle(section.title, fallback: name(for: file)),
                    in: sections.map(\.title)
                )
                sections.append(contentsOf: splitOversized(
                    title: title,
                    text: text
                ))
                totalText += text + "\n"
            }
        }

        guard !sections.isEmpty else { throw KanripoError.noReadableText }
        var seen: [String: Int] = [:]
        sections = sections.map { section in
            let count = (seen[section.title] ?? 0) + 1
            seen[section.title] = count
            return KanripoParsedText.Section(
                title: count == 1 ? section.title : "\(section.title)（\(count)）",
                text: section.text
            )
        }
        let han = totalText.unicodeScalars.filter {
            (0x3400...0x9FFF).contains($0.value) || (0xF900...0xFAFF).contains($0.value)
        }.count
        let punctuation = totalText.filter { chinesePunctuation.contains($0) }.count
        let density = han > 0 ? Double(punctuation) / Double(han) * 1_000 : 0
        return KanripoParsedText(
            sections: sections,
            commentaryOmitted: commentaryOmitted,
            pageCount: pageCount,
            punctuationDensity: density,
            lowPunctuation: density < 2.0,
            mixedWitness: mixedWitness
        )
    }

    private static func split(
        file: String,
        raw: String,
        links: [KanripoReadme.Link],
        fallbackTitle: String
    ) -> [KanripoParsedText.Section] {
        guard !links.isEmpty else {
            return [KanripoParsedText.Section(title: fallbackTitle, text: raw)]
        }
        if links.count == 1 {
            return [KanripoParsedText.Section(title: links[0].label, text: raw)]
        }
        if links.allSatisfy({ $0.anchor != nil }) {
            var result: [KanripoParsedText.Section] = []
            for (index, link) in links.enumerated() {
                guard let anchor = link.anchor else { continue }
                let endAnchor = links.dropFirst(index + 1).first?.anchor
                if let slice = anchoredSlice(
                    raw,
                    anchor: anchor,
                    endAnchor: endAnchor,
                    toEnd: index == links.count - 1
                ) {
                    result.append(KanripoParsedText.Section(title: link.label, text: slice))
                }
            }
            if result.count == links.count {
                return result
            }
        }
        let headings = splitHeadings(raw)
        if headings.count == links.count {
            return zip(links, headings).map {
                KanripoParsedText.Section(title: $0.0.label, text: $0.1)
            }
        }
        return [KanripoParsedText.Section(
            title: links.map(\.label).joined(separator: " · "),
            text: raw
        )]
    }

    private static func anchoredSlice(
        _ raw: String,
        anchor: String,
        endAnchor: String? = nil,
        toEnd: Bool = false
    ) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: anchor)
        guard let regex = try? NSRegularExpression(
            pattern: #"<(?:pb|md):[^>]*\#(escaped)[^>]*>"#
        ) else { return nil }
        let full = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        guard let start = regex.firstMatch(in: raw, range: full),
              let startRange = Range(start.range, in: raw) else { return nil }
        let after = startRange.upperBound..<raw.endIndex
        var end = raw.endIndex
        if let endAnchor {
            let endEscaped = NSRegularExpression.escapedPattern(for: endAnchor)
            if let endRegex = try? NSRegularExpression(
                pattern: #"<(?:pb|md):[^>]*\#(endEscaped)[^>]*>"#
            ), let match = endRegex.firstMatch(
                in: raw,
                range: NSRange(after, in: raw)
            ), let range = Range(match.range, in: raw) {
                end = range.lowerBound
            }
        } else if !toEnd,
                  let next = try? NSRegularExpression(pattern: marker),
                  let match = next.firstMatch(
                    in: raw,
                    range: NSRange(after, in: raw)
                  ),
                  let range = Range(match.range, in: raw) {
            end = range.lowerBound
        }
        return String(raw[startRange.lowerBound..<end])
    }

    private static func splitHeadings(_ raw: String) -> [String] {
        let patterns = [
            #"(?m)^\*{2,6}\s+.+$"#,
            #"(?m)^[0-9]+(?:\.[0-9]+)+[ 、.．].*$"#,
            #"(?m)^第[0-9〇一二三四五六七八九十百千]+[卷回章节篇].*$"#,
            #"(?m)^卷[0-9〇一二三四五六七八九十百千]+.*$"#,
            #"(?m)^〈.+〉$"#
        ]
        var indices: [String.Index] = []
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let matches = regex.matches(
                in: raw,
                range: NSRange(raw.startIndex..<raw.endIndex, in: raw)
            )
            for match in matches {
                if let range = Range(match.range, in: raw) {
                    indices.append(range.lowerBound)
                }
            }
            if !indices.isEmpty { break }
        }
        let sorted = Array(Set(indices)).sorted()
        guard sorted.count > 1 else { return [] }
        var result: [String] = []
        for (index, start) in sorted.enumerated() {
            let end = index + 1 < sorted.count ? sorted[index + 1] : raw.endIndex
            result.append(String(raw[start..<end]))
        }
        return result
    }

    private struct Cleaned {
        var text: String
        var commentary: Int
    }

    private static func clean(_ raw: String, omitCommentary: Bool) -> Cleaned {
        var text = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
        text = text.replacingOccurrences(of: marker, with: "\n\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "¶", with: "")
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"︵[^︶]*︶"#, with: "", options: .regularExpression)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            let value = String(line).trimmingCharacters(in: .whitespaces)
            if value.hasPrefix("#") || value.hasPrefix(":JUAN:") || value.hasPrefix("@fw") {
                return ""
            }
            return value
        }
        text = lines.joined(separator: "\n")

        var commentary = 0
        if omitCommentary {
            let regex = try? NSRegularExpression(pattern: #"[(（]([^()（）]{0,4000})[)）]"#)
            if let regex {
                let matches = regex.matches(
                    in: text,
                    range: NSRange(text.startIndex..<text.endIndex, in: text)
                )
                for match in matches.reversed() {
                    guard let full = Range(match.range, in: text),
                          let inner = Range(match.range(at: 1), in: text) else { continue }
                    let body = String(text[inner])
                    if body.contains("/") || body.count > 20 {
                        text.replaceSubrange(full, with: "")
                        commentary += 1
                    }
                }
            }
        }

        let paragraphs = text.split(separator: "\n", omittingEmptySubsequences: false)
        var output = ""
        var current = ""
        func flush() {
            let value = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty {
                output += (output.isEmpty ? "" : "\n\n") + value
            }
            current = ""
        }
        for rawLine in paragraphs {
            let line = String(rawLine).trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                flush()
                continue
            }
            if current.isEmpty {
                current = line
            } else if line.hasPrefix("　") || line.hasPrefix(" ") {
                current += "\n" + line
            } else {
                current += line
            }
            if let last = current.last, "。！？；：".contains(last) {
                flush()
            }
        }
        flush()
        return Cleaned(text: output.trimmingCharacters(in: .whitespacesAndNewlines), commentary: commentary)
    }

    private static func splitOversized(
        title: String,
        text: String
    ) -> [KanripoParsedText.Section] {
        guard text.count > maxSectionCharacters else {
            return [KanripoParsedText.Section(title: title, text: text)]
        }
        var chunks: [String] = []
        var current = ""
        for paragraph in text.components(separatedBy: "\n\n") {
            if current.count + paragraph.count + 2 > maxSectionCharacters, !current.isEmpty {
                chunks.append(current)
                current = ""
            }
            if paragraph.count > maxSectionCharacters {
                var start = paragraph.startIndex
                while start < paragraph.endIndex {
                    let end = paragraph.index(
                        start,
                        offsetBy: maxSectionCharacters,
                        limitedBy: paragraph.endIndex
                    ) ?? paragraph.endIndex
                    let piece = String(paragraph[start..<end])
                    if !piece.isEmpty { chunks.append(piece) }
                    start = end
                }
            } else {
                current += (current.isEmpty ? "" : "\n\n") + paragraph
            }
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks.enumerated().map { index, chunk in
            KanripoParsedText.Section(
                title: "\(title)（\(index + 1)/\(chunks.count)）",
                text: chunk
            )
        }
    }

    private static func cleanTitle(_ raw: String, fallback: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        value = value.replacingOccurrences(of: "¶", with: "")
        value = value.replacingOccurrences(of: #"^[-\s]+"#, with: "", options: .regularExpression)
        value = value.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return value.isEmpty ? fallback : value
    }

    private static func uniqueTitle(_ title: String, in existing: [String]) -> String {
        guard existing.contains(title) else { return title }
        var index = 2
        while existing.contains("\(title)（\(index)）") {
            index += 1
        }
        return "\(title)（\(index)）"
    }

    private static func name(for file: String) -> String {
        URL(fileURLWithPath: file).deletingPathExtension().lastPathComponent
    }
}
