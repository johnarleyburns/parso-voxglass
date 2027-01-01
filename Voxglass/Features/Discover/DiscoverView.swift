import SwiftUI
import VoxglassCore

struct BrowseView: View {
    @EnvironmentObject private var libraryStore: LibraryStore
    @Environment(CatalogStore.self) private var catalogStore
    @Environment(GutenbergIndexStore.self) private var gutenbergIndex
    @Environment(WolneLekturyStore.self) private var wolneLektury
    @Environment(LiberLiberStore.self) private var liberLiber
    @Environment(LitteratureAudioStore.self) private var litteratureAudio
    @Environment(AozoraBunkoStore.self) private var aozoraBunko
    @Environment(ProjectBenYehudaStore.self) private var projectBenYehuda
    @Environment(KanripoStore.self) private var kanripo
    @Environment(GanjoorStore.self) private var ganjoor
    @Environment(PerseusStore.self) private var perseus
    @Environment(PlaybackCoordinator.self) private var playback
    @Binding var showingNowPlaying: Bool
    @State private var selectedCollection: IACollection?
    @State private var rememberedCollection: IACollection?
    @State private var collectionSort: CatalogSort = .popularity
    @StateObject private var coverStore = CollectionCoverStore(artwork: ArtworkService.shared)
    @AppStorage(AppPreferencesStore.Keys.selectedCollectionIDs) private var selectedCollectionIDsRaw = ""
    @AppStorage(AppPreferencesStore.Keys.selectedLanguages) private var selectedLanguagesRaw = ""
    @State private var showDownloadAllAlert = false
    // Advanced catalog filters belong to this discovery surface only. Do not
    // persist them as app-wide preferences or a choice here can silently
    // narrow another catalog surface later.
    @State private var soloOnly = false
    @State private var searchScope: DiscoverSearchScope = .all
    @State private var sourceFilter: FindSourceFilter = {
        #if DEBUG
        if ScreenshotAutomation.language == "he" { return .projectBenYehudaBooks }
        if ScreenshotAutomation.language == "zh-Hans" || ScreenshotAutomation.language == "zh-Hant" {
            return .kanripoBooks
        }
        if ScreenshotAutomation.language == "fa" { return .ganjoorAudiobooks }
        if ScreenshotAutomation.findLibriVoxOnly { return .librivox }
        #endif
        return .all
    }()
    @State private var gutenbergResults: [GutenbergBook] = []
    @State private var combinedResults: [MergedSearchResult] = []
    @State private var wolneResults: [WolneLekturyBook] = []
    @State private var liberLiberResults: [LiberLiberBook] = []
    @State private var litteratureAudioResults: [LitteratureAudioBook] = []
    @State private var aozoraResults: [AozoraBunkoWork] = []
    @State private var projectBenYehudaResults: [ProjectBenYehudaWork] = []
    @State private var kanripoResults: [KanripoWork] = []
    @State private var ganjoorResults: [GanjoorPoem] = []
    @State private var perseusResults: [PerseusWork] = []
    /// A single catalog listed without a search. Rows move from here into the
    /// results a page at a time as the reader scrolls.
    @State private var isBrowsingCatalog = false
    @State private var isLoadingBrowse = false
    @State private var isLoadingMoreBrowse = false
    @State private var browseLoadFailed = false
    @State private var browseID = UUID()
    @State private var browseRemaining: ArraySlice<MergedSearchCandidate> = []
    @State private var gutenbergBrowseRemaining: ArraySlice<GutenbergCatalogIndexBook> = []
    @State private var liberLiberBrowseNext: LiberLiberBrowsePage?
    @State private var isSearchingGutenberg = false
    @State private var isSearchingWolne = false
    @State private var isSearchingLiberLiber = false
    @State private var isSearchingLitteratureAudio = false
    @State private var isSearchingAozora = false
    @State private var isSearchingProjectBenYehuda = false
    @State private var isSearchingKanripo = false
    @State private var isSearchingGanjoor = false
    @State private var isSearchingPerseus = false
    @State private var gutenbergSearchID = UUID()
    @State private var wolneSearchID = UUID()
    @State private var liberLiberSearchID = UUID()
    @State private var litteratureAudioSearchID = UUID()
    @State private var aozoraSearchID = UUID()
    @State private var projectBenYehudaSearchID = UUID()
    @State private var kanripoSearchID = UUID()
    @State private var ganjoorSearchID = UUID()
    @State private var perseusSearchID = UUID()
    @State private var combinedSearchID = UUID()
    @State private var gutenbergTask: Task<Void, Never>?
    @State private var wolneTask: Task<Void, Never>?
    @State private var liberLiberTask: Task<Void, Never>?
    @State private var litteratureAudioTask: Task<Void, Never>?
    @State private var aozoraTask: Task<Void, Never>?
    @State private var projectBenYehudaTask: Task<Void, Never>?
    @State private var kanripoTask: Task<Void, Never>?
    @State private var ganjoorTask: Task<Void, Never>?
    @State private var perseusTask: Task<Void, Never>?
    @State private var librivoxTask: Task<Void, Never>?
    @State private var collectionLoadTask: Task<Void, Never>?
    @State private var selectedGutenbergBook: GutenbergBook?
    @State private var selectedWolneBook: WolneLekturyBook?
    @State private var selectedLiberLiberBook: LiberLiberBook?
    @State private var selectedLitteratureAudioBook: LitteratureAudioBook?
    @State private var selectedAozoraWork: AozoraBunkoWork?
    @State private var selectedProjectBenYehudaWork: ProjectBenYehudaWork?
    @State private var selectedKanripoWork: KanripoWork?
    @State private var selectedGanjoorPoem: GanjoorPoem?
    @State private var selectedPerseusWork: PerseusWork?
    @State private var searchLifecycle = FindSearchLifecycle()
    @State private var preflightTask: Task<Void, Never>?
    @State private var selectedCatalogResult: CatalogResultRoute?
    @State private var selectedMyBookID: UUID?
    @State private var showsAllMyBooks = false
    @State private var showingHistory = false
    @State private var showingFindLanguages = false
    @State private var showingCollectionInfo: IACollection?
    @State private var loadingCollectionID: String?
    @State private var lastCollectionLoadKey: String?
    @FocusState private var searchFocused: Bool

    var body: some View {
        VoxglassScreen(
            title: "Find",
            scrollToTopTrigger: AnyHashable(selectedCollection?.id ?? "discover.featured"),
            headerLeadingContent: AnyView(discoverCatalogMenu),
            headerTrailingContent: AnyView(discoverHeaderActions),
            content: { discoverContent }
        )
        .sheet(isPresented: $showingHistory) {
            HistoryView(showingNowPlaying: $showingNowPlaying)
                .environmentObject(libraryStore)
        }
        .sheet(isPresented: $showingFindLanguages) {
            FindLanguagesSheet(current: selectedLanguages) { languages in
                selectedLanguagesRaw = AppPreferencesStore.encodeLanguages(languages)
            }
        }
        .sheet(item: $showingCollectionInfo, content: collectionInfoSheet)
        .sheet(item: $selectedGutenbergBook) { book in
            GutenbergBookPreview(book: book, showingNowPlaying: $showingNowPlaying)
                .environmentObject(libraryStore)
                .environment(playback)
        }
        .sheet(item: $selectedWolneBook) { book in
            WolneLekturyBookPreview(book: book, showingNowPlaying: $showingNowPlaying)
                .environmentObject(libraryStore)
                .environment(wolneLektury)
                .environment(playback)
        }
        .sheet(item: $selectedLiberLiberBook) { book in
            LiberLiberBookPreview(book: book, showingNowPlaying: $showingNowPlaying)
                .environmentObject(libraryStore)
                .environment(liberLiber)
                .environment(playback)
        }
        .sheet(item: $selectedLitteratureAudioBook) { book in
            LitteratureAudioBookPreview(book: book, showingNowPlaying: $showingNowPlaying)
                .environmentObject(libraryStore)
                .environment(litteratureAudio)
                .environment(playback)
        }
        .sheet(item: $selectedAozoraWork) { work in
            AozoraBunkoBookPreview(work: work, showingNowPlaying: $showingNowPlaying)
                .environmentObject(libraryStore)
                .environment(aozoraBunko)
                .environment(playback)
        }
        .sheet(item: $selectedProjectBenYehudaWork) { work in
            ProjectBenYehudaBookPreview(work: work, showingNowPlaying: $showingNowPlaying)
                .environmentObject(libraryStore)
                .environment(projectBenYehuda)
                .environment(playback)
        }
        .sheet(item: $selectedKanripoWork) { work in
            KanripoBookPreview(work: work, showingNowPlaying: $showingNowPlaying)
                .environmentObject(libraryStore)
                .environment(kanripo)
                .environment(playback)
        }
        .sheet(item: $selectedGanjoorPoem) { poem in
            GanjoorPoemPreview(poem: poem, showingNowPlaying: $showingNowPlaying)
                .environmentObject(libraryStore)
                .environment(ganjoor)
                .environment(playback)
        }
        .sheet(item: $selectedPerseusWork) { work in
            PerseusBookPreview(work: work, showingNowPlaying: $showingNowPlaying)
                .environmentObject(libraryStore)
                .environment(perseus)
                .environment(playback)
        }
        .alert(isPresented: errorBinding) {
            Alert(
                title: Text("Find Failed"),
                message: Text(verbatim: discoverErrorMessage),
                dismissButton: .cancel(Text("OK"), action: clearDiscoverErrors)
            )
        }
        .toolbar { discoverKeyboardToolbar }
        .onDisappear {
            // Results and the submitted query deliberately survive a tab
            // switch: Find is a place the reader returns to, not a transient
            // search sheet. In-flight searches are allowed to finish so
            // returning to Find restores the same result set instead of an
            // empty state that then has to be re-fetched.
            preflightTask?.cancel()
        }
        .onAppear {
            // A recreated view (memory pressure, fresh tab) still has the
            // store-level query but loses local results. Re-run once so the
            // submitted text and its results stay in sync.
            let hasResults = !combinedResults.isEmpty
                || !gutenbergResults.isEmpty
                || !catalogStore.results.isEmpty
            guard !catalogStore.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !hasResults,
                  !isSearchingCurrentSource else { return }
            Task { await runSearch() }
        }
        .task {
            catalogStore.selectedLanguages = selectedLanguages
            let indexStore = gutenbergIndex
            Task { @MainActor in
                await indexStore.load()
                await indexStore.refreshIfNeeded()
            }
            if wolneEnabled {
                Task { @MainActor in
                    await wolneLektury.loadIfNeeded()
                }
            }
            if aozoraEnabled {
                Task { @MainActor in
                    await aozoraBunko.loadIfNeeded()
                }
            }
            if projectBenYehudaEnabled {
                Task { @MainActor in
                    await projectBenYehuda.loadIfNeeded()
                }
            }
            if kanripoEnabled {
                Task { @MainActor in
                    await kanripo.loadIfNeeded()
                }
            }
            if ganjoorEnabled {
                Task { @MainActor in
                    await ganjoor.loadIfNeeded()
                }
            }
            if perseusEnabled {
                Task { @MainActor in
                    await perseus.loadIfNeeded()
                }
            }
            let collections = IACollectionStore.collections(for: selectedCollectionIDs, languages: selectedLanguages)
            async let covers: Void = coverStore.resolveCovers(for: collections, languages: selectedLanguages)
            async let counts: Void = coverStore.resolveCounts(for: collections, languages: selectedLanguages)
            _ = await (covers, counts)
        }
        #if DEBUG
        .task {
            guard let query = ScreenshotAutomation.searchQuery else {
                // Localized store shots browse LibriVox instead of searching.
                if ScreenshotAutomation.findLibriVoxOnly { await runSearch() }
                return
            }
            catalogStore.query = query
            await runSearch()
        }
        #endif
        .onChange(of: selectedLanguagesRaw) { _, _ in
            catalogStore.selectedLanguages = selectedLanguages
            if wolneEnabled {
                Task { @MainActor in
                    await wolneLektury.loadIfNeeded()
                }
            } else {
                wolneResults = []
                if sourceFilter == .wolneAudiobooks || sourceFilter == .wolneText {
                    sourceFilter = .all
                }
            }
            if !liberLiberEnabled {
                liberLiberResults = []
                if sourceFilter == .liberLiberAudiobooks || sourceFilter == .liberLiberText {
                    sourceFilter = .all
                }
            }
            if !litteratureAudioEnabled {
                litteratureAudioResults = []
                if sourceFilter == .litteratureAudioAudiobooks {
                    sourceFilter = .all
                }
            }
            if aozoraEnabled {
                Task { await aozoraBunko.loadIfNeeded() }
            } else {
                aozoraResults = []
                if sourceFilter == .aozoraBunkoBooks {
                    sourceFilter = .all
                }
            }
            if projectBenYehudaEnabled {
                Task { await projectBenYehuda.loadIfNeeded() }
            } else {
                projectBenYehudaResults = []
                if sourceFilter == .projectBenYehudaBooks {
                    sourceFilter = .all
                }
            }
            if kanripoEnabled {
                Task { await kanripo.loadIfNeeded() }
            } else {
                kanripoResults = []
                if sourceFilter == .kanripoBooks {
                    sourceFilter = .all
                }
            }
            if ganjoorEnabled {
                Task { await ganjoor.loadIfNeeded() }
            } else {
                ganjoorResults = []
                if sourceFilter == .ganjoorAudiobooks {
                    sourceFilter = .all
                }
            }
            if perseusEnabled {
                Task { await perseus.loadIfNeeded() }
            } else {
                perseusResults = []
                if sourceFilter == .perseusBooks {
                    sourceFilter = .all
                }
            }
            if searchLifecycle.isCurrent(draft: catalogStore.query) || isBrowsingCatalog {
                Task { await runSearch() }
            }
            Task {
                let collections = IACollectionStore.collections(for: selectedCollectionIDs, languages: selectedLanguages)
                async let covers: Void = coverStore.resolveCovers(for: collections, languages: selectedLanguages, force: true)
                async let counts: Void = coverStore.resolveCounts(for: collections, languages: selectedLanguages, force: true)
                _ = await (covers, counts)
            }
        }
        .onChange(of: catalogStore.results) { _, results in
            ArtworkService.shared.prefetch(urls: results.map(\.coverURL), limit: 18)
            startOwnershipPreflight(for: results)
        }
        .onChange(of: gutenbergResults) { _, results in
            ArtworkService.shared.prefetch(urls: results.compactMap(\.coverURL), limit: 18)
        }
        .onChange(of: collectionSort) { _, _ in
            guard selectedCollection != nil else { return }
            guard let collection = selectedCollection else { return }
            startCollectionLoad(collection, sort: collectionSort)
        }
        .onChange(of: searchScope) { _, _ in
            guard searchLifecycle.isCurrent(draft: catalogStore.query) else { return }
            Task { await runSearch() }
        }
        .onChange(of: sourceFilter) { _, _ in
            handleSourceChange()
        }
        .onChange(of: catalogStore.query) { _, query in
            showsAllMyBooks = false
            preflightTask?.cancel()
            preflightTask = nil
            if FindSearchLifecycle.normalized(query).isEmpty { searchLifecycle.reset() }
        }
    }

