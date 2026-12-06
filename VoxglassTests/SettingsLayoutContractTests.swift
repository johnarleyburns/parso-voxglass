import Foundation
import Testing

/// Settings stays scannable: the long preference groups collapse, and the
/// Apple Watch section reports status/usage rather than duplicating My Books.
@Suite struct SettingsLayoutContractTests {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func longPreferenceSectionsAreCollapsible() throws {
        let settings = try source("Voxglass/Features/Settings/SettingsView.swift")

        #expect(settings.contains("private struct CollapsibleSettingsSection<Content: View>: View"))
        #expect(settings.contains("withAnimation(Motion.standard) { isExpanded.toggle() }"))
        #expect(settings.contains("CollapsibleSettingsSection(title: \"Languages\"") && settings.contains("identifier: \"settings.languages\""))
        #expect(settings.contains("CollapsibleSettingsSection(title: \"Storage & Cache\"") && settings.contains("identifier: \"settings.storage\""))
        #expect(settings.contains("CollapsibleSettingsSection(title: \"Playback\"") && settings.contains("identifier: \"settings.playback\""))
    }

    @Test func appleWatchSettingsShowStatusAndUsageWithoutBookRows() throws {
        let settings = try source("Voxglass/Features/Settings/SettingsView.swift")
        let start = try #require(settings.range(of: "private struct AppleWatchStatusSection: View {"))
        let end = try #require(settings.range(
            of: "struct SyncStatusSummary: View {",
            range: start.upperBound..<settings.endIndex
        ))
        let section = settings[start.lowerBound..<end.lowerBound]

        #expect(section.contains("relay.connectionStatusText"))
        #expect(section.contains("watchsync.storageSummary"))
        #expect(section.contains("relay.lastWatchReportDate"))
        #expect(section.contains("relay.lastCatalogSentDate"))
        #expect(section.contains("SyncDiagnosticsView()"))
        #expect(!section.contains("ForEach"))
        #expect(!section.contains("Toggle("))
        #expect(!section.contains("sync.book."))
    }

    @Test func diagnosticsDoNotListBookTitles() throws {
        let settings = try source("Voxglass/Features/Settings/SettingsView.swift")

        #expect(!settings.contains("watchStalledBookTitles"))
        #expect(!settings.contains("ForEach(phoneAudioRelay.watchStalledBookTitles"))
    }
}
