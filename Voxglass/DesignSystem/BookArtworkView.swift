import SwiftUI
import VoxglassCore

/// Compatibility wrapper while feature call sites migrate to `CoverPlate`.
@available(*, deprecated, message: "Use CoverPlate")
struct BookCoverView: View {
    var title: String
    var coverURL: URL?
    var cornerRadius: CGFloat = 14
    var body: some View {
        CoverPlate(title: title, author: nil, coverURL: coverURL, size: 68)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Compatibility wrapper while feature call sites migrate to `CoverPlate`.
@available(*, deprecated, message: "Use CoverPlate")
struct SquareBookCoverView: View {
    var title: String
    var size: CGFloat
    var coverURL: URL?
    var cornerRadius: CGFloat = 14
    var showBorder: Bool = true
    var body: some View {
        CoverPlate(title: title, author: nil, coverURL: coverURL, size: size)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay { if showBorder { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).stroke(Palette.hairline) } }
    }
}

/// Compatibility wrapper while feature call sites migrate to `CoverPlate`.
@available(*, deprecated, message: "Use CoverPlate")
struct BookArtworkView: View {
    var title: String
    var size: CGFloat = 68
    var coverURL: URL?
    var cornerRadius: CGFloat = 12
    var showBorder: Bool = true
    var author: String?
    var shape: CoverPlate.Shape = .square

    var body: some View {
        CoverPlate(title: title, author: author, coverURL: coverURL, size: size, shape: shape)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay { if showBorder { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).stroke(Palette.hairline) } }
            .accessibilityHidden(true)
    }
}

struct CollectionArtworkView: View {
    var title: String
    var systemImage: String
    var assetName: String?
    var remoteImageURL: URL?

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let assetName, UIImage(named: assetName) != nil {
                Image(assetName).resizable().scaledToFill()
            } else {
                CoverPlate(title: title, author: nil, coverURL: remoteImageURL, size: 180)
                Image(systemName: systemImage).font(.title2).foregroundStyle(.white.opacity(0.88)).padding(14)
            }
        }
        .clipped()
        .overlay { RoundedRectangle(cornerRadius: Radius.card, style: .continuous).stroke(Palette.hairline) }
        .accessibilityHidden(true)
    }
}

struct VisualSummaryRow: View {
    var artworkURL: URL?
    var fallbackTitle: String
    var systemImage: String
    var title: String
    var subtitle: String
    var metadata: String?
    var trailingSystemImage: String?

    var body: some View {
        HStack(spacing: 12) {
            if artworkURL != nil { CoverPlate(title: fallbackTitle, author: nil, coverURL: artworkURL, size: 48) }
            else { Image(systemName: systemImage).foregroundStyle(Palette.brass).frame(width: 44, height: 44).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9)) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).voxType(.bookTitle).foregroundStyle(Palette.ink).lineLimit(2).minimumScaleFactor(0.82)
                Text(subtitle).voxType(.meta).foregroundStyle(Palette.ink3)
                if let metadata { Text(metadata).voxType(.meta).foregroundStyle(Palette.ink3) }
            }
            Spacer(minLength: 8)
            if let trailingSystemImage { Image(systemName: trailingSystemImage).foregroundStyle(Palette.ink3.opacity(0.7)) }
        }
        .padding(12)
        .contentShape(Rectangle())
    }
}

struct HorizontalCatalogCard: View {
    var result: InternetArchiveSearchResult
    var usesThreeSizeTypography = false
    var cardWidth: CGFloat = 132
    var body: some View {
        HorizontalBookCard(
            title: result.title,
            author: result.displayAuthorLine,
            coverURL: result.coverURL,
            usesThreeSizeTypography: usesThreeSizeTypography,
            cardWidth: cardWidth
        )
    }
}

/// Shared shelf card layout keeps Listen and Discover shelves aligned even
/// when titles or author credits wrap to different numbers of lines.
struct HorizontalBookCard: View {
    var title: String
    var author: String?
    var coverURL: URL?
    var usesThreeSizeTypography = false
    var cardWidth: CGFloat = 132
    @ScaledMetric(relativeTo: .footnote) private var uniformTitleHeight: CGFloat = 54
    @ScaledMetric(relativeTo: .headline) private var titleHeight: CGFloat = 63
    @ScaledMetric(relativeTo: .footnote) private var authorHeight: CGFloat = 48

