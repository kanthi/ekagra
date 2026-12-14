import AppKit
import Combine
import Darwin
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
    private var syncTask: Task<Void, Never>?
    private var syncGeneration: UInt64 = 0
    private var localMutationVersion: UInt64 = 1
    private var lastWrittenVersion: UInt64 = 0
    private var peerCache: [URL: FolderIO.CachedPeer] = [:]
    private var running = false
    private var followUp = false
    private var forceFollowUp = false
    private var isImporting = false
    private var displaysAsleep = false
    private var lastSyncAt: Date?
    private var observers = Set<AnyCancellable>()

    private static let bookmarkKey = "ekagra.sync.folderBookmark"
    private static let deviceKey = "ekagra.sync.deviceID"
    private static let changedKey = "ekagra.settingsChangedAt"
    private static let relativeFormatter = RelativeDateTimeFormatter()
    nonisolated static let folderName = "Ekagra Sync"
    nonisolated static let fileSuffix = ".ekagra.json"

    /// iCloud is for the App Store release; other builds offer Off and Folder.
    static var iCloudAvailable: Bool { HistoryStore.hasICloudEntitlement }

    init(model: AppModel) {
        self.model = model
        folderURL = Self.resolveBookmark()
        let ws = NSWorkspace.shared.notificationCenter
        ws.publisher(for: NSWorkspace.screensDidSleepNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.displaysAsleep = true }
            .store(in: &observers)
        ws.publisher(for: NSWorkspace.screensDidWakeNotification)
            .merge(with: ws.publisher(for: NSWorkspace.didWakeNotification))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.displaysAsleep = false
                guard self.method == .folder, self.folderURL != nil else { return }
                let stale = self.lastSyncAt.map { Date().timeIntervalSince($0) >= 300 } ?? true
                if self.hasLocalChanges || stale { self.syncNow() }
            }
            .store(in: &observers)
    }

    private var hasLocalChanges: Bool { localMutationVersion != lastWrittenVersion }
    private func markLocalDirty() { localMutationVersion &+= 1 }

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
    private var pendingEdit: Date?
    private var settingsChangedAt: Date? {
        pendingEdit ?? UserDefaults.standard.object(forKey: Self.changedKey) as? Date
    }

    func persistEditTime() {
        guard let pendingEdit else { return }
        UserDefaults.standard.set(pendingEdit, forKey: Self.changedKey)
        self.pendingEdit = nil
    }

    // MARK: Triggers

    func start() {
        restart()
    }

    func methodChanged() {
        cancelSync()
        peerCache.removeAll()
        state = .idle
        if method == .folder, folderURL == nil {
            // Picking Folder without one yet asks for it straight away.
            DispatchQueue.main.async { [weak self] in self?.chooseFolder() }
            return
        }
        restart()
    }

    func settingsEdited() {
        pendingEdit = Date()
        markLocalDirty()
        scheduleSync()
    }

    func historyAdded() {
        markLocalDirty()
        scheduleSync()
    }

    private var method: SyncMethod { model?.settings.syncMethod ?? .off }

    private func cancelSync() {
        followUp = false
        forceFollowUp = false
        syncGeneration &+= 1
        pending?.cancel()
        pending = nil
        syncTask?.cancel()
        syncTask = nil
        running = false
    }

    private func restart() {
        timer?.invalidate(); timer = nil
        cancelSync()
        guard method == .folder, folderURL != nil else { return }
        syncNow()
        let t = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.displaysAsleep else { return }
                self.syncNow()
            }
        }
        t.tolerance = 30
        timer = t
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
        p.message = "Pick a folder inside Google Drive, Dropbox, OneDrive or iCloud Drive. Ekagra keeps an \"\(Self.folderName)\" folder in it, and each Mac writes its own file there. Anyone with access can read session labels, times, settings and device names."
        NSApp.activate(ignoringOtherApps: true)
        guard p.runModal() == .OK, let url = p.url else { return }
        do {
            let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
            cancelSync()
            peerCache = [:]
            markLocalDirty()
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

    private static func peerMetadataChanged(old: [URL: FolderIO.CachedPeer], new: [URL: FolderIO.CachedPeer]) -> Bool {
        guard old.count == new.count else { return true }
        for (url, entry) in new {
            guard let prev = old[url], prev.size == entry.size, prev.modified == entry.modified else { return true }
        }
        return false
    }

    func syncNow(forceWrite: Bool = false) {
        guard method == .folder, let model else { return }
        if running {
            followUp = true
            forceFollowUp = forceFollowUp || forceWrite
            return
        }
        guard let container = model.store.container else { state = .failed("History database is unavailable."); return }
        guard let folder = folderURL else { state = .failed("Choose a folder to sync with."); return }
        running = true
        state = .syncing
        let me = device
        let gen = syncGeneration
        let cacheSnapshot = peerCache
        let mutationVersionAtStart = localMutationVersion
        let dirtyAtStart = hasLocalChanges || forceWrite
        syncTask = Task {
            defer {
                if self.syncGeneration == gen {
                    self.running = false
                    self.syncTask = nil
                    if self.followUp {
                        let force = self.forceFollowUp
                        self.followUp = false
                        self.forceFollowUp = false
                        self.syncNow(forceWrite: force)
                    }
                }
            }
            do {
                // 1. Read the other Macs' files off the main thread, reusing unchanged cached peers.
                let (others, updatedCache) = try await Task.detached {
                    try FolderIO.readOthers(in: folder, except: me, cache: cacheSnapshot)
                }.value
                guard !Task.isCancelled, self.syncGeneration == gen, self.method == .folder, self.folderURL == folder else { return }
                let peersChanged = Self.peerMetadataChanged(old: cacheSnapshot, new: updatedCache)

                let otherCount = Set(others.map(\.device.id)).count

                // Fast path: nothing changed locally or on peers — avoid SwiftData fetch, JSON encoding & disk I/O.
                if !peersChanged && !dirtyAtStart {
                    let now = Date()
                    self.lastSyncAt = now
                    state = .synced(now, otherMacs: otherCount)
                    return
                }

                // Local edits still require a full outgoing archive, but unchanged peers
                // don't need to be flattened, hashed and deduplicated again.
                let changed = updatedCache.keys.sorted { $0.path < $1.path }.compactMap { url -> EkagraArchive? in
                    guard let peer = updatedCache[url], peer.archive.device.id != me.id else { return nil }
                    if let old = cacheSnapshot[url], old.modified == peer.modified, old.size == peer.size { return nil }
                    return peer.archive
                }
                let (added, allRecords) = try await model.store.archives.merge(changed, in: container)
                if added > 0 { model.reloadHistory() }
                guard !Task.isCancelled, self.syncGeneration == gen, self.method == .folder, self.folderURL == folder else { return }
                var adoptedSettings = false
                if let (s, at) = ArchiveMerge.newerSettings(than: settingsChangedAt, in: others) {
                    pendingEdit = at
                    model.applySynced(s)
                    persistEditTime()
                    adoptedSettings = true
                }

                // 3. Only write this Mac's archive when local data changed or merged peer updates arrived.
                if dirtyAtStart || added > 0 || adoptedSettings {
                    let snap = EkagraArchive(savedAt: Date(), device: me, settings: model.settings,
                                             settingsChangedAt: settingsChangedAt, history: allRecords)
                    try await Task.detached {
                        try Task.checkCancellation()
                        let data = try snap.encoded()
                        try Task.checkCancellation()
                        try FolderIO.write(data, in: folder, device: me)
                    }.value
                    guard !Task.isCancelled, self.syncGeneration == gen, self.method == .folder, self.folderURL == folder else { return }
                    self.lastWrittenVersion = mutationVersionAtStart
                }
                // A capped merge may still have unprocessed records in an unchanged file.
                if added < HistoryRecord.maxRecordsPerMerge {
                    self.peerCache = updatedCache
                }
                let now = Date()
                self.lastSyncAt = now
                state = .synced(now, otherMacs: otherCount)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, self.syncGeneration == gen, self.method == .folder, self.folderURL == folder else { return }
                // A peer merge may already have committed before the outgoing write failed.
                self.markLocalDirty()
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
                let when = at.timeIntervalSinceNow > -60 ? "just now" : Self.relativeFormatter.localizedString(for: at, relativeTo: Date())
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
        let path = u.path
        for home in ["/Users/\(NSUserName())", NSHomeDirectory()] {
            if path == home { return "~" }
            if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        }
        return path
    }

    // MARK: Export and import

    func exportBackup() {
        guard let model, let container = model.store.container else {
            inform("Couldn't export", "History database is unavailable.", style: .warning)
            return
        }
        let p = NSSavePanel()
        p.allowedContentTypes = [.json]
        let day = Date().formatted(.iso8601.year().month().day())
        p.nameFieldStringValue = "Ekagra Backup \(day)\(Self.fileSuffix)"
        p.message = "Includes settings, device name, session labels and times. Without a password, anyone with the file can read it."
        let protect = NSButton(checkboxWithTitle: "Protect with a password", target: nil, action: nil)
        protect.sizeToFit()
        p.accessoryView = protect
        NSApp.activate(ignoringOtherApps: true)
        guard p.runModal() == .OK, let url = p.url else { return }
        let password: String?
        if protect.state == .on {
            guard let value = BackupProtection.prompt(creating: true) else { return }
            password = value
        } else { password = nil }
        let settings = model.settings
        let editedAt = settingsChangedAt
        Task {
            do {
                let records = try await model.store.archives.records(in: container)
                let count = records.count
                let snap = EkagraArchive(savedAt: Date(), device: device, settings: settings,
                                         settingsChangedAt: editedAt, history: records)
                try await Task.detached {
                    let raw = try snap.encoded()
                    let data = try password.map { try BackupProtection.protect(raw, password: $0) } ?? raw
                    guard data.count <= FolderIO.maxFileBytes else { throw FolderIO.Failure.fileTooLarge }
                    try data.write(to: url, options: .atomic)
                }.value
                backupNote = "Exported \(count) focus record\(count == 1 ? "" : "s") and the settings to “\(url.lastPathComponent)”."
            } catch {
                inform("Couldn't export", error.localizedDescription, style: .warning)
            }
        }
    }

    /// Strips control characters, newlines, and Unicode bidirectional overrides from untrusted backup device names.
    nonisolated static func safeDisplayName(_ raw: String) -> String {
        let filtered = raw.unicodeScalars.filter { s in
            if CharacterSet.controlCharacters.contains(s) || CharacterSet.newlines.contains(s) { return false }
            let v = s.value
            // Block Unicode bidi embedding/override/isolate formatting characters (Trojan Source / dialog spoofing).
            if (0x202A...0x202E).contains(v) || (0x2066...0x2069).contains(v) || v == 0x200E || v == 0x200F { return false }
            return true
        }
        let clean = String(String.UnicodeScalarView(filtered)).trimmingCharacters(in: .whitespaces)
        return clean.isEmpty ? "another device" : String(clean.prefix(64))
    }

    func importBackup() {
        guard !isImporting else { return }
        guard let model, let container = model.store.container else {
            inform("Couldn't import", "History database is unavailable.", style: .warning)
            return
        }
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json]
        p.allowsMultipleSelection = false
        p.message = "Choose an Ekagra backup file."
        NSApp.activate(ignoringOtherApps: true)
        guard p.runModal() == .OK, let url = p.url else { return }
        isImporting = true
        Task { [weak self] in
            defer { self?.isImporting = false }
            let a: EkagraArchive
            do {
                let data = try await Task.detached {
                    try FolderIO.readFileSafely(at: url, allowSymlink: true)
                }.value
                do {
                    a = try await Task.detached {
                        try EkagraArchive.decode(BackupProtection.open(data, password: nil))
                    }.value
                } catch BackupProtection.Failure.passwordRequired {
                    guard let password = BackupProtection.prompt(creating: false) else { return }
                    a = try await Task.detached {
                        try EkagraArchive.decode(BackupProtection.open(data, password: password))
                    }.value
                }
            } catch {
                self?.inform("Couldn't import", error.localizedDescription, style: .warning)
                return
            }
            guard let self, let model = self.model else { return }
            let deviceLabel = Self.safeDisplayName(a.device.name)
            let newCount: Int
            do { newCount = try await model.store.archives.preview(a, in: container) }
            catch {
                inform("Couldn’t read local history", error.localizedDescription, style: .warning)
                return
            }
            let alert = NSAlert()
            alert.messageText = "Import from “\(deviceLabel)”?"
            alert.informativeText = "Saved \(a.savedAt.formatted(date: .abbreviated, time: .shortened)). \(newCount) of \(a.history.count) records are new and ready to import."
            alert.addButton(withTitle: a.settings == nil ? "Import History" : "Import History and Settings")
            if a.settings != nil { alert.addButton(withTitle: "History Only") }
            alert.addButton(withTitle: "Cancel")
            let r = alert.runModal()
            let withSettings = a.settings != nil && r == .alertFirstButtonReturn
            let historyOnly = r == .alertFirstButtonReturn || (a.settings != nil && r == .alertSecondButtonReturn)
            guard historyOnly || withSettings else { return }
            let added: Int
            do {
                // Recheck after the dialog in case sync or a timer completion added records.
                added = try await model.store.archives.merge([a], in: container).0
            } catch {
                inform("Couldn’t save imported history", error.localizedDescription, style: .warning)
                return
            }
            model.reloadHistory()
            if withSettings, let s = a.settings {
                model.settings = model.settings.adopting(s) // counts as an edit, so it syncs on
            }
            self.historyAdded()
            self.backupNote = "Imported \(added) new focus record\(added == 1 ? "" : "s")" + (withSettings ? " and the settings" : "") + " from “\(deviceLabel)”."
        }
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
    /// Hard cap on any sync or backup file read into memory (25 MB holds >100,000 focus records).
    static let maxFileBytes = 25 * 1024 * 1024
    /// Maximum distinct peer files processed in a single sync folder to prevent memory DoS.
    static let maxPeerFiles = 64

    struct CachedPeer: Sendable {
        var modified: Date?
        var size: Int
        var archive: EkagraArchive
    }

    enum Failure: LocalizedError {
        case noAccess
        case invalidFolder
        case fileTooLarge
        case unsupportedFile

        var errorDescription: String? {
            switch self {
            case .noAccess: return "Ekagra can't open the sync folder any more. Choose it again in Settings."
            case .invalidFolder: return "The sync folder isn't a regular folder. Choose another folder in Settings."
            case .fileTooLarge: return "This file is too large to be an Ekagra backup (limit \(FolderIO.maxFileBytes / (1024 * 1024)) MB)."
            case .unsupportedFile: return "This isn't a regular Ekagra backup file."
            }
        }
    }

    static func fileName(for device: EkagraArchive.Device) -> String {
        let safeName = device.name.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: "-")
        let safeID = String(device.id.unicodeScalars.filter(CharacterSet.alphanumerics.contains)).prefix(8)
        let idPart = safeID.isEmpty ? "device" : String(safeID)
        return "\(safeName.isEmpty ? "Mac" : String(safeName.prefix(64)))-\(idPart)\(SyncController.fileSuffix)"
    }

    /// Opens and reads a regular file without symlink TOCTOU races (`O_NOFOLLOW` + `fstat` on the open fd)
    /// and without blocking on named pipes (`O_NONBLOCK` + `S_IFREG`).
    static func readFileSafely(at url: URL, maxBytes: Int = maxFileBytes, allowSymlink: Bool = false) throws -> Data {
        let flags: Int32 = O_RDONLY | O_NONBLOCK | (allowSymlink ? 0 : O_NOFOLLOW)
        let fd = url.withUnsafeFileSystemRepresentation { ptr -> Int32 in
            guard let ptr else { errno = EINVAL; return -1 }
            return Darwin.open(ptr, flags)
        }
        if fd < 0 {
            let err = errno
            if err == ELOOP { throw Failure.unsupportedFile }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(err))
        }
        var st = stat()
        guard fstat(fd, &st) == 0 else {
            let err = errno
            Darwin.close(fd)
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(err))
        }
        guard (st.st_mode & S_IFMT) == S_IFREG else {
            Darwin.close(fd)
            throw Failure.unsupportedFile
        }
        if st.st_size > Int64(maxBytes) {
            Darwin.close(fd)
            throw Failure.fileTooLarge
        }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        let data = try handle.read(upToCount: maxBytes + 1) ?? Data()
        if data.count > maxBytes { throw Failure.fileTooLarge }
        return data
    }

    private static func withAccess<T>(_ folder: URL, _ body: (URL) throws -> T) throws -> T {
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        let dir = folder.lastPathComponent == SyncController.folderName ? folder : folder.appendingPathComponent(SyncController.folderName, isDirectory: true)
        if let vals = try? dir.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey]) {
            if vals.isSymbolicLink == true || vals.isDirectory == false { throw Failure.invalidFolder }
        }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            throw ok ? error : Failure.noAccess
        }
        if let vals = try? dir.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey]),
           vals.isSymbolicLink == true || vals.isDirectory != true {
            throw Failure.invalidFolder
        }
        return try body(dir)
    }

    static func readOthers(in folder: URL, except me: EkagraArchive.Device, cache: [URL: CachedPeer] = [:]) throws -> ([EkagraArchive], [URL: CachedPeer]) {
        try withAccess(folder) { dir in
            let ownName = fileName(for: me)
            let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
            let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys)
                .filter { $0.lastPathComponent.hasSuffix(SyncController.fileSuffix) && $0.lastPathComponent != ownName }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
                .prefix(maxPeerFiles)
            var out: [EkagraArchive] = []
            var nextCache: [URL: CachedPeer] = [:]
            for f in files {
                try Task.checkCancellation()
                guard let vals = try? f.resourceValues(forKeys: Set(keys)),
                      vals.isSymbolicLink != true, vals.isRegularFile == true,
                      let size = vals.fileSize, size <= maxFileBytes else { continue }
                let mtime = vals.contentModificationDate
                if let cached = cache[f], cached.size == size, cached.modified == mtime {
                    nextCache[f] = cached
                    if cached.archive.device.id != me.id { out.append(cached.archive) }
                    continue
                }
                var data: Data?
                var err: NSError?
                NSFileCoordinator().coordinate(readingItemAt: f, options: [], error: &err) { coordinatedURL in
                    data = try? readFileSafely(at: coordinatedURL, maxBytes: maxFileBytes, allowSymlink: false)
                }
                // A file that is still downloading, oversized, or from a newer Ekagra is skipped this time.
                guard let data, let a = try? EkagraArchive.decode(data) else { continue }
                nextCache[f] = CachedPeer(modified: mtime, size: size, archive: a)
                if a.device.id != me.id { out.append(a) }
            }
            return (out, nextCache)
        }
    }

    static func write(_ data: Data, in folder: URL, device: EkagraArchive.Device) throws {
        try withAccess(folder) { dir in
            let f = dir.appendingPathComponent(fileName(for: device))
            var err: NSError?
            var writeError: Error?
            NSFileCoordinator().coordinate(writingItemAt: f, options: .forReplacing, error: &err) { url in
                do { try data.write(to: url, options: .atomic) } catch { writeError = error }
            }
            if let e = err ?? writeError { throw e }
        }
    }
}
