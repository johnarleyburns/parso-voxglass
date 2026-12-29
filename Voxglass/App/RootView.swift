import StoreKit
import SwiftUI
import VoxglassCore
import VoxglassWatchCore

struct RootView: View {
    @EnvironmentObject private var libraryStore: LibraryStore
    @Environment(PlaybackCoordinator.self) private var playback
    @EnvironmentObject private var offlineDownloadManager: OfflineDownloadManager
    @EnvironmentObject private var phoneAudioRelay: PhoneAudioRelay
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview
    @State private var selectedTab: VoxglassTab = .launchDefault
    @State private var miniPlayerRouter = MiniPlayerPresentationRouter()
    @State private var deepLinkedBook: DeepLinkedBook?
    @Namespace private var zoomNamespace

    var body: some View {
        tabsWithPresentation
        .tint(VoxglassTheme.accent)
        .environment(miniPlayerRouter)
        .environment(\.voxglassZoomNamespace, zoomNamespace)
        .onChange(of: playback.currentSession) { _, _ in
            WidgetSnapshotWriter.write(playback: playback)
        }
        .onChange(of: playback.currentSession?.book.id) { _, id in
            miniPlayerRouter.presentWhenSessionIsReady(bookID: id)
        }
        .onChange(of: playback.playbackPhase) { _, phase in
            switch phase {
            case .idle, .failed: miniPlayerRouter.cancelPendingNowPlaying()
            case .preparing, .paused, .playing: break
            }
        }
        .onChange(of: playback.currentSession?.isPlaying) { _, _ in
            WidgetSnapshotWriter.write(playback: playback)
        }
        .onChange(of: playback.sleepMode) { _, _ in
            WidgetSnapshotWriter.write(playback: playback)
        }
        .onReceive(NotificationCenter.default.publisher(for: .playbackAccessibilityAnnouncement)) { notification in
            guard let message = notification.object as? String else { return }
            AccessibilityNotification.Announcement(message).post()
        }
        .onReceive(NotificationCenter.default.publisher(for: .offlineBookDownloadCompleted)) { notification in
            guard let bookID = notification.object as? UUID,
                  let title = libraryStore.book(withID: bookID)?.book.title else { return }
            AccessibilityNotification.Announcement("\(title) downloaded").post()
        }

    }

    /// Single root-owned transition: an explicit change of tab dismisses the
    /// Now Playing sheet (navigation only; playback is untouched).
    private var tabSelection: Binding<VoxglassTab> {
        Binding(
            get: { selectedTab },
            set: { destination in
                let result = RootTabNavigation.reduce(
                    selectedTab: selectedTab,
                    destination: destination,
                    isNowPlayingPresented: miniPlayerRouter.isNowPlayingPresented
                )
                guard result.didChangeSelection else { return }
                if result.dismissNowPlaying { miniPlayerRouter.dismissNowPlayingForNavigation() }
                selectedTab = result.selectedTab
            }
        )
    }

