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
    public static let maxSeconds: TimeInterval = 86_400
    public static let maxLabelLength = 500
    public static let maxRecordsPerMerge = 100_000
    static let minEpoch: TimeInterval = 0
    static let maxEpoch: TimeInterval = 4_102_444_800 // 2100-01-01T00:00:00Z

    public var start: Date
    public var end: Date
    public var seconds: TimeInterval
    public var label: String
    public var countsAsInterval: Bool

    public init(start: Date, end: Date, seconds: TimeInterval, label: String, countsAsInterval: Bool) {
        self.start = start; self.end = end; self.seconds = seconds; self.label = label; self.countsAsInterval = countsAsInterval
    }

    private static func safeRoundedInt(_ v: Double) -> Int {
        guard v.isFinite else { return 0 }
        let bound = 4_000_000_000_000_000_000.0
        return Int(min(max(v, -bound), bound).rounded())
    }

    /// Two records are the same stretch when they start in the same second and last the same whole
    /// seconds. Used to skip duplicates when importing or syncing.
    public var key: String { "\(Self.safeRoundedInt(start.timeIntervalSince1970))/\(Self.safeRoundedInt(seconds))" }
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

    public init(from decoder: Decoder) throws {
        let c: KeyedDecodingContainer<CodingKeys>
        do { c = try decoder.container(keyedBy: CodingKeys.self) }
        catch { throw ReadError.notEkagra }
        guard let decodedApp = try? c.decode(String.self, forKey: .app),
              decodedApp == Self.appName,
              let decodedFormat = try? c.decode(Int.self, forKey: .format),
              decodedFormat >= 1 else {
            throw ReadError.notEkagra
        }
        guard decodedFormat <= Self.currentFormat else { throw ReadError.newerFormat(decodedFormat) }
        app = decodedApp
        format = decodedFormat
        savedAt = try c.decode(Date.self, forKey: .savedAt)
        device = try c.decode(Device.self, forKey: .device)
        settings = try c.decodeIfPresent(EkagraSettings.self, forKey: .settings)
        settingsChangedAt = try c.decodeIfPresent(Date.self, forKey: .settingsChangedAt)
        history = try c.decode([HistoryRecord].self, forKey: .history)
    }

    public static func decode(_ data: Data) throws -> EkagraArchive {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        do {
            return try d.decode(EkagraArchive.self, from: data)
        } catch let e as ReadError {
            throw e
        } catch DecodingError.dataCorrupted(let ctx) where ctx.codingPath.isEmpty {
            throw ReadError.notEkagra
        } catch DecodingError.typeMismatch(_, let ctx) where ctx.codingPath.isEmpty {
            throw ReadError.notEkagra
        }
    }
}

/// Pure merge rules for Import and folder sync.
public enum ArchiveMerge {
    /// Records from `incoming` not already present (by `HistoryRecord.key`), without duplicates among themselves.
    /// Rejects non-finite, zero/negative, over-24h, or out-of-range records and caps label length.
    public static func newRecords(_ incoming: [HistoryRecord], existingKeys: Set<String>) -> [HistoryRecord] {
        var seen = existingKeys
        var out: [HistoryRecord] = []
        for var r in incoming {
            guard out.count < HistoryRecord.maxRecordsPerMerge else { break }
            let startEpoch = r.start.timeIntervalSince1970
            let endEpoch = r.end.timeIntervalSince1970
            guard r.seconds.isFinite, r.seconds > 0, r.seconds <= HistoryRecord.maxSeconds,
                  startEpoch.isFinite, endEpoch.isFinite,
                  startEpoch >= HistoryRecord.minEpoch, endEpoch <= HistoryRecord.maxEpoch,
                  r.end >= r.start else { continue }
            if r.label.count > HistoryRecord.maxLabelLength {
                r.label = String(r.label.prefix(HistoryRecord.maxLabelLength))
            }
            if seen.insert(r.key).inserted { out.append(r) }
        }
        return out
    }

    /// The newest settings among the other Macs' files, if they are newer than this Mac's.
    /// Ignores peer timestamps further in the future than `maxFutureSkew` so a skewed or tampered file
    /// cannot lock shared settings.
    public static func newerSettings(than localChangedAt: Date?, in archives: [EkagraArchive],
                                     now: Date = Date(), maxFutureSkew: TimeInterval = 300) -> (EkagraSettings, Date)? {
        let latestAllowed = now.addingTimeInterval(maxFutureSkew)
        let candidates = archives.compactMap { a -> (EkagraSettings, Date)? in
            guard let s = a.settings, let at = a.settingsChangedAt, at <= latestAllowed else { return nil }
            return (s, at)
        }
        guard let best = candidates.max(by: { $0.1 < $1.1 }) else { return nil }
        let effectiveAt = min(best.1, now)
        if let local = localChangedAt, effectiveAt <= local { return nil }
        return (best.0, effectiveAt)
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
        s.soundVolume = soundVolume
        s.soundscape = soundscape
        s.soundscapeVolume = soundscapeVolume
        s.soundscapeFadeOnBreak = soundscapeFadeOnBreak
        s.smartPauseOnCall = smartPauseOnCall
        s.idlePauseMinutes = idlePauseMinutes
        s.notchPillEnabled = notchPillEnabled
        s.ghostHudEnabled = ghostHudEnabled
        s.ghostHudOpacity = ghostHudOpacity
        s.ghostHudClickThrough = ghostHudClickThrough
        s.calendarLoggingEnabled = calendarLoggingEnabled
        s.obsidianAutoAppendEnabled = obsidianAutoAppendEnabled
        s.shortcutOnFocusStart = shortcutOnFocusStart
        s.shortcutOnBreakStart = shortcutOnBreakStart
        s.shortcutOnFocusComplete = shortcutOnFocusComplete
        return s.clamped()
    }
}
