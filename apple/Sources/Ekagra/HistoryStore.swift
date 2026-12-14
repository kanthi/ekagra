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

    let archives = ArchiveStore()

    func add(_ r: CompletedFocus) throws {
        guard let container else { throw CocoaError(.fileWriteUnknown) }
        let ctx = container.mainContext
        ctx.insert(FocusRecord(start: r.start, end: r.end, seconds: r.seconds, label: r.label, countsAsInterval: r.countsAsInterval))
        do { try ctx.save() } catch {
            ctx.rollback()
            throw error
        }
    }

    /// True only when the running binary was signed with an iCloud container entitlement.
    static var hasICloudEntitlement: Bool {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let v = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-container-identifiers" as CFString, nil)
        return (v as? [String])?.isEmpty == false
    }
}

/// Serialize imports and folder merges. A failed save discards the entire private context.
actor ArchiveStore {
    func records(in container: ModelContainer) throws -> [HistoryRecord] {
        let context = ModelContext(container)
        var records: [HistoryRecord] = []
        try context.enumerate(FetchDescriptor<FocusRecord>(sortBy: [SortDescriptor(\.start)]), batchSize: 512) { row in
            try Task.checkCancellation()
            records.append(HistoryRecord(start: row.start, end: row.end, seconds: row.seconds,
                                         label: row.label, countsAsInterval: row.countsAsInterval))
        }
        return records
    }

    func preview(_ archive: EkagraArchive, in container: ModelContainer) throws -> Int {
        let keys = try Set(records(in: container).lazy.map(\.key))
        return ArchiveMerge.newRecords(archive.history, existingKeys: keys).count
    }

    func merge(_ archives: [EkagraArchive], in container: ModelContainer) throws -> (Int, [HistoryRecord]) {
        let local = try records(in: container)
        guard !archives.isEmpty else { return (0, local) }
        let incoming = archives.lazy.flatMap(\.history)
        var fresh = ArchiveMerge.newRecords(incoming, existingKeys: Set(local.lazy.map(\.key)))
        guard !fresh.isEmpty else { return (0, local) }
        let ctx = ModelContext(container)
        ctx.autosaveEnabled = false
        for record in fresh {
            try Task.checkCancellation()
            ctx.insert(FocusRecord(start: record.start, end: record.end, seconds: record.seconds,
                                   label: record.label, countsAsInterval: record.countsAsInterval))
        }
        try Task.checkCancellation()
        try ctx.save()
        // Local rows are already ordered. Only sort the new rows.
        fresh.sort { $0.start < $1.start }
        var merged: [HistoryRecord] = []
        merged.reserveCapacity(local.count + fresh.count)
        var index = 0
        for row in local {
            while index < fresh.count && fresh[index].start < row.start {
                merged.append(fresh[index])
                index += 1
            }
            merged.append(row)
        }
        merged.append(contentsOf: fresh[index...])
        return (fresh.count, merged)
    }
}

/// A single publication keeps all four History tabs on the same snapshot.
struct HistorySnapshot: Sendable {
    var today = DayStat(day: Date(), focusCount: 0, minutes: 0)
    var week: [DayStat] = []
    var previousWeekMinutes = 0
    var todayHours: [HourStat] = []
    var todaySessions: [FocusEntry] = []
    var monthDays: [DayStat] = []
    var previousMonthMinutes = 0
    var sixMonths: [MonthStat] = []
    var streaks = StreakInfo(current: 0, best: 0)
    var allTime = AllTimeSummary()
}

/// Only the store container crosses actors. Keep the read context and fetched models here.
actor HistoryReader {
    private var cached: (version: Int, calendar: Calendar, day: Date, totals: HistoryMath.DailyTotals, sessions: [FocusEntry])?

    func read(_ container: ModelContainer, detailed: Bool, now: Date, calendar: Calendar,
              version: Int, addition: CompletedFocus?) throws -> HistorySnapshot {
        try Task.checkCancellation()
        let today = calendar.startOfDay(for: now)
        var totals = HistoryMath.DailyTotals(calendar: calendar)
        var result = HistorySnapshot()
        if detailed, let addition, let previous = cached, previous.version &+ 1 == version,
           previous.calendar == calendar, previous.day == today {
            totals = previous.totals
            result.todaySessions = previous.sessions
            if totals.add(end: addition.end, seconds: addition.seconds, countsAsInterval: addition.countsAsInterval) == today {
                result.todaySessions.append(FocusEntry(start: addition.start, end: addition.end, seconds: addition.seconds,
                                                       label: addition.label, countsAsInterval: addition.countsAsInterval))
            }
        } else {
            cached = nil
            let context = ModelContext(container)
            var query = FetchDescriptor<FocusRecord>()
            if !detailed, let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) {
                query.predicate = #Predicate { $0.end >= today && $0.end < tomorrow }
            }
            try context.enumerate(query, batchSize: 512) { record in
                try Task.checkCancellation()
                let day = totals.add(end: record.end, seconds: record.seconds, countsAsInterval: record.countsAsInterval)
                if detailed, day == today {
                    result.todaySessions.append(FocusEntry(start: record.start, end: record.end, seconds: record.seconds,
                                                           label: record.label, countsAsInterval: record.countsAsInterval))
                }
            }
        }

        let days = totals.lastDays(detailed ? 60 : 1, now: now)
        result.today = days.last ?? DayStat(day: today, focusCount: 0, minutes: 0)
        guard detailed else { return result }
        result.week = Array(days.suffix(7))
        result.previousWeekMinutes = days.suffix(14).prefix(7).reduce(0) { $0 + $1.minutes }
        result.monthDays = Array(days.suffix(30))
        result.previousMonthMinutes = days.prefix(30).reduce(0) { $0 + $1.minutes }
        result.todaySessions.sort { $0.end > $1.end }
        result.todayHours = HistoryMath.hourly(entries: result.todaySessions, now: now, calendar: calendar)
        result.sixMonths = totals.lastMonths(6, now: now)
        result.streaks = totals.streaks(now: now)
        result.allTime = totals.allTimeSummary()
        cached = (version, calendar, today, totals, result.todaySessions)
        return result
    }
}
