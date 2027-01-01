import Foundation

/// Separates the Find text field's draft from the query the user actually
/// submitted, so empty-result messaging is only shown for a submitted search.
public struct FindSearchLifecycle: Equatable, Sendable {
    public enum EmptyState: Equatable, Sendable {
        case instructional
        case noBooks
        case noResults
    }

    public private(set) var submittedQuery: String = ""
    public private(set) var hasSubmittedSearch = false

    public init() {}

    public static func normalized(_ draft: String) -> String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Records a submission; returns the normalized term, or nil when empty.
    @discardableResult
    public mutating func submit(draft: String) -> String? {
        let term = Self.normalized(draft)
        guard !term.isEmpty else { return nil }
        submittedQuery = term
        hasSubmittedSearch = true
        return term
    }

    public mutating func reset() {
        submittedQuery = ""
        hasSubmittedSearch = false
    }

    /// True when the draft still matches the submitted query.
    public func isCurrent(draft: String) -> Bool {
        let term = Self.normalized(draft)
        return hasSubmittedSearch && !term.isEmpty && term == submittedQuery
    }

    /// Content for an empty, idle result area.
    public func emptyState(draft: String) -> EmptyState {
        if Self.normalized(draft).isEmpty { return .noBooks }
        return isCurrent(draft: draft) ? .noResults : .instructional
    }

    /// Whether the result surface (rather than the instructional panel) shows.
    public func showsResultsSurface(
        draft: String,
        hasSelectedCollection: Bool,
        isSearching: Bool,
        hasResults: Bool
    ) -> Bool {
        isCurrent(draft: draft) || hasSelectedCollection || isSearching || hasResults
    }
}

/// The Find source menu. `all` combines LibriVox, Gutenberg, and enabled direct
/// libraries through the relevance ranker; the remaining sources stay exclusive.
/// Collections never fall back to a broad search when no collection is selected.
public enum FindSourceFilter: CaseIterable, Hashable, Sendable {
    /// Combined relevance search across LibriVox, Gutenberg Read with AI, and
    /// enabled direct libraries such as Wolne Lektury.
    case all
    case librivox, collections, gutenberg
    /// Independent Polish public-domain streams, available when Polish is enabled.
    case wolneAudiobooks, wolneText
    /// Independent Italian public-domain streams from Liber Liber.
    case liberLiberAudiobooks, liberLiberText
    /// French Litteratureaudio audiobooks (explicit CC/public-domain works).
    case litteratureAudioAudiobooks
    /// Japanese Aozora Bunko books (Aozora Japan-public-domain works).
    case aozoraBunkoBooks
    /// Hebrew Project Ben-Yehuda books (rights-vetted text works).
    case projectBenYehudaBooks
    /// Chinese Kanripo books (Tier A WYG premodern text works).
    case kanripoBooks
    /// Persian Ganjoor poetry recitations.
    case ganjoorAudiobooks
    /// Latin and Ancient Greek Perseus/First1KGreek editions.
    case perseusBooks

    /// A single catalog lists its books before any search. `all` stays
    /// search-only, and collections list their own books once one is chosen.
    public var listsBooksWithoutQuery: Bool {
        self != .all && self != .collections
    }

    public enum SearchDestination: Equatable, Sendable {
        case combined, librivox, collection, gutenberg, wolneAudiobooks, wolneText,
             liberLiberAudiobooks, liberLiberText, litteratureAudioAudiobooks,
             aozoraBunkoBooks, projectBenYehudaBooks, kanripoBooks,
             ganjoorAudiobooks, perseusBooks, none
    }

    public func searchDestination(hasSelectedCollection: Bool) -> SearchDestination {
        switch self {
        case .all: .combined
        case .librivox: .librivox
        case .collections: hasSelectedCollection ? .collection : .none
        case .gutenberg: .gutenberg
        case .wolneAudiobooks: .wolneAudiobooks
        case .wolneText: .wolneText
        case .liberLiberAudiobooks: .liberLiberAudiobooks
        case .liberLiberText: .liberLiberText
        case .litteratureAudioAudiobooks: .litteratureAudioAudiobooks
        case .aozoraBunkoBooks: .aozoraBunkoBooks
        case .projectBenYehudaBooks: .projectBenYehudaBooks
        case .kanripoBooks: .kanripoBooks
        case .ganjoorAudiobooks: .ganjoorAudiobooks
        case .perseusBooks: .perseusBooks
        }
    }
}