    private var tabsWithPresentation: some View {
        tabShell
            .modifier(MiniPlayerBottomAccessory(isSuppressed: selectedTab == .listen))
        .sheet(isPresented: miniPlayerRouter.bindNowPlaying()) {
            BookPageView(book: nil, showingNowPlaying: miniPlayerRouter.bindNowPlaying(), presentationContext: .nowPlayingSheet)
                .environment(playback)
                .environmentObject(libraryStore)
                .environmentObject(offlineDownloadManager)
                .presentationDragIndicator(.visible)
        }
        .overlay(alignment: .topLeading) { AdaptiveNavigationShortcuts(selection: tabSelection) }
        #if DEBUG
        .overlay {
            if ScreenshotAutomation.carPlayPreviewRequested {
                CarPlayScreenshotView()
                    .ignoresSafeArea()
            }
        }
        #endif
        .task {
            if libraryStore.books.isEmpty { await libraryStore.refresh() }
            WidgetSnapshotWriter.write(playback: playback)
            #if DEBUG
            if let title = ScreenshotAutomation.nowPlayingTitle {
                // Let bootstrap's restorePresentedSession finish first; it
                // must not replace the book we are about to present.
                try? await Task.sleep(for: .seconds(2))
                for _ in 0..<80 {
                    if let book = AppServices.shared.screenshotBook(matching: title) {
                        await playback.present(book)
                        if playback.currentSession?.book.id != book.book.id {
                            try? await Task.sleep(for: .seconds(1))
                            await playback.present(book)
                        }
                        miniPlayerRouter.presentNowPlayingFromMiniPlayer(
                            currentBookID: playback.currentSession?.book.id
                        )
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
            #endif
        }
        .task(id: "widget-snapshot-refresh") {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { return }
                WidgetSnapshotWriter.write(playback: playback)
            }
        }
        .task(id: canAskForReview) {
            guard canAskForReview else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
            if ReviewPromptPolicy().consumePrompt(appVersion: version) { requestReview() }
        }
        .task(id: "widget-command-poll") {
            while !Task.isCancelled {
                await handleWidgetCommand()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .sheet(item: $deepLinkedBook) { destination in
            BookPageView(
                book: libraryStore.book(withID: destination.id),
                showingNowPlaying: .constant(false),
                presentationContext: .nowPlayingSheet
            )
            .environment(playback)
            .environmentObject(libraryStore)
            .environmentObject(offlineDownloadManager)
            .environmentObject(phoneAudioRelay)
            .presentationDragIndicator(.visible)
        }
        // Watch "Continue on iPhone" hands off here (after the person accepts it in the App
        // Switcher) and opens My Books. Watch audio is managed from Sync.
        .onContinueUserActivity(WatchHandoffRoute.activityType) { activity in
            if WatchHandoffRoute.route(forActivityType: activity.activityType) == .library {
                selectedTab = .library
            }
        }
        .onOpenURL { url in
            guard url.scheme == "voxglass", url.host == "book",
                  let bookID = UUID(uuidString: url.pathComponents.dropFirst().joined(separator: "/")) else { return }
            deepLinkedBook = DeepLinkedBook(id: bookID)
        }
    }

    /// Only while the app is open and nothing is playing.
    private var canAskForReview: Bool {
        scenePhase == .active && playback.currentSession?.isPlaying != true
    }

    private var tabShell: some View {
        TabView(selection: tabSelection) {
            Tab("Listen", systemImage: "headphones", value: VoxglassTab.listen) {
                ListenView(showingNowPlaying: miniPlayerRouter.bindNowPlaying())
            }
            Tab("My Books", systemImage: "books.vertical", value: VoxglassTab.library) {
                LibraryView(showingNowPlaying: miniPlayerRouter.bindNowPlaying())
            }
            // Dedicated search/discovery destination belongs at the trailing end.
            Tab("Find", systemImage: "magnifyingglass", value: VoxglassTab.find) {
                BrowseView(showingNowPlaying: miniPlayerRouter.bindNowPlaying())
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizeBehavior(.onScrollDown)
        .accessibilityAction(.magicTap) {
            playback.togglePlayPause()
        }
    }

    @MainActor
    private func handleWidgetCommand() async {
        guard let command = WidgetPlaybackCommandStore.consume() else { return }
        switch command {
        case .resume:
            if playback.currentSession == nil {
                await playback.restorePresentedSession(from: libraryStore.books)
            }
            if let session = playback.currentSession {
                if !session.isPlaying { playback.togglePlayPause() }
            } else if let book = libraryStore.recentlyPlayed.first {
                await playback.play(book)
            }
        case .togglePlayPause:
            playback.togglePlayPause()
        case .skipBackward:
            await playback.skip(by: -15)
        case .skipForward:
            await playback.skip(by: 30)
        }
        WidgetSnapshotWriter.write(playback: playback)
    }
}

private struct DeepLinkedBook: Identifiable {
    let id: UUID
}

private struct MiniPlayerBottomAccessory: ViewModifier {
    @Environment(PlaybackCoordinator.self) private var playback
    let isSuppressed: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            // iOS 26.1 can remove the whole accessory slot; a zero-size
            // accessory still left a blank capsule above the tab bar.
            content.tabViewBottomAccessory(isEnabled: !isSuppressed) {
                MiniPlayerAccessory().environment(playback)
            }
        } else {
            content.tabViewBottomAccessory {
                MiniPlayerAccessory(isSuppressed: isSuppressed).environment(playback)
            }
        }
    }
}

enum VoxglassTab: Hashable {
    case listen, library, find

    /// Display order in the tab bar; Find is trailing.
    static let tabBarOrder: [VoxglassTab] = [.listen, .library, .find]

    static var launchDefault: VoxglassTab {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-VoxglassInitialTab"), arguments.indices.contains(index + 1), let tab = VoxglassTab(argument: arguments[index + 1]) { return tab }
        #endif
        return .listen
    }

    init?(argument: String) {
        switch argument.lowercased() {
        case "listen", "home": self = .listen
        case "library": self = .library
        case "find", "search", "explore", "browse", "discover": self = .find
        default: return nil
        }
    }
}

#if DEBUG
/// Debug-only CarPlay preview used by the screenshot generator. App Store
/// Connect has no CarPlay screenshot slot; this renders the real
/// `CarPlayMenuBuilder` output over the seeded library so the CarPlay surface
/// can still be reviewed in the generated screenshot bundle.
struct CarPlayScreenshotView: View {
    private var interface: CarPlayInterface {
        CarPlayMenuBuilder.root(AppServices.shared.carPlayScreenshotState())
    }

    private var tab: CarPlayTab? {
        interface.tabs.first { $0.id == .continueListening } ?? interface.tabs.first
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / 1920, proxy.size.height / 1080, 0.5)
            ZStack {
                Color.black.ignoresSafeArea()
                HStack(spacing: 0) {
                    sidebar
                    Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1)
                    content
                }
                .frame(width: 1920, height: 1080)
                .background(Color(red: 0.055, green: 0.06, blue: 0.07))
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .scaleEffect(scale)
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .accessibilityIdentifier("carplay.screenshot")
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(systemName: "car.fill")
                    .font(Font.system(size: 28, weight: .semibold))
                Text("CarPlay")
                    .font(Font.system(size: 28, weight: .semibold))
                Spacer()
                Text("9:41")
                    .font(Font.system(size: 26, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .foregroundStyle(.white)
            .padding(.bottom, 12)

            ForEach(interface.tabs) { item in
                HStack(spacing: 14) {
                    Image(systemName: item.systemImage)
                        .frame(width: 34)
                    Text(item.title)
                    Spacer(minLength: 0)
                }
                .font(Font.system(size: 26, weight: item.id == tab?.id ? .semibold : .regular))
                .foregroundStyle(item.id == tab?.id ? Color.white : Color.white.opacity(0.62))
                .padding(.horizontal, 16)
                .frame(height: 58)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(item.id == tab?.id ? Color.white.opacity(0.12) : .clear)
                )
            }
            Spacer()
        }
        .padding(30)
        .frame(width: 380)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tab?.title ?? "Continue")
                .font(Font.system(size: 52, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 34)
                .padding(.top, 34)
                .padding(.bottom, 18)

            if let tab {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(tab.sections.indices, id: \.self) { index in
                            let section = tab.sections[index]
                            if let header = section.header {
                                Text(header)
                                    .font(Font.system(size: 24, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.55))
                                    .padding(.top, index == 0 ? 0 : 10)
                            }
                            ForEach(section.items) { item in
                                row(item)
                            }
                        }
                    }
                    .padding(.horizontal, 34)
                    .padding(.bottom, 28)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ item: CarPlayItem) -> some View {
        HStack(spacing: 20) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.10))
                .frame(width: 74, height: 74)
                .overlay {
                    Image(systemName: "book.closed.fill")
                        .font(Font.system(size: 28))
                        .foregroundStyle(Color(red: 0.82, green: 0.62, blue: 0.28))
                }
            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(Font.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white)
                if let subtitle = item.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(Font.system(size: 21))
                        .foregroundStyle(.white.opacity(0.62))
                }
                if let progress = item.progress {
                    GeometryReader { geometry in
                        Capsule()
                            .fill(Color.white.opacity(0.16))
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .fill(Color(red: 0.82, green: 0.62, blue: 0.28))
                                    .frame(width: max(2, geometry.size.width * progress))
                            }
                    }
                    .frame(height: 4)
                    .padding(.top, 4)
                }
            }
            Spacer(minLength: 12)
            if let detail = item.detailText, !detail.isEmpty {
                Text(detail)
                    .font(Font.system(size: 20, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
            }
            if item.accessory == .nowPlaying {
                Image(systemName: "play.circle.fill")
                    .font(Font.system(size: 32))
                    .foregroundStyle(Color(red: 0.82, green: 0.62, blue: 0.28))
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.055))
        )
    }
}
#endif
