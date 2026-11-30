import SwiftUI
import VoxglassCore

struct SectionTitle: View {
    var title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    var actionTitle: LocalizedStringKey?
    var action: (() -> Void)?
    var actionIdentifier: String?
    var titleIdentifier: String?

    var usesThreeSizeTypography = false

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.controls : .body, weight: .bold)
                    .foregroundStyle(Palette.ink)
                    .accessibilityIdentifier(titleIdentifier ?? "")
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.card : .footnote)
                        .foregroundStyle(Palette.ink3)
                }
            }
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.controls : .footnote)
                    .foregroundStyle(Palette.brass)
                    .accessibilityIdentifier(actionIdentifier ?? "")
            }
        }
    }
}

struct FilterChip: View {
    var title: LocalizedStringKey
    var systemImage: String?
    var isSelected: Bool
    var height: CGFloat = 44
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .voxFont(.caption2, weight: .semibold)
                }
                Text(title)
                    .voxFont(.caption, weight: .semibold)
                    .lineLimit(1) // lineLimit-exempt: compact filter control remains one tap target
            }
            .padding(.horizontal, 14)
            .frame(height: height)
            .foregroundStyle(isSelected ? Palette.onBrass : Palette.ink)
            .background {
                Capsule()
                    .fill(isSelected ? Palette.brass : Color.white.opacity(0.08))
            }
            .overlay {
                if !isSelected {
                    Capsule()
                        .stroke(Palette.hairline, lineWidth: 1)
                }
            }
        }
        .buttonStyle(.plain)
        .tactileTap()
    }
}

/// Shared book-scope controls with the app's typography and glass surfaces.
struct BookScopeBar<Selection: Hashable>: View {
    let title: LocalizedStringKey
    @Binding var selection: Selection
    let options: [(value: Selection, title: LocalizedStringKey)]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            buttons
            ScrollView(.horizontal, showsIndicators: false) { buttons }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.value) { option in
                Button {
                    selection = option.value
                } label: {
                    Text(option.title)
                        .voxFont(LibraryScreenTypography.controls)
                        .fixedSize()
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .foregroundStyle(selection == option.value ? Palette.onBrass : Palette.ink)
                        .background(selection == option.value ? Palette.brass : Color.white.opacity(0.08), in: Capsule())
                        .overlay(Capsule().stroke(selection == option.value ? Color.clear : Palette.hairline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .tactileTap()
                .accessibilityAddTraits(selection == option.value ? .isSelected : [])
            }
        }
    }
}

/// A lightweight swipe-to-remove row for the glass shelves, which are built
/// inside a `ScrollView` rather than a system `List`.
struct SwipeToRemoveRow<Content: View>: View {
    let isEditing: Bool
    /// Some shelves (for example On My Watch) use swipe-to-remove directly,
    /// without entering a whole-list edit mode.
    var allowsSwipe = false
    let remove: () -> Void
    @ViewBuilder let content: Content
    @State private var offset: CGFloat = 0

    private var canSwipe: Bool { isEditing || allowsSwipe }

    var body: some View {
        ZStack(alignment: .trailing) {
            if offset < 0 {
                Button(role: .destructive) {
                    withAnimation { offset = 0 }
                    remove()
                } label: {
                    Label("Remove", systemImage: "trash")
                        .labelStyle(.iconOnly)
                        .frame(width: 72)
                        .frame(maxHeight: .infinity)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .background(Palette.danger)
                .transition(.opacity)
            }

            content
                .offset(x: offset)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 12)
                        .onChanged { value in
                            guard canSwipe,
                                  abs(value.translation.width) > abs(value.translation.height) else { return }
                            offset = min(0, max(-72, value.translation.width))
                        }
                        .onEnded { value in
                            guard canSwipe,
                                  abs(value.translation.width) > abs(value.translation.height) else { return }
                            withAnimation(.easeOut(duration: 0.18)) {
                                offset = value.translation.width < -28 ? -72 : 0
                            }
                        }
                )
        }
        .clipped()
        .onChange(of: isEditing) { _, editing in
            if !editing && !allowsSwipe { withAnimation { offset = 0 } }
        }
    }
}

struct VoxglassGroupedSection<Content: View>: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey?
    let content: Content

    init(
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: title, subtitle: subtitle)
            VStack(spacing: 0) {
                content
            }
            .raisedSurface()
        }
    }
}

struct VoxglassListDivider: View {
    var body: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(height: 1)
            .padding(.leading, 58)
    }
}

