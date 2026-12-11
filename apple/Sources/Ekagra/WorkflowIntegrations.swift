import AppKit
import EkagraCore
import EventKit
import Foundation
import UniformTypeIdentifiers

/// Local-only workflow integrations for Track 3:
/// - Write-only Apple Calendar focus block logging (`"Ekagra"` calendar)
/// - Obsidian Daily Note (`YYYY-MM-DD.md`) auto-append via user-chosen security-scoped folder
/// - One-click CSV & Markdown exports
/// - Optional Apple Shortcuts triggers on Focus start, Break start, and Focus complete
@MainActor
final class WorkflowIntegrations: ObservableObject {
    @Published private(set) var calendarStatus: String = "Write-only · creates \"Ekagra\" calendar"
    @Published private(set) var obsidianFolderDisplay: String = "No folder chosen"
    @Published private(set) var exportNote: String?

    private weak var model: AppModel?
    private let eventStore = EKEventStore()
    private var obsidianFolderURL: URL?
    private static let obsidianBookmarkKey = "ekagra.obsidian.folderBookmark.v1"
    private static let calendarTitle = "Ekagra"

    init(model: AppModel) {
        self.model = model
        restoreObsidianBookmark()
        refreshCalendarStatus()
    }

    // MARK: - Timer Transition Hooks

    func onFocusStarted() {
        guard let model else { return }
        let name = model.settings.shortcutOnFocusStart
        if !name.isEmpty {
            runShortcut(named: name, payload: model.label.isEmpty ? "Focus started" : model.label)
        }
    }

    func onBreakStarted() {
        guard let model else { return }
        let name = model.settings.shortcutOnBreakStart
        if !name.isEmpty {
            runShortcut(named: name, payload: "\(model.kind.title) started")
        }
    }

    func onFocusCompleted(_ rec: CompletedFocus) {
        guard let model else { return }
        let entry = FocusEntry(start: rec.start, end: rec.end, seconds: rec.seconds, label: rec.label, countsAsInterval: rec.countsAsInterval)

        if model.settings.calendarLoggingEnabled {
            Task { await self.logToCalendar(entry) }
        }
        if model.settings.obsidianAutoAppendEnabled {
            appendToObsidianDailyNote(entry)
        }
        let name = model.settings.shortcutOnFocusComplete
        if !name.isEmpty {
            let mins = max(1, Int((rec.seconds / 60).rounded()))
            let payload = rec.label.isEmpty ? "Completed \(mins)m focus" : "\(rec.label) (\(mins)m)"
            runShortcut(named: name, payload: payload)
        }
    }

    // MARK: - Apple Calendar (Write-Only EventKit)

