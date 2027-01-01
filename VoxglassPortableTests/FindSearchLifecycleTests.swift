import Testing
import Foundation
@testable import VoxglassPortable

@Suite struct FindSearchLifecycleTests {
    @Test func allIsFirstAndRoutesToCombinedSearch() {
        #expect(FindSourceFilter.allCases == [.all, .librivox, .collections, .gutenberg, .wolneAudiobooks, .wolneText, .liberLiberAudiobooks, .liberLiberText, .litteratureAudioAudiobooks, .aozoraBunkoBooks, .projectBenYehudaBooks, .kanripoBooks, .ganjoorAudiobooks, .perseusBooks])
        #expect(FindSourceFilter.all.searchDestination(hasSelectedCollection: false) == .combined)
        #expect(FindSourceFilter.all.searchDestination(hasSelectedCollection: true) == .combined)
    }

    @Test func specificSourcesStayExclusiveEvenWithAStaleCollectionSelection() {
        for hasCollection in [false, true] {
            #expect(FindSourceFilter.librivox.searchDestination(hasSelectedCollection: hasCollection) == .librivox)
            #expect(FindSourceFilter.gutenberg.searchDestination(hasSelectedCollection: hasCollection) == .gutenberg)
            #expect(FindSourceFilter.wolneAudiobooks.searchDestination(hasSelectedCollection: hasCollection) == .wolneAudiobooks)
            #expect(FindSourceFilter.wolneText.searchDestination(hasSelectedCollection: hasCollection) == .wolneText)
            #expect(FindSourceFilter.liberLiberAudiobooks.searchDestination(hasSelectedCollection: hasCollection) == .liberLiberAudiobooks)
            #expect(FindSourceFilter.liberLiberText.searchDestination(hasSelectedCollection: hasCollection) == .liberLiberText)
            #expect(FindSourceFilter.litteratureAudioAudiobooks.searchDestination(hasSelectedCollection: hasCollection) == .litteratureAudioAudiobooks)
            #expect(FindSourceFilter.aozoraBunkoBooks.searchDestination(hasSelectedCollection: hasCollection) == .aozoraBunkoBooks)
            #expect(FindSourceFilter.projectBenYehudaBooks.searchDestination(hasSelectedCollection: hasCollection) == .projectBenYehudaBooks)
            #expect(FindSourceFilter.kanripoBooks.searchDestination(hasSelectedCollection: hasCollection) == .kanripoBooks)
            #expect(FindSourceFilter.ganjoorAudiobooks.searchDestination(hasSelectedCollection: hasCollection) == .ganjoorAudiobooks)
            #expect(FindSourceFilter.perseusBooks.searchDestination(hasSelectedCollection: hasCollection) == .perseusBooks)
        }
        #expect(FindSourceFilter.collections.searchDestination(hasSelectedCollection: false) == .none)
        #expect(FindSourceFilter.collections.searchDestination(hasSelectedCollection: true) == .collection)
    }

    @Test func everySingleCatalogListsBooksWithoutAQuery() {
        for filter in FindSourceFilter.allCases {
            #expect(filter.listsBooksWithoutQuery == (filter != .all && filter != .collections))
        }
    }

    private func surface(_ l: FindSearchLifecycle, _ draft: String, collection: Bool = false,
                         searching: Bool = false, results: Bool = false) -> Bool {
        l.showsResultsSurface(draft: draft, hasSelectedCollection: collection, isSearching: searching, hasResults: results)
    }

    @Test func freshFindShowsInstructionalState() {
        let l = FindSearchLifecycle()
        #expect(!surface(l, ""))
    }

    @Test func unsubmittedDraftKeepsInstructionalState() {
        let l = FindSearchLifecycle()
        #expect(!surface(l, "mob"))
        #expect(!l.isCurrent(draft: "mob"))
        #expect(l.emptyState(draft: "mob") == .instructional)
    }

    @Test func submittedEmptyQueryShowsNoResultsOnlyAfterSubmit() {
        var l = FindSearchLifecycle()
        #expect(l.submit(draft: "  zzz ") == "zzz")
        #expect(surface(l, "zzz", searching: true))
        #expect(l.emptyState(draft: "zzz") == .noResults)
    }

    @Test func submittedResultsShowSurface() {
        var l = FindSearchLifecycle()
        l.submit(draft: "moby")
        #expect(surface(l, "moby", results: true))
    }

    @Test func editingAfterSubmitDoesNotAttributeEmptyResultToDraft() {
        var l = FindSearchLifecycle()
        l.submit(draft: "zzz")
        #expect(l.emptyState(draft: "zzzz") == .instructional)
        #expect(!surface(l, "zzzz"))
        #expect(!l.isCurrent(draft: "zzzz"))
    }

    @Test func scopeChangeRerunsOnlyForCurrentSubmission() {
        var l = FindSearchLifecycle()
        #expect(!l.isCurrent(draft: "moby"))
        l.submit(draft: "moby")
        #expect(l.isCurrent(draft: "moby"))
    }

    @Test func clearRestoresInstructionalState() {
        var l = FindSearchLifecycle()
        l.submit(draft: "zzz")
        l.reset()
        #expect(!surface(l, ""))
        #expect(!surface(l, "zzz"))
        #expect(l.emptyState(draft: "zzz") == .instructional)
        #expect(l.submit(draft: "   ") == nil)
    }

    @Test func collectionBrowseKeepsNoBooksAndNeverSaysNoResultsForDraft() {
        var l = FindSearchLifecycle()
        #expect(surface(l, "", collection: true))
        #expect(l.emptyState(draft: "") == .noBooks)
        #expect(l.emptyState(draft: "ab") == .instructional)
        l.submit(draft: "ab")
        #expect(l.emptyState(draft: "ab") == .noResults)
    }
}