enum RowAccessory {
    case navigation
    case play
    case loading
    case download(OfflineState, showsNavigation: Bool, watchAvailable: Bool = false)
    case none
}

enum BookListRowStyle {
    case card
    case grouped
}

struct BookListRow: View {
    /// The row's own drawn height. Fixed so the two list screens that disable
    /// scrolling and size their `List` by row count stay in sync with it.
    static let rowContentHeight: CGFloat = 72
    /// Baseline height one grouped row occupies in a `List` — the drawn
    /// content, grouped-row breathing room, and the 5pt top + 5pt bottom
    /// `listRowInsets` the library applies.
    static let fixedRowHeight: CGFloat = rowContentHeight + 16 + 10
    /// A populated My Books row can contain a two-line title, author,
    /// narrator, progress, and watch status. The embedded non-scrolling List
    /// needs a container budget that includes those lines or it clips the
    /// narrator/status at the top of the Finished shelf.
    static let libraryRowMinimumHeight: CGFloat = 160

    var title: String
    var subtitle: String
    var tertiary: String?
    var metadata: String?
    var watchStatus: String?
    var progress: Double? = nil
    var coverURL: URL?
    var accessory: RowAccessory = .navigation
    var style: BookListRowStyle = .card
    var accessibilityLabel: String?
    var isImported: Bool = false
    var usesThreeSizeTypography = false