    private var discoverContent: some View {
            VStack(alignment: .leading, spacing: 18) {
                searchPanel
                if let selectedCollection {
                    selectedCollectionPill(selectedCollection)
                }
                if shouldShowFeaturedCollections {
                    collectionShelves
                }
                myBooksResults
                catalogResults
            }
            .padding(.top, 12)
            // Must live inside VoxglassScreen's content: it wraps content in its
            // own NavigationStack, so a destination attached outside is never
            // registered and taps would appear inert (see LibraryView).
            .navigationDestination(item: $selectedCatalogResult) { route in
                CatalogBookDestinationView(result: route.result, showingNowPlaying: $showingNowPlaying)
                    .id(route.id)
            }
            .navigationDestination(item: $selectedMyBookID) { bookID in
                BookPageView(book: libraryStore.book(withID: bookID), showingNowPlaying: $showingNowPlaying)
            }
    }

    @ToolbarContentBuilder
    private var discoverKeyboardToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button {
                searchFocused = false
            } label: {
                Text("Done")
            }
            .accessibilityIdentifier("discover.dismissKeyboard")
        }
    }

    private func handleSourceChange() {
        let hasQuery = searchLifecycle.isCurrent(draft: catalogStore.query)
        cancelSearchRequests()
        preflightTask?.cancel()
        preflightTask = nil
        catalogStore.resetResultsForNavigation()

        if sourceFilter == .collections {
            catalogStore.query = ""
            searchLifecycle.reset()
            if let rememberedCollection {
                selectedCollection = rememberedCollection
                collectionSort = CatalogSort.defaultSort(for: rememberedCollection)
                startCollectionLoad(rememberedCollection, sort: collectionSort)
            }
        } else {
            if let selectedCollection { rememberedCollection = selectedCollection }
            selectedCollection = nil
            // Choosing a catalog with nothing typed lists its books.
            let browses = sourceFilter.listsBooksWithoutQuery
                && FindSearchLifecycle.normalized(catalogStore.query).isEmpty
            if hasQuery || browses { Task { await runSearch() } }
        }
    }

    /// The catalog selector lives in the leading navigation slot, outside
    /// the trailing filter/history group, so it is a single large top-left
    /// target instead of one control in a crowded glass group.
    private var discoverCatalogMenu: some View {
        Menu {
            Picker("Search source", selection: $sourceFilter) {
                Text("All").tag(FindSourceFilter.all)
                Text("LibriVox").tag(FindSourceFilter.librivox)
                Text("LibriVox Collections").tag(FindSourceFilter.collections)
                Text("Gutenberg Read by AI").tag(FindSourceFilter.gutenberg)
                if wolneEnabled {
                    Text("Wolne Lektury Audiobooks").tag(FindSourceFilter.wolneAudiobooks)
                    Text("Wolne Lektury Books").tag(FindSourceFilter.wolneText)
                }
                if liberLiberEnabled {
                    Text("Liber Liber Audiobooks").tag(FindSourceFilter.liberLiberAudiobooks)
                    Text("Liber Liber Books").tag(FindSourceFilter.liberLiberText)
                }
                if litteratureAudioEnabled {
                    Text("Litteratureaudio Audiobooks").tag(FindSourceFilter.litteratureAudioAudiobooks)
                }
                if aozoraEnabled {
                    Text("Aozora Bunko Books").tag(FindSourceFilter.aozoraBunkoBooks)
                }
                if projectBenYehudaEnabled {
                    Text("Project Ben-Yehuda Books").tag(FindSourceFilter.projectBenYehudaBooks)
                }
                if kanripoEnabled {
                    Text(KanripoCopy.text("Kanripo Books")).tag(FindSourceFilter.kanripoBooks)
                }
                if ganjoorEnabled {
                    Text("Ganjoor Audiobooks").tag(FindSourceFilter.ganjoorAudiobooks)
                }
                if perseusEnabled {
                    Text("Perseus Books").tag(FindSourceFilter.perseusBooks)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: "books.vertical")
                .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                .foregroundStyle(Palette.brass)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel("Search source")
        .accessibilityIdentifier("discover.sourceMenu")
    }

    private var discoverHeaderActions: some View {
        HStack(spacing: 2) {

            Menu {
                Picker("Search in", selection: $searchScope) {
                    Text("All").tag(DiscoverSearchScope.all)
                    Text("Title").tag(DiscoverSearchScope.title)
                    Text("Author").tag(DiscoverSearchScope.author)
                    Text("Narrator").tag(DiscoverSearchScope.narrator)
                }
                .pickerStyle(.inline)
                Divider()
                Toggle("Single narrator", isOn: $soloOnly)
                if selectedCollection != nil {
                    Picker("Sort", selection: $collectionSort) {
                        ForEach(CatalogSort.availableSorts(for: selectedCollection ?? IACollectionStore.popular)) { sort in
                            Text(sort.title).tag(sort)
                        }
                    }
                    if selectedCollection?.isCurated == true, !catalogStore.activeCuratedManifest.isEmpty {
                        Text("Download all is available in collection details")
                            .voxFont(LibraryScreenTypography.card)
                            .foregroundStyle(Palette.ink3)
                    }
                }
            } label: {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                    .foregroundStyle(Palette.brass)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("Filter and sort")
            .accessibilityIdentifier("discover.filterButton")

            Button {
                showingFindLanguages = true
            } label: {
                Image(systemName: "globe")
                    .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                    .foregroundStyle(Palette.brass)
                    .frame(width: 36, height: 36)
                    .overlay(alignment: .topTrailing) {
                        if !selectedLanguages.isEmpty {
                            Text(verbatim: "\(selectedLanguages.count)")
                                .voxFont(.caption2, weight: .bold)
                                .foregroundStyle(Palette.onBrass)
                                .frame(minWidth: 15, minHeight: 15)
                                .background(Palette.brass, in: Circle())
                                .offset(x: 3, y: -2)
                        }
                    }
            }
            .accessibilityLabel("Search Languages")
            .accessibilityHint("Choose which book languages appear in Find")
            .accessibilityIdentifier("discover.languagesButton")

            Button {
                showingHistory = true
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                    .foregroundStyle(Palette.brass)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("Listening History")
            .accessibilityIdentifier("discover.historyButton")
        }
    }

    private var searchPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Palette.ink3)

                TextField("Search books, authors, or narrators", text: Binding(get: { catalogStore.query }, set: { catalogStore.query = $0 }))
                    .foregroundStyle(Palette.ink)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .accessibilityLabel("Search catalog for books, authors, or narrators")
                    .accessibilityIdentifier("discover.catalogSearch")
                    .focused($searchFocused)
                    .onSubmit { Task { await runSearch() } }

                if !catalogStore.query.isEmpty {
                    Button {
                        searchFocused = false
                        clearSearchAndRestoreBrowseState()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Palette.ink3)
                    }
                    .accessibilityLabel("Clear catalog search")
                }

                if isSearchingCurrentSource {
                    ProgressView()
                        .frame(width: 20, height: 20)
                }
            }
            .voxFont(LibraryScreenTypography.controls)
            .padding(.horizontal, 14)
            .frame(minHeight: 46)
            .raisedSurface()
        }
    }

    private func selectedCollectionPill(_ collection: IACollection) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "square.grid.2x2.fill")
                    .voxFont(LibraryScreenTypography.card, weight: .semibold)
                Text(collection.title)
                    .voxFont(LibraryScreenTypography.card, weight: .semibold)
                Spacer(minLength: 0)
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        cancelSearchRequests()
                        selectedCollection = nil
                        rememberedCollection = nil
                        if !searchLifecycle.isCurrent(draft: catalogStore.query) {
                            catalogStore.resetResultsForNavigation()
                        } else {
                            Task { await runSearch() }
                        }
                    }
                } label: {
                    Image(systemName: "xmark")
                        .voxFont(LibraryScreenTypography.card, weight: .bold)
                        .frame(width: 28, height: 28)
                }
                .accessibilityLabel("Clear selected collection")
                .accessibilityIdentifier("discover.selectedCollection.clear")
            }
            .foregroundStyle(Palette.brass)
            .padding(.horizontal, 10)
            .frame(minHeight: 34)
            .raisedSurface()
            .accessibilityIdentifier("discover.selectedCollection")

            Button {
                showingCollectionInfo = collection
            } label: {
                Label("About", systemImage: "info.circle")
                    .labelStyle(.titleAndIcon)
                    .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                    .foregroundStyle(Palette.brass)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 34)
                    .raisedSurface()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("discover.selectedCollectionAbout")

            Spacer(minLength: 0)
        }
    }

    private var collectionShelves: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Featured Collections", usesThreeSizeTypography: true)
            VStack(spacing: 10) {
                ForEach(IACollectionStore.collections(for: selectedCollectionIDs, languages: selectedLanguages)) { collection in
                    ExploreCollectionCard(
                        collection: collection,
                        previews: coverStore.previews(for: collection),
                        resolvedCoverURL: coverStore.coverURL(for: collection),
                        approximateCount: coverStore.count(for: collection),
                        isSelected: false,
                        isLoading: loadingCollectionID == collection.id,
                        onSelect: { search(collection) }
                    )
                }
            }
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
        .animation(.easeInOut(duration: 0.25), value: shouldShowFeaturedCollections)
    }

    private var shouldShowFeaturedCollections: Bool {
        sourceFilter == .collections && selectedCollection == nil
    }

    /// The reader's own books, apart from the catalog and shown while typing.
    /// Choosing one catalog in the source menu searches only that catalog.
    @ViewBuilder
    private var myBooksResults: some View {
        let matches = sourceFilter == .all
            ? LibraryVoiceSearch.books(matching: catalogStore.query, in: libraryStore.books)
            : []
        if !matches.isEmpty {
            let limit = 5
            let books = showsAllMyBooks ? matches : Array(matches.prefix(limit))
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(
                    title: "My Books",
                    actionTitle: books.count < matches.count ? "See More" : nil,
                    action: { showsAllMyBooks = true },
                    actionIdentifier: "discover.myBooks.seeMore",
                    titleIdentifier: "discover.myBooks",
                    usesThreeSizeTypography: true
                )
                if LayoutMetrics.isPad {
                    LazyVGrid(columns: discoverColumns, spacing: 16) {
                        ForEach(books) { myBookButton($0) }
                    }
                    .padding(.top, 4)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(books.enumerated()), id: \.element.id) { index, book in
                            myBookButton(book)
                            if index < books.count - 1 {
                                VoxglassListDivider()
                            }
                        }
                    }
                    .padding(.top, 4)
                    .raisedSurface()
                }
            }
        }
    }

    private func myBookButton(_ book: BookWithChapters) -> some View {
        Button {
            searchFocused = false
            selectedMyBookID = book.id
        } label: {
            if LayoutMetrics.isPad {
                LargeBookCard(
                    title: book.book.title,
                    author: book.book.displayAuthorLine,
                    description: book.book.summary,
                    coverURL: book.book.coverURL,
                    accessory: .navigation,
                    isImported: book.book.displayAuthorLine == nil,
                    style: .card
                )
                .frame(maxWidth: .infinity, minHeight: LayoutMetrics.gridCardMinHeight, alignment: .topLeading)
            } else {
                CompactBookRowView(book: book, style: .grouped, usesThreeSizeTypography: true)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("discover.myBooks.\(book.id.uuidString)")
    }

    @ViewBuilder
    private var catalogResults: some View {
        if isInitialFindState {
            EmptyStatePanel(
                title: "Find a book",
                message: "Search results will display here after you press Find.",
                systemImage: "magnifyingglass",
                usesThreeSizeTypography: true
            )
        } else if hasActiveCatalogResultsSurface {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(title: LocalizedStringKey(resultsTitle), usesThreeSizeTypography: true)
                if selectedCollection != nil {
                    if selectedCollection?.isCurated == true {
                        curatedStatusBanner
                        downloadAllButton
                    }
                }

                if isLoadingBrowse {
                    combinedLoadingSection
                } else if sourceFilter == .all {
                    if !combinedResults.isEmpty {
                        combinedResultSection
                    } else if isSearchingCurrentSource {
                        combinedLoadingSection
                    } else if !gutenbergIndex.isAvailable, gutenbergIndex.lastRefreshError != nil {
                        gutenbergUnavailablePanel
                    } else if searchLifecycle.isCurrent(draft: catalogStore.query) || isBrowsingCatalog {
                        EmptyStatePanel(title: "No Results Yet", message: "Try a different title, author, or narrator.", systemImage: "magnifyingglass", usesThreeSizeTypography: true)
                    }
                } else if sourceFilter == .wolneAudiobooks || sourceFilter == .wolneText {
                    if !combinedResults.isEmpty {
                        combinedResultSection
                    } else if isSearchingWolne {
                        combinedLoadingSection
                    } else if let error = activeWolneError {
                        wolneUnavailablePanel(error)
                    } else if searchLifecycle.isCurrent(draft: catalogStore.query) || isBrowsingCatalog {
                        EmptyStatePanel(title: wolneEmptyTitle, message: wolneEmptyMessage, systemImage: "books.vertical", usesThreeSizeTypography: true)
                    }
                } else if sourceFilter == .litteratureAudioAudiobooks {
                    if !combinedResults.isEmpty {
                        combinedResultSection
                    } else if isSearchingLitteratureAudio {
                        combinedLoadingSection
                    } else if let error = litteratureAudio.error {
                        litteratureAudioUnavailablePanel(error)
                    } else if searchLifecycle.isCurrent(draft: catalogStore.query) || isBrowsingCatalog {
                        EmptyStatePanel(
                            title: litteratureAudioEmptyTitle,
                            message: litteratureAudioEmptyMessage,
                            systemImage: "books.vertical",
                            usesThreeSizeTypography: true
                        )
                    }
                } else if sourceFilter == .aozoraBunkoBooks {
                    if !combinedResults.isEmpty {
                        combinedResultSection
                    } else if isSearchingAozora {
                        combinedLoadingSection
                    } else if let error = aozoraBunko.error {
                        aozoraUnavailablePanel(error)
                    } else if searchLifecycle.isCurrent(draft: catalogStore.query) || isBrowsingCatalog {
                        EmptyStatePanel(
                            title: aozoraEmptyTitle,
                            message: aozoraEmptyMessage,
                            systemImage: "books.vertical",
                            usesThreeSizeTypography: true
                        )
                    }
                } else if sourceFilter == .projectBenYehudaBooks {
                    if !combinedResults.isEmpty {
                        combinedResultSection
                    } else if isSearchingProjectBenYehuda {
                        combinedLoadingSection
                    } else if let error = projectBenYehuda.error {
                        projectBenYehudaUnavailablePanel(error)
                    } else if searchLifecycle.isCurrent(draft: catalogStore.query) || isBrowsingCatalog {
                        EmptyStatePanel(
                            title: projectBenYehudaEmptyTitle,
                            message: projectBenYehudaEmptyMessage,
                            systemImage: "books.vertical",
                            usesThreeSizeTypography: true
                        )
                    }
                } else if sourceFilter == .kanripoBooks {
                    if !combinedResults.isEmpty {
                        combinedResultSection
                    } else if isSearchingKanripo {
                        combinedLoadingSection
                    } else if let error = kanripo.error {
                        kanripoUnavailablePanel(error)
                    } else if searchLifecycle.isCurrent(draft: catalogStore.query) || isBrowsingCatalog {
                        EmptyStatePanel(
                            title: LocalizedStringKey(KanripoCopy.text("No Kanripo Books")),
                            message: LocalizedStringKey(KanripoCopy.text("Try a Chinese title or author, like 論語 (论语) or 司馬遷 (司马迁).")),
                            systemImage: "books.vertical",
                            usesThreeSizeTypography: true
                        )
                    }
                } else if sourceFilter == .ganjoorAudiobooks {
                    if !combinedResults.isEmpty {
                        combinedResultSection
                    } else if isSearchingGanjoor {
                        combinedLoadingSection
                    } else if let error = ganjoor.error {
                        ganjoorUnavailablePanel(error)
                    } else if searchLifecycle.isCurrent(draft: catalogStore.query) || isBrowsingCatalog {
                        EmptyStatePanel(
                            title: "No Ganjoor Recitations",
                            message: "Try a Persian poet or poem, like حافظ or سعدی.",
                            systemImage: "waveform",
                            usesThreeSizeTypography: true
                        )
                    }
                } else if sourceFilter == .perseusBooks {
                    if !combinedResults.isEmpty {
                        combinedResultSection
                    } else if isSearchingPerseus {
                        combinedLoadingSection
                    } else if let error = perseus.error {
                        perseusUnavailablePanel(error)
                    } else if searchLifecycle.isCurrent(draft: catalogStore.query) || isBrowsingCatalog {
                        EmptyStatePanel(
                            title: "No Perseus Editions",
                            message: "Try a Latin or Ancient Greek author, like Homer or Virgil.",
                            systemImage: "books.vertical",
                            usesThreeSizeTypography: true
                        )
                    }
                } else if sourceFilter == .liberLiberAudiobooks || sourceFilter == .liberLiberText {
                    if !combinedResults.isEmpty {
                        combinedResultSection
                    } else if isSearchingLiberLiber {
                        combinedLoadingSection
                    } else if searchLifecycle.isCurrent(draft: catalogStore.query) || isBrowsingCatalog {
                        EmptyStatePanel(
                            title: liberLiberEmptyTitle,
                            message: liberLiberEmptyMessage,
                            systemImage: "books.vertical",
                            usesThreeSizeTypography: true
                        )
                    }
                } else if sourceFilter == .gutenberg {
                    if !gutenbergResults.isEmpty {
                        gutenbergResultSection
                    } else if isSearchingGutenberg {
                        gutenbergLoadingSection
                    } else if !gutenbergIndex.isAvailable, gutenbergIndex.lastRefreshError != nil {
                        gutenbergUnavailablePanel
                    } else if searchLifecycle.isCurrent(draft: catalogStore.query) || isBrowsingCatalog {
                        EmptyStatePanel(title: "No Results Yet", message: "Try a different title, author, or narrator.", systemImage: "magnifyingglass", usesThreeSizeTypography: true)
                    }
                } else if catalogStore.results.isEmpty {
                    if catalogStore.isSearching {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text(searchProgressLabel)
                                .voxFont(LibraryScreenTypography.controls)
                                .foregroundStyle(Palette.ink2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .raisedSurface()
                    } else {
                        switch searchLifecycle.emptyState(draft: catalogStore.query) {
                        case .instructional:
                            EmptyStatePanel(
                                title: "Find a book",
                                message: "Search results will display here after you press Find.",
                                systemImage: "magnifyingglass",
                                usesThreeSizeTypography: true
                            )
                        case .noBooks:
                            EmptyStatePanel(
                                title: "No Books Yet",
                                message: "Try another collection or search above.",
                                systemImage: "square.stack",
                                usesThreeSizeTypography: true
                            )
                        case .noResults:
                            EmptyStatePanel(
                                title: "No Results Yet",
                                message: "Try a different title, author, or narrator.",
                                systemImage: "square.stack",
                                usesThreeSizeTypography: true
                            )
                        }
                    }
                } else {
                    let results = soloOnly
                        ? catalogStore.results.filter { $0.narrationKind == .solo }
                        : catalogStore.results
                    if results.isEmpty && soloOnly {
                        EmptyStatePanel(
                            title: "No Single-narrator Results",
                            message: "Try turning off the Single narrator filter to see more audiobooks.",
                            systemImage: "mic",
                            usesThreeSizeTypography: true
                        )
                    } else {
                        Group {
                            if LayoutMetrics.isPad {
                                LazyVGrid(columns: discoverColumns, spacing: 16) {
                                    ForEach(results) { result in
                                        searchResultButton(result)
                                    }
                                }
                            } else {
                                LazyVStack(spacing: 0) {
                                    ForEach(Array(results.enumerated()), id: \.element.id) { index, result in
                                        searchResultButton(result)
                                        if index < results.count - 1 {
                                            VoxglassListDivider()
                                        }
                                    }
                                }
                                .padding(.top, 4)
                                .raisedSurface()
                            }
                        }
                        .opacity(catalogStore.isSearching ? 0.5 : 1.0)
                    }

                    if catalogStore.hasMore {
                        loadMoreButton
                    }
                }
            }
        }
    }

    private var discoverColumns: [GridItem] {
        [
            GridItem(.flexible(), spacing: 16),
            GridItem(.flexible(), spacing: 16)
        ]
    }

    @ViewBuilder
    private func searchResultButton(_ result: InternetArchiveSearchResult) -> some View {
        Button {
            Task { await presentResult(result) }
        } label: {
            if LayoutMetrics.isPad {
                LargeBookCard(
                    title: result.title,
                    author: result.displayAuthorLine,
                    description: result.description,
                    coverURL: result.coverURL,
                    metadata: libraryStore.cachedOwnedBook(for: result) != nil
                        ? "\(InternetArchiveResultRow.ownedLabel) · \(result.recordingDetailsLine)"
                        : result.recordingDetailsLine,
                    accessory: .navigation,
                    style: .card,
                    descriptionLineLimit: 8
                )
                .frame(maxWidth: .infinity, minHeight: LayoutMetrics.gridCardMinHeight, alignment: .topLeading)
            } else {
                InternetArchiveResultRow(
                    result: result,
                    style: .grouped,
                    isLoading: false,
                    isInMyBooks: libraryStore.cachedOwnedBook(for: result) != nil,
                    usesThreeSizeTypography: true
                )
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("discover.result.\(result.identifier)")
        .accessibilityHint(libraryStore.cachedOwnedBook(for: result) != nil ? String(localized: "Opens the existing item in My Books") : String(localized: "Opens a paused preview with Play and Add to My Books actions"))
        .disabled(catalogStore.isSearching)
    }

    private var isSearchingCurrentSource: Bool {
        if isLoadingBrowse { return true }
        return switch sourceFilter {
        case .all: catalogStore.isSearching || isSearchingGutenberg || isSearchingWolne || isSearchingLiberLiber || isSearchingLitteratureAudio || isSearchingAozora || isSearchingProjectBenYehuda || isSearchingKanripo || isSearchingGanjoor || isSearchingPerseus
        case .gutenberg: isSearchingGutenberg
        case .wolneAudiobooks, .wolneText: isSearchingWolne
        case .liberLiberAudiobooks, .liberLiberText: isSearchingLiberLiber
        case .litteratureAudioAudiobooks: isSearchingLitteratureAudio
        case .aozoraBunkoBooks: isSearchingAozora
        case .projectBenYehudaBooks: isSearchingProjectBenYehuda
        case .kanripoBooks: isSearchingKanripo
        case .ganjoorAudiobooks: isSearchingGanjoor
        case .perseusBooks: isSearchingPerseus
        case .librivox, .collections: catalogStore.isSearching
        }
    }

    private var hasActiveCatalogResultsSurface: Bool {
        searchLifecycle.showsResultsSurface(
            draft: catalogStore.query,
            hasSelectedCollection: selectedCollection != nil || isBrowsingCatalog,
            isSearching: isSearchingCurrentSource,
            hasResults: {
                switch sourceFilter {
                case .all: !combinedResults.isEmpty
                case .wolneAudiobooks, .wolneText: !combinedResults.isEmpty
                case .liberLiberAudiobooks, .liberLiberText: !combinedResults.isEmpty
                case .litteratureAudioAudiobooks: !combinedResults.isEmpty
                case .aozoraBunkoBooks: !combinedResults.isEmpty
                case .projectBenYehudaBooks: !combinedResults.isEmpty
                case .kanripoBooks: !combinedResults.isEmpty
                case .ganjoorAudiobooks: !combinedResults.isEmpty
                case .perseusBooks: !combinedResults.isEmpty
                case .gutenberg: !gutenbergResults.isEmpty
                case .librivox, .collections: !catalogStore.results.isEmpty
                }
            }()
        )
    }

    private var isInitialFindState: Bool {
        !hasActiveCatalogResultsSurface
    }

    private var browseTitle: String {
        switch sourceFilter {
        case .all, .collections: ""
        case .librivox: "LibriVox"
        case .gutenberg: "Gutenberg Read by AI"
        case .wolneAudiobooks: "Wolne Lektury Audiobooks"
        case .wolneText: "Wolne Lektury Books"
        case .liberLiberAudiobooks: "Liber Liber Audiobooks"
        case .liberLiberText: "Liber Liber Books"
        case .litteratureAudioAudiobooks: "Litteratureaudio Audiobooks"
        case .aozoraBunkoBooks: "Aozora Bunko Books"
        case .projectBenYehudaBooks: "Project Ben-Yehuda Books"
        case .kanripoBooks: KanripoCopy.text("Kanripo Books")
        case .ganjoorAudiobooks: "Ganjoor Audiobooks"
        case .perseusBooks: "Perseus Books"
        }
    }

    private var resultsTitle: String {
        if isBrowsingCatalog { return browseTitle }
        let draft = FindSearchLifecycle.normalized(catalogStore.query)
        if !draft.isEmpty {
            return searchLifecycle.isCurrent(draft: draft)
                ? String(localized: "Search Results")
                : String(localized: "Previous Results")
        }
        if let selectedCollection { return selectedCollection.title }
        return String(localized: "Search Results")
    }

    private var curatedStatusBanner: some View {
        Text(curatedStatusMessage)
            .voxFont(LibraryScreenTypography.card, weight: .medium)
            .foregroundStyle(Palette.brass)
            .padding(.bottom, 2)
            .accessibilityLabel(curatedStatusMessage)
    }

    private var curatedStatusMessage: String {
        switch collectionSort {
        case .curation:
            String(localized: "Hand-picked list · shown in curation order")
        case .popularity:
            String(localized: "Sorted by popularity")
        case .title:
            String(localized: "Sorted by title")
        case .author:
            String(localized: "Sorted by author")
        case .recordedDate:
            String(localized: "Sorted by date")
        }
    }

    private var downloadAllButton: some View {
        VStack(spacing: 8) {
            if let progress = catalogStore.batchProgress {
                VStack(spacing: 4) {
                    ProgressView(value: Double(progress.completed), total: Double(progress.total)) {
                        HStack {
                            Text("Downloading \(progress.completed) of \(progress.total)")
                                .voxFont(LibraryScreenTypography.card, weight: .medium)
                                .foregroundStyle(Palette.ink2)
                            Spacer()
                            Button("Cancel") {
                                catalogStore.cancelBatchDownload()
                            }
                            .voxFont(LibraryScreenTypography.card, weight: .semibold)
                            .foregroundStyle(Palette.brass)
                        }
                    }
                    .tint(Palette.brass)
                }
                .padding(.vertical, 4)
            }

            if !catalogStore.isBatchDownloading {
                let manifestCount = catalogStore.activeCuratedManifest.count
                if manifestCount > 0 {
                    Button {
                        showDownloadAllAlert = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.circle.fill")
                                .voxFont(LibraryScreenTypography.controls)
                            Text("Download All (\(manifestCount) items)")
                                .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                        }
                        .foregroundStyle(Palette.brass)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 12)
                        .raisedSurface()
                    }
                    .buttonStyle(.plain)
                    .confirmationDialog(
                        "Download All",
                        isPresented: $showDownloadAllAlert,
                        titleVisibility: .visible
                    ) {
                        Button("Download \(manifestCount) items", role: .destructive) {
                            Task { await catalogStore.downloadAllCurated(into: libraryStore) }
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("""
                            This will download all \(manifestCount) audiobooks in this collection. \
                            Estimated total: ~\(CatalogStore.formattedBatchSize(entryCount: manifestCount)). \
                            Downloading over cellular may incur data charges. \
                            Are you sure you want to continue?
                            """)
                    }
                }
            }
        }
    }

    private var loadMoreButton: some View {
        Button {
            Task { await catalogStore.loadMore() }
        } label: {
            HStack(spacing: 10) {
                if catalogStore.isLoadingMore {
                    ProgressView()
                    Text("Loading")
                } else {
                    Text("See More")
                    Image(systemName: "chevron.down")
                        .voxFont(LibraryScreenTypography.card, weight: .bold)
                }
            }
            .voxFont(LibraryScreenTypography.controls, weight: .semibold)
            .foregroundStyle(Palette.ink2)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .raisedSurface()
        }
        .buttonStyle(.plain)
        .disabled(catalogStore.isLoadingMore)
        .onAppear {
            Task { await catalogStore.loadMore() }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding {
            catalogStore.catalogError != nil || libraryStore.importError != nil
        } set: { isPresented in
            if !isPresented {
                catalogStore.catalogError = nil
                libraryStore.importError = nil
            }
        }
    }

    private func search(_ collection: IACollection) {
        let defaultSort = CatalogSort.defaultSort(for: collection)
        withAnimation(.easeInOut(duration: 0.25)) {
            selectedCollection = collection
            rememberedCollection = collection
            searchFocused = false
            catalogStore.query = ""
            collectionSort = defaultSort
        }
        startCollectionLoad(collection, sort: defaultSort)
    }

    private func startCollectionLoad(_ collection: IACollection, sort: CatalogSort) {
        // The selection is immediate, while the request runs independently of
        // SwiftUI's state-commit timing. This prevents a tap from launching a
        // request with the previous (or nil) collection and gives the card a
        // visible loading state on the first tap.
        let loadKey = "\(collection.id)|\(String(describing: sort))"
        if loadingCollectionID == collection.id, lastCollectionLoadKey == loadKey {
            return
        }
        lastCollectionLoadKey = loadKey
        loadingCollectionID = collection.id
        collectionLoadTask?.cancel()
        collectionLoadTask = Task {
            guard !Task.isCancelled else { return }
            await loadSelectedCollection(collection: collection, sort: sort)
            guard !Task.isCancelled, selectedCollection?.id == collection.id else { return }
            loadingCollectionID = nil
        }
    }

    private func loadSelectedCollection(collection: IACollection? = nil, sort: CatalogSort? = nil) async {
        guard sourceFilter == .collections, let collection = collection ?? selectedCollection else { return }
        await catalogStore.searchAdvanced(
            collection.archiveQuery,
            sort: sort ?? collectionSort,
            collectionID: collection.id
        )
    }

    private func runSearch() async {
        let term = FindSearchLifecycle.normalized(catalogStore.query)
        // Cancel the previous source before dispatching exactly one request.
        cancelSearchRequests()
        preflightTask?.cancel()
        preflightTask = nil
        catalogStore.resetResultsForNavigation()
        let destination = sourceFilter.searchDestination(hasSelectedCollection: selectedCollection != nil)
        guard destination != .none, !term.isEmpty || destination == .collection else {
            searchLifecycle.reset()
            if sourceFilter.listsBooksWithoutQuery { await browseCatalog() }
            return
        }
        searchLifecycle.submit(draft: term)

        switch destination {
        case .combined:
            let searchID = gutenbergSearchID
            let wolneID = wolneSearchID
            let combinedID = UUID()
            combinedSearchID = combinedID
            combinedResults = []
            wolneResults = []
            let store = catalogStore
            librivoxTask = Task {
                guard !Task.isCancelled else { return }
                await store.searchLibriVox(term)
                await refreshCombinedResults(term: term, searchID: combinedID)
            }
            gutenbergTask = Task {
                guard !Task.isCancelled else { return }
                await searchGutenberg(term, searchID: searchID)
                await refreshCombinedResults(term: term, searchID: combinedID)
            }
            wolneTask = Task {
                guard !Task.isCancelled else { return }
                await searchWolne(term, searchID: wolneID, mode: .all)
                await refreshCombinedResults(term: term, searchID: combinedID)
            }
            let liberID = liberLiberSearchID
            liberLiberTask = Task {
                guard !Task.isCancelled else { return }
                await searchLiberLiber(term, searchID: liberID, mode: .all)
                await refreshCombinedResults(term: term, searchID: combinedID)
            }
            let litteratureID = litteratureAudioSearchID
            litteratureAudioTask = Task {
                guard !Task.isCancelled else { return }
                await searchLitteratureAudio(term, searchID: litteratureID)
                await refreshCombinedResults(term: term, searchID: combinedID)
            }
            let aozoraID = aozoraSearchID
            aozoraTask = Task {
                guard !Task.isCancelled else { return }
                await searchAozora(term, searchID: aozoraID)
                await refreshCombinedResults(term: term, searchID: combinedID)
            }
            let benYehudaID = projectBenYehudaSearchID
            projectBenYehudaTask = Task {
                guard !Task.isCancelled else { return }
                await searchProjectBenYehuda(term, searchID: benYehudaID)
                await refreshCombinedResults(term: term, searchID: combinedID)
            }
            let kanripoID = kanripoSearchID
            kanripoTask = Task {
                guard !Task.isCancelled else { return }
                await searchKanripo(term, searchID: kanripoID)
                await refreshCombinedResults(term: term, searchID: combinedID)
            }
            let ganjoorID = ganjoorSearchID
            ganjoorTask = Task {
                guard !Task.isCancelled else { return }
                await searchGanjoor(term, searchID: ganjoorID)
                await refreshCombinedResults(term: term, searchID: combinedID)
            }
            let perseusID = perseusSearchID
            perseusTask = Task {
                guard !Task.isCancelled else { return }
                await searchPerseus(term, searchID: perseusID)
                await refreshCombinedResults(term: term, searchID: combinedID)
            }
        case .wolneAudiobooks, .wolneText:
            let wolneID = wolneSearchID
            let combinedID = UUID()
            combinedSearchID = combinedID
            combinedResults = []
            wolneResults = []
            let mode: WolneSearchMode = destination == .wolneAudiobooks ? .audiobooks : .text
            wolneTask = Task {
                guard !Task.isCancelled else { return }
                await searchWolne(term, searchID: wolneID, mode: mode)
                await refreshWolneOnlyResults(term: term, searchID: combinedID)
            }
        case .liberLiberAudiobooks, .liberLiberText:
            let liberID = liberLiberSearchID
            let combinedID = UUID()
            combinedSearchID = combinedID
            combinedResults = []
            liberLiberResults = []
            let mode: LiberLiberSearchMode = destination == .liberLiberAudiobooks ? .audiobooks : .text
            liberLiberTask = Task {
                guard !Task.isCancelled else { return }
                await searchLiberLiber(term, searchID: liberID, mode: mode)
                await refreshLiberLiberOnlyResults(term: term, searchID: combinedID)
            }
        case .litteratureAudioAudiobooks:
            let litteratureID = litteratureAudioSearchID
            let combinedID = UUID()
            combinedSearchID = combinedID
            combinedResults = []
            litteratureAudioResults = []
            litteratureAudioTask = Task {
                guard !Task.isCancelled else { return }
                await searchLitteratureAudio(term, searchID: litteratureID)
                await refreshLitteratureAudioOnlyResults(term: term, searchID: combinedID)
            }
        case .aozoraBunkoBooks:
            let aozoraID = aozoraSearchID
            let combinedID = UUID()
            combinedSearchID = combinedID
            combinedResults = []
            aozoraResults = []
            aozoraTask = Task {
                guard !Task.isCancelled else { return }
                await searchAozora(term, searchID: aozoraID)
                await refreshAozoraOnlyResults(term: term, searchID: combinedID)
            }
        case .projectBenYehudaBooks:
            let benYehudaID = projectBenYehudaSearchID
            let combinedID = UUID()
            combinedSearchID = combinedID
            combinedResults = []
            projectBenYehudaResults = []
            projectBenYehudaTask = Task {
                guard !Task.isCancelled else { return }
                await searchProjectBenYehuda(term, searchID: benYehudaID)
                await refreshProjectBenYehudaOnlyResults(term: term, searchID: combinedID)
            }
        case .kanripoBooks:
            let kanripoID = kanripoSearchID
            let combinedID = UUID()
            combinedSearchID = combinedID
            combinedResults = []
            kanripoResults = []
            kanripoTask = Task {
                guard !Task.isCancelled else { return }
                await searchKanripo(term, searchID: kanripoID)
                await refreshKanripoOnlyResults(term: term, searchID: combinedID)
            }
        case .ganjoorAudiobooks:
            let ganjoorID = ganjoorSearchID
            let combinedID = UUID()
            combinedSearchID = combinedID
            combinedResults = []
            ganjoorResults = []
            ganjoorTask = Task {
                guard !Task.isCancelled else { return }
                await searchGanjoor(term, searchID: ganjoorID)
                await refreshGanjoorOnlyResults(term: term, searchID: combinedID)
            }
        case .perseusBooks:
            let perseusID = perseusSearchID
            let combinedID = UUID()
            combinedSearchID = combinedID
            combinedResults = []
            perseusResults = []
            perseusTask = Task {
                guard !Task.isCancelled else { return }
                await searchPerseus(term, searchID: perseusID)
                await refreshPerseusOnlyResults(term: term, searchID: combinedID)
            }
        case .collection:
            guard let selectedCollection else { return }
            let collectionQuery = term.isEmpty
                ? selectedCollection.archiveQuery
                : "(\(selectedCollection.archiveQuery)) AND (\(scopedQuery(term, includeCatalogScope: false)))"
            let store = catalogStore
            let sort = collectionSort
            librivoxTask = Task {
                guard !Task.isCancelled else { return }
                await store.searchAdvanced(collectionQuery, sort: sort, collectionID: selectedCollection.id)
            }
        case .librivox:
            let store = catalogStore
            let scope = searchScope
            let scoped = scopedQuery(term)
            librivoxTask = Task {
                guard !Task.isCancelled else { return }
                switch scope {
                case .all: await store.searchLibriVox(term)
                case .title, .author, .narrator: await store.searchAdvanced(scoped, sort: .popularity)
                }
            }
        case .gutenberg:
            let searchID = gutenbergSearchID
            gutenbergTask = Task { await searchGutenberg(term, searchID: searchID) }
        case .none:
            return
        }
        if destination == .combined {
            let libriVox = librivoxTask
            let gutenberg = gutenbergTask
            let wolne = wolneTask
            let liber = liberLiberTask
            let litterature = litteratureAudioTask
            let aozora = aozoraTask
            let benYehuda = projectBenYehudaTask
            let kanripoRequest = kanripoTask
            let ganjoorRequest = ganjoorTask
            let perseusRequest = perseusTask
            await withTaskCancellationHandler {
                await libriVox?.value
                await gutenberg?.value
                await wolne?.value
                await liber?.value
                await litterature?.value
                await aozora?.value
                await benYehuda?.value
                await kanripoRequest?.value
                await ganjoorRequest?.value
                await perseusRequest?.value
            } onCancel: {
                libriVox?.cancel()
                gutenberg?.cancel()
                wolne?.cancel()
                liber?.cancel()
                litterature?.cancel()
                aozora?.cancel()
                benYehuda?.cancel()
                kanripoRequest?.cancel()
                ganjoorRequest?.cancel()
                perseusRequest?.cancel()
            }
        } else {
            // Only one of these tasks can be created by the exclusive switch.
            let candidates: [Task<Void, Never>?] = [
                gutenbergTask, librivoxTask, wolneTask, liberLiberTask,
                litteratureAudioTask, aozoraTask, projectBenYehudaTask,
                kanripoTask, ganjoorTask, perseusTask
            ]
            let request = candidates.compactMap { $0 }.first
            await withTaskCancellationHandler {
                await request?.value
            } onCancel: {
                request?.cancel()
            }
        }
    }

    /// Lists the chosen catalog: LibriVox by popularity, Liber Liber's texts in
    /// its own A–Z title order, and every other catalog by author.
    private func browseCatalog() async {
        let source = sourceFilter
        let id = UUID()
        browseID = id
        isBrowsingCatalog = true
        if source == .librivox {
            await catalogStore.searchAdvanced(LibriVoxCatalogScope.query, sort: .popularity)
            return
        }

        isLoadingBrowse = true
        defer { if browseID == id { isLoadingBrowse = false } }

        if source == .gutenberg {
            await gutenbergIndex.prepareForSearch()
            let books = await gutenbergIndex.browse(preferredLanguages: selectedLanguages)
            guard browseID == id else { return }
            gutenbergBrowseRemaining = books[...]
            appendBrowsePage()
            return
        }
        if source == .liberLiberText {
            liberLiberBrowseNext = .first
            await loadLiberLiberBrowsePage(id: id)
            return
        }

        let books = await browseCandidates(for: source)
        let languages = selectedLanguages
        let ordered = await Task.detached(priority: .userInitiated) {
            CatalogBrowser.ordered(books, preferredLanguages: languages)
        }.value
        guard browseID == id else { return }
        browseRemaining = ordered[...]
        appendBrowsePage()
    }

    private func browseCandidates(for source: FindSourceFilter) async -> [MergedSearchCandidate] {
        switch source {
        case .wolneAudiobooks:
            await wolneLektury.loadAudiobooksIfNeeded()
            return wolneLektury.audiobooks.map { .wolneLektury($0) }
        case .wolneText:
            await wolneLektury.loadBooksIfNeeded()
            return wolneLektury.books.map { .wolneLektury($0) }
        case .liberLiberAudiobooks:
            return liberLiber.audiobooks.map { .liberLiber($0) }
        case .litteratureAudioAudiobooks:
            return litteratureAudio.audiobooks.map { .litteratureAudio($0) }
        case .aozoraBunkoBooks:
            await aozoraBunko.loadIfNeeded()
            return aozoraBunko.works.map { .aozoraBunko($0) }
        case .projectBenYehudaBooks:
            await projectBenYehuda.loadIfNeeded()
            return projectBenYehuda.works.map { .projectBenYehuda($0) }
        case .kanripoBooks:
            await kanripo.loadIfNeeded()
            return kanripo.works.map { .kanripo($0) }
        case .ganjoorAudiobooks:
            await ganjoor.loadIfNeeded()
            return ganjoor.poems.map { .ganjoor($0) }
        case .perseusBooks:
            await perseus.loadIfNeeded()
            return perseus.works.map { .perseus($0) }
        case .all, .collections, .librivox, .gutenberg, .liberLiberText:
            return []
        }
    }

    private var browseHasMore: Bool {
        !browseRemaining.isEmpty || !gutenbergBrowseRemaining.isEmpty || liberLiberBrowseNext != nil
    }

    private func appendBrowsePage() {
        let size = CatalogBrowser.pageSize
        combinedResults += CatalogBrowser.rows(browseRemaining.prefix(size))
        browseRemaining = browseRemaining.dropFirst(size)
        gutenbergResults += gutenbergIndex.books(from: gutenbergBrowseRemaining.prefix(size))
        gutenbergBrowseRemaining = gutenbergBrowseRemaining.dropFirst(size)
    }

    private func loadMoreBrowse() {
        guard liberLiberBrowseNext != nil else {
            appendBrowsePage()
            return
        }
        let id = browseID
        Task { await loadLiberLiberBrowsePage(id: id) }
    }

    private func loadLiberLiberBrowsePage(id: UUID) async {
        guard browseID == id, !isLoadingMoreBrowse, let page = liberLiberBrowseNext else { return }
        isLoadingMoreBrowse = true
        browseLoadFailed = false
        defer { if browseID == id { isLoadingMoreBrowse = false } }
        do {
            let result = try await liberLiber.browseTextBooks(from: page)
            guard browseID == id else { return }
            let shown = Set(combinedResults.map(\.id))
            combinedResults += CatalogBrowser.rows(result.books.map { .liberLiber($0) })
                .filter { !shown.contains($0.id) }
            liberLiberBrowseNext = result.next
        } catch {
            guard browseID == id else { return }
            browseLoadFailed = true
            catalogStore.catalogError = error.localizedDescription
        }
    }

    /// The last row of a browsed catalog: adds the next page when it scrolls
    /// into view. After a failed download it waits for a tap.
    @ViewBuilder
    private func browseMoreRow(shown: Int) -> some View {
        if isBrowsingCatalog, browseHasMore {
            Group {
                if browseLoadFailed {
                    Button("See More") { loadMoreBrowse() }
                        .foregroundStyle(Palette.brass)
                } else {
                    ProgressView()
                        .onAppear { loadMoreBrowse() }
                }
            }
            .voxFont(LibraryScreenTypography.controls, weight: .semibold)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .id("discover.browseMore.\(shown)")
            .accessibilityIdentifier("discover.browseMore")
        }
    }

    private func resetBrowse() {
        browseID = UUID()
        isBrowsingCatalog = false
        isLoadingBrowse = false
        isLoadingMoreBrowse = false
        browseLoadFailed = false
        browseRemaining = []
        gutenbergBrowseRemaining = []
        liberLiberBrowseNext = nil
    }

    private func refreshCombinedResults(term: String, searchID: UUID) async {
        guard sourceFilter == .all,
              combinedSearchID == searchID,
              !Task.isCancelled else { return }
        combinedResults = MergedSearchRanker().rank(
            query: term,
            libriVox: catalogStore.results,
            gutenberg: gutenbergResults,
            wolneLektury: wolneResults,
            liberLiber: liberLiberResults,
            litteratureAudio: litteratureAudioResults,
            aozoraBunko: aozoraResults,
            projectBenYehuda: projectBenYehudaResults,
            kanripo: kanripoResults,
            ganjoor: ganjoorResults,
            perseus: perseusResults,
            preferredLanguages: selectedLanguages
        )
    }

    private func cancelSearchRequests() {
        resetBrowse()
        collectionLoadTask?.cancel()
        collectionLoadTask = nil
        loadingCollectionID = nil
        lastCollectionLoadKey = nil
        librivoxTask?.cancel()
        librivoxTask = nil
        gutenbergTask?.cancel()
        gutenbergTask = nil
        wolneTask?.cancel()
        wolneTask = nil
        wolneSearchID = UUID()
        wolneResults = []
        isSearchingWolne = false
        liberLiberTask?.cancel()
        liberLiberTask = nil
        liberLiberSearchID = UUID()
        liberLiberResults = []
        isSearchingLiberLiber = false
        litteratureAudioTask?.cancel()
        litteratureAudioTask = nil
        litteratureAudioSearchID = UUID()
        litteratureAudioResults = []
        isSearchingLitteratureAudio = false
        aozoraTask?.cancel()
        aozoraTask = nil
        aozoraSearchID = UUID()
        aozoraResults = []
        isSearchingAozora = false
        projectBenYehudaTask?.cancel()
        projectBenYehudaTask = nil
        projectBenYehudaSearchID = UUID()
        projectBenYehudaResults = []
        isSearchingProjectBenYehuda = false
        kanripoTask?.cancel()
        kanripoTask = nil
        kanripoSearchID = UUID()
        kanripoResults = []
        isSearchingKanripo = false
        ganjoorTask?.cancel()
        ganjoorTask = nil
        ganjoorSearchID = UUID()
        ganjoorResults = []
        isSearchingGanjoor = false
        perseusTask?.cancel()
        perseusTask = nil
        perseusSearchID = UUID()
        perseusResults = []
        isSearchingPerseus = false
        combinedSearchID = UUID()
        combinedResults = []
        invalidateGutenbergSearch()
    }

    private enum WolneSearchMode {
        case all, audiobooks, text
    }

    private func searchWolne(
        _ term: String,
        searchID: UUID,
        mode: WolneSearchMode
    ) async {
        guard wolneSearchID == searchID, wolneEnabled, !term.isEmpty, !Task.isCancelled else {
            return
        }
        isSearchingWolne = true
        defer {
            if wolneSearchID == searchID { isSearchingWolne = false }
        }

        let results: [WolneLekturyBook]
        switch mode {
        case .all:
            await wolneLektury.loadIfNeeded()
            results = wolneLektury.search(term)
        case .audiobooks:
            await wolneLektury.loadAudiobooksIfNeeded()
            results = wolneLektury.searchAudiobooks(term)
        case .text:
            await wolneLektury.loadBooksIfNeeded()
            results = wolneLektury.searchBooks(term)
        }
        guard wolneSearchID == searchID, !Task.isCancelled else { return }
        wolneResults = results
    }

    private func refreshWolneOnlyResults(term: String, searchID: UUID) async {
        guard sourceFilter == .wolneAudiobooks || sourceFilter == .wolneText,
              combinedSearchID == searchID,
              !Task.isCancelled else { return }
        combinedResults = MergedSearchRanker().rank(
            query: term,
            libriVox: [],
            gutenberg: [],
            wolneLektury: wolneResults,
            liberLiber: [],
            preferredLanguages: selectedLanguages
        )
    }

    private enum LiberLiberSearchMode {
        case all, audiobooks, text
    }

    private func searchLiberLiber(
        _ term: String,
        searchID: UUID,
        mode: LiberLiberSearchMode
    ) async {
        guard liberLiberSearchID == searchID,
              liberLiberEnabled,
              !term.isEmpty,
              !Task.isCancelled else { return }
        isSearchingLiberLiber = true
        defer {
            if liberLiberSearchID == searchID { isSearchingLiberLiber = false }
        }

        let results: [LiberLiberBook]
        switch mode {
        case .all:
            results = await liberLiber.searchAll(term)
        case .audiobooks:
            results = liberLiber.searchAudiobooks(term)
        case .text:
            results = await liberLiber.searchTextBooks(term)
        }
        guard liberLiberSearchID == searchID, !Task.isCancelled else { return }
        liberLiberResults = results
    }

    private func refreshLiberLiberOnlyResults(term: String, searchID: UUID) async {
        guard sourceFilter == .liberLiberAudiobooks || sourceFilter == .liberLiberText,
              combinedSearchID == searchID,
              !Task.isCancelled else { return }
        combinedResults = MergedSearchRanker().rank(
            query: term,
            libriVox: [],
            gutenberg: [],
            wolneLektury: [],
            liberLiber: liberLiberResults,
            preferredLanguages: selectedLanguages
        )
    }

    private func searchLitteratureAudio(_ term: String, searchID: UUID) async {
        guard litteratureAudioSearchID == searchID,
              litteratureAudioEnabled,
              !term.isEmpty,
              !Task.isCancelled else { return }
        isSearchingLitteratureAudio = true
        defer {
            if litteratureAudioSearchID == searchID { isSearchingLitteratureAudio = false }
        }
        let results = litteratureAudio.search(term)
        guard litteratureAudioSearchID == searchID, !Task.isCancelled else { return }
        litteratureAudioResults = results
    }

    private func refreshLitteratureAudioOnlyResults(term: String, searchID: UUID) async {
        guard sourceFilter == .litteratureAudioAudiobooks,
              combinedSearchID == searchID,
              !Task.isCancelled else { return }
        combinedResults = MergedSearchRanker().rank(
            query: term,
            libriVox: [],
            gutenberg: [],
            wolneLektury: [],
            liberLiber: [],
            litteratureAudio: litteratureAudioResults,
            preferredLanguages: selectedLanguages
        )
    }

    private func searchAozora(_ term: String, searchID: UUID) async {
        guard aozoraSearchID == searchID,
              aozoraEnabled,
              !term.isEmpty,
              !Task.isCancelled else { return }
        isSearchingAozora = true
        defer {
            if aozoraSearchID == searchID { isSearchingAozora = false }
        }
        await aozoraBunko.loadIfNeeded()
        guard aozoraSearchID == searchID, !Task.isCancelled else { return }
        aozoraResults = aozoraBunko.search(term)
    }

    private func refreshAozoraOnlyResults(term: String, searchID: UUID) async {
        guard sourceFilter == .aozoraBunkoBooks,
              combinedSearchID == searchID,
              !Task.isCancelled else { return }
        combinedResults = MergedSearchRanker().rank(
            query: term,
            libriVox: [],
            gutenberg: [],
            wolneLektury: [],
            liberLiber: [],
            aozoraBunko: aozoraResults,
            preferredLanguages: selectedLanguages
        )
    }

    private func searchProjectBenYehuda(_ term: String, searchID: UUID) async {
        guard projectBenYehudaSearchID == searchID,
              projectBenYehudaEnabled,
              !term.isEmpty,
              !Task.isCancelled else { return }
        isSearchingProjectBenYehuda = true
        defer {
            if projectBenYehudaSearchID == searchID { isSearchingProjectBenYehuda = false }
        }
        await projectBenYehuda.loadIfNeeded()
        guard projectBenYehudaSearchID == searchID, !Task.isCancelled else { return }
        projectBenYehudaResults = projectBenYehuda.search(term)
    }

    private func refreshProjectBenYehudaOnlyResults(term: String, searchID: UUID) async {
        guard sourceFilter == .projectBenYehudaBooks,
              combinedSearchID == searchID,
              !Task.isCancelled else { return }
        combinedResults = MergedSearchRanker().rank(
            query: term,
            libriVox: [],
            gutenberg: [],
            wolneLektury: [],
            liberLiber: [],
            projectBenYehuda: projectBenYehudaResults,
            preferredLanguages: selectedLanguages
        )
    }

    private func searchKanripo(_ term: String, searchID: UUID) async {
        guard kanripoSearchID == searchID,
              kanripoEnabled,
              !term.isEmpty,
              !Task.isCancelled else { return }
        isSearchingKanripo = true
        defer {
            if kanripoSearchID == searchID { isSearchingKanripo = false }
        }
        await kanripo.loadIfNeeded()
        guard kanripoSearchID == searchID, !Task.isCancelled else { return }
        kanripoResults = kanripo.search(term)
    }

    private func refreshKanripoOnlyResults(term: String, searchID: UUID) async {
        guard sourceFilter == .kanripoBooks,
              combinedSearchID == searchID,
              !Task.isCancelled else { return }
        combinedResults = MergedSearchRanker().rank(
            query: term,
            libriVox: [],
            gutenberg: [],
            wolneLektury: [],
            liberLiber: [],
            kanripo: kanripoResults,
            preferredLanguages: selectedLanguages
        )
    }

    private func searchGanjoor(_ term: String, searchID: UUID) async {
        guard ganjoorSearchID == searchID,
              ganjoorEnabled,
              !term.isEmpty,
              !Task.isCancelled else { return }
        isSearchingGanjoor = true
        defer {
            if ganjoorSearchID == searchID { isSearchingGanjoor = false }
        }
        await ganjoor.loadIfNeeded()
        guard ganjoorSearchID == searchID, !Task.isCancelled else { return }
        ganjoorResults = ganjoor.search(term)
    }

    private func refreshGanjoorOnlyResults(term: String, searchID: UUID) async {
        guard sourceFilter == .ganjoorAudiobooks,
              combinedSearchID == searchID,
              !Task.isCancelled else { return }
        combinedResults = MergedSearchRanker().rank(
            query: term,
            libriVox: [],
            gutenberg: [],
            wolneLektury: [],
            liberLiber: [],
            ganjoor: ganjoorResults,
            preferredLanguages: selectedLanguages
        )
    }

    private func searchPerseus(_ term: String, searchID: UUID) async {
        guard perseusSearchID == searchID,
              perseusEnabled,
              !term.isEmpty,
              !Task.isCancelled else { return }
        isSearchingPerseus = true
        defer {
            if perseusSearchID == searchID { isSearchingPerseus = false }
        }
        await perseus.loadIfNeeded()
        guard perseusSearchID == searchID, !Task.isCancelled else { return }
        perseusResults = perseus.search(term)
    }

    private func refreshPerseusOnlyResults(term: String, searchID: UUID) async {
        guard sourceFilter == .perseusBooks,
              combinedSearchID == searchID,
              !Task.isCancelled else { return }
        combinedResults = MergedSearchRanker().rank(
            query: term,
            libriVox: [],
            gutenberg: [],
            wolneLektury: [],
            liberLiber: [],
            perseus: perseusResults,
            preferredLanguages: selectedLanguages
        )
    }

    private func searchGutenberg(_ term: String, searchID: UUID) async {
        guard sourceFilter == .gutenberg || sourceFilter == .all,
              gutenbergSearchID == searchID, !term.isEmpty, !Task.isCancelled else {
            return
        }
        gutenbergSearchID = searchID
        isSearchingGutenberg = true
        gutenbergResults = []
        defer {
            if gutenbergSearchID == searchID { isSearchingGutenberg = false }
        }

        // A first search can race the Discover `.task` that downloads the
        // mirror index. Load the cached snapshot and join/start one refresh
        // before deciding the mirror is unavailable, so a healthy mirror stays
        // the primary source and gutenberg.org is only a real fallback.
        await gutenbergIndex.prepareForSearch()
        guard gutenbergSearchID == searchID, !Task.isCancelled else { return }

        if gutenbergIndex.isAvailable {
            let results = await gutenbergIndex.search(term, preferredLanguages: selectedLanguages)
            guard gutenbergSearchID == searchID, !Task.isCancelled else { return }
            if !results.isEmpty {
                gutenbergResults = filteredGutenberg(results)
                return
            }
            // The mirror returned no result; keep the legacy client as a
            // last-resort safety net rather than reporting an empty search.
        }

        do {
            // The client is nonisolated, so network and HTML/JSON parsing run
            // off the main actor; only the assignment below touches view state.
            let results = try await GutenbergCatalogClient().search(term)
            guard gutenbergSearchID == searchID, !Task.isCancelled else { return }
            gutenbergResults = filteredGutenberg(results.map {
                $0.withMirrorURLs(gutenbergIndex.mirrorBaseURL)
            })
        } catch {
            guard gutenbergSearchID == searchID, !Task.isCancelled else { return }
            gutenbergResults = []
            let mirrorState = gutenbergIndex.isAvailable
                ? "Mirror index: \(gutenbergIndex.index?.books.count ?? 0) books."
                : "Mirror unavailable: \(gutenbergIndex.lastRefreshError ?? "unknown error")"
            catalogStore.catalogError = "\(Self.gutenbergErrorMessage(for: error))\n\(mirrorState)"
        }
    }

    private static func gutenbergErrorMessage(for error: Error) -> String {
        guard let error = error as? GutenbergCatalogError else {
            return String(localized: "Project Gutenberg search failed: \(error.localizedDescription)")
        }
        switch error {
        case .temporarilyUnavailable:
            return String(localized: "Project Gutenberg is temporarily unavailable. Please try again later.")
        case .unexpectedResponse:
            return String(localized: "Project Gutenberg returned an unexpected response. Please try again.")
        case .httpStatus(let status):
            return String(localized: "Project Gutenberg search failed (HTTP \(status)).")
        }
    }

    private func filteredGutenberg(_ books: [GutenbergBook]) -> [GutenbergBook] {
        guard !selectedLanguages.isEmpty else { return books }
        return books.filter {
            GutenbergLanguagePreference.matches(languages: $0.languages, selection: selectedLanguages)
        }
    }

    private func invalidateGutenbergSearch() {
        gutenbergTask?.cancel()
        gutenbergTask = nil
        gutenbergSearchID = UUID()
        isSearchingGutenberg = false
        gutenbergResults = []
    }

    private var searchProgressLabel: String {
        switch sourceFilter {
        case .all: "Searching all sources"
        case .gutenberg: "Searching Project Gutenberg"
        case .wolneAudiobooks: "Searching Wolne Lektury audiobooks"
        case .wolneText: "Searching Wolne Lektury books"
        case .liberLiberAudiobooks: "Searching Liber Liber audiobooks"
        case .liberLiberText: "Searching Liber Liber books"
        case .litteratureAudioAudiobooks: "Searching Litteratureaudio audiobooks"
        case .aozoraBunkoBooks: "Searching Aozora Bunko books"
        case .projectBenYehudaBooks: "Searching Project Ben-Yehuda books"
        case .kanripoBooks: KanripoCopy.text("Searching Kanripo books")
        case .ganjoorAudiobooks: "Searching Ganjoor recitations"
        case .perseusBooks: "Searching Perseus editions"
        case .librivox: "Searching LibriVox"
        case .collections: "Loading collection"
        }
    }

    private var liberLiberEmptyTitle: LocalizedStringKey {
        if sourceFilter == .liberLiberAudiobooks {
            return "No Liber Liber Audiobooks"
        }
        return "No Liber Liber Books"
    }

    private var liberLiberEmptyMessage: LocalizedStringKey {
        if sourceFilter == .liberLiberAudiobooks {
            return "Try an Italian audiobook title or author, like I promessi sposi."
        }
        return "Try an Italian book title or author, like I promessi sposi or Pinocchio."
    }

    private var litteratureAudioEmptyTitle: LocalizedStringKey {
        "No Litteratureaudio Audiobooks"
    }

    private var litteratureAudioEmptyMessage: LocalizedStringKey {
        "Try a French audiobook title or author, like Les Misérables."
    }

    private func litteratureAudioUnavailablePanel(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Litteratureaudio catalog unavailable")
                .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                .foregroundStyle(Palette.ink)
            Text(error)
                .voxFont(LibraryScreenTypography.card)
                .foregroundStyle(Palette.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .raisedSurface()
        .accessibilityIdentifier("discover.litteratureaudio.unavailable")
    }

    private var aozoraEmptyTitle: LocalizedStringKey {
        "No Aozora Bunko Books"
    }

    private var aozoraEmptyMessage: LocalizedStringKey {
        "Try a Japanese title, author, or kana reading, like 坊っちゃん or なつめそうせき."
    }

    private func aozoraUnavailablePanel(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Aozora Bunko catalog unavailable")
                .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                .foregroundStyle(Palette.ink)
            Text(error)
                .voxFont(LibraryScreenTypography.card)
                .foregroundStyle(Palette.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .raisedSurface()
        .accessibilityIdentifier("discover.aozora.unavailable")
    }

    private var projectBenYehudaEmptyTitle: LocalizedStringKey {
        "No Project Ben-Yehuda Books"
    }

    private var projectBenYehudaEmptyMessage: LocalizedStringKey {
        "Try a Hebrew title or author, like חצי-נחמה or אחד העם."
    }

    private func projectBenYehudaUnavailablePanel(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Project Ben-Yehuda catalog unavailable")
                .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                .foregroundStyle(Palette.ink)
            Text(error)
                .voxFont(LibraryScreenTypography.card)
                .foregroundStyle(Palette.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .raisedSurface()
        .accessibilityIdentifier("discover.benyehuda.unavailable")
    }

    private func kanripoUnavailablePanel(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(KanripoCopy.text("Kanripo catalog unavailable"))
                .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                .foregroundStyle(Palette.ink)
            Text(error)
                .voxFont(LibraryScreenTypography.card)
                .foregroundStyle(Palette.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .raisedSurface()
        .accessibilityIdentifier("discover.kanripo.unavailable")
    }

    private func ganjoorUnavailablePanel(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ganjoor catalog unavailable")
                .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                .foregroundStyle(Palette.ink)
            Text(error)
                .voxFont(LibraryScreenTypography.card)
                .foregroundStyle(Palette.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .raisedSurface()
        .accessibilityIdentifier("discover.ganjoor.unavailable")
    }

    private func perseusUnavailablePanel(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Perseus catalog unavailable")
                .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                .foregroundStyle(Palette.ink)
            Text(error)
                .voxFont(LibraryScreenTypography.card)
                .foregroundStyle(Palette.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .raisedSurface()
        .accessibilityIdentifier("discover.perseus.unavailable")
    }

    private var activeWolneError: String? {
        switch sourceFilter {
        case .wolneAudiobooks: wolneLektury.audiobooksError
        case .wolneText: wolneLektury.booksError
        default: nil
        }
    }

    private var wolneEmptyTitle: LocalizedStringKey {
        if sourceFilter == .wolneAudiobooks {
            return "No Wolne Lektury Audiobooks"
        }
        return "No Wolne Lektury Books"
    }

    private var wolneEmptyMessage: LocalizedStringKey {
        if sourceFilter == .wolneAudiobooks {
            return "Try a Polish audiobook title or author, like Lalka or Quo Vadis."
        }
        return "Try a Polish book title or author, like Lalka or Antymonachomachia."
    }

    @ViewBuilder
    private var combinedResultSection: some View {
        if LayoutMetrics.isPad {
            LazyVGrid(columns: discoverColumns, spacing: 16) {
                ForEach(combinedResults) { result in
                    combinedResultRow(result)
                }
                browseMoreRow(shown: combinedResults.count)
            }
            .padding(.top, 4)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(Array(combinedResults.enumerated()), id: \.element.id) { index, result in
                    combinedResultRow(result)
                    if index < combinedResults.count - 1 {
                        VoxglassListDivider()
                    }
                }
                browseMoreRow(shown: combinedResults.count)
            }
            .padding(.top, 4)
            .raisedSurface()
        }
    }

    @ViewBuilder
    private func combinedResultRow(_ result: MergedSearchResult) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                openCombinedCandidate(result.primary)
            } label: {
                combinedCandidateLabel(result.primary)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("discover.combined.\(result.id)")

            if !result.alternates.isEmpty {
                HStack(spacing: 8) {
                    Text("Also available")
                        .voxFont(LibraryScreenTypography.card, weight: .semibold)
                        .foregroundStyle(Palette.ink3)
                    ForEach(Array(result.displayAlternates.enumerated()), id: \.element.id) { _, alternate in
                        Button {
                            openCombinedCandidate(alternate)
                        } label: {
                            Text(combinedAlternateLabel(alternate))
                                .voxFont(LibraryScreenTypography.card, weight: .semibold)
                                .foregroundStyle(Palette.brass)
                                .padding(.horizontal, 8)
                                .frame(minHeight: 28)
                                .raisedSurface()
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("discover.combined.alternate.\(alternate.id)")
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
        }
    }

    @ViewBuilder
    private func combinedCandidateLabel(_ candidate: MergedSearchCandidate) -> some View {
        switch candidate {
        case .libriVox(let result):
            if LayoutMetrics.isPad {
                LargeBookCard(
                    title: result.title,
                    author: result.displayAuthorLine,
                    description: result.description,
                    coverURL: result.coverURL,
                    metadata: libraryStore.cachedOwnedBook(for: result) != nil
                        ? "\(InternetArchiveResultRow.ownedLabel) · \(result.recordingDetailsLine)"
                        : result.recordingDetailsLine,
                    accessory: .navigation,
                    style: .card,
                    descriptionLineLimit: 8
                )
                .frame(maxWidth: .infinity, minHeight: LayoutMetrics.gridCardMinHeight, alignment: .topLeading)
            } else {
                InternetArchiveResultRow(
                    result: result,
                    style: .grouped,
                    isLoading: false,
                    isInMyBooks: libraryStore.cachedOwnedBook(for: result) != nil,
                    usesThreeSizeTypography: true
                )
            }
        case .readByAI(let book):
            if LayoutMetrics.isPad {
                LargeBookCard(
                    title: book.title,
                    author: book.authorLine,
                    description: book.subjects.isEmpty ? nil : book.subjects.prefix(3).joined(separator: ", "),
                    coverURL: book.coverURL,
                    metadata: "READ WITH AI · PROJECT GUTENBERG",
                    accessory: .navigation,
                    style: .card,
                    descriptionLineLimit: 8
                )
                .frame(maxWidth: .infinity, minHeight: LayoutMetrics.gridCardMinHeight, alignment: .topLeading)
            } else {
                HStack(spacing: 12) {
                    CoverPlate(
                        title: book.title,
                        author: book.authorLine,
                        coverURL: book.coverURL,
                        size: 48,
                        shape: .portrait
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(book.title).voxFont(LibraryScreenTypography.card, weight: .semibold).foregroundStyle(Palette.ink)
                        Text(book.authorLine).voxFont(LibraryScreenTypography.card).foregroundStyle(Palette.ink2)
                        Text("READ WITH AI · PROJECT GUTENBERG")
                            .voxFont(LibraryScreenTypography.card, weight: .bold)
                            .foregroundStyle(Palette.brass)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Palette.ink3)
                }
                .padding(14)
            }
        case .wolneLektury(let book):
            let metadata = "WOLNE LEKTURY · \(book.mediaLabel.uppercased())"
            if LayoutMetrics.isPad {
                LargeBookCard(
                    title: book.title,
                    author: book.authorLine,
                    description: [book.genre, book.epoch].compactMap { $0 }.joined(separator: " · "),
                    coverURL: book.coverURL,
                    metadata: metadata,
                    accessory: .navigation,
                    style: .card,
                    descriptionLineLimit: 8
                )
                .frame(maxWidth: .infinity, minHeight: LayoutMetrics.gridCardMinHeight, alignment: .topLeading)
            } else {
                HStack(spacing: 12) {
                    CoverPlate(
                        title: book.title,
                        author: book.authorLine,
                        coverURL: book.coverURL,
                        size: 48,
                        shape: .portrait
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(book.title).voxFont(LibraryScreenTypography.card, weight: .semibold).foregroundStyle(Palette.ink)
                        Text(book.authorLine).voxFont(LibraryScreenTypography.card).foregroundStyle(Palette.ink2)
                        Text(metadata)
                            .voxFont(LibraryScreenTypography.card, weight: .bold)
                            .foregroundStyle(Palette.brass)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Palette.ink3)
                }
                .padding(14)
            }
        case .liberLiber(let book):
            let metadata = "LIBER LIBER · \(book.mediaLabel.uppercased())"
            if LayoutMetrics.isPad {
                LargeBookCard(
                    title: book.title,
                    author: book.authorLine,
                    description: nil,
                    coverURL: nil,
                    metadata: metadata,
                    accessory: .navigation,
                    style: .card,
                    descriptionLineLimit: 8
                )
                .frame(maxWidth: .infinity, minHeight: LayoutMetrics.gridCardMinHeight, alignment: .topLeading)
            } else {
                HStack(spacing: 12) {
                    CoverPlate(
                        title: book.title,
                        author: book.authorLine,
                        coverURL: nil,
                        size: 48,
                        shape: .portrait
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(book.title).voxFont(LibraryScreenTypography.card, weight: .semibold).foregroundStyle(Palette.ink)
                        Text(book.authorLine).voxFont(LibraryScreenTypography.card).foregroundStyle(Palette.ink2)
                        Text(metadata)
                            .voxFont(LibraryScreenTypography.card, weight: .bold)
                            .foregroundStyle(Palette.brass)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Palette.ink3)
                }
                .padding(14)
            }
        case .litteratureAudio(let book):
            let metadata = "LITTERATUREAUDIO · \(book.licence.displayName.uppercased())"
            if LayoutMetrics.isPad {
                LargeBookCard(
                    title: book.title,
                    author: book.authorLine,
                    description: book.attributionText,
                    coverURL: nil,
                    metadata: metadata,
                    accessory: .navigation,
                    style: .card,
                    descriptionLineLimit: 8
                )
                .frame(maxWidth: .infinity, minHeight: LayoutMetrics.gridCardMinHeight, alignment: .topLeading)
            } else {
                HStack(spacing: 12) {
                    CoverPlate(
                        title: book.title,
                        author: book.authorLine,
                        coverURL: nil,
                        size: 48,
                        shape: .portrait
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(book.title).voxFont(LibraryScreenTypography.card, weight: .semibold).foregroundStyle(Palette.ink)
                        Text(book.authorLine).voxFont(LibraryScreenTypography.card).foregroundStyle(Palette.ink2)
                        Text(metadata)
                            .voxFont(LibraryScreenTypography.card, weight: .bold)
                            .foregroundStyle(Palette.brass)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Palette.ink3)
                }
                .padding(14)
            }
        case .ganjoor(let poem):
            let metadata = "GANJOOR · PERSIAN RECITATION"
            if LayoutMetrics.isPad {
                LargeBookCard(
                    title: poem.title,
                    author: poem.poet,
                    description: poem.attributionText,
                    coverURL: nil,
                    metadata: metadata,
                    accessory: .navigation,
                    style: .card,
                    descriptionLineLimit: 8
                )
                .frame(maxWidth: .infinity, minHeight: LayoutMetrics.gridCardMinHeight, alignment: .topLeading)
            } else {
                HStack(spacing: 12) {
                    CoverPlate(title: poem.title, author: poem.poet, coverURL: nil, size: 48, shape: .portrait)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(poem.title).voxFont(LibraryScreenTypography.card, weight: .semibold).foregroundStyle(Palette.ink)
                        Text(poem.poet).voxFont(LibraryScreenTypography.card).foregroundStyle(Palette.ink2)
                        Text(metadata).voxFont(LibraryScreenTypography.card, weight: .bold).foregroundStyle(Palette.brass)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Palette.ink3)
                }
                .padding(14)
            }
        case .perseus(let work):
            let metadata = work.isGreek ? "PERSEUS · ANCIENT GREEK" : "PERSEUS · LATIN"
            if LayoutMetrics.isPad {
                LargeBookCard(
                    title: work.title,
                    author: work.author,
                    description: work.editionLabel,
                    coverURL: nil,
                    metadata: metadata,
                    accessory: .navigation,
                    style: .card,
                    descriptionLineLimit: 8
                )
                .frame(maxWidth: .infinity, minHeight: LayoutMetrics.gridCardMinHeight, alignment: .topLeading)
            } else {
                HStack(spacing: 12) {
                    CoverPlate(title: work.title, author: work.author, coverURL: nil, size: 48, shape: .portrait)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(work.title).voxFont(LibraryScreenTypography.card, weight: .semibold).foregroundStyle(Palette.ink)
                        Text(work.author).voxFont(LibraryScreenTypography.card).foregroundStyle(Palette.ink2)
                        Text(metadata).voxFont(LibraryScreenTypography.card, weight: .bold).foregroundStyle(Palette.brass)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Palette.ink3)
                }
                .padding(14)
            }
        case .kanripo(let work):
            let metadata = "KANRIPO · READ WITH AI"
            let script = KanripoScript.preferred()
            if LayoutMetrics.isPad {
                LargeBookCard(
                    title: work.displayTitle(script: script),
                    author: work.authorLine(script: script),
                    description: work.extent,
                    coverURL: nil,
                    metadata: metadata,
                    accessory: .navigation,
                    style: .card,
                    descriptionLineLimit: 8
                )
                .frame(maxWidth: .infinity, minHeight: LayoutMetrics.gridCardMinHeight, alignment: .topLeading)
            } else {
                HStack(spacing: 12) {
                    CoverPlate(
                        title: work.displayTitle(script: script),
                        author: work.authorLine(script: script),
                        coverURL: nil,
                        size: 48,
                        shape: .portrait
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(work.displayTitle(script: script)).voxFont(LibraryScreenTypography.card, weight: .semibold).foregroundStyle(Palette.ink)
                        Text(work.authorLine(script: script)).voxFont(LibraryScreenTypography.card).foregroundStyle(Palette.ink2)
                        Text(metadata)
                            .voxFont(LibraryScreenTypography.card, weight: .bold)
                            .foregroundStyle(Palette.brass)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Palette.ink3)
                }
                .padding(14)
            }
        case .projectBenYehuda(let work):
            let metadata = "PROJECT BEN-YEHUDA · HEBREW TEXT"
            if LayoutMetrics.isPad {
                LargeBookCard(
                    title: work.displayTitle,
                    author: work.authorLine,
                    description: work.sourceEdition.isEmpty ? nil : work.sourceEdition,
                    coverURL: nil,
                    metadata: metadata,
                    accessory: .navigation,
                    style: .card,
                    descriptionLineLimit: 8
                )
                .frame(maxWidth: .infinity, minHeight: LayoutMetrics.gridCardMinHeight, alignment: .topLeading)
            } else {
                HStack(spacing: 12) {
                    CoverPlate(
                        title: work.title,
                        author: work.authorLine,
                        coverURL: nil,
                        size: 48,
                        shape: .portrait
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(work.displayTitle).voxFont(LibraryScreenTypography.card, weight: .semibold).foregroundStyle(Palette.ink)
                        Text(work.authorLine).voxFont(LibraryScreenTypography.card).foregroundStyle(Palette.ink2)
                        Text(metadata)
                            .voxFont(LibraryScreenTypography.card, weight: .bold)
                            .foregroundStyle(Palette.brass)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Palette.ink3)
                }
                .padding(14)
            }
        case .aozoraBunko(let work):
            let metadata = "AOZORA BUNKO · JAPANESE TEXT"
            if LayoutMetrics.isPad {
                LargeBookCard(
                    title: work.displayTitle,
                    author: work.authorLine,
                    description: work.writingStyle.isEmpty ? nil : work.writingStyle,
                    coverURL: nil,
                    metadata: metadata,
                    accessory: .navigation,
                    style: .card,
                    descriptionLineLimit: 8
                )
                .frame(maxWidth: .infinity, minHeight: LayoutMetrics.gridCardMinHeight, alignment: .topLeading)
            } else {
                HStack(spacing: 12) {
                    CoverPlate(
                        title: work.title,
                        author: work.authorLine,
                        coverURL: nil,
                        size: 48,
                        shape: .portrait
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(work.displayTitle).voxFont(LibraryScreenTypography.card, weight: .semibold).foregroundStyle(Palette.ink)
                        Text(work.authorLine).voxFont(LibraryScreenTypography.card).foregroundStyle(Palette.ink2)
                        Text(metadata)
                            .voxFont(LibraryScreenTypography.card, weight: .bold)
                            .foregroundStyle(Palette.brass)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Palette.ink3)
                }
                .padding(14)
            }
        }
    }

    private func combinedAlternateLabel(_ candidate: MergedSearchCandidate) -> String {
        switch candidate {
        case .libriVox:
            String(localized: "LibriVox")
        case .readByAI:
            String(localized: "Read with AI")
        case .wolneLektury:
            "Wolne Lektury"
        case .liberLiber:
            "Liber Liber"
        case .litteratureAudio:
            "Litteratureaudio"
        case .aozoraBunko:
            "Aozora Bunko"
        case .projectBenYehuda:
            "Project Ben-Yehuda"
        case .kanripo:
            "Kanripo"
        case .ganjoor:
            "Ganjoor"
        case .perseus:
            "Perseus"
        }
    }

    private func openCombinedCandidate(_ candidate: MergedSearchCandidate) {
        switch candidate {
        case .libriVox(let result):
            Task { await presentResult(result) }
        case .readByAI(let book):
            selectedGutenbergBook = book
        case .wolneLektury(let book):
            selectedWolneBook = book
        case .liberLiber(let book):
            selectedLiberLiberBook = book
        case .litteratureAudio(let book):
            selectedLitteratureAudioBook = book
        case .aozoraBunko(let work):
            selectedAozoraWork = work
        case .projectBenYehuda(let work):
            selectedProjectBenYehudaWork = work
        case .kanripo(let work):
            selectedKanripoWork = work
        case .ganjoor(let poem):
            selectedGanjoorPoem = poem
        case .perseus(let work):
            selectedPerseusWork = work
        }
    }

    private var combinedLoadingSection: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(searchProgressLabel)
                .voxFont(LibraryScreenTypography.controls)
                .foregroundStyle(Palette.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .raisedSurface()
        .accessibilityIdentifier("discover.combined.loading")
    }

    private var gutenbergUnavailablePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Gutenberg catalog unavailable")
                .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                .foregroundStyle(Palette.ink)
            if let error = gutenbergIndex.lastRefreshError {
                Text(error)
                    .voxFont(LibraryScreenTypography.card)
                    .foregroundStyle(Palette.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                Task { await retryGutenbergCatalog() }
            } label: {
                Label("Retry catalog", systemImage: "arrow.clockwise")
                    .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                    .foregroundStyle(Palette.brass)
            }
            .buttonStyle(.plain)
            .disabled(gutenbergIndex.isRefreshing)
            .accessibilityIdentifier("discover.gutenberg.retry")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .raisedSurface()
        .accessibilityIdentifier("discover.gutenberg.unavailable")
    }

    private func wolneUnavailablePanel(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(sourceFilter == .wolneAudiobooks ? "Wolne audiobook catalog unavailable" : "Wolne book catalog unavailable")
                .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                .foregroundStyle(Palette.ink)
            Text(error)
                .voxFont(LibraryScreenTypography.card)
                .foregroundStyle(Palette.ink3)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Task { await retryWolneCatalog() }
            } label: {
                Label("Retry catalog", systemImage: "arrow.clockwise")
                    .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                    .foregroundStyle(Palette.brass)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("discover.wolne.retry")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .raisedSurface()
        .accessibilityIdentifier("discover.wolne.unavailable")
    }

    private func retryWolneCatalog() async {
        switch sourceFilter {
        case .wolneAudiobooks:
            await wolneLektury.loadAudiobooksIfNeeded(force: true)
        case .wolneText:
            await wolneLektury.loadBooksIfNeeded(force: true)
        default:
            await wolneLektury.loadIfNeeded(force: true)
        }
        if searchLifecycle.isCurrent(draft: catalogStore.query) {
            await runSearch()
        }
    }

    private func retryGutenbergCatalog() async {
        await gutenbergIndex.refreshIfNeeded(force: true)
        if searchLifecycle.isCurrent(draft: catalogStore.query) {
            await runSearch()
        }
    }

    private var gutenbergResultSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(title: "Project Gutenberg", usesThreeSizeTypography: true)
            if LayoutMetrics.isPad {
                LazyVGrid(columns: discoverColumns, spacing: 16) {
                    ForEach(gutenbergResults) { book in
                        gutenbergResultButton(book)
                    }
                    browseMoreRow(shown: gutenbergResults.count)
                }
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(gutenbergResults) { book in
                        gutenbergResultButton(book)
                    }
                    browseMoreRow(shown: gutenbergResults.count)
                }
                .raisedSurface()
            }
        }
    }

    @ViewBuilder
    private func gutenbergResultButton(_ book: GutenbergBook) -> some View {
        Button { selectedGutenbergBook = book } label: {
            if LayoutMetrics.isPad {
                LargeBookCard(
                    title: book.title,
                    author: book.authorLine,
                    description: book.subjects.isEmpty ? nil : book.subjects.prefix(3).joined(separator: ", "),
                    coverURL: book.coverURL,
                    metadata: "READ WITH AI · PROJECT GUTENBERG",
                    accessory: .navigation,
                    style: .card,
                    descriptionLineLimit: 8
                )
                .frame(maxWidth: .infinity, minHeight: LayoutMetrics.gridCardMinHeight, alignment: .topLeading)
            } else {
                HStack(spacing: 12) {
                    CoverPlate(
                        title: book.title,
                        author: book.authorLine,
                        coverURL: book.coverURL,
                        size: 48,
                        shape: .portrait
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(book.title).voxFont(LibraryScreenTypography.card, weight: .semibold).foregroundStyle(Palette.ink)
                        Text(book.authorLine).voxFont(LibraryScreenTypography.card).foregroundStyle(Palette.ink2)
                        Text("READ WITH AI · PROJECT GUTENBERG").voxFont(LibraryScreenTypography.card, weight: .bold).foregroundStyle(Palette.brass)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Palette.ink3)
                }.padding(14)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("discover.gutenberg.\(book.id)")
    }

    private var gutenbergLoadingSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(title: "Project Gutenberg", usesThreeSizeTypography: true)
            HStack(spacing: 12) {
                ProgressView()
                Text("Searching Project Gutenberg")
                    .voxFont(LibraryScreenTypography.controls)
                    .foregroundStyle(Palette.ink2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .raisedSurface()
            .accessibilityIdentifier("discover.gutenberg.loading")
        }
    }

    private func startOwnershipPreflight(for displayed: [InternetArchiveSearchResult]) {
        guard sourceFilter != .gutenberg, !displayed.isEmpty, catalogStore.catalogError == nil else { return }
        preflightTask?.cancel()
        let results = displayed
        let catalogStore = catalogStore
        let libraryStore = libraryStore
        preflightTask = Task {
            await catalogStore.reconcileLegacyOwnership(results: results, into: libraryStore)
        }
    }

    private func scopedQuery(_ text: String, includeCatalogScope: Bool = true) -> String {
        let escaped = text.replacingOccurrences(of: "\"", with: "")
        let scopeClause = includeCatalogScope ? " AND \(LibriVoxCatalogScope.query)" : ""

        switch searchScope {
        case .all:
            return text
        case .title:
            return "title:\"\(escaped)\"\(scopeClause)"
        case .author:
            return "creator:\"\(escaped)\"\(scopeClause)"
        case .narrator:
            return "(creator:\"\(escaped)\" OR description:\"\(escaped)\")\(scopeClause)"
        }
    }

    private func clearSearchAndRestoreBrowseState() {
        preflightTask?.cancel()
        preflightTask = nil
        searchLifecycle.reset()
        cancelSearchRequests()
        catalogStore.resetResultsForNavigation()
        catalogStore.query = ""
        searchScope = .all
        if sourceFilter == .collections, let selectedCollection {
            startCollectionLoad(selectedCollection, sort: collectionSort)
        } else if sourceFilter.listsBooksWithoutQuery {
            Task { await runSearch() }
        }
    }

    private func presentResult(_ result: InternetArchiveSearchResult) async {
        // Push immediately; CatalogBookDestinationView performs the metadata
        // import after navigation so the tap has instant visual feedback.
        selectedCatalogResult = CatalogResultRoute(result: result)
    }

    private var selectedCollectionIDs: Set<String> {
        AppPreferencesStore.decodeCollectionIDs(selectedCollectionIDsRaw)
    }

    private var selectedLanguages: Set<String> {
        AppPreferencesStore.decodeLanguages(selectedLanguagesRaw)
    }

    private var wolneEnabled: Bool {
        WolneLekturySource.isEnabled(for: selectedLanguages)
    }

    private var liberLiberEnabled: Bool {
        LiberLiberSource.isEnabled(for: selectedLanguages)
    }

    private var litteratureAudioEnabled: Bool {
        LitteratureAudioSource.isEnabled(for: selectedLanguages)
    }

    private var aozoraEnabled: Bool {
        AozoraBunkoSource.isEnabled(for: selectedLanguages)
    }

    private var projectBenYehudaEnabled: Bool {
        ProjectBenYehudaSource.isEnabled(for: selectedLanguages)
    }

    private var kanripoEnabled: Bool {
        KanripoSource.isEnabled(for: selectedLanguages)
    }

    private var ganjoorEnabled: Bool {
        GanjoorSource.isEnabled(for: selectedLanguages)
    }

    private var perseusEnabled: Bool {
        PerseusSource.isEnabled(for: selectedLanguages)
    }

    private var discoverErrorMessage: String {
        catalogStore.catalogError ?? libraryStore.importError ?? ""
    }

    private func clearDiscoverErrors() {
        catalogStore.catalogError = nil
        libraryStore.importError = nil
    }

    private func collectionInfoSheet(_ collection: IACollection) -> some View {
        CollectionInfoSheet(
            collection: collection,
            resolvedCoverURL: coverStore.coverURL(for: collection),
            approximateCount: coverStore.count(for: collection)
        )
    }
}

private enum DiscoverSearchScope: Hashable {
    case all
    case title
    case author
    case narrator
}

private struct ExploreCollectionCard: View {
    var collection: IACollection
    var previews: [CollectionBookPreview]
    var resolvedCoverURL: URL?
    var approximateCount: Int?
    var isSelected: Bool
    var isLoading: Bool
    var onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    CollectionFan(books: fanBooks)
                    Spacer()
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(collection.title).voxFont(LibraryScreenTypography.card, weight: .semibold).foregroundStyle(Palette.ink)
                    Spacer(minLength: 4)
                }
                Text(collection.description).voxFont(LibraryScreenTypography.card).foregroundStyle(Palette.ink3).lineLimit(2)
                if let caption = approximateCountCaption { Text(caption).voxFont(LibraryScreenTypography.card, weight: .semibold).foregroundStyle(Palette.ink2) }
            }
            .padding(14)
            // The visual surface is the control. Keep the complete card in
            // the button's hit shape so taps on its title, description,
            // count, and empty artwork space all open the collection.
            // Give the Button label the full visual card bounds. A frame on
            // the Button itself changes layout, but does not reliably expand
            // the label's hit target into otherwise empty card space.
            .frame(maxWidth: .infinity, minHeight: 196, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("discover.collection.\(collection.id)")
        .frame(maxWidth: .infinity)
        .frame(minHeight: 196)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .raisedSurface()
        .overlay(alignment: .topTrailing) {
            if collection.isCurated { curatedBadge }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isSelected ? Palette.brass : .clear, lineWidth: 2)
        }
        .overlay {
            if isLoading {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Palette.bg.opacity(0.72))
                ProgressView()
                    .tint(Palette.brass)
                    .scaleEffect(1.15)
                    .accessibilityLabel("Loading collection")
            }
        }
    }

    /// The resolver returns the most popular books first. CollectionFan draws
    /// its plates back-to-front, so reverse the three previews before drawing
    /// them to put the most popular title on the front/top plate.
    private var fanBooks: [(title: String, author: String?)] {
        let books = Array(previews.prefix(3).reversed())
        return (0..<3).map { index in
            guard books.indices.contains(index) else { return (collection.title, nil) }
            let book = books[index]
            let author = book.author.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized = author.lowercased().replacingOccurrences(of: "  ", with: " ")
            let isPlaceholder = normalized.isEmpty
                || normalized == "unknown"
                || normalized == "unknown author"
                || normalized == "uknown"
                || normalized == "uknown author"
            return (book.title, isPlaceholder ? nil : author)
        }
    }

    private var curatedBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: "rosette")
                .voxFont(LibraryScreenTypography.card, weight: .bold)
            Text("CURATED")
                .voxFont(LibraryScreenTypography.card, weight: .bold)
        }
        .foregroundStyle(Palette.onBrass)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Palette.brass)
        .cornerRadius(4)
        .padding(6)
        .accessibilityElement()
        .accessibilityLabel("Curated collection")
        .accessibilityIdentifier("collection.curatedBadge")
    }

    private var approximateCountCaption: String? {
        guard let count = approximateCount, count > 0 else { return nil }
        if collection.isCurated {
            let formatted = Self.formatter.string(from: NSNumber(value: count)) ?? "\(count)"
            return String(localized: "\(formatted) books")
        }
        let rounded = Self.roundedToTwoSignificantFigures(count)
        let formatted = Self.formatter.string(from: NSNumber(value: rounded)) ?? "\(rounded)"
        return String(localized: "\(formatted)+ books")
    }

    private static let formatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        return formatter
    }()

    private static func roundedToTwoSignificantFigures(_ value: Int) -> Int {
        guard value >= 100 else { return value }
        let digits = Int(floor(log10(Double(value)))) + 1
        let factor = Int(pow(10.0, Double(digits - 2)))
        return Int((Double(value) / Double(factor)).rounded()) * factor
    }
}

