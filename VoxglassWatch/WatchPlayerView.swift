import AVFoundation
import SwiftUI
import WatchKit
import VoxglassWatchCore
import VoxglassWatchProtocol

/// Watch redesign §5 P1–P3, S1–S3, A1, A3 — one fixed player face made for spoken audio. Chapter
/// title over book title, a chapter hairline with times (tap to toggle chapter / book remaining at
/// the current speed), back 15 · play · forward 30, and a toolbar of Chapters · Speed · Sleep ·
/// Output. The Crown is volume. Failures replace the transport with a Problem Card in place.
struct WatchPlayerView: View {
    @EnvironmentObject private var services: WatchAppServices
    @Binding var path: [WatchRoute]
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showingOutput = false
    @State private var outputName: String?

    private var playback: WatchPlaybackSnapshot { services.playback }
    private var book: WatchBookDTO? { services.playbackBook }

    /// The system audio-route name is supplied by watchOS and can remain in
    /// the simulator's UI language. Marketing screenshots must not mix an
    /// English system label into a localized page, so hide that chip while
    /// capturing.
    private var isScreenshotCapture: Bool {
        ProcessInfo.processInfo.arguments.contains("-VoxglassWatchScreenshotSeed")
    }

    var body: some View {
        ZStack {
            background
            VStack(spacing: 4) {
                // S3: a Problem Card replaces the whole face — no chip or titles around it.
                if !isFailed && !isScreenshotCapture { chips }
                if let book {
                    if !isFailed { titles(book) }
                    content(book)
                } else {
                    Text("Nothing playing").font(.headline).foregroundStyle(.secondary).padding(.top, 20)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            // The back button and the clock share the top row; the output chip gets its own row
            // below them (mockup P1).
            .padding(.top, 8)
        }
        .onAppear {
            refreshOutput()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { _ in
            refreshOutput()
        }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingOutput, onDismiss: { services.retryPlayback() }) {
            WatchOutputSheet(outputName: outputName)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAdjustableAction { direction in
            // VoiceOver: swipe up/down skips forward 30 / back 15 (A3).
            services.skip(by: direction == .increment ? WatchSkip.forward : -WatchSkip.backward)
        }
    }

    // MARK: Background (cover tint)

    private var background: some View {
        RadialGradient(colors: [Color(red: 0.48, green: 0.35, blue: 0.18), Color(red: 0.16, green: 0.12, blue: 0.09), .black],
                       center: .top, startRadius: 0, endRadius: 210)
            .opacity(isLuminanceReduced ? 0.45 : 0.9)
            .ignoresSafeArea()
            .accessibilityElement()
            .accessibilityIdentifier("watch.book.artwork")
            .accessibilityLabel(Text("Cover"))
    }

    // MARK: Chips: output (+ source) and sleep

    private var chips: some View {
        HStack(spacing: 4) {
            WatchTargetChip(systemImage: "headphones", title: outputTitle, tone: .onArtwork)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(outputName ?? String(localized: "No audio output")))
                .accessibilityValue(Text(sourceLabel ?? ""))
                .accessibilityIdentifier("watch.book.output")
            if let remaining = services.sleepRemaining, services.sleepTimer != nil {
                WatchTargetChip(systemImage: "moon.fill", title: WatchTimeFormat.short(remaining), tone: .neutral)
                    .accessibilityLabel(Text("Sleep timer, \(WatchTimeFormat.short(remaining)) left"))
                    .accessibilityIdentifier("watch.book.sleepChip")
            }
        }
    }

    private var outputTitle: String {
        let name = outputName ?? String(localized: "No output")
        if playback.sourceKind == .stream { return String(localized: "\(name) · streaming") }
        return name
    }

    private var sourceLabel: String? {
        switch playback.sourceKind {
        case .downloaded: String(localized: "Downloaded")
        case .stream: String(localized: "Streaming")
        case nil: nil
        }
    }

    private func refreshOutput() {
        outputName = AVAudioSession.sharedInstance().currentRoute.outputs.first?.portName
    }

    // MARK: Titles

    private func titles(_ book: WatchBookDTO) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            // P1: the chapter title leads. The "Chapter N" caption appears only when the title
            // doesn't already say it.
            if !currentChapterTitle(book).localizedCaseInsensitiveContains("\(playback.chapterIndex + 1)") {
                Text("Chapter \(playback.chapterIndex + 1)")
                    .font(.caption2).foregroundStyle(.white.opacity(0.7))
                    .accessibilityIdentifier("watch.book.chapterNumber")
            }
            Text(currentChapterTitle(book))
                .font(.headline)
                .lineLimit(dynamicTypeSize >= .accessibility1 ? 2 : 1)
                .accessibilityIdentifier("watch.book.currentChapter")
            if dynamicTypeSize < .accessibility1 {
                Text(book.title).font(.footnote).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                    .accessibilityIdentifier("watch.book.title")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    private func currentChapterTitle(_ book: WatchBookDTO) -> String {
        guard book.chapters.indices.contains(playback.chapterIndex) else { return book.title }
        return book.chapters[playback.chapterIndex].title
    }

    // MARK: Content per state

    @ViewBuilder
    private func content(_ book: WatchBookDTO) -> some View {
        if case .failed(let message) = playback.phase {
            problemCard(message)
        } else if isLuminanceReduced {
            Text("\(WatchTimeFormat.short(max(0, playback.duration - playback.position))) left in chapter")
                .font(.caption2).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
        } else {
            WatchProgressHairline(fraction: playback.progress)
                .padding(.horizontal, 4)
            if dynamicTypeSize < .accessibility1 { times(book) }
            transport
            // While audio plays the face is P1 (the rate is on the toolbar); any other state —
            // connecting, buffering, paused, waiting for output — is said in words here.
            if !playback.isActuallyPlaying {
                Text(statusLine)
                    .font(.caption2).foregroundStyle(.secondary)
                    .accessibilityIdentifier("watch.book.phase")
            }
        }
    }

    /// P1: chapter times. (Book time left lives on Home and in the Smart Stack card; a tap target
    /// this small failed the hit-region audit.)
    private func times(_ book: WatchBookDTO) -> some View {
        HStack {
            Text(WatchTimeFormat.clock(playback.position)).accessibilityIdentifier("watch.book.elapsed")
            Spacer()
            Text(verbatim: "−\(WatchTimeFormat.clock(max(0, playback.duration - playback.position)))")
                .accessibilityIdentifier("watch.book.remaining")
        }
        .font(.caption2).monospacedDigit().foregroundStyle(.secondary)
        .padding(.horizontal, 4)
    }

    private var transport: some View {
        HStack {
            WatchLocalVolumeControl(enabled: !isLuminanceReduced && services.playbackBook != nil)
                .frame(width: 40, height: 40)
                .accessibilityIdentifier("watch.book.volume")
            Spacer(minLength: 4)
            WatchTransportButton(systemImage: playPauseSymbol,
                                 label: playback.isActuallyPlaying ? Text("Pause") : Text("Play"),
                                 role: .primary, isBusy: isBusy, diameterOverride: 50) {
                services.togglePlayPause()
            }
            .accessibilityIdentifier("watch.book.play")
            .accessibilityValue(Text(statusLine))
            .watchPrimaryActionShortcut()
            Spacer(minLength: 4)
            WatchTransportButton(systemImage: "line.3.horizontal", label: Text("More"),
                                 isEnabled: book != nil, diameterOverride: 40) {
                path.append(.playerMenu)
            }
            .accessibilityIdentifier("watch.book.menu")
        }
        .padding(.horizontal, 2)
        .padding(.top, 2)
    }

    private var playPauseSymbol: String {
        if playback.isActuallyPlaying { return "pause.fill" }
        return "play.fill"
    }

    private var canTransport: Bool {
        switch playback.phase {
        case .playing, .paused, .buffering: true
        default: false
        }
    }

    private var isBusy: Bool {
        switch playback.phase {
        case .preparing, .waitingForOutput, .buffering: true
        default: false
        }
    }

    private var statusLine: String {
        let speed = WatchSpeed.label(playback.rate)
        switch playback.phase {
        case .idle: return String(localized: "Ready")
        case .preparing: return String(localized: "Preparing…")
        case .waitingForOutput: return String(localized: "Connecting to headphones…")
        case .buffering: return String(localized: "Buffering…")
        case .playing: return String(localized: "Playing · \(speed)")
        case .paused: return String(localized: "Paused · \(speed)")
        case .ended: return String(localized: "Finished")
        case .failed(let message): return message
        }
    }

    // MARK: Problem Cards (S1–S3)

    @ViewBuilder
    private func problemCard(_ message: String) -> some View {
        switch playback.failureKind ?? .other {
        case .noOutput:
            WatchProblemCard(
                systemImage: "airplayaudio", title: "Choose Audio Output",
                message: String(localized: "Connect headphones or choose the Watch speaker."),
                actions: [.init(title: "Choose Output", systemImage: "airplayaudio", identifier: "watch.book.chooseOutput") {
                    showingOutput = true
                }],
                code: playback.failureCode,
                messageLineLimit: 2)
        case .chapterUnavailable:
            WatchProblemCard(
                systemImage: "iphone.slash", title: "Chapter Not on This Watch", message: message,
                actions: chapterUnavailableActions,
                code: playback.failureCode)
        case .stalled, .other:
            WatchProblemCard(
                systemImage: "exclamationmark.triangle", title: "Audio Didn't Start", message: message,
                actions: [.init(title: "Try Again", systemImage: "arrow.clockwise", identifier: "watch.book.retry") {
                    services.retryPlayback()
                }],
                code: playback.failureCode)
        }
    }

    private var chapterUnavailableActions: [WatchProblemCard.Action] {
        var actions: [WatchProblemCard.Action] = [
            .init(title: "Try Again", systemImage: "arrow.clockwise", identifier: "watch.book.retry") {
                services.retryPlayback()
            }
        ]
        if playback.chapterIndex > 0 {
            actions.append(.init(title: "Back to Chapter \(playback.chapterIndex)", isPrimary: false,
                                 identifier: "watch.book.previousAvailable") {
                services.previousChapter()
            })
        }
        return actions
    }

    private var isFailed: Bool {
        if case .failed = playback.phase { return true }
        return false
    }
}

/// Native output volume and crown orientation, not a second player-gain control.
private struct WatchLocalVolumeControl: WKInterfaceObjectRepresentable {
    let enabled: Bool
    func makeWKInterfaceObject(context: Context) -> WKInterfaceVolumeControl { WKInterfaceVolumeControl(origin: .local) }
    func updateWKInterfaceObject(_ control: WKInterfaceVolumeControl, context: Context) {
        if enabled { control.focus() } else { control.resignFocus() }
    }
    static func dismantleWKInterfaceObject(_ control: WKInterfaceVolumeControl, coordinator: ()) { control.resignFocus() }
}

/// Output (§5): watchOS has no route-picker view, so this hosts the system `NowPlayingView`, whose
/// AirPlay button switches the output.
struct WatchOutputSheet: View {
    let outputName: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 4) {
                if let outputName {
                    Text("Now: \(outputName)").font(.caption2).foregroundStyle(.secondary)
                }
                NowPlayingView()
            }
            .navigationTitle(Text("Output"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .accessibilityIdentifier("watch.book.outputSheet")
    }
}

/// Hamburger menu: skips, speed, sleep, output, About Book and Chapters, each doing its action.
struct WatchPlayerMenuView: View {
    @EnvironmentObject private var services: WatchAppServices
    @Binding var path: [WatchRoute]
    @State private var showingOutput = false

    private var canSkip: Bool {
        switch services.playback.phase {
        case .playing, .paused, .buffering: true
        default: false
        }
    }

    var body: some View {
        List {
            row("gobackward.15", "Back 15 seconds", "watch.menu.skipBack") { services.skip(by: -WatchSkip.backward) }
                .disabled(!canSkip)
            row("goforward.30", "Forward 30 seconds", "watch.menu.skipForward") { services.skip(by: WatchSkip.forward) }
                .disabled(!canSkip)
            row("speedometer", "Speed \(WatchSpeed.label(services.playback.rate))", "watch.menu.speed") { path.append(.speed) }
            row("moon", "Sleep Timer", "watch.menu.sleep") { path.append(.sleep) }
            row("airplayaudio", "Output", "watch.menu.output") { showingOutput = true }
            row("info.circle", "About Book", "watch.menu.about") {
                if let id = services.playbackBook?.id { path.append(.bookInfo(id)) }
            }
            .disabled(services.playbackBook == nil)
            row("list.bullet", "Chapters", "watch.menu.chapters") {
                if let id = services.playbackBook?.id { path.append(.chapters(id)) }
            }
            .disabled(services.playbackBook == nil)
        }
        .navigationTitle(Text("More"))
        .sheet(isPresented: $showingOutput) {
            WatchOutputSheet(outputName: AVAudioSession.sharedInstance().currentRoute.outputs.first?.portName)
        }
    }

    private func row(_ image: String, _ title: LocalizedStringKey, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: image) }
            .accessibilityIdentifier(id)
    }
}

/// About Book: the same details the phone shows — title, author, reader, length, date added, summary.
struct WatchBookInfoView: View {
    let book: WatchBookDTO

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text(book.title).font(.headline)
                if let author = book.author, !author.isEmpty {
                    Text(author).font(.caption2).foregroundStyle(.secondary)
                }
                if let narrator = book.narrator, !narrator.isEmpty {
                    Text("Read by \(narrator)").font(.caption2).foregroundStyle(.secondary)
                }
                if book.duration > 0 {
                    Text(WatchTimeFormat.short(book.duration)).font(.caption2).foregroundStyle(.secondary)
                }
                if let added = book.addedAt {
                    Text("Added \(added.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if let summary = book.summary, !summary.isEmpty {
                    Text(summary).font(.footnote).padding(.top, 4)
                        .accessibilityIdentifier("watch.bookInfo.summary")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(Text("About Book"))
        .accessibilityIdentifier("watch.bookInfo")
    }
}
