import SwiftUI
import UniformTypeIdentifiers
import VoxglassCore

struct BookPageView: View {
    @Environment(PlaybackCoordinator.self) private var playback
    @EnvironmentObject private var libraryStore: LibraryStore
    @EnvironmentObject private var offlineManager: OfflineDownloadManager
    @EnvironmentObject private var phoneAudioRelay: PhoneAudioRelay
    @Environment(\.voxglassZoomNamespace) private var zoomNamespace
    @Environment(\.dismiss) private var dismiss
    var book: BookWithChapters?
    @Binding var showingNowPlaying: Bool
    var presentationContext: BookPagePresentationContext = .pushedDetail
    @State private var showingEQ = false
    @State private var showingBookmarks = false
    @State private var showingOverflow = false
    @State private var showingBookDetails = false
    @State private var showingChapters = false
    @State private var showCellularPrompt = false
    @State private var showRemoveConfirm = false
    @State private var showRemoveOfflineConfirm = false
    @State private var showingPlaylistPicker = false
    @State private var genre: LibriVoxBrowseCategory?
    @State private var userToggleCount = 0
    @State private var skipBackCount = 0
    @State private var skipForwardCount = 0
    @State private var isDescriptionExpanded = false
    @State private var ambientPalette = ArtworkPalette(
        dominant: PlateRGB(red: 0.16, green: 0.12, blue: 0.08),
        vivid: PlateRGB(red: 0.32, green: 0.20, blue: 0.08),
        deep: PlateRGB(red: 0.04, green: 0.03, blue: 0.02)
    )
    @State private var showCompactHeader = false
    /// Chapter titles are parsed with an O(n²) grouping pass. Cache the
    /// result per book instead of rebuilding it on every 1 Hz playback tick or
    /// scroll-driven body update.
    @State private var displayTitles: [UUID: ChapterDisplayTitle] = [:]
    @State private var readWithAIVoiceLabel = ""
    @State private var missingReadWithAIVoiceLanguage: String?
    @State private var showingReadWithAIVoice = false
    @State private var toastMessage: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var showingReselect = false
    @State private var showingReconnect = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(RecentlyViewedBooksStore.key) private var recentlyViewedRaw = ""
    @AppStorage(AppPreferencesStore.Keys.readWithAIVoiceIdentifier) private var selectedReadWithAIVoiceIdentifier = ""

    private var resolved: BookWithChapters? {
        if let book { return libraryStore.book(withID: book.book.id) ?? book }
        guard let s = playback.currentSession else { return nil }
        return libraryStore.book(withID: s.book.id) ?? BookWithChapters(book: s.book, chapters: s.chapters)
    }

    private var isActiveSession: Bool {
        guard let resolved else { return false }
        return playback.currentSession?.book.id == resolved.book.id
    }

    private var offlineState: OfflineState {
        guard let resolved else { return .notCached }
        return offlineManager.state(for: resolved.book.id)
    }

