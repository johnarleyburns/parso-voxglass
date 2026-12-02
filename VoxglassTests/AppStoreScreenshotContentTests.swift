import Foundation
import Testing

/// Contracts for the marketing surfaces generated from the App Store
/// screenshot pipeline: Dark mode is the primary appearance, the Now Playing
/// shot uses the LibriVox Art of War recording, and the website still shows
/// the supported light appearance in its own section.
@Suite struct AppStoreScreenshotContentTests {
    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func nowPlayingScreenshotFeaturesTheLibriVoxArtOfWar() throws {
        let script = try source("scripts/generate-app-store-screenshots.sh")
        let services = try source("Voxglass/App/AppServices.swift")

        #expect(script.contains("now_playing_title=\"Art of War\""))
        #expect(services.contains("(\"Art of War\", 0, 300, 5)"))
    }

    @Test func websiteLeadsWithDarkModeAndKeepsTheLightModeSection() throws {
        let html = try source("docs/index.html")

        #expect(html.contains("assets/iphone-dark-now-playing.webp"))
        #expect(html.contains("assets/ipad-dark-listen.webp"))
        #expect(!html.contains("data-theme=\"light\""))
        #expect(html.contains("id=\"light-mode\""))
        #expect(html.contains("Full light mode support"))
        #expect(html.contains("assets/iphone-now-playing.webp"))
    }
}
