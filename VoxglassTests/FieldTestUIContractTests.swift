import Foundation
import Testing

/// Field-test UI contracts: supporter badge visibility, the On My Watch
/// management surface, and the compact mini-player.
@Suite struct FieldTestUIContractTests {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func supporterBadgeCanBeHiddenIndependentlyOfSupport() throws {
        let preferences = try source("Voxglass/Core/AppPreferencesStore.swift")
        let listen = try source("Voxglass/Features/Listen/ListenView.swift")
        let settings = try source("Voxglass/Features/Settings/SettingsView.swift")

        #expect(preferences.contains("showSupporterBadge"))
        #expect(listen.contains("@AppStorage(AppPreferencesStore.Keys.showSupporterBadge)"))
        #expect(listen.contains("isSupporter && showSupporterBadge"))
        #expect(settings.contains("Show Supporter badge"))
        #expect(settings.contains("settings.showSupporterBadge"))
    }

    @Test func onMyWatchUsesTheWatchTransferPattern() throws {
        let library = try source("Voxglass/Features/Library/LibraryView.swift")

        #expect(library.contains("library.watchBluetoothTip"))
        #expect(library.contains("For faster Apple Watch transfers"))
        #expect(library.contains("CompactBookRowView"))
        #expect(library.contains("watchBookStatus(for:"))
        #expect(library.contains("progressFraction"))
        #expect(library.contains("Try Again"))
        #expect(library.contains("retryStalledBookTransferToWatch"))
        #expect(library.contains("SwipeToRemoveRow"))
        #expect(library.contains("pendingWatchRemoval"))
        #expect(library.contains("Remove from Apple Watch?"))
        #expect(library.contains("Removal sent to Apple Watch."))
        #expect(library.contains("library.watchToast"))
    }

    @Test func miniPlayerDropsSkipButtonsAndGivesTheTitleTwoRows() throws {
        let mini = try source("Voxglass/Features/Chrome/MiniPlayerAccessory.swift")

        #expect(!mini.contains("chrome.miniPlayer.skipBackward"))
        #expect(!mini.contains("chrome.miniPlayer.skipForward"))
        #expect(!mini.contains("expandedControls"))
        #expect(mini.contains(".voxType(.subheadline)"))
        #expect(mini.contains(".lineLimit(2)"))
        #expect(mini.contains(".padding(.vertical, placement == .inline ? 14 : 18)"))
    }

    @Test func swipeToRemoveCanBeUsedWithoutWholeListEditMode() throws {
        let components = try source("Voxglass/DesignSystem/VoxglassComponents.swift")

        #expect(components.contains("var allowsSwipe"))
        #expect(components.contains("isEditing || allowsSwipe"))
    }
}
