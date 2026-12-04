import SwiftUI
import VoxglassCore

/// Preview/import sheet for a Wolne Lektury work. Audio editions become native
/// audiobooks; text editions are downloaded as EPUB and read with the same
/// Read with AI path as Project Gutenberg.
struct WolneLekturyBookPreview: View {
    let book: WolneLekturyBook
    @Binding var showingNowPlaying: Bool

    @EnvironmentObject private var libraryStore: LibraryStore
    @Environment(WolneLekturyStore.self) private var wolneLektury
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

                    Text("Source: Wolne Lektury · public-domain Polish literature. Available under the source’s free licences; attribution is preserved in the book details.")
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
        book.hasAudio ? "Wolne Lektury audiobook" : "Wolne Lektury text"
    }

    private var preparationDescription: String {
        book.hasAudio
            ? "Voxglass will stream this native Polish recording and keep your position in My Books."
            : "Voxglass will download the EPUB once, keep its text on this iPhone, and read it aloud with your selected system voice."
    }

    private var actionTitle: String {
        book.hasAudio ? "Preview audiobook" : "Preview with Read with AI"
    }

    private func addAndPreview() async {
        isPreparing = true
        defer { isPreparing = false }
        do {
            let detail = try await wolneLektury.detail(for: book)
            if !detail.audioFiles.isEmpty {
                guard let imported = await libraryStore.importWolneLekturyAudio(book, detail: detail) else {
                    throw WolneLekturyError.noPlayableAudio
                }
                await playback.present(imported)
                guard playback.currentSession?.book.id == imported.book.id else {
                    throw WolneLekturyError.noPlayableAudio
                }
                showingNowPlaying = true
                dismiss()
                return
            }

            guard let epubURL = detail.epubURL else {
                throw WolneLekturyError.noReadableText
            }
            let request = try await ReadWithAIImporter.downloadAndPrepare(
                epubURL: epubURL,
                sourceTitle: "Wolne Lektury",
                sourceURL: book.detailsURL,
                stableIdentifier: "wolne-\(book.slug)",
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
