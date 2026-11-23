import AppKit
import EkagraCore
import UniformTypeIdentifiers

// Sync and backup.
//
// - Folder sync: the user picks a folder, usually inside Google Drive, Dropbox, OneDrive or iCloud
//   Drive. Ekagra keeps an "Ekagra Sync" folder in it, where every Mac writes only its own file and
//   reads the others'. Two Macs never write the same file, so the cloud app never has a conflict to
//   resolve. History is merged (duplicates skipped); the most recently edited settings win.
// - iCloud: SwiftData mirrored to CloudKit (HistoryStore). Offered only in a signed build that has
//   the iCloud entitlement, i.e. the App Store release.
// - Export / Import: one JSON file with settings and the whole history.

@MainActor
final class SyncController: ObservableObject {
    enum State: Equatable {
        case idle
        case syncing
        case synced(Date, otherMacs: Int)
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var folderURL: URL?
    /// The result of the last Export or Import, shown under the Backup row. Success goes here rather than in
    /// an alert: Apple's HIG asks not to interrupt with an alert that has nothing to act on.
    @Published private(set) var backupNote: String?

    private weak var model: AppModel?
    private var timer: Timer?
    private var pending: DispatchWorkItem?
    private var running = false

    private static let bookmarkKey = "ekagra.sync.folderBookmark"
    private static let deviceKey = "ekagra.sync.deviceID"
    private static let changedKey = "ekagra.settingsChangedAt"
    nonisolated static let folderName = "Ekagra Sync"
    nonisolated static let fileSuffix = ".ekagra.json"

    /// iCloud is for the App Store release; other builds offer Off and Folder.
    static var iCloudAvailable: Bool { HistoryStore.hasICloudEntitlement }

    init(model: AppModel) {
        self.model = model
        folderURL = Self.resolveBookmark()
    }

    // MARK: This Mac

    let device: EkagraArchive.Device = {
        let d = UserDefaults.standard
        let id = d.string(forKey: deviceKey) ?? {
            let new = UUID().uuidString
            d.set(new, forKey: deviceKey)
            return new
        }()
        return .init(id: id, name: Host.current().localizedName ?? "Mac")
    }()

    /// When the settings were last changed by hand on any Mac (as far as this one knows).
    var settingsChangedAt: Date? {
        get { UserDefaults.standard.object(forKey: Self.changedKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: Self.changedKey) }
    }

    func archive(includeSettings: Bool = true) -> EkagraArchive {
        let m = model
        return EkagraArchive(savedAt: Date(), device: device,
                             settings: includeSettings ? m?.settings : nil,
                             settingsChangedAt: includeSettings ? settingsChangedAt : nil,
                             history: m?.store.allRecords() ?? [])
    }

    // MARK: Triggers

    func start() {
        restart()
    }

    func methodChanged() {
        state = .idle
        if method == .folder, folderURL == nil {
            // Picking Folder without one yet asks for it straight away.
            DispatchQueue.main.async { [weak self] in self?.chooseFolder() }
            return
        }
        restart()
    }

    func settingsEdited() {
        settingsChangedAt = Date()
        scheduleSync()
    }

    func historyAdded() { scheduleSync() }

    private var method: SyncMethod { model?.settings.syncMethod ?? .off }