    func refreshCalendarStatus() {
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .writeOnly, .fullAccess:
            calendarStatus = "Connected · logs to \"Ekagra\" calendar"
        case .denied, .restricted:
            calendarStatus = "Denied · allow in System Settings → Privacy → Calendars"
        case .notDetermined:
            calendarStatus = "Write-only · prompts only when turned on"
        @unknown default:
            calendarStatus = "Write-only · logs to \"Ekagra\" calendar"
        }
    }

    func requestCalendarAccessIfNeeded() {
        let status = EKEventStore.authorizationStatus(for: .event)
        guard status == .notDetermined else {
            refreshCalendarStatus()
            return
        }
        Task {
            do {
                let granted = try await eventStore.requestWriteOnlyAccessToEvents()
                await MainActor.run {
                    self.calendarStatus = granted
                        ? "Connected · logs to \"Ekagra\" calendar"
                        : "Permission declined · turn on in System Settings → Calendars"
                }
            } catch {
                await MainActor.run {
                    self.calendarStatus = "Unavailable · check Calendar access in System Settings"
                }
            }
        }
    }

    private func logToCalendar(_ entry: FocusEntry) async {
        let status = EKEventStore.authorizationStatus(for: .event)
        if status == .notDetermined {
            let granted = (try? await eventStore.requestWriteOnlyAccessToEvents()) ?? false
            await MainActor.run { self.refreshCalendarStatus() }
            guard granted else { return }
        } else if status != .writeOnly && status != .fullAccess {
            await MainActor.run { self.refreshCalendarStatus() }
            return
        }

        let targetCalendar = findOrCreateEkagraCalendar()
        guard let cal = targetCalendar else { return }

        let event = EKEvent(eventStore: eventStore)
        event.calendar = cal
        event.startDate = entry.start
        event.endDate = max(entry.end, entry.start.addingTimeInterval(60))
        let mins = max(1, Int((entry.seconds / 60).rounded()))
        event.title = entry.label.isEmpty ? "Ekagra Focus" : entry.label
        event.notes = "Logged automatically by Ekagra (\(mins) min focus)."

        do {
            try eventStore.save(event, span: .thisEvent, commit: true)
        } catch {
            // Non-fatal: history is already persisted locally in SwiftData.
        }
    }

    private func findOrCreateEkagraCalendar() -> EKCalendar? {
        if let existing = eventStore.calendars(for: .event).first(where: { $0.title == Self.calendarTitle && $0.allowsContentModifications }) {
            return existing
        }
        let cal = EKCalendar(for: .event, eventStore: eventStore)
        cal.title = Self.calendarTitle
        cal.cgColor = NSColor(srgbRed: 0.91, green: 0.455, blue: 0.38, alpha: 1.0).cgColor
        if let source = eventStore.defaultCalendarForNewEvents?.source
            ?? eventStore.sources.first(where: { $0.sourceType == .calDAV || $0.sourceType == .local }) {
            cal.source = source
            do {
                try eventStore.saveCalendar(cal, commit: true)
                return cal
            } catch {
                return eventStore.defaultCalendarForNewEvents
            }
        }
        return eventStore.defaultCalendarForNewEvents
    }

    // MARK: - Obsidian Daily Notes Folder (Security-Scoped Bookmark)

    func chooseObsidianFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose Obsidian Daily Notes Folder"
        panel.message = "Ekagra will append completed focus stretches to YYYY-MM-DD.md inside this folder."
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(data, forKey: Self.obsidianBookmarkKey)
            obsidianFolderURL = url
            obsidianFolderDisplay = url.lastPathComponent
        } catch {
            obsidianFolderDisplay = "Couldn’t save folder access"
        }
    }

    private func restoreObsidianBookmark() {
        guard let data = UserDefaults.standard.data(forKey: Self.obsidianBookmarkKey) else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) else {
            return
        }
        obsidianFolderURL = url
        obsidianFolderDisplay = url.lastPathComponent
        if stale, url.startAccessingSecurityScopedResource() {
            defer { url.stopAccessingSecurityScopedResource() }
            if let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
                UserDefaults.standard.set(fresh, forKey: Self.obsidianBookmarkKey)
            }
        }
    }

    private func appendToObsidianDailyNote(_ entry: FocusEntry) {
        guard let folder = obsidianFolderURL else { return }
        guard folder.startAccessingSecurityScopedResource() else { return }
        defer { folder.stopAccessingSecurityScopedResource() }

        let filename = HistoryExport.dailyNoteFilename(for: entry.end)
        let noteURL = folder.appendingPathComponent(filename, isDirectory: false)
        // Refuse symlinks to protect against unexpected writes outside the chosen folder.
        if let vals = try? noteURL.resourceValues(forKeys: [.isSymbolicLinkKey]), vals.isSymbolicLink == true {
            return
        }

        let existing = (try? String(contentsOf: noteURL, encoding: .utf8)) ?? ""
        let line = HistoryExport.markdownLine(for: entry)
        let updated = HistoryExport.appendMarkdownLine(line, to: existing)
        try? updated.write(to: noteURL, atomically: true, encoding: .utf8)
    }

    // MARK: - One-Click CSV & Markdown Export

    func exportCSV() {
        guard let model else { return }
        let entries = model.store.allEntries()
        let csv = HistoryExport.csv(entries: entries)
        let panel = NSSavePanel()
        panel.title = "Export Focus History as CSV"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "Ekagra-focus-\(todayStamp()).csv"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            exportNote = "Exported \(entries.count) session\(entries.count == 1 ? "" : "s") to \(url.lastPathComponent)"
        } catch {
            exportNote = "Couldn’t save CSV file"
        }
    }

    func exportMarkdown() {
        guard let model else { return }
        let entries = model.store.allEntries()
        let md = HistoryExport.markdownJournal(entries: entries)
        let panel = NSSavePanel()
        panel.title = "Export Focus History as Markdown"
        if let mdType = UTType(filenameExtension: "md") {
            panel.allowedContentTypes = [mdType, .plainText]
        } else {
            panel.allowedContentTypes = [.plainText]
        }
        panel.nameFieldStringValue = "Ekagra-focus-\(todayStamp()).md"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try md.write(to: url, atomically: true, encoding: .utf8)
            exportNote = "Exported Markdown journal to \(url.lastPathComponent)"
        } catch {
            exportNote = "Couldn’t save Markdown file"
        }
    }

    // MARK: - Apple Shortcuts Hooks (Sandbox-Safe URL Trigger)

    func runShortcut(named name: String, payload: String) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return }
        var comps = URLComponents()
        comps.scheme = "shortcuts"
        comps.host = "run-shortcut"
        comps.queryItems = [
            URLQueryItem(name: "name", value: cleanName),
            URLQueryItem(name: "input", value: "text"),
            URLQueryItem(name: "text", value: payload),
        ]
        guard let url = comps.url else { return }
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = false
        NSWorkspace.shared.open(url, configuration: cfg) { _, _ in }
    }

    private func todayStamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}