    var body: some View {
        styledRow
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityLabel ?? "\(title), \(subtitle)")
    }

    @ViewBuilder
    private var styledRow: some View {
        switch style {
        case .card:
            rowContent
                .padding(.vertical, 10)
                .raisedSurface()
        case .grouped:
            rowContent
                .padding(.vertical, 8)
        }
    }

    private var rowContent: some View {
        // Top-aligned, not centered: rows with more populated optional lines
        // (a "My Narration" row's real narrator/watch-status text vs. a
        // library row showing only title + subtitle) grow taller than their
        // neighbors, and centering within that variable height visibly
        // shifted the artwork and trailing accessory up or down row to row.
        // Top alignment keeps both pinned to the same offset from the row's
        // top edge regardless of how much text follows.
        HStack(alignment: .top, spacing: 12) {
            // No `.fixedSize()`: a book with a real downloaded cover has no
            // intrinsic size of its own, so the explicit frame below was
            // always respected — but the generated text+icon placeholder
            // used when a book has no artwork DOES have real intrinsic
            // content size, and `.fixedSize()` let it render at that larger
            // natural size instead of the intended 56×56, pushing the whole
            // row's artwork and trailing accessory outward for exactly the
            // books missing real cover art.
            CoverPlate(title: title, author: subtitle, coverURL: coverURL, size: 48)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.card : .subheadline, weight: .medium)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(usesThreeSizeTypography ? 1 : 0.86)
                if isImported {
                    ImportedTag(usesThreeSizeTypography: usesThreeSizeTypography)
                } else if !subtitle.isEmpty {
                    Text(subtitle)
                        .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.card : .footnote)
                        .foregroundStyle(Palette.ink3)
                        .lineLimit(1)
                }
                if let tertiary, !tertiary.isEmpty {
                    Text(tertiary)
                        .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.card : .caption)
                        .foregroundStyle(Palette.brass)
                        .lineLimit(1)
                }
                if let metadata, !metadata.isEmpty {
                    Text(metadata)
                        .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.card : .caption2)
                        .foregroundStyle(Palette.ink3)
                        .lineLimit(1)
                }
                if let watchStatus, !watchStatus.isEmpty {
                    Label(watchStatus, systemImage: "applewatch")
                        .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.card : .caption2)
                        .foregroundStyle(Palette.brass)
                        .lineLimit(1)
                }
                if let progress, progress > 0, progress < 1 {
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Palette.ink3.opacity(0.20))
                            Capsule().fill(Palette.brass).frame(width: geometry.size.width * min(max(progress, 0), 1))
                        }
                    }
                    .frame(height: 3)
                    .frame(maxWidth: 160)
                    .accessibilityHidden(true)
                }
            }

            Spacer(minLength: 8)

            rowAccessory
                .frame(width: 44, alignment: .trailing)
                .accessibilityHidden(true)
        }
        // Fixed, not `minHeight`: both list screens that use this row lay their
        // `List` out at `rowCount * BookListRow.fixedRowHeight` with scrolling
        // disabled, so every row must be exactly that tall. A `minHeight` let
        // rows with more populated optional lines (a narration's narrator +
        // watch-status text) grow past their neighbors and past the height the
        // container reserved, clipping the last rows.
        .frame(minHeight: 72)
        .alignmentGuide(.listRowSeparatorLeading) { dimensions in dimensions[.leading] }
        .padding(.horizontal, 12)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var rowAccessory: some View {
        switch accessory {
        case .navigation:
            Image(systemName: "chevron.right")
                .voxFont(.caption2, weight: .bold)
                .foregroundStyle(Palette.ink3.opacity(0.7))
                .frame(width: 24, height: 44)
        case .play:
            Image(systemName: "play.circle.fill")
                .voxFont(.title, weight: .semibold)
                .foregroundStyle(Palette.brass)
                .frame(width: 44, height: 44)
        case .loading:
            ProgressView()
                .frame(width: 44, height: 44)
        case .download(let state, let showsNavigation, let watchAvailable):
            // Leading-aligned, not the VStack default of `.center`: the
            // download icon's own HStack is 44pt wide (28 + 16 for the
            // trailing chevron), and the watch icon below it has no
            // intrinsic width of its own — centering it under that full
            // 44pt row instead of under the download icon's own 28pt
            // column visibly shifted it right by roughly half the download
            // icon's width. Giving the watch icon the same 28pt column
            // width keeps both glyphs sharing one vertical line.
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    downloadAccessory(for: state)
                    if showsNavigation {
                        Image(systemName: "chevron.right")
                            .voxFont(.caption2, weight: .bold)
                            .foregroundStyle(Palette.ink3.opacity(0.7))
                            .frame(width: 16, height: 44)
                    }
                }
                // Always shown, not just when there's a known watch-transfer
                // record — a book with no record at all is exactly a book
                // not on the watch, same as `.notAvailable`, so it should
                // render identically (outline), not disappear entirely.
                Image(systemName: "applewatch")
                    .symbolVariant(watchAvailable ? .fill : .none)
                    .voxFont(.caption, weight: .semibold)
                    .foregroundStyle(watchAvailable ? Palette.brass : Palette.ink3.opacity(0.4))
                    .frame(width: 28)
                    .accessibilityLabel(watchAvailable ? "Downloaded to Apple Watch" : "Not downloaded to Apple Watch") // l10n-exempt: state-dependent accessibility or status copy
            }
        case .none:
            EmptyView()
        }
    }

    @ViewBuilder
    private func downloadAccessory(for state: OfflineState) -> some View {
        switch state {
        case .cached:
            Image(systemName: "checkmark.circle.fill")
                .voxFont(.body, weight: .semibold)
                .foregroundStyle(Palette.brass)
                .frame(width: 28, height: 44)
                .symbolEffect(.bounce, value: state)
        case .downloading(let progress):
            ZStack {
                Circle()
                    .stroke(Palette.ink3.opacity(0.3), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: CGFloat(progress))
                    .stroke(Palette.brass, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "arrow.down")
                    .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.card : .caption2)
                    .foregroundStyle(Palette.brass)
            }
            .frame(width: 20, height: 20)
            .frame(width: 28, height: 44)
        case .notCached:
            Image(systemName: "arrow.down.circle")
                .voxFont(.body)
                .foregroundStyle(Palette.ink3)
                .frame(width: 28, height: 44)
        case .failed:
            Image(systemName: "exclamationmark.circle")
                .voxFont(.body)
                .foregroundStyle(Palette.danger)
                .frame(width: 28, height: 44)
        }
    }
}

struct DisclosureListRow: View {
    var icon: String
    var title: LocalizedStringKey
    var detail: LocalizedStringKey?
    var count: Int?
    var isEnabled: Bool = true
    var showsChevron: Bool = true

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .voxFont(.subheadline)
                .foregroundStyle(isEnabled ? Palette.brass : Palette.ink3.opacity(0.55))
                .frame(width: 32, height: 32)
                .background {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .voxFont(.subheadline, weight: .medium)
                    .foregroundStyle(isEnabled ? Palette.ink : Palette.ink2)
                    .minimumScaleFactor(0.82)
                if let detail {
                    Text(detail)
                        .voxFont(.caption2)
                        .foregroundStyle(Palette.ink3)
                }
            }

            Spacer(minLength: 10)

            if let count {
                Text("\(count)")
                    .voxFont(.caption2, weight: .semibold, design: .monospaced)
                    .foregroundStyle(Palette.ink3)
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .background {
                        Capsule()
                            .fill(Color.white.opacity(0.07))
                    }
            }

