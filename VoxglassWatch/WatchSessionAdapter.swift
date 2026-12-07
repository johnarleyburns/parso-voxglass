import Foundation
import AVFoundation
@preconcurrency import WatchConnectivity
import VoxglassWatchProtocol
import VoxglassWatchCore

/// Native messaging handles metadata; Apple file transfer handles only AAC audio and artwork.
@MainActor
final class WatchSessionAdapter: NSObject, ObservableObject {
    static let shared = WatchSessionAdapter()
    @Published private(set) var isReachable = false
    @Published private(set) var snapshot: WatchLibrarySnapshot?
    @Published private(set) var connectionError: String?
    @Published private(set) var phoneTransferProgress: [WatchBookID: (done: Int, total: Int)] = [:]
    @Published private(set) var bookReports: [WatchBookID: WatchManifestAcknowledgement] = [:]
    @Published private(set) var isSyncing = false
    @Published private(set) var syncNeedsAttention = false
    private var syncGeneration = 0
    @Published private(set) var syncMessage: String?
    @Published private(set) var lastCatalogDate: Date?
    @Published private(set) var isReconciling = false
    @Published private(set) var audioReceipt = UserDefaults.standard.string(forKey: "watch.audioReceipt") ?? "No audio received yet."
    @Published private(set) var artworkReceipt = "No artwork received this session."
    @Published private(set) var reportMessage = "No watch report sent this session."
    private var reportGeneration = 0
    private var catalogGeneration: UInt64 = 0
    private var committedGeneration: UInt64 = 0
    nonisolated private static let catalogIngestor = WatchCatalogIngestor()
    // Guards only small UserDefaults bookkeeping shared by native file callbacks and MainActor
    // catalog callbacks. It is never held across file I/O; `files` owns all disk mutation.
    nonisolated private static let metadataLock = NSLock()
    nonisolated private static let files = WatchDownloadedFiles()
    private var lastReceivedBookID: WatchBookID?
    private let smoke = ProcessInfo.processInfo.arguments.contains("-uiTestSeed")
        || ProcessInfo.processInfo.arguments.contains("-VoxglassWatchScreenshotSeed")
        || ProcessInfo.processInfo.environment["VOXGLASS_WATCH_SMOKE_ALICE"] == "1"
    private static let snapshotKey = "watch.librarySnapshot"
    static let resetKey = "watch.listeningResetPending"
    private static let installEpochKey = "watch.installEpoch"
    private static var audioRoot: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DownloadedBooks", isDirectory: true)
    }
    /// A random ID minted once per fresh watch-app install, persisted in this app's own
    /// `UserDefaults` — which a delete + reinstall wipes, same as `"watch.reportRevision"`. Lets the
    /// phone's `WatchCatalogAcceptanceResolver` tell "this report's revision is lower because the
    /// watch was reinstalled" apart from a genuinely stale/out-of-order delivery.
    private static var installEpoch: String {
        if let existing = UserDefaults.standard.string(forKey: installEpochKey) { return existing }
        let fresh = UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: installEpochKey)
        return fresh
    }

    override init() {
        super.init()
        if UserDefaults.standard.bool(forKey: Self.resetKey) {
            // Deletion runs off MainActor; the reset flag survives until cleanup succeeds.
            startPendingReset()
        } else { loadSnapshot() }
        if smoke { seedSmoke(); return }
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
        reconcileFiles(forceReport: true)
    }

    private func loadSnapshot() {
        if let data = UserDefaults.standard.data(forKey: Self.snapshotKey) {
            snapshot = try? JSONDecoder().decode(WatchLibrarySnapshot.self, from: data)
        }
    }

    /// A confirmed reset applies before opening the listening state. Narration outboxes are
    /// deliberately excluded: unsubmitted review events must never be erased.
    private func startPendingReset() {
        let root = Self.audioRoot
        Task { [weak self] in
            do {
                _ = try await Self.files.resetDownloadedState(at: root)
                guard let self else { return }
                Self.metadataLock.withLock {
                    for key in [Self.snapshotKey, "watch.downloaded", "watch.listened", "watch.audioReceipt", "watch.removedBookIDs", "watch.bookRevisions", Self.resetKey] {
                        UserDefaults.standard.removeObject(forKey: key)
                    }
                }
                WatchContinueListeningStore.save(nil)
                await Self.catalogIngestor.resetState()
                snapshot = nil
                bookReports = [:]
                phoneTransferProgress = [:]
                audioReceipt = "No audio received yet."
            } catch {
                guard let self else { return }
                connectionError = "Reset failed: \(error.localizedDescription). Relaunch to retry."
                if snapshot == nil { loadSnapshot() }
                reconcileFiles(forceReport: true)
            }
        }
    }

    /// Refresh local diagnostics and consume the phone's latest retained context, never request it.
    func refresh() {
        guard !smoke, WCSession.isSupported() else { return }
        isReachable = WCSession.default.activationState == .activated && WCSession.default.isReachable
        apply(WCSession.default.receivedApplicationContext)
        reconcileFiles(forceReport: true)
    }

    /// The sole watch-initiated sync request is live-only, matching Cladiron's settings sync.
    func syncNow() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              WCSession.default.isReachable else {
            isReachable = false
            syncMessage = "Sync Now available when connected to iPhone."
            return
        }
        guard !isSyncing else { return }
        isSyncing = true
        syncNeedsAttention = false
        syncGeneration += 1
        let generation = syncGeneration
        syncMessage = "Sync sent."
        guard let data = try? WatchProtocolEnvelope.encode(kind: .reconcileRequest,
            payload: [String: String](), libraryID: snapshot?.pairedLibraryID ?? .unknown) else {
            isSyncing = false
            syncNeedsAttention = true
            syncMessage = String(localized: "Tap Sync to try again")
            return
        }
        // `replyHandler`/`errorHandler` closures written inline inside this @MainActor class
        // silently inherit MainActor isolation — but WCSession (imported `@preconcurrency`) invokes
        // them on its own background delegate queue, not the main actor. That mismatch isn't a
        // compile error here; it's a Swift 6 runtime isolation trap the instant Apple calls back,
        // which is exactly what made tapping "Sync Now" crash. `@Sendable` keeps these closures from
        // inheriting isolation; any state they touch still hops back via `Task { @MainActor in }`.
        WCSession.default.sendMessage(WatchProtocolEnvelope.dictionary(for: data), replyHandler: { @Sendable _ in },
            errorHandler: { @Sendable [weak self] error in
                let message = error.localizedDescription
                Task { @MainActor in
                    guard let self, self.isSyncing, self.syncGeneration == generation else { return }
                    self.isSyncing = false
                    self.syncNeedsAttention = true
                    self.syncMessage = message
                }
            })
        Task { [weak self] in
            do { try await Task.sleep(for: .seconds(8)) } catch { return }
            guard let self, isSyncing, syncGeneration == generation else { return }
            isSyncing = false
            syncNeedsAttention = true
            syncMessage = "Sync sent. No updated iPhone catalog received yet."
        }
    }

    /// Receipt only extracts immutable `Data` and a generation token; parsing, validation, and
    /// snapshot persistence happen in `catalogIngestor`, off MainActor.
    private func apply(_ dictionary: [String: Any]) {
        guard let data = WatchProtocolEnvelope.payloadData(in: dictionary) else { return }
        catalogGeneration += 1
        let generation = catalogGeneration
        let current = snapshot
        Task { [weak self] in
            let route = await Self.catalogIngestor.route(data, generation: generation, current: current)
            guard let self else { return }
            switch route {
            case .unreadable: break
            case .other(let envelope): handle(envelope)
            case .catalog(let result): commit(result)
            }
        }
    }

    /// The minimal atomic MainActor commit of an accepted catalog.
    private func commit(_ result: WatchCatalogIngestionResult) {
        guard case .accepted(let catalog) = result, catalog.generation > committedGeneration else { return }
        committedGeneration = catalog.generation
        Self.metadataLock.lock()
        defer { Self.metadataLock.unlock() }
        let value = catalog.snapshot
        snapshot = value
        lastCatalogDate = catalog.sentAt
        isSyncing = false
        syncNeedsAttention = false
        syncMessage = "Sync updated."
        connectionError = nil
        var removed = Set(UserDefaults.standard.stringArray(forKey: "watch.removedBookIDs") ?? [])
        var revisions = UserDefaults.standard.dictionary(forKey: "watch.bookRevisions") ?? [:]
        for book in catalog.books {
            let latest = revisions[book.bookID] as? Int64 ?? 0
            if book.metadataRevision > latest, !book.isRemoving { removed.remove(book.bookID) }
            revisions[book.bookID] = max(latest, book.metadataRevision)
        }
        UserDefaults.standard.set(revisions, forKey: "watch.bookRevisions")
        UserDefaults.standard.set(Array(removed), forKey: "watch.removedBookIDs")
        if catalog.needsReconciliation { reconcileFiles(forceReport: true) }
        else if !isReconciling { publishCurrentReports() }
    }

    private func handle(_ envelope: WatchProtocolEnvelope) {
        // Only small metadata is guarded here; file I/O never runs under this lock.
        Self.metadataLock.lock()
        defer { Self.metadataLock.unlock() }
        switch envelope.kind {
        case .removeBookDownload:
            guard let manifest = try? envelope.decodePayload(WatchManifest.self),
                  WatchPhonePushFiles.safeComponent(manifest.bookID.rawValue) else { return }
            var revisions = UserDefaults.standard.dictionary(forKey: "watch.bookRevisions") ?? [:]
            guard manifest.revision >= (revisions[manifest.bookID.rawValue] as? Int64 ?? 0) else { return }
            revisions[manifest.bookID.rawValue] = manifest.revision
            UserDefaults.standard.set(revisions, forKey: "watch.bookRevisions")
            var removed = Set(UserDefaults.standard.stringArray(forKey: "watch.removedBookIDs") ?? [])
            removed.insert(manifest.bookID.rawValue)
            UserDefaults.standard.set(Array(removed), forKey: "watch.removedBookIDs")
            let root = Self.audioRoot
            let bookID = manifest.bookID
            let revision = manifest.revision
            let libraryID = envelope.pairedLibraryID
            Task { [weak self] in
                do {
                    try await Self.files.removeBook(bookID: bookID, at: root)
                    guard let self else { return }
                    Self.metadataLock.withLock {
                        bookReports.removeValue(forKey: bookID)
                        phoneTransferProgress.removeValue(forKey: bookID)
                        snapshot?.books.removeAll { $0.id == bookID }
                    }
                    if let reduced = snapshot { Task { await Self.catalogIngestor.persist(reduced) } }
                    var removal = WatchManifestAcknowledgement(bookID: bookID, revision: revision,
                        complete: false, installedBytes: 0)
                    removal.isRemoval = true
                    report(removal, libraryID: libraryID)
                    reconcileFiles()
                } catch {
                    // No removal acknowledgement; catalog/report state stays so the phone can retry.
                    self?.connectionError = "Removal failed: \(error.localizedDescription)"
                }
            }
        case .reconcileRequest:
            reconcileFiles(forceReport: true)
        default: break
        }
    }

    /// Local removal also reports a tombstone so the phone can retire its selection.
    func removeLocalBook(_ book: WatchBookDTO) async throws {
        try await Self.files.removeBook(bookID: book.id, at: Self.audioRoot)
        Self.metadataLock.withLock {
            var removed = Set(UserDefaults.standard.stringArray(forKey: "watch.removedBookIDs") ?? [])
            removed.insert(book.id.rawValue)
            UserDefaults.standard.set(Array(removed), forKey: "watch.removedBookIDs")
            snapshot?.books.removeAll { $0.id == book.id }
            bookReports.removeValue(forKey: book.id)
            phoneTransferProgress.removeValue(forKey: book.id)
        }
        if let snapshot { await Self.catalogIngestor.persist(snapshot) }
        var removal = WatchManifestAcknowledgement(bookID: book.id, revision: book.metadataRevision,
            complete: false, installedBytes: 0)
        removal.isRemoval = true
        report(removal)
        reconcileFiles()
    }

    private func reconcileFiles(forceReport: Bool = false) {
        guard !smoke, let snapshot else { return }
        reportGeneration += 1
        let generation = reportGeneration
        isReconciling = true
        let root = Self.audioRoot
        Task { [weak self] in
            let reports = await Task.detached {
                snapshot.books.map { WatchPhonePushFiles.report(book: $0, root: root) }
            }.value
            guard let self, generation == reportGeneration else { return }
            isReconciling = false
            let old = bookReports
            bookReports = Dictionary(uniqueKeysWithValues: reports.map { ($0.bookID, $0) })
            phoneTransferProgress = Dictionary(uniqueKeysWithValues: reports.filter { !$0.complete }.map { value in
                (value.bookID, (done: value.installedChapterIDs?.count ?? 0,
                    total: snapshot.books.first { $0.id == value.bookID }?.chapters.count ?? 0))
            })
            if forceReport || old != bookReports { publishCurrentReports() }
            if let id = lastReceivedBookID, bookReports[id]?.complete == true {
                audioReceipt = "Audio installed and ready to play."
                UserDefaults.standard.set(audioReceipt, forKey: "watch.audioReceipt")
            }
        }
    }

    /// Status reports are metadata, not requests. No fresh transfer is scheduled here.
    func publishCurrentReports() {
        guard !isReconciling else { return }
        let revision = Int64(UserDefaults.standard.integer(forKey: "watch.reportRevision")) + 1
        UserDefaults.standard.set(revision, forKey: "watch.reportRevision")
        guard let snapshot, WCSession.isSupported(), WCSession.default.activationState == .activated,
              let data = try? WatchProtocolEnvelope.encode(kind: .watchCatalog,
                payload: WatchDeviceCatalog(
                    reports: bookReports.values.sorted { $0.bookID.rawValue < $1.bookID.rawValue },
                    installEpoch: Self.installEpoch
                ),
                libraryID: snapshot.pairedLibraryID, revision: revision) else { return }
        let message = WatchProtocolEnvelope.dictionary(for: data)
        // Native context coalesces periodic inventory reports; live delivery is only a fast path.
        do { try WCSession.default.updateApplicationContext(message) }
        catch { connectionError = "Report failed: \(error.localizedDescription)" }
        if WCSession.default.isReachable { WCSession.default.sendMessage(message, replyHandler: nil, errorHandler: nil) }
        reportMessage = "Watch inventory sent to iPhone. \(bookReports.values.filter(\.complete).count) books installed."
    }

    private func report(_ value: WatchManifestAcknowledgement, libraryID: WatchPairedLibraryID? = nil) {
        guard let data = try? WatchProtocolEnvelope.encode(kind: .watchManifest, payload: value,
            libraryID: libraryID ?? snapshot?.pairedLibraryID ?? .unknown, revision: value.revision),
              WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        WCSession.default.transferUserInfo(WatchProtocolEnvelope.dictionary(for: data))
        reportMessage = "Report queued for iPhone. \(value.installedChapterIDs?.count ?? 0) chapters installed."
    }

    /// Playback positions are a separate, durable stream from the coalesced
    /// watch-inventory context. In particular, a pause while the phone is out
    /// of reach must be delivered when it reconnects.
    func publishPlaybackCheckpoint(_ checkpoint: WatchPlaybackCheckpoint) {
        let revision = Int64(UserDefaults.standard.integer(forKey: "watch.playbackRevision")) + 1
        guard !smoke, WCSession.isSupported(), WCSession.default.activationState == .activated,
              let data = try? WatchProtocolEnvelope.encode(
                kind: .playbackSnapshot,
                payload: checkpoint,
                libraryID: snapshot?.pairedLibraryID ?? .unknown,
                revision: revision
              ) else { return }
        UserDefaults.standard.set(revision, forKey: "watch.playbackRevision")
        let message = WatchProtocolEnvelope.dictionary(for: data)
        WCSession.default.transferUserInfo(message)
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil, errorHandler: nil)
        }
    }

    private var screenshotLanguage: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-VoxglassWatchScreenshotLanguage"),
              arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    private func seedSmoke() {
        if ProcessInfo.processInfo.arguments.contains("-VoxglassWatchScreenshotSeed") {
            seedScreenshotLibrary()
            return
        }
        let id = WatchBookID("alice")
        snapshot = WatchLibrarySnapshot(pairedLibraryID: "smoke", revision: 1, books: [
            WatchBookDTO(id: id, title: "Alice's Adventures in Wonderland", author: "Lewis Carroll",
                chapters: (1...3).map { WatchChapterDTO(id: WatchChapterID("alice-\($0)"),
                    index: $0 - 1, title: "Chapter \($0)", duration: 640) })])
        bookReports[id] = WatchManifestAcknowledgement(bookID: id, revision: 1, complete: true, installedBytes: 3)
    }

    /// Debug-only App Store screenshot corpus. Keeps actual watch UI and
    /// progress rendering, without requiring a paired phone transfer.
    private func seedScreenshotLibrary() {
        let language = screenshotLanguage
        let specs: [(title: String, author: String)]
        let chapterPrefix: String
        var chapterSuffix = ""
        switch language {
        case "de":
            chapterPrefix = "Kapitel"
            specs = [
                ("Die Leiden des jungen Werther", "Johann Wolfgang von Goethe"),
                ("Märchen", "Jacob und Wilhelm Grimm"),
                ("Winnetou I", "Karl May"),
                ("Alice's Abenteuer im Wunderland", "Lewis Carroll"),
                ("Tausend und eine Nacht, Band 1", "Unbekannt"),
                ("Klein Zaches, genannt Zinnober", "E. T. A. Hoffmann"),
                ("Die Abenteuer Tom Sawyers", "Mark Twain"),
                ("Das Grüne Gesicht", "Gustav Meyrink")
            ]
        case "fr":
            chapterPrefix = "Chapitre"
            specs = [
                ("Fables de La Fontaine, livre 01", "Jean de La Fontaine"),
                ("Le Comte de Monte Cristo", "Alexandre Dumas"),
                ("Le tour du monde en quatre-vingts jours", "Jules Verne"),
                ("Les Trois mousquetaires", "Alexandre Dumas"),
                ("Histoires ou Contes du temps passé", "Charles Perrault"),
                ("Livre de Ruth", "Louis Segond"),
                ("Le rouge et le noir", "Stendhal"),
                ("Notre-Dame de Paris", "Victor Hugo")
            ]
        case "es":
            chapterPrefix = "Capítulo"
            specs = [
                ("Don Quijote, Volume 1", "Miguel de Cervantes Saavedra"),
                ("Las Fábulas de Esopo, vol. 01", "Esopo"),
                ("Novelas Cortas", "Pedro Antonio de Alarcón"),
                ("El Evangelio Segun San Juan", "Reina Valera"),
                ("La Regenta", "Leopoldo Alas"),
                ("Fortunata y Jacinta", "Benito Pérez Galdós"),
                ("Cantares de gesta", "Anónimo"),
                ("Poesías", "Gustavo Adolfo Bécquer")
            ]
        case "it":
            chapterPrefix = "Capitolo"
            specs = [
                ("Le avventure di Pinocchio", "C. Collodi"),
                ("La Vita Nuova", "Dante Alighieri"),
                ("La Divina Commedia", "Dante Alighieri"),
                ("Il Fu Mattia Pascal", "Luigi Pirandello"),
                ("Vita dei campi", "Giovanni Verga"),
                ("La Contessa di Karolystria", "Antonio Ghislanzoni"),
                ("I Promessi Sposi", "Alessandro Manzoni"),
                ("Le Novelle", "Grazia Deledda")
            ]
        case "pt-BR":
            chapterPrefix = "Capítulo"
            specs = [
                ("Amor de Perdição", "Camilo Castelo Branco"),
                ("Os Lusíadas", "Luís Vaz de Camões"),
                ("A Mão e a Luva", "Joaquim Maria Machado de Assis"),
                ("Casa Velha", "Joaquim Maria Machado de Assis"),
                ("Contos Brasileiros 001", "Vários"),
                ("Dom Casmurro", "Joaquim Maria Machado de Assis"),
                ("Memórias Póstumas de Brás Cubas", "Joaquim Maria Machado de Assis"),
                ("O Cortiço", "Aluísio Azevedo")
            ]
        case "nl":
            chapterPrefix = "Hoofdstuk"
            specs = [
                ("Groote Verwachtingen", "Charles Dickens"),
                ("Anna Karenina", "Leo Tolstoy"),
                ("Aboe Bakar", "Paul Adriaan Daum"),
                ("Sprookjes van de Gebroeders Grimm", "Jacob en Wilhelm Grimm"),
                ("20.000 Mijlen onder Zee", "Jules Verne"),
                ("Eline Vere", "Louis Couperus"),
                ("De Kleine Johannes", "Frederik van Eeden"),
                ("Camera Obscura", "Nicolaas Beets")
            ]
        case "pl":
            chapterPrefix = "Rozdział"
            specs = [
                ("Antymonachomachia", "Ignacy Krasicki"),
                ("Na wzgórzu róż", "Stefan Grabiński"),
                ("Wampir", "Władysław Reymont"),
                ("Tajemnica Baskerville'ów", "Arthur Conan Doyle"),
                ("Rękopis znaleziony w Saragossie", "Jan Potocki"),
                ("Sklepy cynamonowe", "Bruno Schulz"),
                ("Lalka", "Bolesław Prus"),
                ("Quo Vadis", "Henryk Sienkiewicz")
            ]
        case "fi":
            chapterPrefix = "Luku"
            specs = [
                ("Helsinkiin", "Juhani Aho"),
                ("Ruhtinas", "Niccolò Machiavelli"),
                ("Liian Paha Sappi", "Aaro Hellaakoski"),
                ("Satuja ja tarinoita I", "Hans Christian Andersen"),
                ("Seitsemän veljestä", "Aleksis Kivi"),
                ("Rautatie", "Juhani Aho"),
                ("Kalevala", "Elias Lönnrot"),
                ("Tuntematon sotilas", "Väinö Linna")
            ]
        case "zh-Hans", "zh-Hant":
            chapterPrefix = "第"
            chapterSuffix = "章"
            specs = [
                ("孫子兵法", "孫武"),
                ("論語", "孔子"),
                ("唐詩三百首", "多人"),
                ("弟子規", "李毓秀"),
                ("紅樓夢", "曹雪芹"),
                ("西遊記", "吳承恩"),
                ("三國演義", "羅貫中"),
                ("水滸傳", "施耐庵")
            ]
        case "en-GB":
            chapterPrefix = "Chapter"
            specs = [
                ("The Art of War", "Sun Tzu"),
                ("Alice's Adventures in Wonderland", "Lewis Carroll"),
                ("The Adventures of Tom Sawyer", "Mark Twain"),
                ("The Adventures of Sherlock Holmes", "Arthur Conan Doyle"),
                ("Moby Dick, or the Whale", "Herman Melville"),
                ("Adventures of Huckleberry Finn", "Mark Twain"),
                ("Pride and Prejudice", "Jane Austen"),
                ("Frankenstein", "Mary Shelley")
            ]
        default:
            chapterPrefix = "Chapter"
            specs = [
                ("The Art of War", "Sun Tzu"),
                ("Alice's Adventures in Wonderland", "Lewis Carroll"),
                ("Pride and Prejudice", "Jane Austen"),
                ("Moby Dick, or the Whale", "Herman Melville"),
                ("The Adventures of Sherlock Holmes", "Arthur Conan Doyle"),
                ("Dracula", "Bram Stoker"),
                ("Frankenstein", "Mary Shelley"),
                ("The Time Machine", "H. G. Wells")
            ]
        }
        let books = specs.enumerated().map { index, spec in
            let id = WatchBookID("watch-screenshot-\(index + 1)")
            let chapters = (1...8).map { chapter in
                WatchChapterDTO(
                    id: WatchChapterID("watch-screenshot-\(index + 1)-\(chapter)"),
                    index: chapter - 1,
                    title: chapterSuffix.isEmpty
                        ? "\(chapterPrefix) \(chapter)"
                        : "\(chapterPrefix)\(chapter)\(chapterSuffix)",
                    duration: 540 + Double(chapter * 30)
                )
            }
            return WatchBookDTO(
                id: id,
                title: spec.title,
                author: spec.author,
                duration: chapters.reduce(0) { $0 + $1.duration },
                chapters: chapters
            )
        }
        snapshot = WatchLibrarySnapshot(pairedLibraryID: "screenshots", revision: 1, books: books)
        for book in books {
            bookReports[book.id] = WatchManifestAcknowledgement(
                bookID: book.id,
                revision: 1,
                complete: true,
                installedBytes: Int64(book.chapters.count) * 1_000_000
            )
        }
        var listened: [String: WatchListenedRecord] = [:]
        let progress: [(book: Int, chapter: Int, position: TimeInterval, minutesAgo: Int)] = [
            (0, 0, 240, 15),
            (1, 1, 520, 60),
            (2, 2, 380, 120),
            (3, 3, 640, 180)
        ]
        for item in progress {
            let book = books[item.book]
            listened[book.id.rawValue] = WatchListenedRecord(
                chapterIndex: item.chapter,
                position: item.position,
                date: Date().addingTimeInterval(-Double(item.minutesAgo) * 60)
            )
        }
        if let data = try? JSONEncoder().encode(listened) {
            UserDefaults.standard.set(data, forKey: "watch.listened")
        }
        isReachable = true
        connectionError = nil
    }
}

