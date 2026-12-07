import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Shared size decisions for the larger iPad reading surfaces. iPhone keeps
/// the compact shelf card; iPad uses a wider card with the title/author to the
/// right of the artwork and a description underneath.
enum LayoutMetrics {
    static var isPad: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        false
        #endif
    }

    /// Artwork used by Continue Listening and the large iPad shelf cards.
    static var shelfCoverSize: CGFloat { isPad ? 200 : 132 }

    static var largeCardWidth: CGFloat { 460 }
    /// The tall card height used by the Listen carousel.
    static var largeCardHeight: CGFloat { 440 }
    /// Grid cards size to their content. This small floor keeps short cards
    /// visually consistent without reserving the carousel's 440-point height
    /// and leaving a large blank area below each book.
    static var gridCardMinHeight: CGFloat { 220 }
    static var largeListRowMinimumHeight: CGFloat { 320 }

    static var jumpBackInColumns: Int { isPad ? 2 : 1 }
}