    private func restart() {
        timer?.invalidate(); timer = nil
        guard method == .folder, folderURL != nil else { return }
        syncNow()
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.syncNow() }
        }
    }

    /// Settles a burst of changes (a slider being dragged) into one sync.
    private func scheduleSync() {
        guard method == .folder else { return }
        pending?.cancel()
        let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.syncNow() } }
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: w)
    }

    // MARK: Folder

    func chooseFolder() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.canCreateDirectories = true
        p.allowsMultipleSelection = false
        p.prompt = "Use This Folder"
        p.message = "Pick a folder inside Google Drive, Dropbox, OneDrive or iCloud Drive. Ekagra keeps an \"\(Self.folderName)\" folder in it, and each Mac writes its own file there."
        NSApp.activate(ignoringOtherApps: true)
        guard p.runModal() == .OK, let url = p.url else { return }
        do {
            let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
            folderURL = url
            if method != .folder { model?.settings.syncMethod = .folder } else { restart() }
        } catch {
            state = .failed("Couldn't keep access to that folder: \(error.localizedDescription)")
        }
    }

    private static func resolveBookmark() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: bookmarkKey)
        }
        return url
    }

    func syncNow() {
        guard method == .folder, !running, let model else { return }
        guard let folder = folderURL else { state = .failed("Choose a folder to sync with."); return }
        running = true
        state = .syncing
        let me = device
        Task {
            defer { running = false }
            do {
                // 1. Read the other Macs' files.
                let others = try await Task.detached { try FolderIO.readOthers(in: folder, except: me.id) }.value
                // 2. Merge them in.
                let added = model.store.insert(others.flatMap(\.history))
                if added > 0 { model.reloadHistory() }
                if let (s, at) = ArchiveMerge.newerSettings(than: settingsChangedAt, in: others) {
                    settingsChangedAt = at
                    model.applySynced(s)
                }
                // 3. Write this Mac's file with everything it now knows.
                let data = try archive().encoded()
                try await Task.detached { try FolderIO.write(data, in: folder, device: me) }.value
                state = .synced(Date(), otherMacs: Set(others.map(\.device.id)).count)
            } catch {
                state = .failed(error.localizedDescription)
            }
        }
    }

    // MARK: Status

    func statusText(_ method: SyncMethod, iCloud: SyncStatus) -> String {
        switch method {
        case .off: return "Off. Everything stays on this Mac."
        case .iCloud: return iCloud.text
        case .folder:
            switch state {
            case .idle: return folderURL == nil ? "Choose a folder to start." : "Waiting to sync."
            case .syncing: return "Syncing…"
            case .synced(let at, let n):
                let when = at.timeIntervalSinceNow > -60 ? "just now" : RelativeDateTimeFormatter().localizedString(for: at, relativeTo: Date())
                return "Synced \(when)" + (n == 0 ? ". No other Macs yet." : " with \(n) other Mac\(n == 1 ? "" : "s").")
            case .failed(let m): return m
            }
        }
    }

    /// A few words for the menu and History.
    func shortStatus(_ method: SyncMethod, iCloud: SyncStatus) -> String {
        switch method {
        case .off: return "On this Mac"
        case .iCloud: return iCloud == .on ? "Synced with iCloud" : "On this Mac"
        case .folder:
            if case .synced = state { return "Synced to folder" }
            if case .failed = state { return "Folder sync needs attention" }
            return "Folder sync"
        }
    }

    /// The choices this build can offer. iCloud joins them in the App Store release.
    static var methods: [SyncMethod] { iCloudAvailable ? [.off, .folder, .iCloud] : [.off, .folder] }

    static var footnote: String {
        "Folder sync works through Google Drive, Dropbox, OneDrive or iCloud Drive: pick a folder inside one, on each Mac. "
            + (iCloudAvailable ? "" : "iCloud sync comes with the App Store version. ")
            + "The running timer stays on each Mac."
    }

    var folderDisplay: String {
        guard let u = folderURL else { return "None" }
        return u.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    // MARK: Export and import

    func exportBackup() {
        let p = NSSavePanel()
        p.allowedContentTypes = [.json]
        let day = Date().formatted(.iso8601.year().month().day())
        p.nameFieldStringValue = "Ekagra Backup \(day)\(Self.fileSuffix)"
        p.message = "Settings and the whole focus history, as one file."
        NSApp.activate(ignoringOtherApps: true)
        guard p.runModal() == .OK, let url = p.url else { return }
        do {
            try archive().encoded().write(to: url, options: .atomic)
            let n = archive(includeSettings: false).history.count
            backupNote = "Exported \(n) focus record\(n == 1 ? "" : "s") and the settings to “\(url.lastPathComponent)”."
        } catch {
            inform("Couldn't export", error.localizedDescription, style: .warning)
        }
    }

    func importBackup() {
        guard let model else { return }
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json]
        p.allowsMultipleSelection = false
        p.message = "Choose an Ekagra backup file."
        NSApp.activate(ignoringOtherApps: true)
        guard p.runModal() == .OK, let url = p.url else { return }
        let a: EkagraArchive
        do {
            a = try EkagraArchive.decode(try Data(contentsOf: url))
        } catch {
            inform("Couldn't import", error.localizedDescription, style: .warning)
            return
        }
        let fresh = ArchiveMerge.newRecords(a.history, existingKeys: Set(model.store.allRecords().map(\.key)))
        let alert = NSAlert()
        alert.messageText = "Import from “\(a.device.name)”?"
        alert.informativeText = "Saved \(a.savedAt.formatted(date: .abbreviated, time: .shortened)). \(fresh.count) of \(a.history.count) focus records are new here; the rest are already on this Mac."
        alert.addButton(withTitle: a.settings == nil ? "Import History" : "Import History and Settings")
        if a.settings != nil { alert.addButton(withTitle: "History Only") }
        alert.addButton(withTitle: "Cancel")
        let r = alert.runModal()
        let withSettings = a.settings != nil && r == .alertFirstButtonReturn
        let historyOnly = r == .alertFirstButtonReturn || (a.settings != nil && r == .alertSecondButtonReturn)
        guard historyOnly || withSettings else { return }
        let added = model.store.insert(a.history)
        model.reloadHistory()
        if withSettings, let s = a.settings {
            model.settings = model.settings.adopting(s) // counts as an edit, so it syncs on
        }
        historyAdded()
        backupNote = "Imported \(added) new focus record\(added == 1 ? "" : "s")" + (withSettings ? " and the settings" : "") + " from “\(a.device.name)”."
    }

    private func inform(_ title: String, _ text: String, style: NSAlert.Style = .informational) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.alertStyle = style
        a.runModal()
    }
}