            if showsChevron {
                Image(systemName: "chevron.right")
                    .voxFont(.caption2, weight: .bold)
                    .foregroundStyle(Palette.ink3.opacity(isEnabled ? 0.7 : 0.25))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .opacity(isEnabled ? 1 : 0.62)
    }
}

struct PrimaryActionButton: View {
    var title: LocalizedStringKey
    var systemImage: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .voxFont(.subheadline, weight: .bold)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .foregroundStyle(Palette.onBrass)
                .background {
                    Capsule()
                        .fill(LinearGradient(
                            colors: [Palette.brass, Palette.brassDeep],
                            startPoint: .top, endPoint: .bottom))
                }
        }
        .buttonStyle(.plain)
        .tactileTap()
    }
}

struct SecondaryActionButton: View {
    var title: LocalizedStringKey
    var systemImage: String
    var isEnabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .voxFont(.subheadline, weight: .semibold)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 46)
                .foregroundStyle(isEnabled ? Palette.ink : Palette.ink3)
                .raisedSurface()
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .tactileTap()
    }
}

struct CompactBookRowView: View {
    var book: BookWithChapters
    var sourceTitle: String?
    var metadata: String? = nil
    var accessory: RowAccessory = .navigation
    var style: BookListRowStyle = .card
    var watchStorage: WatchBookStorageInfo?
    var isMyNarration: Bool = false
    var progress: Double? = nil

    var usesThreeSizeTypography = false

    var body: some View {
        BookListRow(
            title: book.book.title,
            subtitle: book.book.displayAuthorLine ?? "",
            tertiary: book.book.narratorLine,
            metadata: metadata,
            watchStatus: watchStorageText,
            progress: progress,
            coverURL: book.book.coverURL,
            accessory: accessory,
            style: style,
            accessibilityLabel: accessibilityText,
            isImported: book.book.displayAuthorLine == nil,
            usesThreeSizeTypography: usesThreeSizeTypography
        )
    }

    private var accessibilityText: String {
        var parts = [book.book.title]
        if let author = book.book.displayAuthorLine {
            parts.append("by \(author)")
        }
        if let metadata, !metadata.isEmpty {
            parts.append(metadata)
        }
        if let watchStorageText {
            parts.append(watchStorageText)
        }
        return parts.joined(separator: ", ")
    }

    private var watchStorageText: String? {
        watchStorage?.phoneLibraryStatusText
    }
}

struct EmptyStatePanel: View {
    var title: LocalizedStringKey
    var message: LocalizedStringKey
    var systemImage: String

    var usesThreeSizeTypography = false

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(Palette.brass)
            Text(title)
                .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.controls : .callout, weight: .semibold)
                .foregroundStyle(Palette.ink)
            Text(message)
                .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.card : .subheadline)
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .raisedSurface()
    }
}

struct ProvenanceChip: View {
    let sourceKind: SourceKind?
    var body: some View {
        let (icon, text) = badge
        HStack(spacing: 4) {
            Image(systemName: icon).voxFont(.caption2)
            Text(text)
        }
        .voxFont(.caption2, weight: .bold)
        .kerning(0.5)
        .foregroundStyle(.white)
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(Color.black.opacity(0.45), in: Capsule())
    }

    private var badge: (String, String) {
        switch sourceKind {
        case .librivox:
            return ("waveform", "LIBRIVOX")
        case .internetArchive, .internetArchiveURL:
            return ("cloud", "ARCHIVE.ORG")
        case .localFiles, .none:
            return ("iphone", "ON DEVICE")
        case .readWithAI:
            return ("text.book.closed", "READ WITH AI")
        }
    }
}

extension BookWithChapters {
    func libraryDetailLine(sourceTitle: String? = nil) -> String {
        var parts = [
            String(localized: "\(chapters.count) chapters"),
            TimeFormatting.compactDuration(totalDuration)
        ]
        if let sourceTitle, !sourceTitle.isEmpty {
            parts.append(sourceTitle)
        }
        return parts.joined(separator: " - ")
    }
}


extension SourceKind {
    var displayName: String {
        switch self {
        case .librivox:
            return "LibriVox"
        case .internetArchive:
            return "Internet Archive"
        case .internetArchiveURL:
            return String(localized: "Archive URL")
        case .localFiles:
            return String(localized: "Imported")
        case .readWithAI:
            return String(localized: "Read with AI")
        }
    }
}