extension WatchSessionAdapter: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let reachable = activationState == .activated && session.isReachable
        let message = error?.localizedDescription
        Task { @MainActor in self.isReachable = reachable; self.connectionError = message; self.refresh() }
    }
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.activationState == .activated && session.isReachable
        Task { @MainActor in self.isReachable = reachable }
    }
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let box = WatchUncheckedBox(context)
        Task { @MainActor in self.apply(box.value) }
    }
    nonisolated func session(_ session: WCSession, didReceiveUserInfo info: [String: Any]) {
        let box = WatchUncheckedBox(info)
        Task { @MainActor in self.apply(box.value) }
    }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let box = WatchUncheckedBox(message)
        Task { @MainActor in self.apply(box.value) }
    }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        let box = WatchUncheckedBox(message)
        let reply = WatchUncheckedBox(replyHandler)
        // Acknowledge native delivery before any asynchronous disk reconciliation.
        reply.value(["received": true])
        Task { @MainActor in self.apply(box.value) }
    }
    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        guard let metadata = file.metadata, let bookID = metadata["bookID"] as? String,
              let name = metadata["chapterFilename"] as? String,
              let bytes = metadata["expectedBytes"] as? Int64,
              let hash = metadata["expectedSHA256"] as? String,
              let revision = metadata["revision"] as? Int64,
              let kind = metadata["assetKind"] as? String,
              kind == "audio-aac96" || kind == "artwork" else { return }
        Self.metadataLock.lock()
        var revisions = UserDefaults.standard.dictionary(forKey: "watch.bookRevisions") ?? [:]
        let latest = revisions[bookID] as? Int64 ?? 0
        guard revision >= latest else { Self.metadataLock.unlock(); return }
        var removed = Set(UserDefaults.standard.stringArray(forKey: "watch.removedBookIDs") ?? [])
        if removed.contains(bookID) {
            guard revision > latest else { Self.metadataLock.unlock(); return }
            removed.remove(bookID)
            UserDefaults.standard.set(Array(removed), forKey: "watch.removedBookIDs")
        }
        revisions[bookID] = revision
        UserDefaults.standard.set(revisions, forKey: "watch.bookRevisions")
        Self.metadataLock.unlock()
        let validator: (@Sendable (URL) throws -> Void)?
        if kind == "audio-aac96" {
            validator = { @Sendable url in try WatchAACAssetValidator.validate(url) }
        } else {
            validator = nil
        }
        do {
            let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("DownloadedBooks", isDirectory: true)
            _ = try Self.files.install(source: file.fileURL, root: root, bookID: bookID,
                filename: name, expectedBytes: bytes, expectedSHA256: hash,
                validateAudio: validator)
            Task { @MainActor in
                if kind == "artwork" { self.artworkReceipt = "Artwork installed." }
                else {
                    self.lastReceivedBookID = WatchBookID(bookID)
                    self.audioReceipt = "Audio received and validated; checking installed catalog."
                    UserDefaults.standard.set(self.audioReceipt, forKey: "watch.audioReceipt")
                }
                self.reconcileFiles()
            }
        } catch {
            let reason = error.localizedDescription
            Task { @MainActor in
                let book = self.snapshot?.books.first(where: { $0.id.rawValue == bookID })
                let chapter = book?.chapters.first(where: { name.hasPrefix($0.id.rawValue) })
                let message: String
                if let chapter {
                    message = "Apple Watch rejected chapter \(chapter.index + 1): \(reason). The book was not installed."
                } else {
                    message = "Apple Watch rejected \(name): \(reason). The book was not installed."
                }
                self.audioReceipt = "Installation failed: \(message)"; self.connectionError = message
                var value = self.bookReports[WatchBookID(bookID)] ?? WatchManifestAcknowledgement(
                    bookID: WatchBookID(bookID), revision: revision, complete: false, installedBytes: 0)
                value.complete = false; value.failureMessage = message
                self.report(value)
            }
        }
    }
}

private struct WatchUncheckedBox<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}
