import Foundation

/// Pure local formatters for CSV spreadsheets and Obsidian Daily Note Markdown logs.
public enum HistoryExport {
    private static let isoDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let clock24Formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f
    }()

    /// Filename for an Obsidian Daily Note (`2026-12-10.md`).
    public static func dailyNoteFilename(for date: Date, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "yyyy-MM-dd"
        return "\(f.string(from: date)).md"
    }

    /// One Obsidian-friendly Markdown bullet for a finished focus stretch.
    public static func markdownLine(for entry: FocusEntry, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "HH:mm"

        let startText = f.string(from: entry.start)
        let endText = f.string(from: entry.end)
        let mins = max(1, Int((entry.seconds / 60).rounded()))
        let parsed = SessionTagFormatter.parse(entry.label)

        var line = "- \(startText)–\(endText) · \(mins)m"
        if !parsed.tag.isEmpty && !parsed.intention.isEmpty {
            line += " · \(parsed.tag) — \(parsed.intention)"
        } else if !parsed.tag.isEmpty {
            line += " · \(parsed.tag)"
        } else if !parsed.intention.isEmpty {
            line += " · \(parsed.intention)"
        }
        return line
    }

    /// Formats a day's entries under a clean `### Ekagra Focus Log` section for Obsidian Daily Notes.
    public static func markdownDailySection(entries: [FocusEntry], calendar: Calendar = .current) -> String {
        let sorted = entries.sorted { $0.start < $1.start }
        var lines = ["### Ekagra Focus Log"]
        for entry in sorted {
            lines.append(markdownLine(for: entry, calendar: calendar))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Appends a single focus bullet under `### Ekagra Focus Log` inside existing Daily Note text,
    /// creating the section if it does not yet exist.
    public static func appendMarkdownLine(_ line: String, to existing: String) -> String {
        let heading = "### Ekagra Focus Log"
        let trimmed = existing.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "\(heading)\n\(line)\n"
        }
        if existing.contains(line) {
            return existing
        }
        if let headingRange = existing.range(of: heading) {
            let afterHeading = existing[headingRange.upperBound...]
            // Insert before the next markdown heading if one exists, otherwise at end of file.
            if let nextHeading = afterHeading.range(of: "\n#") {
                var out = String(existing[..<nextHeading.lowerBound])
                if !out.hasSuffix("\n") { out += "\n" }
                out += line + "\n"
                out += String(existing[nextHeading.lowerBound...])
                return out
            } else {
                var out = existing
                if !out.hasSuffix("\n") { out += "\n" }
                out += line + "\n"
                return out
            }
        }
        var out = existing
        if !out.hasSuffix("\n\n") {
            out += out.hasSuffix("\n") ? "\n" : "\n\n"
        }
        out += "\(heading)\n\(line)\n"
        return out
    }

    /// Full multi-day Markdown focus journal (newest day first).
    public static func markdownJournal(entries: [FocusEntry], calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "yyyy-MM-dd"

        let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.end) }
        let sortedDays = grouped.keys.sorted(by: >)
        var out = ["# Ekagra Focus Journal", ""]
        for day in sortedDays {
            let items = (grouped[day] ?? []).sorted { $0.start < $1.start }
            let totalMins = items.reduce(0) { $0 + max(1, Int(($1.seconds / 60).rounded())) }
            out.append("## \(f.string(from: day)) · \(HistoryMath.duration(minutes: totalMins))")
            for item in items {
                out.append(markdownLine(for: item, calendar: calendar))
            }
            out.append("")
        }
        return out.joined(separator: "\n")
    }

    /// RFC-4180 CSV export (`date,start,end,minutes,tag,intention,counts_as_interval`), oldest first.
    /// Guards against spreadsheet formula injection on untrusted intention strings.
    public static func csv(entries: [FocusEntry], calendar: Calendar = .current) -> String {
        let dayFmt = DateFormatter()
        dayFmt.locale = Locale(identifier: "en_US_POSIX")
        dayFmt.calendar = calendar
        dayFmt.timeZone = calendar.timeZone
        dayFmt.dateFormat = "yyyy-MM-dd"

        let timeFmt = DateFormatter()
        timeFmt.locale = Locale(identifier: "en_US_POSIX")
        timeFmt.calendar = calendar
        timeFmt.timeZone = calendar.timeZone
        timeFmt.dateFormat = "HH:mm"

        var rows = ["date,start,end,minutes,tag,intention,counts_as_interval"]
        for entry in entries.sorted(by: { $0.start < $1.start }) {
            let mins = max(1, Int((entry.seconds / 60).rounded()))
            let parsed = SessionTagFormatter.parse(entry.label)
            let cols = [
                dayFmt.string(from: entry.end),
                timeFmt.string(from: entry.start),
                timeFmt.string(from: entry.end),
                "\(mins)",
                csvField(parsed.tag),
                csvField(parsed.intention),
                entry.countsAsInterval ? "true" : "false",
            ]
            rows.append(cols.joined(separator: ","))
        }
        return rows.joined(separator: "\n") + "\n"
    }

    private static func csvField(_ raw: String) -> String {
        var s = raw
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
        if let first = s.first, ["=", "+", "-", "@"].contains(first) {
            s = "'" + s
        }
        let escaped = s.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }
}
