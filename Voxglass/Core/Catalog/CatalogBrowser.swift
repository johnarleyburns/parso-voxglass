import Foundation

/// Orders a whole catalog for browsing without a search: by author, then
/// title. Search keeps its own relevance ranking.
public enum CatalogBrowser {
    /// Rows added at a time as the reader scrolls.
    public static let pageSize = 50

    /// Runs over complete catalogs, so call it off the main actor.
    public static func ordered(
        _ candidates: [MergedSearchCandidate],
        preferredLanguages: Set<String>
    ) -> [MergedSearchCandidate] {
        var seen: Set<String> = []
        let allowed = candidates.filter {
            GutenbergLanguagePreference.matches(languages: $0.languages, selection: preferredLanguages)
                && seen.insert($0.id).inserted
        }
        // Each author is compared once, then books only within one author.
        let keys = allowed.map(authorKey)
        let authors = Set(keys).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let rank = Dictionary(uniqueKeysWithValues: authors.enumerated().map { ($1, $0) })
        return zip(allowed, keys)
            .map { (book: $0, rank: rank[$1] ?? 0, title: titleKey($0)) }
            .sorted {
                if $0.rank != $1.rank { return $0.rank < $1.rank }
                let order = $0.title.localizedStandardCompare($1.title)
                return order == .orderedSame ? $0.book.id < $1.book.id : order == .orderedAscending
            }
            .map(\.book)
    }

    /// Rows for the existing combined results list.
    public static func rows(_ candidates: some Sequence<MergedSearchCandidate>) -> [MergedSearchResult] {
        candidates.map {
            MergedSearchResult(id: $0.id, workKey: $0.id, primary: $0, alternates: [], relevance: 0)
        }
    }

    /// The name a reader looks an author up by. Catalogs written "First Last"
    /// sort by surname; the others already hold a usable order or reading.
    static func authorKey(_ candidate: MergedSearchCandidate) -> String {
        let key: String
        switch candidate {
        case .wolneLektury(let book):
            key = surnameFirst(book.author)
        case .litteratureAudio(let book):
            key = surnameFirst(book.authors.first ?? "")
        case .liberLiber(let book):
            key = liberLiberKey(book)
        case .aozoraBunko(let work):
            key = work.contributors.first.map { $0.reading.isEmpty ? $0.name : $0.reading } ?? ""
        case .perseus(let work):
            key = work.author
        case .ganjoor(let poem):
            key = poem.poet
        case .libriVox, .readByAI, .projectBenYehuda, .kanripo:
            key = candidate.authorLine
        }
        return key.trimmingCharacters(in: .punctuationCharacters.union(.symbols).union(.whitespaces))
    }

    private static func titleKey(_ candidate: MergedSearchCandidate) -> String {
        switch candidate {
        case .aozoraBunko(let work) where !work.sortReading.isEmpty: work.sortReading
        case .ganjoor(let poem): poem.fullTitle
        default: candidate.title
        }
    }

    static func surnameFirst(_ name: String) -> String {
        var words = name.split(separator: " ").map(String.init)
        while words.count > 1, let last = words.last,
              ["père", "pere", "fils"].contains(last.lowercased()) {
            words.removeLast()
        }
        guard words.count > 1 else { return name }
        // "Augusto De Angelis" is filed under D, "Alfred de Musset" under M.
        let particles: Set<String> = ["De", "Di", "Da", "Del", "Della", "La", "Le", "Van", "Von"]
        var start = words.count - 1
        while start > 1, particles.contains(words[start - 1]) { start -= 1 }
        return (words[start...] + words[..<start]).joined(separator: " ")
    }

    /// Liber Liber's addresses carry the letter it files each author under.
    private static func liberLiberKey(_ book: LiberLiberBook) -> String {
        let words = book.author.split(separator: " ").map(String.init)
        let letter = book.url.pathComponents
            .first { $0.hasPrefix("autori-") }
            .map { String($0.dropFirst("autori-".count)) } ?? ""
        guard letter.count == 1,
              let start = words.indices.dropFirst().first(where: {
                  words[$0].lowercased().hasPrefix(letter)
              }) else {
            return words.first?.lowercased().hasPrefix(letter) == true
                ? book.author
                : surnameFirst(book.author)
        }
        return (words[start...] + words[..<start]).joined(separator: " ")
    }
}