    var body: some View {
        ZStack {
            ArtworkAmbientBackground(palette: ambientPalette)
                .ignoresSafeArea()

            if let resolved {
                NavigationStack {
                    VStack(spacing: 0) {
                        GeometryReader { viewport in
                            ScrollView(showsIndicators: false) {
                                VStack(spacing: 0) {
                                    Spacer().frame(height: resolved.book.isPending ? 8 : 16)
                                    coverSection(
                                        resolved,
                                        availableWidth: max(0, viewport.size.width - 48),
                                        availableHeight: viewport.size.height
                                    )
                                    Spacer().frame(height: resolved.book.isPending ? 12 : 22)
                                    metadataSection(resolved)
                                    if presentationContext != .nowPlayingSheet {
                                        libraryAction(resolved)
                                        chipRow(resolved)
                                    }
                                    Spacer(minLength: resolved.book.isPending ? 8 : 16)
                                    // A pending catalog/Read with AI preview is still a
                                    // playable book. Hiding playback and chapters here
                                    // left the Preview sheet with metadata only.
                                    VStack(spacing: 0) {
                                        scrubber(resolved)
                                        transportControls(resolved)
                                    }
                                    if resolved.book.isPending,
                                       presentationContext == .nowPlayingSheet {
                                        addToMyBooksButton
                                            .padding(.top, 15)
                                    }
                                    if presentationContext != .nowPlayingSheet {
                                        aboutSection(resolved)
                                    }
                                    if presentationContext != .nowPlayingSheet {
                                        discoveryLinks(resolved)
                                    }
                                }
                                .padding(.horizontal, 24)
                                .padding(.bottom, 20)
                                .frame(minHeight: viewport.size.height)
                            }
                            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                                geometry.contentOffset.y + geometry.contentInsets.top
                            } action: { _, offset in
                                let shouldShow = offset > 320
                                guard showCompactHeader != shouldShow else { return }
                                showCompactHeader = shouldShow
                            }
                        }
                    }
                    .navigationTitle(
                        presentationContext == .nowPlayingSheet ? String(localized: "Book")
                        : resolved.book.isPending ? String(localized: "Preview")
                        : resolved.book.title
                    )
                    .navigationBarTitleDisplayMode(.inline)
                    .navigationBarBackButtonHidden(presentationContext == .nowPlayingSheet)
                    .toolbar {
                        ToolbarItemGroup(placement: .topBarLeading) {
                            Button { showingBookDetails = true } label: {
                                Image(systemName: "book")
                            }
                            .accessibilityLabel("Book Details")
                            .accessibilityIdentifier("nowplaying.info")
                            Button { showingChapters = true } label: {
                                Image(systemName: "list.bullet")
                            }
                            .accessibilityLabel("Chapters")
                            .accessibilityIdentifier("nowplaying.chapters")
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button { showingOverflow = true } label: {
                                Image(systemName: "ellipsis")
                            }
                            .accessibilityLabel("Actions")
                            .accessibilityIdentifier("nowplaying.more")
                        }
                    }
                    .overlay(alignment: .top) {
                        if showCompactHeader {
                            compactHeader(resolved)
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }
                    }
                }
                .task(id: resolved.book.id) {
                    await loadGenre(for: resolved)
                }
                .task(id: resolved.book.id) {
                    await libraryStore.hydrateDurationsIfNeeded(for: resolved.book.id)
                }
                .task(id: resolved.book.id) {
                    let chapters = resolved.chapters
                    let parsed = await Task.detached(priority: .utility) {
                        ChapterDisplayTitles.make(for: chapters)
                    }.value
                    guard !Task.isCancelled else { return }
                    displayTitles = parsed
                    refreshReadWithAIVoiceLabel(for: resolved)
                }
                .onChange(of: selectedReadWithAIVoiceIdentifier) { _, _ in
                    refreshReadWithAIVoiceLabel(for: resolved)
                }
                .task(id: resolved.book.coverURL) {
                    await loadAmbientPalette(for: resolved.book.coverURL)
                }
                .onAppear {
                    recentlyViewedRaw = RecentlyViewedBooksStore.recording(
                        bookID: resolved.book.id,
                        in: recentlyViewedRaw
                    )
                }
            } else {
                ContentUnavailableView("Nothing Playing", systemImage: "headphones")
                .foregroundStyle(Palette.ink)
            }
        }
        .overlay(alignment: .bottom) { toastOverlay }
        .animation(Motion.standard, value: toastMessage)
        .onAppear {
            #if DEBUG
            if presentationContext == .nowPlayingSheet,
               ScreenshotReadiness.matches(bookTitle: resolved?.book.title,
                                           expected: ScreenshotAutomation.nowPlayingTitle) {
                ScreenshotAutomation.writeNowPlayingReadyMarker()
            }
            #endif
        }
        // The artwork-immersive background now follows the system appearance;
        // text and controls use the dynamic palette instead of forced white.
        .navigationBarBackButtonHidden(presentationContext == .nowPlayingSheet)
        .sheet(isPresented: $showingEQ) {
            NavigationStack {
                EQView()
                    .environment(playback)
            }
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingBookmarks) {
            NavigationStack {
                BookmarksView()
                    .environment(playback)
                    .environmentObject(libraryStore)
            }
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingChapters) {
            if let resolved {
                NavigationStack {
                    ChaptersView(book: resolved, showingNowPlaying: $showingNowPlaying)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { showingChapters = false }
                            }
                        }
                }
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showingBookDetails) {
            bookOptionsSheet(audioOnly: false)
        }
        .sheet(isPresented: $showingOverflow) {
            bookOptionsSheet(audioOnly: true)
        }
        .sheet(isPresented: $showingReadWithAIVoice) {
            if let bookID = resolved?.book.id {
                NavigationStack {
                    ReadWithAIVoicePicker(bookID: bookID) { preference in
                        playback.selectReadWithAIVoice(preference, for: bookID)
                    }
                }
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showingPlaylistPicker) {
            NavigationStack {
                AddToPlaylistSheet(bookID: resolved?.book.id ?? UUID())
            }
            .presentationDragIndicator(.visible)
        }
        .confirmationDialog(
            "You're on cellular data",
            isPresented: $showCellularPrompt,
            titleVisibility: .visible
        ) {
            Button("Cache now on cellular") {
                Task { await startOffline(allowCellular: true) }
            }
            Button("Wait for Wi-Fi", role: .cancel) {}
        } message: {
            Text("Caching a whole book can use significant cellular data.")
        }
        .alert("Playback Interrupted", isPresented: playbackErrorBinding) {
            if let failure = playbackFailure, failure.isRetryable {
                Button("Try Again") {
                    playback.playbackError = nil
                    playback.retryPlayback()
                }
            }
            if let failure = playbackFailure, failure.needsReconnect {
                Button("Reconnect Audio") {
                    playback.playbackError = nil
                    showingReconnect = true
                }
            }
            if let failure = playbackFailure, failure.needsReselect {
                Button("Reselect Folder or File") {
                    playback.playbackError = nil
                    showingReselect = true
                }
            }
            Button("OK", role: .cancel) {
                playback.playbackError = nil
            }
        } message: {
            Text(playback.playbackErrorMessage ?? "")
        }
        .alert("Install a Voice", isPresented: missingReadWithAIVoiceBinding) {
            Button("OK", role: .cancel) { missingReadWithAIVoiceLanguage = nil }
        } message: {
            Text("Read with AI needs an installed \(missingVoiceLanguageName) voice. Open iPhone Settings > Accessibility > Read & Speak > System Voice, choose \(missingVoiceLanguageName), download a voice, then return to Voxglass.")
        }
        .sheet(isPresented: $showingReconnect) {
            if let resolved {
                ReconnectAudioSheet(book: resolved)
                    .environment(playback)
                    .environmentObject(libraryStore)
            }
        }
        .fileImporter(isPresented: $showingReselect, allowedContentTypes: [.folder, .audio]) { result in
            guard case .success(let url) = result else { return }
            Task { await repairLocalAccess(selected: url) }
        }
        .confirmationDialog(
            "Remove the offline copy?",
            isPresented: $showRemoveOfflineConfirm,
            titleVisibility: .visible
        ) {
            Button("Remove offline copy", role: .destructive) {
                Task {
                    guard let book = resolved else { return }
                    await offlineManager.removeOffline(book: book)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The book stays in My Books; only its cached audio is freed.")
        }
        .confirmationDialog(
            resolved.map { "Remove \"\($0.book.title)\" from My Books?" } ?? "",
            isPresented: $showRemoveConfirm,
            titleVisibility: .visible
        ) {
            Button("Remove from My Books", role: .destructive) {
                Task {
                    guard let book = resolved else { return }
                    await libraryStore.delete(book: book)
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes the book and its cached audio from this device.")
        }
    }

    private var playbackErrorBinding: Binding<Bool> {
        Binding {
            playback.playbackError != nil
        } set: { isPresented in
            if !isPresented { playback.playbackError = nil }
        }
    }

    private func repairLocalAccess(selected url: URL) async {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        await libraryStore.repairLocalAccess(selected: url)
        guard let session = playback.currentSession,
              let fresh = libraryStore.book(withID: session.book.id) else { return }
        let chapter = fresh.chapters.first { $0.id == session.chapter.id }
        playback.selectAndPlay(fresh, chapter: chapter ?? session.chapter)
    }

    private var playbackFailure: PlaybackFailure? {
        guard case .failed(let failure) = playback.playbackPhase else { return nil }
        return failure
    }

    @ViewBuilder
    private func libraryAction(_ resolved: BookWithChapters) -> some View {
        if resolved.book.isPending {
            addToMyBooksButton
                .padding(.top, 8)
        }
    }

    private var addToMyBooksButton: some View {
        Button {
            addToMyBooks()
        } label: {
            Label("Add to My Books", systemImage: "plus")
                .voxFont(.subheadline, weight: .bold)
                .foregroundStyle(Color(hex: 0x241605))
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .fill(Palette.brass)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .stroke(Palette.ink.opacity(0.14), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("bookpage.addToLibrary")
    }

    /// Converts the pending preview into the owned Book page in place. The
    /// playback coordinator owns the session, so an active preview keeps
    /// playing at the same chapter/time while the title and Add button update.
    /// If a refresh ever tears the session down, restore the captured point.
    private func addToMyBooks() {
        guard let resolved else { return }
        let bookID = resolved.book.id
        let session = playback.currentSession
        let sameBookSession = session?.book.id == bookID
        let chapter = sameBookSession ? session?.chapter : nil
        let position = sameBookSession ? playback.playhead : nil
        let wasPlaying = sameBookSession
            && (session?.isPlaying == true || playback.playbackPhase == .playing)

        Task {
            await libraryStore.confirmAddToLibrary(bookID)
            if sameBookSession,
               playback.currentSession?.book.id != bookID,
               let fresh = libraryStore.book(withID: bookID),
               let chapter {
                await playback.present(fresh, chapter: chapter)
                if let position { await playback.seek(to: position) }
                if wasPlaying { playback.togglePlayPause() }
            }
            showToast(String(localized: "Book added to My Books"))
        }
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        withAnimation(Motion.standard) { toastMessage = message }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.standard) { toastMessage = nil }
        }
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let toastMessage {
            Text(toastMessage)
                .voxFont(.subheadline, weight: .semibold)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().stroke(Palette.hairline, lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
                .padding(.horizontal, 24)
                .padding(.bottom, 28)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .accessibilityIdentifier("bookpage.toast")
        }
    }

    private func coverSection(
        _ resolved: BookWithChapters,
        availableWidth: CGFloat,
        availableHeight: CGFloat
    ) -> some View {
        // The Now Playing cover was too small to read on both phone and iPad.
        // Aim for twice the old plate size, capped by the actual sheet width so
        // the cover still fits without horizontal scrolling. On a phone Now
        // Playing sheet, also cap by height so a long title/narrator block
        // cannot push the scrubber and transport below the fold.
        let base: CGFloat = isActiveSession ? 236 : 210
        let widthCap = min(max(availableWidth, 160), base * 2)
        let heightCap = presentationContext == .nowPlayingSheet && availableWidth < 600
            ? max(160, availableHeight * 0.38)
            : base * 2
        let target = min(widthCap, heightCap)
        let size: CGFloat = dynamicTypeSize >= .accessibility2 ? min(target, 240) : target
        return ZStack(alignment: .bottomLeading) {
            coverArtwork(resolved, size: size)
                .shadow(color: .black.opacity(0.55), radius: 24, y: 0)

            if !isActiveSession {
                ProgressRing(progress: progressFor(resolved))
                    .offset(x: 6, y: 6)
                    .frame(width: 44, height: 44, alignment: .bottomTrailing)
            }
        }
        .frame(width: size, height: size)
        .accessibilityIdentifier("nowplaying.cover")
    }

    private func compactHeader(_ resolved: BookWithChapters) -> some View {
        HStack(spacing: 10) {
            CoverPlate(title: resolved.book.title, author: resolved.book.displayAuthorLine, coverURL: resolved.book.coverURL, size: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text(resolved.book.title).voxType(.body)
                Text("\(Int((progressFor(resolved) * 100).rounded()))% · \(TimeFormatting.compactDuration(bookRemaining(for: resolved) ?? 0)) left")
                    .voxType(.timecode)
                    .foregroundStyle(Palette.ink2)
            }
            Spacer(minLength: 4)
            if let session = playback.currentSession, session.book.id == resolved.book.id {
                Button { playback.togglePlayPause() } label: {
                    Image(systemName: session.isPlaying ? "pause.fill" : "play.fill")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(session.isPlaying ? "Pause" : "Play") // l10n-exempt: state-dependent accessibility or status copy
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .glassEffect(.regular, in: .capsule)
        .accessibilityIdentifier("nowplaying.compactHeader")
        .padding(.horizontal, 12)
    }

    private func loadAmbientPalette(for url: URL?) async {
        guard let url else { return }
        let image: UIImage?
        if let cached = ArtworkService.shared.cachedImage(for: url) {
            image = cached
        } else {
            image = await ArtworkService.shared.image(for: url)
        }
        guard let image else { return }
        ambientPalette = ArtworkPaletteProvider.shared.palette(for: image, url: url)
    }

    @ViewBuilder
    private func coverArtwork(_ resolved: BookWithChapters, size: CGFloat) -> some View {
        let plate = CoverPlate(title: resolved.book.title, author: resolved.book.displayAuthorLine, coverURL: resolved.book.coverURL, size: size)
        if let zoomNamespace {
            plate.matchedGeometryEffect(id: "book.cover.\(resolved.book.id.uuidString)", in: zoomNamespace)
        } else {
            plate
        }
    }

    private func progressFor(_ resolved: BookWithChapters) -> Double {
        guard let progress = libraryStore.progressByBook[resolved.book.id],
              let totalDuration = resolved.totalDuration, totalDuration > 0 else { return 0 }
        return progress.lastPosition / totalDuration
    }

    /// Remaining time for the book this page is showing — never another
    /// book's session. Mirrors `progressFor`'s per-book source of truth.
    private func bookRemaining(for resolved: BookWithChapters) -> TimeInterval? {
        if let session = playback.currentSession,
           session.book.id == resolved.book.id,
           let remaining = session.bookRemaining {
            return remaining
        }
        // Durations can arrive after playback.present() (duration hydration
        // updates the library copy). Fall back to that copy instead of keeping
        // "remaining" blank forever.
        guard let total = resolved.totalDuration else { return nil }
        let saved = libraryStore.progressByBook[resolved.book.id]?.lastPosition ?? 0
        return max(total - saved, 0)
    }

    private func resumeChapterTitle(for resolved: BookWithChapters) -> String? {
        guard let progress = libraryStore.progressByBook[resolved.book.id],
              !progress.isFinished else { return nil }
        var accumulated: TimeInterval = 0
        for ch in resolved.chapters {
            guard let dur = ch.duration else { return nil }
            if accumulated + dur > progress.lastPosition {
                return ch.title
            }
            accumulated += dur
        }
        return nil
    }

    private func metadataSection(_ resolved: BookWithChapters) -> some View {
        VStack(spacing: 6) {
            Text(resolved.book.title)
                .voxFont(.body, weight: .bold)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.72)
                .foregroundStyle(Palette.ink)

            authorLinks(resolved)

            if libraryStore.source(for: resolved.book)?.kind == .readWithAI {
                HStack(spacing: 6) {
                    Text("Read by AI ‘\(readWithAIVoiceDisplayName(for: resolved.book.id))’")
                        .voxFont(.footnote)
                        .foregroundStyle(Palette.brass)
                    Button {
                        showingReadWithAIVoice = true
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .voxFont(.caption2, weight: .bold)
                            .foregroundStyle(Palette.brass)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Palette.hairline))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Change AI voice")
                    .accessibilityIdentifier("nowplaying.changeAIVoice")
                }
            } else if presentationContext == .nowPlayingSheet {
                nowPlayingNarratorLine(resolved)
            } else if let narratorLine = resolved.book.narratorLine {
                narratorsLink(resolved, narratorLine: narratorLine)
            }

            if presentationContext != .nowPlayingSheet {
                if resolved.narrationKind == .solo {
                    Text("Single narrator")
                        .voxFont(.footnote)
                        .foregroundStyle(Palette.brass)
                }
            }
            chapterLine(resolved)
        }
        .padding(.horizontal, 16)
        .accessibilityIdentifier("nowplaying.title")
    }

    private func authorLinks(_ resolved: BookWithChapters) -> some View {
        VStack(alignment: .center, spacing: 2) {
            ForEach(resolved.book.authors.filter { !isPlaceholderAuthor($0) }, id: \.self) { author in
                NavigationLink {
                    AuthorDetailView(authorName: author, showingNowPlaying: $showingNowPlaying)
                } label: {
                    Text(author)
                        .voxFont(.subheadline)
                        .foregroundStyle(Palette.brass)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func isPlaceholderAuthor(_ value: String) -> Bool {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized.isEmpty
            || normalized == "unknown"
            || normalized == "unknown author"
            || normalized == "uknown author"
            || normalized == "uknown"
    }

    /// The Now Playing sheet keeps one compact narrator row. Ganjoor chapters
    /// each name their own reciter; listing every reciter in the book made the
    /// metadata block several lines tall and pushed the transport off-screen.
    @ViewBuilder
    private func nowPlayingNarratorLine(_ resolved: BookWithChapters) -> some View {
        if let line = nowPlayingNarratorText(resolved) {
            Text(line)
                .voxFont(.footnote)
                .foregroundStyle(Palette.brass)
                .lineLimit(1)
                .truncationMode(.tail)
                .multilineTextAlignment(.center)
        }
    }

    private func nowPlayingNarratorText(_ resolved: BookWithChapters) -> String? {
        if isActiveSession, let session = playback.currentSession {
            let names = session.chapter.narrators
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if !names.isEmpty {
                return String(localized: "Read by \(names.joined(separator: ", "))")
            }
        }
        return resolved.book.narratorLine
    }

    private func narratorsLink(_ resolved: BookWithChapters, narratorLine: String) -> some View {
        Group {
            if let narrator = resolved.book.narrators.first,
               narrator != "Unknown author",
               !narrator.isEmpty {
                NavigationLink {
                    NarratorDetailView(narratorName: narrator, showingNowPlaying: $showingNowPlaying)
                } label: {
                    Text(narratorLine)
                        .voxFont(.footnote)
                        .foregroundStyle(Palette.brass)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                .buttonStyle(.plain)
            } else {
                Text(narratorLine)
                    .voxFont(.footnote)
                    .foregroundStyle(Palette.ink3)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        }
    }

    @ViewBuilder
    private func chapterLine(_ resolved: BookWithChapters) -> some View {
        if isActiveSession, let session = playback.currentSession {
            let display = displayTitles[session.chapter.id]
            VStack(spacing: 2) {
                Text(display?.compactLine ?? session.chapter.title)
                    .voxFont(presentationContext == .nowPlayingSheet ? .footnote : .caption)
                    .foregroundStyle(Palette.ink3)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .contentTransition(.opacity)
                    .accessibilityIdentifier("nowplaying.chapter")
                // The Now Playing sheet already names this chapter's narrator.
                if presentationContext != .nowPlayingSheet,
                   let narratorLine = NarratorDisplay.chapterLine(chapter: session.chapter, bookNarrators: resolved.book.narrators) {
                    Text(narratorLine)
                        .voxFont(.caption2)
                        .foregroundStyle(Palette.ink3.opacity(0.8))
                }
            }
        } else if let resumeChapter = resumeChapterTitle(for: resolved) {
            Text("Resume · \(resumeChapter)")
                .voxFont(.caption)
                .foregroundStyle(Palette.ink3)
        } else if presentationContext != .nowPlayingSheet {
            Text("\(resolved.chapters.count) chapters")
                .voxFont(.caption)
                .foregroundStyle(Palette.ink3)
        }
    }

    private func chipRow(_ resolved: BookWithChapters) -> some View {
        HStack(spacing: 6) {
            if let genre {
                Text(genre.title)
                    .voxFont(.caption2, weight: .semibold)
                    .foregroundStyle(Palette.brass)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Palette.hairline))
                    .accessibilityLabel("Genre: \(genre.title)")
            }

            Text("\(resolved.chapters.count) chapters")
                .voxFont(.caption2, weight: .semibold)
                .foregroundStyle(Palette.ink2)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Capsule().fill(Palette.hairline))

            if offlineState == .cached {
                Text("Available offline")
                    .voxFont(.caption2, weight: .semibold)
                    .foregroundStyle(Palette.brass)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Palette.hairline))
            } else if libraryStore.source(for: resolved.book)?.title == "Aozora Bunko" {
                Text("Public domain in Japan")
                    .voxFont(.caption2, weight: .semibold)
                    .foregroundStyle(Palette.ink2)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Palette.hairline))
            } else if libraryStore.source(for: resolved.book)?.title == "Project Ben-Yehuda" {
                Text("Public domain in Israel")
                    .voxFont(.caption2, weight: .semibold)
                    .foregroundStyle(Palette.ink2)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Palette.hairline))
            } else if libraryStore.source(for: resolved.book)?.title == "Kanripo"
                || libraryStore.source(for: resolved.book)?.title == "Perseus"
                || libraryStore.source(for: resolved.book)?.title == "First1KGreek" {
                Text("CC BY-SA edition")
                    .voxFont(.caption2, weight: .semibold)
                    .foregroundStyle(Palette.ink2)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Palette.hairline))
            } else if libraryStore.source(for: resolved.book)?.title == "Ganjoor" {
                Text("Free recitation")
                    .voxFont(.caption2, weight: .semibold)
                    .foregroundStyle(Palette.ink2)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Palette.hairline))
            } else {
                Text("Public domain")
                    .voxFont(.caption2, weight: .semibold)
                    .foregroundStyle(Palette.ink2)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Palette.hairline))
            }
        }
        .padding(.top, 9)
    }

    private func scrubber(_ resolved: BookWithChapters) -> some View {
        let session = playback.currentSession
        let isActive = session?.book.id == resolved.book.id
        let savedProgress = libraryStore.progressByBook[resolved.book.id]

        let chapterFallbackPosition: TimeInterval
        let chapterFallbackDuration: TimeInterval
        let elapsedBeforeChapter: TimeInterval

        if let session, session.book.id == resolved.book.id {
            let libraryDuration = resolved.chapters
                .first(where: { $0.id == session.chapter.id })?
                .duration
            chapterFallbackPosition = session.position
            chapterFallbackDuration = session.chapter.duration
                ?? session.duration
                ?? libraryDuration
                ?? 1
            elapsedBeforeChapter = session.elapsedBeforeCurrentChapter
        } else {
            // For inactive books, derive chapter-relative values from saved progress
            let savedPos = savedProgress?.lastPosition ?? 0
            let sorted = resolved.chapters.naturallySorted()
            var accumulator: TimeInterval = 0
            var foundChapter = sorted.first
            var foundElapsed: TimeInterval = 0
            for ch in sorted {
                guard let dur = ch.duration else { break }
                if accumulator + dur > savedPos {
                    foundChapter = ch
                    foundElapsed = accumulator
                    break
                }
                accumulator += dur
            }
            chapterFallbackPosition = max(0, savedPos - foundElapsed)
            chapterFallbackDuration = foundChapter?.duration ?? sorted.first?.duration ?? 1
            elapsedBeforeChapter = foundElapsed
        }

        return ScrubberView(
            isActiveBook: isActive,
            chapterFallbackPosition: chapterFallbackPosition,
            chapterFallbackDuration: chapterFallbackDuration,
            elapsedBeforeChapter: elapsedBeforeChapter,
            // Only reuse the live session's duration when the session is the
            // SAME book. Previously any existing session supplied the total,
            // so opening an inactive book (e.g. from Jump Back In) while a
            // longer book kept playing reported that other book's length —
            // live report: The Two Gentlemen of Verona (2 hr) showed
            // "23 hr, 57 min left in book".
            totalBookDuration: (session?.book.id == resolved.book.id ? session?.totalBookDuration : nil)
                ?? resolved.totalDuration,
            topPadding: resolved.book.isPending ? 8 : 20,
            onSeekChapterPosition: { target in
                Task { await playback.seek(to: target) }
            }
        )
    }

    private func transportControls(_ resolved: BookWithChapters) -> some View {
        let controls = HStack(spacing: 0) {
            Spacer(minLength: 0)

            Button {
                skipBackCount += 1
                let configured = UserDefaults.standard.object(forKey: AppPreferencesStore.Keys.skipBackInterval) != nil
                    ? UserDefaults.standard.integer(forKey: AppPreferencesStore.Keys.skipBackInterval) : 15
                Task { await playback.skip(by: -TimeInterval(configured)) }
            } label: {
                let configured = UserDefaults.standard.object(forKey: AppPreferencesStore.Keys.skipBackInterval) != nil
                    ? UserDefaults.standard.integer(forKey: AppPreferencesStore.Keys.skipBackInterval) : 15
                Image(systemName: SkipSymbol.back(configured))
                    .voxFont(.title3)
                    .foregroundStyle(Palette.ink)
                    .frame(width: 52, height: 52)
                    .raisedSurface()
                    .symbolEffect(.bounce.byLayer, value: skipBackCount)
            }
            .opacity(isActiveSession ? 1 : 0.42)
            .allowsHitTesting(isActiveSession)
            .accessibilityLabel("Back \(UserDefaults.standard.object(forKey: AppPreferencesStore.Keys.skipBackInterval) != nil ? UserDefaults.standard.integer(forKey: AppPreferencesStore.Keys.skipBackInterval) : 15) seconds")
            .accessibilityIdentifier("nowplaying.skipBack")
            .sensoryFeedback(.impact(flexibility: .soft), trigger: skipBackCount)

            Spacer(minLength: 0)

            if isActiveSession, let session = playback.currentSession {
                Button {
                    userToggleCount += 1
                    if playback.decodeRecoveryAttempt != nil { playback.pause() }
                    else { playback.togglePlayPause() }
                } label: {
                    Group {
                        // `currentSession` publishes before the engine actually
                        // finishes loading (`playbackPhase == .preparing`), so
                        // without this the button just sat on a static "play"
                        // glyph for however long the load took — for a large
                        // local-files book (bookmark resolution + AVAsset
                        // duration probe) that could be several seconds with
                        // no feedback at all, reading as a frozen/janky UI.
                        if playback.decodeRecoveryAttempt != nil {
                            Image(systemName: "pause.fill")
                                .voxFont(.title, weight: .bold)
                                .foregroundStyle(Palette.ink)
                        } else if playback.playbackPhase == .preparing {
                            ProgressView()
                                .tint(Palette.ink)
                        } else {
                            Image(systemName: session.isPlaying ? "pause.fill" : "play.fill")
                                .voxFont(.title, weight: .bold)
                                .foregroundStyle(Palette.ink)
                                .contentTransition(.symbolEffect(.replace.downUp))
                        }
                    }
                    .frame(width: 66, height: 66)
                    .background(Circle().fill(Palette.ink.opacity(0.12)))
                }
                .disabled(playback.playbackPhase == .preparing && playback.decodeRecoveryAttempt == nil)
                .accessibilityLabel(playback.decodeRecoveryAttempt != nil ? "Stop audio recovery" : (playback.playbackPhase == .preparing ? "Loading" : (session.isPlaying ? "Pause" : "Play"))) // l10n-exempt: state-dependent accessibility or status copy
                .accessibilityIdentifier("bookpage.togglePlayback")
                .sensoryFeedback(.impact(weight: .light), trigger: userToggleCount)
            } else {
                Button {
                    playback.selectAndPlay(resolved)
                } label: {
                    Image(systemName: "play.fill")
                        .voxFont(.title, weight: .bold)
                        .foregroundStyle(Palette.onBrass)
                        .frame(width: 66, height: 66)
                        .background(
                            Circle()
                                .fill(LinearGradient(
                                    colors: [Palette.brass, Palette.brassDeep],
                                    startPoint: .top, endPoint: .bottom))
                        )
                }
                .accessibilityLabel("Play")
                .accessibilityIdentifier("bookpage.play")
            }

            Spacer(minLength: 0)

            Button {
                skipForwardCount += 1
                let configured = UserDefaults.standard.object(forKey: AppPreferencesStore.Keys.skipForwardInterval) != nil
                    ? UserDefaults.standard.integer(forKey: AppPreferencesStore.Keys.skipForwardInterval) : 30
                Task { await playback.skip(by: TimeInterval(configured)) }
            } label: {
                Image(systemName: SkipSymbol.forward(
                    UserDefaults.standard.object(forKey: AppPreferencesStore.Keys.skipForwardInterval) != nil
                        ? UserDefaults.standard.integer(forKey: AppPreferencesStore.Keys.skipForwardInterval) : 30)
                )
                    .voxFont(.title3)
                    .foregroundStyle(Palette.ink)
                    .frame(width: 52, height: 52)
                    .raisedSurface()
                    .symbolEffect(.bounce.byLayer, value: skipForwardCount)
            }
            .opacity(isActiveSession ? 1 : 0.42)
            .allowsHitTesting(isActiveSession)
            .accessibilityLabel("Forward \(UserDefaults.standard.object(forKey: AppPreferencesStore.Keys.skipForwardInterval) != nil ? UserDefaults.standard.integer(forKey: AppPreferencesStore.Keys.skipForwardInterval) : 30) seconds")
            .accessibilityIdentifier("nowplaying.skipForward")
            .sensoryFeedback(.impact(flexibility: .soft), trigger: skipForwardCount)

            Spacer(minLength: 0)
        }
        return VStack(spacing: 8) {
            controls
            if isActiveSession, let attempt = playback.decodeRecoveryAttempt {
                Group {
                    if attempt == 0 {
                        Text("The saved audio was damaged. Downloading it again.")
                    } else {
                        Text("Recovering audio: skipping forward 1 second (\(attempt)/3).")
                    }
                }
                .voxFont(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("nowplaying.decodeRecovery")
            } else if isActiveSession, playback.isWaitingForAudio {
                Text("Waiting for the connection. Playback will continue by itself.")
                    .voxFont(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("nowplaying.waitingForAudio")
            }
        }
        .frame(maxWidth: 360)
        .frame(maxWidth: .infinity)
        .buttonStyle(.plain)
        .padding(.top, 16)
        .accessibilityIdentifier("nowplaying.details")
    }

    private func bookOptionsSheet(audioOnly: Bool) -> some View {
        BookPageOverflowSheet(
            book: resolved ?? BookWithChapters(book: Book(title: "", authors: [], sourceID: UUID()), chapters: []),
            showingNowPlaying: $showingNowPlaying,
            showRemoveOfflineConfirm: $showRemoveOfflineConfirm,
            showCellularPrompt: $showCellularPrompt,
            showRemoveConfirm: $showRemoveConfirm,
            showReconnectAudio: $showingReconnect,
            genre: genre,
            audioOnly: audioOnly
        )
        .environment(playback)
        .environmentObject(libraryStore)
        .environmentObject(offlineManager)
        .environmentObject(phoneAudioRelay)
        .presentationDragIndicator(.visible)
    }

    private var missingReadWithAIVoiceBinding: Binding<Bool> {
        Binding(
            get: { missingReadWithAIVoiceLanguage != nil },
            set: { if !$0 { missingReadWithAIVoiceLanguage = nil } }
        )
    }

    private var missingVoiceLanguageName: String {
        guard let language = ReadWithAILanguage.voiceLanguage(for: missingReadWithAIVoiceLanguage) else { return "" }
        return ReadWithAILanguage.displayName(for: language)
    }

    private func readWithAIVoiceDisplayName(for bookID: UUID) -> String {
        // `readWithAIVoiceLabel` is refreshed once per book or voice change.
        // Calling AVSpeechSynthesisVoice.speechVoices() from every body pass
        // made preview scrolling stutter while narration was active.
        guard readWithAIVoiceLabel.isEmpty else { return readWithAIVoiceLabel }
        return ReadWithAISpeechAudioEngine.voiceDisplayName(
            for: ReadWithAIVoicePreferences.preference(for: bookID),
            language: resolvedReadWithAILanguage(for: bookID)
        )
    }

    /// Books imported before the language preference existed still get the
    /// right voice on first open. Detect from their own text instead of
    /// silently using the interface language.
    private func resolvedReadWithAILanguage(for bookID: UUID) -> String? {
        if let stored = ReadWithAIVoicePreferences.language(for: bookID) {
            return stored
        }
        guard let book = libraryStore.book(withID: bookID),
              let textURL = book.chapters
                  .lazy
                  .compactMap(\.localURL)
                  .first(where: { $0.pathExtension == "voxtext" }),
              let text = try? String(contentsOf: textURL, encoding: .utf8),
              let detected = ReadWithAILanguage.detect(in: text) else {
            return nil
        }
        playback.adoptReadWithAILanguage(detected, for: bookID)
        return detected
    }

    private func refreshReadWithAIVoiceLabel(for resolved: BookWithChapters) {
        guard libraryStore.source(for: resolved.book)?.kind == .readWithAI else {
            readWithAIVoiceLabel = ""
            missingReadWithAIVoiceLanguage = nil
            return
        }
        let language = resolvedReadWithAILanguage(for: resolved.book.id)
        readWithAIVoiceLabel = ReadWithAISpeechAudioEngine.voiceDisplayName(
            for: ReadWithAIVoicePreferences.preference(for: resolved.book.id),
            language: language
        )
        if let language,
           ReadWithAILanguage.canonicalCode(language) != nil,
           !ReadWithAIVoiceCatalog.hasInstalledVoice(for: language) {
            #if DEBUG
            // Screenshot simulators do not have every marketing language's
            // voice downloaded; suppress the install alert so the capture is
            // not blocked by a modal.
            missingReadWithAIVoiceLanguage = ScreenshotAutomation.language == nil ? language : nil
            #else
            missingReadWithAIVoiceLanguage = language
            #endif
        } else {
            missingReadWithAIVoiceLanguage = nil
        }
    }

    @ViewBuilder
    private func aboutSection(_ resolved: BookWithChapters) -> some View {
        if let summary = resolved.book.summary, !summary.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "About")
                VStack(alignment: .leading, spacing: 6) {
                    Text(summary)
                        .voxFont(.subheadline)
                        .foregroundStyle(Palette.ink2)
                        .lineLimit(isDescriptionExpanded ? nil : 1)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        withAnimation {
                            isDescriptionExpanded.toggle()
                        }
                    } label: {
                        Text(isDescriptionExpanded ? "Show less" : "Show more") // l10n-exempt: state-dependent accessibility or status copy
                            .voxFont(.caption, weight: .semibold)
                            .foregroundStyle(Palette.brass)
                    }
                }
                .padding(14)
                .raisedSurface()
            }
            .padding(.top, 16)
        }
    }

    @ViewBuilder
    private func discoveryLinks(_ resolved: BookWithChapters) -> some View {
        let author = resolved.book.displayAuthorLine ?? ""
        let narrator = resolved.book.narrators.first?.trimmingCharacters(in: .whitespaces) ?? ""
        let hasAuthor = !author.isEmpty
        let hasNarrator = !narrator.isEmpty

        if hasAuthor || hasNarrator || genre != nil {
            VoxglassGroupedSection(title: "Discover More") {
                if hasAuthor {
                    discoveryLink(
                        label: "More by \(author)",
                        systemImage: "person.fill",
                        destinationTitle: author,
                        query: Self.authorQuery(author)
                    )
                    if hasNarrator || genre != nil {
                        VoxglassListDivider()
                    }
                }
                if hasNarrator {
                    discoveryLink(
                        label: "More read by \(narrator)",
                        systemImage: "mic.fill",
                        destinationTitle: narrator,
                        query: Self.narratorQuery(narrator)
                    )
                    if genre != nil {
                        VoxglassListDivider()
                    }
                }
                if let genre {
                    discoveryLink(
                        label: "More in \(genre.title)",
                        systemImage: genre.systemImage,
                        destinationTitle: genre.title,
                        query: Self.genreQuery(genre)
                    )
                }
            }
            .padding(.top, 16)
        }
    }

    private func discoveryLink(
        label: LocalizedStringKey,
        systemImage: String,
        destinationTitle: String,
        query: String
    ) -> some View {
        NavigationLink {
            CatalogDiscoveryView(
                title: destinationTitle,
                archiveQuery: query,
                showingNowPlaying: $showingNowPlaying
            )
            .environment(playback)
            .environmentObject(libraryStore)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .voxFont(.subheadline)
                    .foregroundStyle(Palette.brass)
                    .frame(width: 32, height: 32)
                Text(label)
                    .voxFont(.subheadline, weight: .medium)
                    .foregroundStyle(Palette.ink)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .voxFont(.caption2, weight: .bold)
                    .foregroundStyle(Palette.ink3)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func loadGenre(for resolved: BookWithChapters) async {
        let subjects = await libraryStore.bookSubjects(for: resolved.book.id)
        genre = LibriVoxBrowseCategory.category(forSubjects: subjects)
    }

    private func startOffline(allowCellular: Bool) async {
        guard let book = resolved else { return }
        let decision = await offlineManager.makeAvailableOffline(
            book: book,
            isCellular: NetworkMonitor.shared.isCellular,
            allowCellularOverride: allowCellular
        )
        switch decision {
        case .needsCellularConfirmation:
            showCellularPrompt = true
        case .start:
            break
        }
    }

    private static let discoveryScope = " AND \(LibriVoxCatalogScope.query)"

    static func authorQuery(_ author: String) -> String {
        "creator:\"\(escapeQuotes(author))\"\(discoveryScope)"
    }

    static func narratorQuery(_ narrator: String) -> String {
        let escaped = escapeQuotes(narrator)
        return "(creator:\"\(escaped)\" OR description:\"\(escaped)\")\(discoveryScope)"
    }

    static func genreQuery(_ category: LibriVoxBrowseCategory) -> String {
        category.archiveQuery.contains("mediatype:")
            ? category.archiveQuery
            : category.archiveQuery + " AND mediatype:audio"
    }

    private static func escapeQuotes(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: " ")
            .replacingOccurrences(of: "\"", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct ProgressRing: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle()
                .stroke(Palette.hairline, lineWidth: 3)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(progress, 0), 1)))
                .stroke(Palette.brass, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int((progress * 100).rounded()))%")
                .voxFont(.caption2, weight: .semibold)
                .foregroundStyle(Palette.brass)
        }
        .frame(width: 44, height: 44)
                .background(Circle().fill(Palette.surface).shadow(color: .black.opacity(0.5), radius: 6, y: 0))
    }
}

