import AppIntents
import EkagraCore
import Foundation

/// Native Apple Shortcuts actions for Ekagra.
/// All intents run silently without bringing windows to the foreground (`openAppWhenRun = false`),
/// so users can chain macOS Focus Mode, Slack status, music, or automations effortlessly.

struct StartFocusIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Focus"
    static var description = IntentDescription("Starts or resumes a focus interval in Ekagra.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let msg = AppDelegate.shared?.performIntentAction { model in
            if model.engine.kind.isBreak {
                model.skip()
            } else if model.engine.isPaused {
                model.toggle()
            } else if model.engine.phase == .ready {
                model.startFocus()
            }
            return EkagraIntentStatus.describe(model)
        } ?? "Ekagra is not running."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct PauseResumeIntent: AppIntent {
    static var title: LocalizedStringResource = "Pause or Resume Timer"
    static var description = IntentDescription("Pauses a running interval, resumes a paused one, or finishes focus overtime.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let msg = AppDelegate.shared?.performIntentAction { model in
            model.toggle()
            return EkagraIntentStatus.describe(model)
        } ?? "Ekagra is not running."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct SkipIntervalIntent: AppIntent {
    static var title: LocalizedStringResource = "Skip Interval"
    static var description = IntentDescription("Moves to the next focus or break interval in Ekagra.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let msg = AppDelegate.shared?.performIntentAction { model in
            model.skip()
            return EkagraIntentStatus.describe(model)
        } ?? "Ekagra is not running."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct StartBreakIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Break"
    static var description = IntentDescription("Begins a break immediately in Ekagra.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let msg = AppDelegate.shared?.performIntentAction { model in
            if model.engine.kind == .focus {
                model.skip()
            }
            if model.engine.kind.isBreak, !model.engine.isRunning {
                model.startBreak()
            }
            return EkagraIntentStatus.describe(model)
        } ?? "Ekagra is not running."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct GetStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Ekagra Status"
    static var description = IntentDescription("Returns the current focus or break state and remaining time.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let msg = AppDelegate.shared?.performIntentAction { model in
            EkagraIntentStatus.describe(model)
        } ?? "Ekagra is not running."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct SetSessionTagIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Focus Tag & Intention"
    static var description = IntentDescription("Sets the optional session tag and 1-line focus intention in Ekagra.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Tag", default: "")
    var tag: String

    @Parameter(title: "Intention", default: "")
    var intention: String

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let msg = AppDelegate.shared?.performIntentAction { model in
            model.activeSessionTag = tag
            model.sessionIntention = intention
            return model.label.isEmpty ? "Cleared session tag." : "Session set to \(model.label)."
        } ?? "Ekagra is not running."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct SetSoundscapeIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Focus Soundscape"
    static var description = IntentDescription("Selects an offline ambient noise or Indian focus instrument in Ekagra (e.g. Brown Noise, Tanpura Drone, Bansuri Flute, Sitar Alap, Off).")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Soundscape Name", default: "Tanpura Drone")
    var soundscapeName: String

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let msg = AppDelegate.shared?.performIntentAction { model in
            let needle = soundscapeName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let match = SoundscapeKind.allCases.first(where: { $0.title.lowercased() == needle || $0.rawValue.lowercased() == needle || $0.title.lowercased().contains(needle) }) {
                model.settings.soundscape = match
                return match == .off ? "Soundscape turned off." : "Soundscape set to \(match.title)."
            }
            return "Unknown soundscape '\(soundscapeName)'."
        } ?? "Ekagra is not running."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct ApplyCadencePresetIntent: AppIntent {
    static var title: LocalizedStringResource = "Apply Cadence Preset"
    static var description = IntentDescription("Switches Ekagra to 25/5, 50/10, 90/20, or 15/3 focus cadence.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Preset (25/5, 50/10, 90/20, or 15/3)", default: "50/10")
    var presetName: String

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let msg = AppDelegate.shared?.performIntentAction { model in
            let clean = presetName.replacingOccurrences(of: " ", with: "").lowercased()
            if let match = CadencePreset.all.first(where: {
                $0.title.replacingOccurrences(of: " ", with: "").lowercased() == clean
                    || $0.id == clean
                    || $0.subtitle.lowercased().contains(clean)
            }) {
                model.applyPreset(match)
                return "Cadence set to \(match.title) (\(match.subtitle))."
            }
            return "Unknown preset '\(presetName)'. Try 25/5, 50/10, 90/20, or 15/3."
        } ?? "Ekagra is not running."
        return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
    }
}

struct EkagraShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartFocusIntent(),
            phrases: [
                "Start focus in \(.applicationName)",
                "Start \(.applicationName)",
            ],
            shortTitle: "Start Focus",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: PauseResumeIntent(),
            phrases: [
                "Pause \(.applicationName)",
                "Resume \(.applicationName)",
            ],
            shortTitle: "Pause or Resume",
            systemImageName: "playpause"
        )
        AppShortcut(
            intent: StartBreakIntent(),
            phrases: [
                "Start a break in \(.applicationName)",
                "Take a break in \(.applicationName)",
            ],
            shortTitle: "Start Break",
            systemImageName: "cup.and.saucer"
        )
        AppShortcut(
            intent: SkipIntervalIntent(),
            phrases: [
                "Skip interval in \(.applicationName)",
            ],
            shortTitle: "Skip Interval",
            systemImageName: "forward.end"
        )
        AppShortcut(
            intent: GetStatusIntent(),
            phrases: [
                "Check \(.applicationName) status",
            ],
            shortTitle: "Get Status",
            systemImageName: "clock"
        )
    }
}

@MainActor
private enum EkagraIntentStatus {
    static func describe(_ model: AppModel) -> String {
        let kind = model.kind.title
        let round = "Round \(model.roundText)"
        if model.isOvertime {
            return "Focus overtime · +\(HistoryMath.clock(model.overtimeElapsed)) (\(round))"
        }
        let clock = HistoryMath.clock(model.remaining)
        switch model.engine.phase {
        case .ready:
            if model.breakDeferredForCall {
                return "\(kind) paused for call · \(clock)"
            }
            return "\(kind) ready · \(clock) (\(round))"
        case .running:
            return "\(kind) · \(clock) left (\(round))"
        case .paused:
            if model.pausedForIdle {
                return "\(kind) paused while away · \(clock) left"
            }
            return "\(kind) paused · \(clock) left (\(round))"
        case .overtime:
            return "Focus overtime · +\(HistoryMath.clock(model.overtimeElapsed)) (\(round))"
        }
    }
}