/// Quick access to the same book-language selection used by Settings. The
/// draft is committed on Done so toggling several languages does not fire a
/// network search for every chip.
private struct FindLanguagesSheet: View {
    let onApply: (Set<String>) -> Void
    @State private var selection: Set<String>
    @Environment(\.dismiss) private var dismiss

    init(current: Set<String>, onApply: @escaping (Set<String>) -> Void) {
        self.onApply = onApply
        _selection = State(initialValue: current)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Choose the book languages Find may search. This is the same saved language setting as Settings > Languages; leaving every language off searches all of them.")
                        .voxFont(.footnote)
                        .foregroundStyle(Palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)

                    LanguageFilterPicker(selection: $selection)

                    Text("Read with AI still uses each book's own language for its voice, even when that language is not enabled here.")
                        .voxFont(.caption)
                        .foregroundStyle(Palette.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
            }
            .background(VoxglassBackground())
            .navigationTitle("Find Languages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        onApply(selection)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("discover.languagesSheet")
    }
}

private struct CollectionInfoSheet: View {
    let collection: IACollection
    let resolvedCoverURL: URL?
    let approximateCount: Int?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    CollectionArtworkView(
                        title: collection.title,
                        systemImage: collection.systemImage,
                        assetName: collection.assetName,
                        remoteImageURL: resolvedCoverURL
                    )
                    .frame(height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    Text(collection.title)
                        .voxFont(.title2, weight: .heavy)
                        .foregroundStyle(Palette.ink)
                    if let approximateCount, approximateCount > 0 {
                        Text("Approximately \(approximateCount.formatted()) books")
                            .voxFont(.footnote, weight: .semibold)
                            .foregroundStyle(Palette.brass)
                    }
                    if !collection.summaryLine.isEmpty {
                        Text(collection.summaryLine)
                            .voxFont(.subheadline, weight: .semibold)
                            .foregroundStyle(Palette.ink2)
                    }
                    Text(collection.description)
                        .voxFont(.subheadline)
                        .foregroundStyle(Palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(18)
            }
            .background(VoxglassBackground())
            .navigationTitle("Collection info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// Single navigation value for a tapped catalog result so the destination
/// can never receive a stale or nil result.
private struct CatalogResultRoute: Identifiable, Hashable {
    let result: InternetArchiveSearchResult
    var id: String { result.identifier }
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) } // hash-exempt: Hashable identity, not a visual hash
}