/// Book-scoped "Reconnect Audio": pick the original file or folder, review the
/// proposed chapter mapping, confirm. Nothing is written until Confirm.
struct ReconnectAudioSheet: View {
    @Environment(PlaybackCoordinator.self) private var playback
    @EnvironmentObject private var libraryStore: LibraryStore
    @Environment(\.dismiss) private var dismiss
    let book: BookWithChapters

    @State private var showingPicker = false
    @State private var selection: URL?
    @State private var preview: LocalAudioRepairPreview?
    @State private var mapping: [UUID: URL] = [:]
    @State private var statusMessage: String?
    @State private var isWorking = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("This audiobook needs its audio file reconnected on this device.")
                    Button("Choose File or Folder") { showingPicker = true }
                        .disabled(isWorking)
                        .accessibilityIdentifier("reconnect.choose")
                }
                if let preview {
                    previewSection(preview)
                }
                if let statusMessage {
                    Section { Text(statusMessage).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Reconnect Audio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .fileImporter(isPresented: $showingPicker, allowedContentTypes: [.folder, .audio]) { result in
            guard case .success(let url) = result else {
                statusMessage = String(localized: "No file was selected.")
                return
            }
            Task { await loadPreview(url) }
        }
    }

    @ViewBuilder
    private func previewSection(_ preview: LocalAudioRepairPreview) -> some View {
        Section(preview.layout == .sharedFile ? "One file for the whole book" : "Match chapters to files") {
            if preview.layout == .sharedFile {
                Text("Use the selected file for all \(book.chapters.count) chapters? Chapter offsets and progress are kept.")
            } else {
                ForEach(book.chapters) { chapter in
                    Picker(chapter.title, selection: binding(for: chapter.id)) {
                        Text("Choose…").tag(URL?.none)
                        ForEach(preview.candidates, id: \.self) { url in
                            Text(url.lastPathComponent).tag(URL?.some(url))
                        }
                    }
                }
            }
            Button("Confirm and Reconnect") { Task { await commit() } }
                .disabled(isWorking || !isMappingComplete)
                .accessibilityIdentifier("reconnect.confirm")
        }
    }

    private func binding(for id: UUID) -> Binding<URL?> {
        Binding { mapping[id] } set: { mapping[id] = $0 }
    }

    private var isMappingComplete: Bool {
        book.chapters.allSatisfy { mapping[$0.id] != nil }
            && (preview?.layout != .multiFile || Set(mapping.values).count == mapping.count)
    }

    private func loadPreview(_ url: URL) async {
        isWorking = true
        defer { isWorking = false }
        let outcome = await libraryStore.repairLocalAudio(bookID: book.book.id, selection: url, mapping: nil)
        selection = url
        switch outcome {
        case .preview(let proposal):
            preview = proposal
            mapping = proposal.proposed
            statusMessage = proposal.isComplete ? nil : String(localized: "Some chapters need a file chosen manually.")
        default:
            preview = nil
            mapping = [:]
            statusMessage = message(for: outcome)
        }
    }

    private func commit() async {
        guard let selection else { return }
        isWorking = true
        defer { isWorking = false }
        let bookID = book.book.id
        let outcome = await libraryStore.repairLocalAudio(bookID: bookID, selection: selection, mapping: mapping)
        guard case .success = outcome else {
            statusMessage = message(for: outcome)
            return
        }
        // Re-seat only a matching, not-yet-loaded session; playback resumes
        // only after the user presses Play/Retry.
        if let fresh = libraryStore.book(withID: bookID) { playback.reloadSessionAfterRepair(fresh) }
        dismiss()
    }

    private func message(for outcome: LocalAudioRepairOutcome) -> String {
        switch outcome {
        case .noMatch: String(localized: "No matching audio was found in that selection.")
        case .ambiguous: String(localized: "More than one file matches. Choose a file for each chapter.")
        case .incompleteMapping: String(localized: "Every chapter needs a file before reconnecting.")
        case .invalidDuration: String(localized: "That file is too short for this audiobook's chapters.")
        case .denied: String(localized: "Voxglass couldn't get access to that location.")
        case .cancelled: String(localized: "Reconnect was cancelled. Nothing was changed.")
        case .preview, .success: ""
        case .error: String(localized: "Couldn't reconnect the audio. Nothing was changed.")
        }
    }
}
