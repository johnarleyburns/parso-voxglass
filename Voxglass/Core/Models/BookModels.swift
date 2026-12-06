import Foundation
import os

public enum NarrationKind: String, Codable, Equatable, Sendable {
    case solo
    case mixedOrUnknown
}

public struct Book: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var authors: [String]
    public var narrators: [String]
    public var summary: String?
    public var sourceID: UUID
    public var coverURL: URL?
    public var createdAt: Date
    public var updatedAt: Date
    public var isFavorite: Bool
    /// True for a book that only exists to make a just-browsed catalog
    /// result playable (chapters/URLs need somewhere to live) — not an
    /// explicit "add to My Books" action. Hidden from `LibraryStore.books`
    /// until the user confirms via the book page's "+" button, at which
    /// point this flips to `false` and it behaves like any other book.
    public var isPending: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        authors: [String],
        narrators: [String] = [],
        summary: String? = nil,
        sourceID: UUID,
        coverURL: URL? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isFavorite: Bool = false,
        isPending: Bool = false
    ) {
        self.id = id
        self.title = title
        self.authors = authors
        self.narrators = narrators
        self.summary = summary
        self.sourceID = sourceID
        self.coverURL = coverURL
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isFavorite = isFavorite
        self.isPending = isPending
    }

    public var authorLine: String {
        authors.isEmpty ? "Unknown author" : authors.joined(separator: ", ")
    }

    public var narratorLine: String? {
        narrators.isEmpty
            ? nil
            : String(
                localized: "Read by \(narrators.joined(separator: ", "))",
                bundle: .module
            )
    }

    public var narrationKind: NarrationKind {
        NarrationClassifier.classify(narrators: narrators)
    }
}

public struct Chapter: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var bookID: UUID
    public var title: String
    public var sortKey: String
    public var index: Int
    /// Absolute position in `localURL`/`remoteURL` where this chapter starts.
    /// Most chapter files start at zero; single-file audiobooks use this to
    /// describe chapters within one shared audio asset.
    public var startTime: TimeInterval
    public var duration: TimeInterval?
    public var remoteURL: URL?
    public var opusURL: URL?
    public var localURL: URL?
    /// A security-scoped bookmark for `localURL`, present when this chapter
    /// references a file left in place on disk (import doesn't copy it into
    /// the app's own storage) rather than a copy the app owns. Needed to
    /// regain read access to it after the app relaunches.
    public var localBookmark: Data?
    public var narrators: [String]

    public init(
        id: UUID = UUID(),
        bookID: UUID,
        title: String,
        sortKey: String? = nil,
        index: Int,
        startTime: TimeInterval = 0,
        duration: TimeInterval? = nil,
        remoteURL: URL? = nil,
        opusURL: URL? = nil,
        localURL: URL? = nil,
        localBookmark: Data? = nil,
        narrators: [String] = []
    ) {
        self.id = id
        self.bookID = bookID
        self.title = title
        self.sortKey = sortKey ?? title
        self.index = index
        self.startTime = startTime
        self.duration = duration
        self.remoteURL = remoteURL
        self.opusURL = opusURL
        self.localURL = localURL
        self.localBookmark = localBookmark
        self.narrators = narrators
    }

    public var playableURL: URL? {
        localURL ?? remoteURL
    }

    /// The URL playback should use. A stale absolute local path (iOS moves the
    /// app container on update) is rebased onto the current container first;
    /// a local file that exists always wins, then the remote URL, then — for
    /// local-only books with no remote fallback — the original local URL so
    /// the caller surfaces a playback error instead of silently skipping.
    public func resolvedPlayableURL() -> URL? {
        // Metadata only: no security scope is started here. Playback acquires
        // a lease through `PlaybackSourceResolver`.
        if let localBookmark, let resolved = PlaybackSourceResolver.system.bookmarkURL(localBookmark) {
            return resolved
        }
        guard let localURL else { return remoteURL }
        let local = ContainerPathRebase.rebase(localURL)
        if FileManager.default.fileExists(atPath: local.path) {
            return local
        }
        return remoteURL ?? local
    }
}

public struct Source: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var kind: SourceKind
    public var title: String
    public var url: URL?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        kind: SourceKind,
        title: String,
        url: URL? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.url = url
        self.createdAt = createdAt
    }
}

public enum SourceKind: String, Codable, CaseIterable, Sendable {
    case librivox
    case internetArchive
    case internetArchiveURL
    case localFiles
    /// A local EPUB-derived text book spoken by the system voice at playback.
    case readWithAI
    /// A directly imported Wolne Lektury audio or text book.
    case wolneLektury
    /// A directly imported Liber Liber audio or text book.
    case liberLiber
    /// A directly imported French Litteratureaudio audiobook.
    case litteratureAudio
    /// A directly imported Ganjoor Persian poetry recitation.
    case ganjoor
}

public struct BookWithChapters: Identifiable, Codable, Equatable, Sendable {
    public var book: Book
    public var chapters: [Chapter]

    public init(book: Book, chapters: [Chapter]) {
        self.book = book
        self.chapters = chapters
    }

    public var id: UUID { book.id }

    /// Total book duration, or `nil` when any chapter lacks a known
    /// duration. Internet Archive items commonly omit `length` metadata for
    /// some files, so `chapter.duration` can legitimately be `nil` for a
    /// subset of chapters — summing only the chapters that DO have a known
    /// duration (the previous behavior here) silently produced a wildly
    /// wrong total book length whenever most chapters lacked one (live-
    /// reproduced: an 11-hour LibriVox book showing "1m left in book" at the
    /// very start, because only one short chapter had `length` metadata).
    /// `PlaybackSession.totalBookDuration` already gets this right — this
    /// mirrors that same all-or-nothing rule instead of duplicating the bug.
    public var totalDuration: TimeInterval? {
        let durations = chapters.compactMap(\.duration)
        guard !durations.isEmpty, durations.count == chapters.count else { return nil }
        return durations.reduce(0, +)
    }

    public var narrationKind: NarrationKind {
        book.narrationKind
    }
}

public extension Array where Element == Chapter {
    func naturallySorted() -> [Chapter] {
        sorted { lhs, rhs in
            if lhs.index != rhs.index {
                return lhs.index < rhs.index
            }
            return lhs.sortKey.localizedStandardCompare(rhs.sortKey) == .orderedAscending
        }
    }
}
