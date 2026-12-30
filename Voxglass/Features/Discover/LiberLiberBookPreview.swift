import SwiftUI
import VoxglassCore

enum KanripoCopy {
    static func text(_ key: String) -> String {
        NSLocalizedString(key, bundle: .main, comment: "")
    }
}

/// Preview/import sheet for a Liber Liber work. Audiobooks stream native MP3
/// chapters; books use the site's EPUB download through Read with AI.
struct LiberLiberBookPreview: View {
    let book: LiberLiberBook
    @Binding var showingNowPlaying: Bool

    @EnvironmentObject private var libraryStore: LibraryStore
    @Environment(LiberLiberStore.self) private var liberLiber
    @Environment(PlaybackCoordinator.self) private var playback
    @Environment(\.dismiss) private var dismiss

    @State private var isPreparing = false
    @State private var error: String?

    var body: some View {
        ZStack {
            VoxglassBackground()
            NavigationStack {
                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: book.hasAudio ? "waveform" : "text.book.closed.fill")
                        .font(.system(.largeTitle))
                        .foregroundStyle(Palette.brass)
                    Text(book.title)
                        .voxFont(.title, weight: .bold)
                        .foregroundStyle(Palette.ink)
                    Text(book.authorLine)
                        .voxFont(.body)
                        .foregroundStyle(Palette.ink2)
                    Label(mediaTitle, systemImage: book.hasAudio ? "waveform" : "book")
                        .voxFont(.caption, weight: .bold)
                        .foregroundStyle(Palette.brass)

                    Text(preparationDescription)
                        .voxFont(.body)
                        .foregroundStyle(Palette.ink2)

                    Text("Source: Liber Liber. Licence and narrator credits are shown on the item page and preserved in the book details.")
                        .voxFont(.caption)
                        .foregroundStyle(Palette.ink3)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer()

                    Button {
                        Task { await addAndPreview() }
                    } label: {
                        HStack {
                            if isPreparing { ProgressView() }
                            Text(isPreparing ? "Preparing…" : actionTitle)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.brass)
                    .disabled(isPreparing)
                }
                .padding(24)
                .navigationTitle("Book Preview")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .alert("Couldn't Prepare Book", isPresented: Binding(
                    get: { error != nil },
                    set: { if !$0 { error = nil } }
                )) {
                    Button("OK", role: .cancel) { error = nil }
                } message: {
                    Text(error ?? "")
                }
            }
        }
    }

    private var mediaTitle: String {
        book.hasAudio ? "Liber Liber audiolibro" : "Liber Liber testo"
    }

    private var preparationDescription: String {
        book.hasAudio
            ? "Voxglass will stream this native Italian recording and keep your position in My Books."
            : "Voxglass will download the EPUB once, keep its text on this iPhone, and read it aloud with your selected system voice."
    }

    private var actionTitle: String {
        book.hasAudio ? "Preview audiolibro" : "Preview with Read with AI"
    }

    private func addAndPreview() async {
        isPreparing = true
        defer { isPreparing = false }
        do {
            let detail = try await liberLiber.detail(for: book)
            if book.hasAudio, !detail.audioFiles.isEmpty {
                guard let imported = await libraryStore.importLiberLiberAudio(book, detail: detail) else {
                    throw LiberLiberError.noPlayableAudio
                }
                await playback.present(imported)
                guard playback.currentSession?.book.id == imported.book.id else {
                    throw LiberLiberError.noPlayableAudio
                }
                showingNowPlaying = true
                dismiss()
                return
            }

            guard let epubURL = detail.epubURL else {
                throw LiberLiberError.noReadableText
            }
            let request = try await ReadWithAIImporter.downloadAndPrepare(
                epubURL: epubURL,
                sourceTitle: "Liber Liber",
                sourceURL: book.url,
                stableIdentifier: "liberliber-\(book.id)",
                title: book.title,
                authors: [book.author],
                isPending: true
            )
            guard let imported = await libraryStore.importReadWithAI(request) else {
                throw ReadWithAIImporter.ImportError.libraryImportFailed(
                    libraryStore.importError ?? "The library could not save this book."
                )
            }
            guard !imported.chapters.isEmpty else {
                throw ReadWithAIImporter.ImportError.noReadableText
            }
            await playback.present(imported)
            guard playback.currentSession?.book.id == imported.book.id else {
                throw ReadWithAIImporter.ImportError.noReadableText
            }
            showingNowPlaying = true
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
import SwiftUI
import VoxglassCore

/// Preview/import sheet for a Litteratureaudio French audiobook. The bundled
/// index contains only works with an explicit Creative Commons or
/// public-domain term; this sheet preserves the narrator and licence credit.
struct LitteratureAudioBookPreview: View {
    let book: LitteratureAudioBook
    @Binding var showingNowPlaying: Bool

    @EnvironmentObject private var libraryStore: LibraryStore
    @Environment(LitteratureAudioStore.self) private var litteratureAudio
    @Environment(PlaybackCoordinator.self) private var playback
    @Environment(\.dismiss) private var dismiss

    @State private var isPreparing = false
    @State private var error: String?

    var body: some View {
        ZStack {
            VoxglassBackground()
            NavigationStack {
                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: "waveform")
                        .font(.system(.largeTitle))
                        .foregroundStyle(Palette.brass)
                    Text(book.title)
                        .voxFont(.title, weight: .bold)
                        .foregroundStyle(Palette.ink)
                    Text(book.authorLine)
                        .voxFont(.body)
                        .foregroundStyle(Palette.ink2)
                    Label("Litteratureaudio audiobook", systemImage: "waveform")
                        .voxFont(.caption, weight: .bold)
                        .foregroundStyle(Palette.brass)

                    Text("Voxglass will stream this native French recording and keep your position in My Books.")
                        .voxFont(.body)
                        .foregroundStyle(Palette.ink2)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(book.licence.displayName)
                            .voxFont(.caption, weight: .bold)
                            .foregroundStyle(Palette.brass)
                        Text(book.attributionText)
                            .voxFont(.caption)
                            .foregroundStyle(Palette.ink3)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("This catalog includes only works with an explicit Creative Commons or public-domain term.")
                            .voxFont(.caption)
                            .foregroundStyle(Palette.ink3)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer()

                    Button {
                        Task { await addAndPreview() }
                    } label: {
                        HStack {
                            if isPreparing { ProgressView() }
                            Text(isPreparing ? "Preparing…" : "Preview audiobook")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.brass)
                    .disabled(isPreparing)
                }
                .padding(24)
                .navigationTitle("Book Preview")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .alert("Couldn't Prepare Book", isPresented: Binding(
                    get: { error != nil },
                    set: { if !$0 { error = nil } }
                )) {
                    Button("OK", role: .cancel) { error = nil }
                } message: {
                    Text(error ?? "")
                }
            }
        }
    }

    private func addAndPreview() async {
        isPreparing = true
        defer { isPreparing = false }
        do {
            let detail = try await litteratureAudio.detail(for: book)
            guard !detail.tracks.isEmpty else {
                throw LitteratureAudioError.noPlayableAudio
            }
            guard let imported = await libraryStore.importLitteratureAudio(book, detail: detail) else {
                throw LitteratureAudioError.noPlayableAudio
            }
            await playback.present(imported)
            guard playback.currentSession?.book.id == imported.book.id else {
                throw LitteratureAudioError.noPlayableAudio
            }
            showingNowPlaying = true
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Preview/import sheet for an Aozora Bunko Japanese text work. The source is
/// text-only, so the action creates local `.voxtext` chapters for Read with AI.
struct AozoraBunkoBookPreview: View {
    let work: AozoraBunkoWork
    @Binding var showingNowPlaying: Bool

    @EnvironmentObject private var libraryStore: LibraryStore
    @Environment(AozoraBunkoStore.self) private var aozoraBunko
    @Environment(PlaybackCoordinator.self) private var playback
    @Environment(\.dismiss) private var dismiss

    @State private var isPreparing = false
    @State private var error: String?

    var body: some View {
        ZStack {
            VoxglassBackground()
            NavigationStack {
                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: "text.book.closed.fill")
                        .font(.system(.largeTitle))
                        .foregroundStyle(Palette.brass)
                    Text(work.displayTitle)
                        .voxFont(.title, weight: .bold)
                        .foregroundStyle(Palette.ink)
                    Text(work.authorLine)
                        .voxFont(.body)
                        .foregroundStyle(Palette.ink2)
                    if !work.translatorLine.isEmpty {
                        Text("Translator: \(work.translatorLine)")
                            .voxFont(.caption)
                            .foregroundStyle(Palette.ink2)
                    }
                    Label("Aozora Bunko (青空文庫) · Japanese text", systemImage: "text.book.closed")
                        .voxFont(.caption, weight: .bold)
                        .foregroundStyle(Palette.brass)

                    Text("Voxglass will download this public-domain Japanese text once, keep it on this iPhone, and read it aloud with a Japanese system voice.")
                        .voxFont(.body)
                        .foregroundStyle(Palette.ink2)

                    VStack(alignment: .leading, spacing: 6) {
                        if !work.writingStyle.isEmpty {
                            Text(work.writingStyle)
                                .voxFont(.caption, weight: .bold)
                                .foregroundStyle(Palette.brass)
                        }
                        Text("Public domain in Japan. Aozora Bunko is a text library, so this is a Books-only source with no native audio.")
                            .voxFont(.caption)
                            .foregroundStyle(Palette.ink3)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Source: \(work.cardURL.absoluteString)")
                            .voxFont(.caption2)
                            .foregroundStyle(Palette.ink3)
                            .textSelection(.enabled)
                    }

                    Spacer()

                    Button {
                        Task { await addAndPreview() }
                    } label: {
                        HStack {
                            if isPreparing { ProgressView() }
                            Text(isPreparing ? "Preparing…" : "Preview with Read with AI")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.brass)
                    .disabled(isPreparing)
                }
                .padding(24)
                .navigationTitle("Book Preview")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .alert("Couldn't Prepare Book", isPresented: Binding(
                    get: { error != nil },
                    set: { if !$0 { error = nil } }
                )) {
                    Button("OK", role: .cancel) { error = nil }
                } message: {
                    Text(error ?? "")
                }
            }
        }
    }

    private func addAndPreview() async {
        isPreparing = true
        defer { isPreparing = false }
        do {
            let request = try await AozoraTextImporter.downloadAndPrepare(work: work)
            guard let imported = await libraryStore.importReadWithAI(request) else {
                throw AozoraBunkoError.noReadableText
            }
            await playback.present(imported)
            guard playback.currentSession?.book.id == imported.book.id else {
                throw AozoraBunkoError.noReadableText
            }
            showingNowPlaying = true
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Preview/import sheet for a Project Ben-Yehuda Hebrew text work. The source
/// is text-only, so the action creates local `.voxtext` chapters for Read with
/// AI and lets the Hebrew voice be selected independently of the interface.
struct ProjectBenYehudaBookPreview: View {
    let work: ProjectBenYehudaWork
    @Binding var showingNowPlaying: Bool

    @EnvironmentObject private var libraryStore: LibraryStore
    @Environment(ProjectBenYehudaStore.self) private var projectBenYehuda
    @Environment(PlaybackCoordinator.self) private var playback
    @Environment(\.dismiss) private var dismiss

    @State private var isPreparing = false
    @State private var error: String?

    var body: some View {
        ZStack {
            VoxglassBackground()
            NavigationStack {
                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: "text.book.closed.fill")
                        .font(.system(.largeTitle))
                        .foregroundStyle(Palette.brass)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(work.displayTitle)
                            .voxFont(.title, weight: .bold)
                            .foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.leading)
                            .environment(\.layoutDirection, .rightToLeft)
                        Text(work.authorLine)
                            .voxFont(.body)
                            .foregroundStyle(Palette.ink2)
                            .multilineTextAlignment(.leading)
                            .environment(\.layoutDirection, .rightToLeft)
                    }

                    if !work.translators.isEmpty {
                        Text("Translator: \(work.translatorLine)")
                            .voxFont(.caption)
                            .foregroundStyle(Palette.ink2)
                    }

                    Label("Project Ben-Yehuda (פרויקט בן־יהודה) · Hebrew text", systemImage: "text.book.closed")
                        .voxFont(.caption, weight: .bold)
                        .foregroundStyle(Palette.brass)

                    Text("Voxglass will download this public-domain Hebrew text once, keep it on this iPhone, and read it aloud with a Hebrew system voice. Niqqud and right-to-left text are preserved.")
                        .voxFont(.body)
                        .foregroundStyle(Palette.ink2)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            if !work.genre.isEmpty {
                                Text(work.genre.capitalized)
                                    .voxFont(.caption2, weight: .bold)
                                    .foregroundStyle(Palette.brass)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(Palette.hairline))
                            }
                            Text("Death-years ≤ 1955")
                                .voxFont(.caption2, weight: .bold)
                                .foregroundStyle(Palette.ink2)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Palette.hairline))
                        }
                        Text("Public domain in Israel. This edition is limited to works whose known contributors died by 1955. Project Ben-Yehuda is a text library, so this is a Books-only source with no native audio.")
                            .voxFont(.caption)
                            .foregroundStyle(Palette.ink3)
                            .fixedSize(horizontal: false, vertical: true)
                        if !work.sourceEdition.isEmpty {
                            Text("Source edition: \(work.sourceEdition)")
                                .voxFont(.caption2)
                                .foregroundStyle(Palette.ink3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text("Source: \(work.sourceURL.absoluteString)")
                            .voxFont(.caption2)
                            .foregroundStyle(Palette.ink3)
                            .textSelection(.enabled)
                    }

                    Spacer()

                    Button {
                        Task { await addAndPreview() }
                    } label: {
                        HStack {
                            if isPreparing { ProgressView() }
                            Text(isPreparing ? "Preparing…" : "Preview with Read with AI")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.brass)
                    .disabled(isPreparing)
                }
                .padding(24)
                .navigationTitle("Book Preview")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .alert("Couldn't Prepare Book", isPresented: Binding(
                    get: { error != nil },
                    set: { if !$0 { error = nil } }
                )) {
                    Button("OK", role: .cancel) { error = nil }
                } message: {
                    Text(error ?? "")
                }
            }
        }
    }

    private func addAndPreview() async {
        isPreparing = true
        defer { isPreparing = false }
        do {
            let request = try await ProjectBenYehudaTextImporter.downloadAndPrepare(work: work)
            guard let imported = await libraryStore.importReadWithAI(request) else {
                throw ProjectBenYehudaError.noReadableText
            }
            await playback.present(imported)
            guard playback.currentSession?.book.id == imported.book.id else {
                throw ProjectBenYehudaError.noReadableText
            }
            showingNowPlaying = true
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Preview/import sheet for a Kanripo Chinese text work. The source is
/// text-only; the selected written standard is applied to the title, chapters,
/// and speech language.
struct KanripoBookPreview: View {
    let work: KanripoWork
    @Binding var showingNowPlaying: Bool

    @EnvironmentObject private var libraryStore: LibraryStore
    @Environment(KanripoStore.self) private var kanripo
    @Environment(PlaybackCoordinator.self) private var playback
    @Environment(\.dismiss) private var dismiss

    @State private var script: KanripoScript = .preferred()
    @State private var isPreparing = false
    @State private var error: String?

    private var displayTitle: String {
        work.displayTitle(script: script)
    }

    private var displayAuthors: String {
        work.authorLine(script: script)
    }

    var body: some View {
        ZStack {
            VoxglassBackground()
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Image(systemName: "text.book.closed.fill")
                            .font(.system(.largeTitle))
                            .foregroundStyle(Palette.brass)
                        Text(displayTitle)
                            .voxFont(.title, weight: .bold)
                            .foregroundStyle(Palette.ink)
                        Text(displayAuthors)
                            .voxFont(.body)
                            .foregroundStyle(Palette.ink2)
                        if let dynasty = work.dynasty, !dynasty.isEmpty {
                            Text(dynasty)
                                .voxFont(.caption)
                                .foregroundStyle(Palette.ink3)
                        }

                        Picker(KanripoCopy.text("Text"), selection: $script) {
                            Text(KanripoCopy.text("Simplified")).tag(KanripoScript.hans)
                            Text(KanripoCopy.text("Traditional")).tag(KanripoScript.hant)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("kanripo.script")

                        Label(KanripoCopy.text("Kanseki Repository (Kanripo) · Chinese text"), systemImage: "text.book.closed")
                            .voxFont(.caption, weight: .bold)
                            .foregroundStyle(Palette.brass)

                        Text(KanripoCopy.text(
                            script == .hans
                                ? "Voxglass will download this premodern Chinese text once, keep it on this iPhone, and read it aloud with a Simplified Chinese system voice. The Kanripo transcription is licensed CC BY-SA 4.0."
                                : "Voxglass will download this premodern Chinese text once, keep it on this iPhone, and read it aloud with a Traditional Chinese system voice. The Kanripo transcription is licensed CC BY-SA 4.0."
                        ))
                            .voxFont(.body)
                            .foregroundStyle(Palette.ink2)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text(work.baseEdition)
                                    .voxFont(.caption2, weight: .bold)
                                    .foregroundStyle(Palette.brass)
                                Text(work.category)
                                    .voxFont(.caption2, weight: .bold)
                                    .foregroundStyle(Palette.ink2)
                                if !work.subcategory.isEmpty {
                                    Text(work.subcategory)
                                        .voxFont(.caption2, weight: .bold)
                                        .foregroundStyle(Palette.ink2)
                                }
                            }
                            if let extent = work.extent, !extent.isEmpty {
                                Text(String(format: KanripoCopy.text("Extent: %@"), extent))
                                    .voxFont(.caption2)
                                    .foregroundStyle(Palette.ink3)
                            }
                            Text(KanripoCopy.text("Wenyuange Siku Quanshu (1782) edition. Premodern text; the transcription is CC BY-SA 4.0."))
                                .voxFont(.caption)
                                .foregroundStyle(Palette.ink3)
                                .fixedSize(horizontal: false, vertical: true)
                            if work.lowPunctuation {
                                Text(KanripoCopy.text("This is an unpunctuated WYG edition; Read with AI may pause less naturally."))
                                    .voxFont(.caption)
                                    .foregroundStyle(Palette.brass)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if work.mixedWitness {
                                Text(KanripoCopy.text("This WYG edition contains some secondary SBCK witness markers."))
                                    .voxFont(.caption)
                                    .foregroundStyle(Palette.ink3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Text(KanripoCopy.text("Main text only; interlinear commentary is omitted where present. Kanripo has no native audio, so this is a Books-only source."))
                                .voxFont(.caption)
                                .foregroundStyle(Palette.ink3)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(String(format: KanripoCopy.text("Source: %@"), work.sourceURL.absoluteString))
                                .voxFont(.caption2)
                                .foregroundStyle(Palette.ink3)
                                .textSelection(.enabled)
                        }

                        Button {
                            Task { await addAndPreview() }
                        } label: {
                            HStack {
                                if isPreparing { ProgressView() }
                                Text(isPreparing ? "Preparing…" : "Preview with Read with AI")
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.brass)
                        .disabled(isPreparing)
                    }
                    .padding(24)
                }
                .navigationTitle("Book Preview")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .alert("Couldn't Prepare Book", isPresented: Binding(
                    get: { error != nil },
                    set: { if !$0 { error = nil } }
                )) {
                    Button("OK", role: .cancel) { error = nil }
                } message: {
                    Text(error ?? "")
                }
            }
        }
    }

    private func addAndPreview() async {
        isPreparing = true
        defer { isPreparing = false }
        do {
            let request = try await KanripoTextImporter.downloadAndPrepare(
                work: work,
                script: script
            )
            guard let imported = await libraryStore.importReadWithAI(request) else {
                throw KanripoError.noReadableText
            }
            await playback.present(imported)
            guard playback.currentSession?.book.id == imported.book.id else {
                throw KanripoError.noReadableText
            }
            showingNowPlaying = true
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Preview/import sheet for a Ganjoor Persian poetry recitation.
struct GanjoorPoemPreview: View {
    let poem: GanjoorPoem
    @Binding var showingNowPlaying: Bool

    @EnvironmentObject private var libraryStore: LibraryStore
    @Environment(GanjoorStore.self) private var ganjoor
    @Environment(PlaybackCoordinator.self) private var playback
    @Environment(\.dismiss) private var dismiss

    @State private var isPreparing = false
    @State private var error: String?

    var body: some View {
        ZStack {
            VoxglassBackground()
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Image(systemName: "waveform")
                            .font(.system(.largeTitle))
                            .foregroundStyle(Palette.brass)
                        Text(poem.title)
                            .voxFont(.title, weight: .bold)
                            .foregroundStyle(Palette.ink)
                        Text(poem.poet)
                            .voxFont(.body)
                            .foregroundStyle(Palette.ink2)
                        Label("Ganjoor Persian recitation", systemImage: "waveform")
                            .voxFont(.caption, weight: .bold)
                            .foregroundStyle(Palette.brass)

                        Text(poem.attributionText)
                            .voxFont(.body)
                            .foregroundStyle(Palette.ink2)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(poem.recitationCount) recitation(s)")
                                .voxFont(.caption, weight: .bold)
                                .foregroundStyle(Palette.brass)
                            Text("Reciters permit free reuse, including commercial use, with attribution to the reciter and the original source.")
                                .voxFont(.caption)
                                .foregroundStyle(Palette.ink3)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Ganjoor is an audio-only source here; poem text and AI translations are not shipped because the site's text editions have unresolved rights.")
                                .voxFont(.caption)
                                .foregroundStyle(Palette.ink3)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Source: \(poem.sourceURL.absoluteString)")
                                .voxFont(.caption2)
                                .foregroundStyle(Palette.ink3)
                                .textSelection(.enabled)
                        }

                        Button {
                            Task { await addAndPreview() }
                        } label: {
                            HStack {
                                if isPreparing { ProgressView() }
                                Text(isPreparing ? "Preparing…" : "Preview audiobook")
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.brass)
                        .disabled(isPreparing)
                    }
                    .padding(24)
                }
                .navigationTitle("Book Preview")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .alert("Couldn't Prepare Book", isPresented: Binding(
                    get: { error != nil },
                    set: { if !$0 { error = nil } }
                )) {
                    Button("OK", role: .cancel) { error = nil }
                } message: {
                    Text(error ?? "")
                }
            }
        }
    }

    private func addAndPreview() async {
        isPreparing = true
        defer { isPreparing = false }
        do {
            guard let imported = await libraryStore.importGanjoorAudio(poem) else {
                throw GanjoorError.noPlayableAudio
            }
            await playback.present(imported)
            guard playback.currentSession?.book.id == imported.book.id else {
                throw GanjoorError.noPlayableAudio
            }
            showingNowPlaying = true
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Preview/import sheet for a Perseus or First1KGreek edition.
struct PerseusBookPreview: View {
    let work: PerseusWork
    @Binding var showingNowPlaying: Bool

    @EnvironmentObject private var libraryStore: LibraryStore
    @Environment(PerseusStore.self) private var perseus
    @Environment(PlaybackCoordinator.self) private var playback
    @Environment(\.dismiss) private var dismiss

    @State private var isPreparing = false
    @State private var error: String?

    var body: some View {
        ZStack {
            VoxglassBackground()
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Image(systemName: "text.book.closed.fill")
                            .font(.system(.largeTitle))
                            .foregroundStyle(Palette.brass)
                        Text(work.title)
                            .voxFont(.title, weight: .bold)
                            .foregroundStyle(Palette.ink)
                        Text(work.author)
                            .voxFont(.body)
                            .foregroundStyle(Palette.ink2)
                        Label(
                            work.isGreek ? "Perseus Ancient Greek edition" : "Perseus Latin edition",
                            systemImage: "text.book.closed"
                        )
                        .voxFont(.caption, weight: .bold)
                        .foregroundStyle(Palette.brass)

                        Text("Voxglass will download this CC BY-SA edition from GitHub and read it aloud with the matching system voice. The underlying classical text is public domain.")
                            .voxFont(.body)
                            .foregroundStyle(Palette.ink2)

                        VStack(alignment: .leading, spacing: 6) {
                            Text(work.source)
                                .voxFont(.caption, weight: .bold)
                                .foregroundStyle(Palette.brass)
                            if !work.editionLabel.isEmpty {
                                Text("Edition: \(work.editionLabel)")
                                    .voxFont(.caption)
                                    .foregroundStyle(Palette.ink3)
                            }
                            if let wordCount = work.wordCount {
                                Text("About \(wordCount) words.")
                                    .voxFont(.caption)
                                    .foregroundStyle(Palette.ink3)
                            }
                            Text("CC BY-SA 4.0 edition from \(work.repo).")
                                .voxFont(.caption)
                                .foregroundStyle(Palette.ink3)
                            Text(verbatim: work.citation)
                                .voxFont(.caption2)
                                .foregroundStyle(Palette.ink3)
                                .textSelection(.enabled)
                            ForEach([PerseusSource.libraryURL, work.repositoryURL], id: \.self) { url in
                                Link(destination: url) {
                                    Text(verbatim: url.absoluteString)
                                        .voxFont(.caption2)
                                        .multilineTextAlignment(.leading)
                                }
                                .tint(Palette.brass)
                            }
                        }

                        Button {
                            Task { await addAndPreview() }
                        } label: {
                            HStack {
                                if isPreparing { ProgressView() }
                                Text(isPreparing ? "Preparing…" : "Preview with Read with AI")
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.brass)
                        .disabled(isPreparing)
                    }
                    .padding(24)
                }
                .navigationTitle("Book Preview")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .alert("Couldn't Prepare Book", isPresented: Binding(
                    get: { error != nil },
                    set: { if !$0 { error = nil } }
                )) {
                    Button("OK", role: .cancel) { error = nil }
                } message: {
                    Text(error ?? "")
                }
            }
        }
    }

    private func addAndPreview() async {
        isPreparing = true
        defer { isPreparing = false }
        do {
            let request = try await PerseusTextImporter.downloadAndPrepare(work: work)
            guard let imported = await libraryStore.importReadWithAI(request) else {
                throw PerseusError.noReadableText
            }
            await playback.present(imported)
            guard playback.currentSession?.book.id == imported.book.id else {
                throw PerseusError.noReadableText
            }
            showingNowPlaying = true
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
