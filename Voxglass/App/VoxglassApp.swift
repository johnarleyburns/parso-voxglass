// SPDX-License-Identifier: GPL-3.0-or-later
//
// Voxglass — Copyright (C) 2026 John Arley Burns.
// Licensed under the GNU General Public License v3.0 or later, with an
// additional permission under GPLv3 §7 allowing distribution through
// Apple's App Store. Full text, including that permission: ../../LICENSE.
// Source: https://github.com/johnarleyburns/parso-voxglass

import Foundation
import SwiftUI
import VoxglassCore
import os

@main
struct VoxglassApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var services = AppServices.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(services.libraryStore)
                .environment(services.catalogStore)
                .environment(services.gutenbergIndexStore)
                .environment(services.wolneLekturyStore)
                .environment(services.liberLiberStore)
                .environment(services.litteratureAudioStore)
                .environment(services.aozoraBunkoStore)
                .environment(services.projectBenYehudaStore)
                .environment(services.kanripoStore)
                .environment(services.ganjoorStore)
                .environment(services.perseusStore)
                .environment(services.playbackCoordinator)
                .environmentObject(services.homeRecommendationStore)
                .environmentObject(services.offlineDownloadManager)
                .environmentObject(services.listeningStatsStore)
                .environmentObject(services.folderWatchService)
                .environmentObject(services.playlistStore)
                .environmentObject(services.libraryBackupService)
                .environmentObject(services.phoneAudioRelay)
                .task {
                    await services.bootstrapOnce()
                    #if DEBUG
                    await services.prepareScreenshotsIfRequested()
                    #endif
                }
                .onChange(of: scenePhase) { _, newPhase in
                    services.playbackCoordinator.handleScenePhase(newPhase)
                }
        }
    }
}

/// Small, durable launch breadcrumb for failures that never become a crash
/// report. iOS watchdog terminations and jetsam events can leave TestFlight
/// with no ordinary exception report, while this file still tells us which
/// bootstrap phase was active on the next launch.
@MainActor
final class LaunchDiagnostics {
    static let shared = LaunchDiagnostics()

    private static let logger = Logger(subsystem: "guru.parso.voxglass", category: "launch")
    private let fileURL: URL
    private var record: [String: Any] = [:]

    private init() {
        let support = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.temporaryDirectory
        let directory = support.appendingPathComponent("Voxglass", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("launch-diagnostics.json")

        if let data = try? Data(contentsOf: fileURL),
           let previous = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let state = previous["state"] as? String,
           state == "running" || state == "deferred" {
            let phase = previous["phase"] as? String ?? "unknown"
            Self.logger.error("previous launch ended during phase=\(phase, privacy: .public)")
        }
    }

    func begin() {
        record = [
            "state": "running",
            "phase": "app-delegate",
            "startedAt": Date().timeIntervalSince1970,
            "updatedAt": Date().timeIntervalSince1970
        ]
        write()
        Self.logger.info("launch started")
    }

    func phase(_ name: String) {
        record["phase"] = name
        record["updatedAt"] = Date().timeIntervalSince1970
        write()
        Self.logger.info("launch phase=\(name, privacy: .public)")
    }

    func markInteractive() {
        record["state"] = "ready"
        record["phase"] = "interactive"
        record["updatedAt"] = Date().timeIntervalSince1970
        write()
        Self.logger.info("launch interactive")
    }

    /// Separate from `phase` so a stalled offline-session activation is
    /// distinguishable from `interactive` in the next launch's breadcrumb.
    func noteOfflineSession(_ status: String) {
        record["offlineSession"] = status
        record["updatedAt"] = Date().timeIntervalSince1970
        write()
        Self.logger.info("offline-session \(status, privacy: .public)")
    }

    func beginDeferredWork() {
        record["state"] = "deferred"
        record["updatedAt"] = Date().timeIntervalSince1970
        write()
    }

    func finishDeferredWork() {
        record["state"] = "ready"
        record["phase"] = "complete"
        record["updatedAt"] = Date().timeIntervalSince1970
        write()
        Self.logger.info("launch bootstrap complete")
    }

    private func write() {
        guard JSONSerialization.isValidJSONObject(record),
              let data = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]) else {
            return
        }
        try? data.write(to: fileURL, options: .atomic)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        LaunchDiagnostics.shared.begin()
        return true
    }

    func application(
        _ application: UIApplication,
        handleEventsForBackgroundURLSession identifier: String,
        completionHandler: @escaping () -> Void
    ) {
        let hasManager = OfflineBackgroundEventRelay.shared.receive(
            identifier: identifier,
            completionHandler: completionHandler
        )
        if !hasManager {
            // Background relaunch before any manager exists: build services
            // outside this callback, then activate (which delivers the handler).
            Task { await AppServices.shared.offlineDownloadManager.activateSession() }
        }
    }
}