    private var resolvedTitleHeight: CGFloat { usesThreeSizeTypography ? uniformTitleHeight : titleHeight }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CoverPlate(title: title, author: author, coverURL: coverURL, size: cardWidth)
            Text(title)
                .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.card : .headline, weight: .medium)
                .fontDesign(usesThreeSizeTypography ? .default : .serif)
                .foregroundStyle(Palette.ink)
                .lineLimit(3)
                .frame(maxWidth: .infinity, minHeight: resolvedTitleHeight, maxHeight: resolvedTitleHeight, alignment: .topLeading)
                .padding(.top, 7)
            if let author, !author.isEmpty {
                Text(author)
                    .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.card : .footnote)
                    .foregroundStyle(Palette.ink3)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, minHeight: authorHeight, maxHeight: authorHeight, alignment: .topLeading)
                    .padding(.top, 1)
            } else {
                Color.clear
                    .frame(height: authorHeight + 1)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: cardWidth, height: cardWidth + 10 + resolvedTitleHeight + authorHeight, alignment: .topLeading)
    }
}

/// The larger iPad reading card: artwork on the left, title/author/metadata to
/// the right, and the book description spanning the full card width below.
struct LargeBookCard: View {
    var title: String
    var author: String?
    var description: String?
    var coverURL: URL?
    var metadata: String?
    var accessory: RowAccessory = .none
    var progress: Double? = nil
    var isImported = false
    var style: LargeBookCardStyle = .card
    var coverSize: CGFloat = LayoutMetrics.shelfCoverSize
    var usesThreeSizeTypography = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                CoverPlate(title: title, author: author, coverURL: coverURL, size: coverSize)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .voxFont(LibraryScreenTypography.controls, weight: .semibold)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    if isImported {
                        ImportedTag(usesThreeSizeTypography: usesThreeSizeTypography)
                    } else if let author, !author.isEmpty {
                        Text(author)
                            .voxFont(LibraryScreenTypography.card)
                            .foregroundStyle(Palette.ink2)
                            .lineLimit(2)
                    }
                    if let metadata, !metadata.isEmpty {
                        Text(metadata)
                            .voxFont(LibraryScreenTypography.card)
                            .foregroundStyle(Palette.brass)
                            .lineLimit(2)
                    }
                    if let progress, progress > 0, progress < 1 {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Palette.ink3.opacity(0.20))
                                Capsule()
                                    .fill(Palette.brass)
                                    .frame(width: geometry.size.width * min(max(progress, 0), 1))
                            }
                        }
                        .frame(height: 3)
                        .frame(maxWidth: 220)
                        .accessibilityHidden(true)
                    }
                }

                Spacer(minLength: 8)

                if hasAccessory {
                    accessoryView
                        .frame(width: 44, alignment: .trailing)
                        .accessibilityHidden(true)
                }
            }

            if let description, !description.isEmpty {
                Text(description)
                    .voxFont(LibraryScreenTypography.card)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .modifier(LargeBookCardSurface(style: style))
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var accessoryView: some View {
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
        default:
            EmptyView()
        }
    }

    private var hasAccessory: Bool {
        if case .none = accessory { return false }
        return true
    }
}

enum LargeBookCardStyle {
    case card
    case grouped
}

private struct LargeBookCardSurface: ViewModifier {
    let style: LargeBookCardStyle

    @ViewBuilder
    func body(content: Content) -> some View {
        switch style {
        case .card:
            content.raisedSurface()
        case .grouped:
            content
        }
    }
}

extension Book {
    /// A display-only author fallback for imported books and a filter for
    /// archive placeholder credits that should not appear in the UI.
    var displayAuthorLine: String? {
        let names = authors
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !Self.isUnknownAuthor($0) }
        if !names.isEmpty { return names.joined(separator: ", ") }
        guard authors.isEmpty || authors == ["Local Files"] else { return nil }
        return ImportedTitles.parse(title).author
    }

    private static func isUnknownAuthor(_ value: String) -> Bool {
        let normalized = value.lowercased().replacingOccurrences(of: "  ", with: " ")
        return normalized == "unknown"
            || normalized == "unknown author"
            || normalized == "uknown author"
            || normalized == "uknown"
    }
}

struct ImportedTag: View {
    var usesThreeSizeTypography = false

    var body: some View {
        Text("IMPORTED")
            .voxFont(usesThreeSizeTypography ? LibraryScreenTypography.card : .caption2, weight: usesThreeSizeTypography ? .regular : .bold)
            .tracking(usesThreeSizeTypography ? 0 : 0.6)
            .foregroundStyle(Palette.ink2)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .overlay { RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.14)) }
    }
}
