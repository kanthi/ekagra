import Foundation
import EkagraCore
import Security
import SwiftData

/// A finished focus stretch. Every property has a default so the model can sync through CloudKit.
@Model
final class FocusRecord {
    var start: Date = Date()
    var end: Date = Date()
    var seconds: Double = 0
    var label: String = ""
    var countsAsInterval: Bool = true

    init(start: Date, end: Date, seconds: Double, label: String, countsAsInterval: Bool) {
        self.start = start; self.end = end; self.seconds = seconds; self.label = label; self.countsAsInterval = countsAsInterval
    }
}

enum SyncStatus: Equatable {
    case off
    case on
    case needsSignedBuild
    case signedOut
    case failed(String)

    var text: String {
        switch self {
        case .off: return "Off. Everything stays on this Mac."
        case .on: return "On. History syncs through your iCloud."
        case .needsSignedBuild: return "iCloud sync comes with the App Store version. Use Folder to sync now."
        case .signedOut: return "Sign in to iCloud in System Settings to sync."
        case .failed(let m): return "Couldn't start sync: \(m)"
        }
    }
}

/// History in SwiftData. With sync on (and an iCloud-entitled, signed build) the same store mirrors to
/// the user's private CloudKit database; otherwise it is local only.
@MainActor
final class HistoryStore {
    private(set) var container: ModelContainer?
    private(set) var status: SyncStatus = .off
    var isAvailable: Bool { container != nil }

    static let cloudContainerID = "iCloud.com.king.ekagra"

    private var storeURL: URL {
        // Application Support is inside the app's container when sandboxed. The test hook only picks a
        // safe subfolder name there, never "." / ".." or a path outside it.
        let raw = TestHooks.env("EKAGRA_SUPPORT_DIR").map { URL(fileURLWithPath: $0).lastPathComponent }
        let name: String
        if let raw, !raw.isEmpty, raw != ".", raw != "..", !raw.contains("/") { name = raw } else { name = "Ekagra" }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let base = appSupport.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("History.store")
    }

    func configure(sync: Bool) {
        var wantCloud = false
        if sync {
            if !Self.hasICloudEntitlement { status = .needsSignedBuild }
            else if FileManager.default.ubiquityIdentityToken == nil { status = .signedOut }
            else { wantCloud = true; status = .on }
        } else {
            status = .off
        }
        let config = ModelConfiguration(url: storeURL, cloudKitDatabase: wantCloud ? .private(Self.cloudContainerID) : .none)
        do {
            container = try ModelContainer(for: FocusRecord.self, configurations: config)
        } catch {
            status = wantCloud ? .failed(error.localizedDescription) : status
            do {
                container = try ModelContainer(for: FocusRecord.self, configurations: ModelConfiguration(url: storeURL, cloudKitDatabase: .none))
            } catch let localError {
                container = nil
                status = .failed(localError.localizedDescription)
                NSLog("Ekagra: could not open history store: \(localError.localizedDescription)")
            }
        }
    }

    func add(_ r: CompletedFocus) {
        guard let ctx = container?.mainContext else { return }
        ctx.insert(FocusRecord(start: r.start, end: r.end, seconds: r.seconds, label: r.label, countsAsInterval: r.countsAsInterval))
        do { try ctx.save() } catch { NSLog("Ekagra: failed to save focus record: \(error.localizedDescription)") }
    }

    /// Every record, oldest first, for export and sync files.
    func allRecords() -> [HistoryRecord] {
        guard let ctx = container?.mainContext else { return [] }
        let d = FetchDescriptor<FocusRecord>(sortBy: [SortDescriptor(\.start)])
        return ((try? ctx.fetch(d)) ?? []).map {
            HistoryRecord(start: $0.start, end: $0.end, seconds: $0.seconds, label: $0.label, countsAsInterval: $0.countsAsInterval)
        }
    }

    /// Adds the records this Mac doesn't have yet, returning both how many were added and the full
    /// combined list (oldest first) using a single SwiftData fetch.
    func insertAndFetchAll(_ records: [HistoryRecord]) -> (added: Int, all: [HistoryRecord]) {
        guard let ctx = container?.mainContext else { return (0, []) }
        var existing = allRecords()
        let fresh = ArchiveMerge.newRecords(records, existingKeys: Set(existing.map(\.key)))
        guard !fresh.isEmpty else { return (0, existing) }
        for r in fresh {
            ctx.insert(FocusRecord(start: r.start, end: r.end, seconds: r.seconds, label: r.label, countsAsInterval: r.countsAsInterval))
        }
        do { try ctx.save() } catch { NSLog("Ekagra: failed to save merged history: \(error.localizedDescription)") }
        existing.append(contentsOf: fresh)
        existing.sort { $0.start < $1.start }
        return (fresh.count, existing)
    }

    /// Inserts already-filtered, validated records without re-fetching existing history.
    @discardableResult
    func insertPrevalidated(_ fresh: [HistoryRecord]) -> Int {
        guard let ctx = container?.mainContext, !fresh.isEmpty else { return 0 }
        for r in fresh {
            ctx.insert(FocusRecord(start: r.start, end: r.end, seconds: r.seconds, label: r.label, countsAsInterval: r.countsAsInterval))
        }
        do { try ctx.save() } catch { NSLog("Ekagra: failed to save imported history: \(error.localizedDescription)") }
        return fresh.count
    }

    /// Adds the records this Mac doesn't have yet. Returns how many were added.
    @discardableResult
    func insert(_ records: [HistoryRecord]) -> Int {
        insertAndFetchAll(records).added
    }

    func entries(since: Date) -> [FocusEntry] {
        guard let ctx = container?.mainContext else { return [] }
        let d = FetchDescriptor<FocusRecord>(predicate: #Predicate { $0.end >= since })
        return ((try? ctx.fetch(d)) ?? []).map {
            FocusEntry(start: $0.start, end: $0.end, seconds: $0.seconds, label: $0.label, countsAsInterval: $0.countsAsInterval)
        }
    }

    func allEntries() -> [FocusEntry] {
        guard let ctx = container?.mainContext else { return [] }
        let d = FetchDescriptor<FocusRecord>(sortBy: [SortDescriptor(\.end)])
        return ((try? ctx.fetch(d)) ?? []).map {
            FocusEntry(start: $0.start, end: $0.end, seconds: $0.seconds, label: $0.label, countsAsInterval: $0.countsAsInterval)
        }
    }

    /// True only when the running binary was signed with an iCloud container entitlement.
    static var hasICloudEntitlement: Bool {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let v = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-container-identifiers" as CFString, nil)
        return (v as? [String])?.isEmpty == false
    }
}