#if DEBUG
/// Debug-only launch hooks used by `scripts/generate-app-store-screenshots.sh`.
/// Compiled out of Release/App Store builds.
enum ScreenshotAutomation {
    static var seedLibraryRequested: Bool {
        value(for: "-VoxglassScreenshotSeed") != nil
    }

    static var searchQuery: String? {
        value(for: "-VoxglassScreenshotSearch")
    }

    static var nowPlayingTitle: String? {
        value(for: "-VoxglassScreenshotNowPlaying")
    }

    /// App language used for localized marketing screenshots. The simulator
    /// system language is set by the capture script; this flag additionally
    /// restricts the seeded library and language filter to the same language.
    static var language: String? {
        value(for: "-VoxglassScreenshotLanguage")
    }

    static var libraryLanguageID: String? {
        switch language {
        case "en", "en-GB": return "eng"
        case "de": return "deu"
        case "fr": return "fre"
        case "es": return "spa"
        case "it": return "ita"
        case "pt-BR": return "por"
        case "nl": return "nld"
        case "ja": return "jpn"
        case "zh-Hans", "zh-Hant": return "zho"
        case "ru": return "rus"
        case "pl": return "pol"
        case "he": return "heb"
        case "fa": return "fas"
        case "fi": return "fin"
        case "el": return "ell"
        default: return nil
        }
    }

    static var carPlayPreviewRequested: Bool {
        value(for: "-VoxglassCarPlayScreenshot") != nil
    }

    static var settingsRequested: Bool {
        value(for: "-VoxglassScreenshotSettings") != nil
    }

    /// Debug-only hook for the "Bring your own book" website screenshot.
    static var addBookRequested: Bool {
        value(for: "-VoxglassScreenshotAddBook") != nil
    }

    static var purchaseRequested: Bool {
        value(for: "-VoxglassScreenshotPurchase") != nil
    }

    /// Localized store screenshots must not show English Gutenberg results in
    /// a French, Spanish, etc. Find screen. Restrict the Find source to
    /// LibriVox, whose query already applies the selected language filter.
    static var findLibriVoxOnly: Bool {
        value(for: "-VoxglassScreenshotFindLibriVoxOnly") != nil
    }

    static var seedMarkerURL: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("VoxglassScreenshotsSeeded")
    }

    /// Written by the presented Now Playing sheet so the capture script can
    /// wait for the screen it is supposed to record instead of racing a fixed
    /// sleep and saving the Listen screen twice.
    static var nowPlayingReadyMarkerURL: URL {
        seedMarkerURL.deletingLastPathComponent()
            .appendingPathComponent("VoxglassScreenshotNowPlayingReady")
    }

    static func writeNowPlayingReadyMarker() {
        try? Data("ready".utf8).write(to: nowPlayingReadyMarkerURL)
    }

    private static func value(for flag: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: flag),
              arguments.indices.contains(index + 1) else { return nil }
        let value = arguments[index + 1].trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
#endif
