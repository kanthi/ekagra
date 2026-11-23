import Foundation

/// How history and settings move between Macs.
public enum SyncMethod: String, Codable, CaseIterable, Sendable {
    /// Everything stays on this Mac. Export and Import still work.
    case off
    /// SwiftData mirrored to the user's private CloudKit database. Needs a signed build with iCloud.
    case iCloud
    /// A folder the user picks, usually inside Google Drive, Dropbox, OneDrive or iCloud Drive.
    /// Each Mac writes its own file there and reads the others'.
    case folder

    public var title: String {
        switch self {
        case .off: return "Off"
        case .iCloud: return "iCloud"
        case .folder: return "Folder"
        }
    }
}

/// One finished focus stretch, as it travels in a backup or sync file.
public struct HistoryRecord: Codable, Equatable, Hashable, Sendable {
    public var start: Date
    public var end: Date
    public var seconds: TimeInterval
    public var label: String
    public var countsAsInterval: Bool

    public init(start: Date, end: Date, seconds: TimeInterval, label: String, countsAsInterval: Bool) {
        self.start = start; self.end = end; self.seconds = seconds; self.label = label; self.countsAsInterval = countsAsInterval
    }

    /// Two records are the same stretch when they start in the same second and last the same whole
    /// seconds. Used to skip duplicates when importing or syncing.
    public var key: String { "\(Int(start.timeIntervalSince1970.rounded()))/\(Int(seconds.rounded()))" }
}

/// The file Ekagra writes for Export and for folder sync. Plain JSON, readable by people and by
/// a future Ekagra on iOS or Android.
public struct EkagraArchive: Codable, Equatable, Sendable {
    public static let currentFormat = 1
    public static let appName = "Ekagra"

    public struct Device: Codable, Equatable, Sendable {
        public var id: String
        public var name: String
        public init(id: String, name: String) { self.id = id; self.name = name }
    }

    public var app: String = EkagraArchive.appName
    public var format: Int = EkagraArchive.currentFormat
    public var savedAt: Date
    public var device: Device
    /// nil when the file carries history only.
    public var settings: EkagraSettings?
    /// When the settings were last changed by hand, on whichever Mac. Newest wins when syncing.
    public var settingsChangedAt: Date?
    public var history: [HistoryRecord]

    public init(savedAt: Date, device: Device, settings: EkagraSettings?, settingsChangedAt: Date?, history: [HistoryRecord]) {
        self.savedAt = savedAt; self.device = device; self.settings = settings
        self.settingsChangedAt = settingsChangedAt; self.history = history
    }

    public enum ReadError: Error, Equatable, LocalizedError {
        case notEkagra
        case newerFormat(Int)

        public var errorDescription: String? {
            switch self {
            case .notEkagra: return "This isn't an Ekagra backup file."
            case .newerFormat(let n): return "This file was made by a newer Ekagra (format \(n)). Update Ekagra to read it."
            }
        }
    }

    public func encoded() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return try e.encode(self)
    }

    public static func decode(_ data: Data) throws -> EkagraArchive {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        struct Header: Decodable { var app: String?; var format: Int? }
        guard let h = try? d.decode(Header.self, from: data), h.app == appName, let format = h.format else { throw ReadError.notEkagra }
        guard format <= currentFormat else { throw ReadError.newerFormat(format) }
        return try d.decode(EkagraArchive.self, from: data)
    }
}

/// Pure merge rules for Import and folder sync.
public enum ArchiveMerge {
    /// Records from `incoming` not already present (by `HistoryRecord.key`), without duplicates among themselves.
    public static func newRecords(_ incoming: [HistoryRecord], existingKeys: Set<String>) -> [HistoryRecord] {
        var seen = existingKeys
        var out: [HistoryRecord] = []
        for r in incoming where r.seconds > 0 && r.end >= r.start {
            if seen.insert(r.key).inserted { out.append(r) }
        }
        return out
    }

    /// The newest settings among the other Macs' files, if they are newer than this Mac's.
    public static func newerSettings(than localChangedAt: Date?, in archives: [EkagraArchive]) -> (EkagraSettings, Date)? {
        let candidates = archives.compactMap { a -> (EkagraSettings, Date)? in
            guard let s = a.settings, let at = a.settingsChangedAt else { return nil }
            return (s, at)
        }
        guard let best = candidates.max(by: { $0.1 < $1.1 }) else { return nil }
        if let local = localChangedAt, best.1 <= local { return nil }
        return best
    }
}

extension EkagraSettings {
    /// `other`'s choices, keeping what belongs to this device only: how it syncs, its shortcuts,
    /// its menu-bar display, how it alerts for a break and which sound it plays. Phones have no
    /// full-screen break, shortcuts or menu bar, and their files leave those out, so taking them
    /// would reset a Mac to defaults.
    public func adopting(_ other: EkagraSettings) -> EkagraSettings {
        var s = other
        s.syncMethod = syncMethod
        s.shortcuts = shortcuts
        s.menuBarDisplay = menuBarDisplay
        s.breakAlert = breakAlert
        s.soundName = soundName
        return s.clamped()
    }
}