/// File work for folder sync, off the main thread. Cloud folders can be slow to answer.
enum FolderIO {
    enum Failure: LocalizedError {
        case noAccess
        var errorDescription: String? { "Ekagra can't open the sync folder any more. Choose it again in Settings." }
    }

    private static func withAccess<T>(_ folder: URL, _ body: (URL) throws -> T) throws -> T {
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        let dir = folder.lastPathComponent == SyncController.folderName ? folder : folder.appendingPathComponent(SyncController.folderName, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            throw ok ? error : Failure.noAccess
        }
        return try body(dir)
    }

    static func readOthers(in folder: URL, except myID: String) throws -> [EkagraArchive] {
        try withAccess(folder) { dir in
            let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.hasSuffix(SyncController.fileSuffix) }
            var out: [EkagraArchive] = []
            for f in files {
                var data: Data?
                var err: NSError?
                NSFileCoordinator().coordinate(readingItemAt: f, options: [], error: &err) { data = try? Data(contentsOf: $0) }
                // A file that is still downloading or from a newer Ekagra is skipped this time.
                guard let data, let a = try? EkagraArchive.decode(data), a.device.id != myID else { continue }
                out.append(a)
            }
            return out
        }
    }

    static func write(_ data: Data, in folder: URL, device: EkagraArchive.Device) throws {
        try withAccess(folder) { dir in
            let safe = device.name.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: "-")
            let f = dir.appendingPathComponent("\(safe.isEmpty ? "Mac" : safe)-\(device.id.prefix(8))\(SyncController.fileSuffix)")
            var err: NSError?
            var writeError: Error?
            NSFileCoordinator().coordinate(writingItemAt: f, options: .forReplacing, error: &err) { url in
                do { try data.write(to: url, options: .atomic) } catch { writeError = error }
            }
            if let e = err ?? writeError { throw e }
        }
    }
}
