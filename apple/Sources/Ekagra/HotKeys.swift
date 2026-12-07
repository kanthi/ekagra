import AppKit
import Carbon.HIToolbox
import EkagraCore
import SwiftUI

/// Global keyboard shortcuts. Uses the system hot-key API, which works while other apps are in
/// front and needs no Accessibility permission.
@MainActor
final class HotKeys: ObservableObject {
    static let shared = HotKeys()

    /// Actions whose shortcut another app (or macOS) already owns.
    @Published private(set) var taken: Set<ShortcutAction> = []

    private var refs: [EventHotKeyRef] = []
    private var actions: [UInt32: ShortcutAction] = [:]
    private var handler: ((ShortcutAction) -> Void)?
    private var eventHandler: EventHandlerRef?
    private var current: [String: KeyCombo] = [:]
    private var suspended = false
    private var activeRecorder: (id: UUID, cancel: () -> Void)?

    private init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let callback: EventHandlerUPP = { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let err = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                        nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard err == noErr else { return err }
            let me = Unmanaged<HotKeys>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated { me.fire(id.id) }
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), callback, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
    }

    /// Registers the shortcuts, replacing any registered before.
    func apply(_ shortcuts: [String: KeyCombo], handler: @escaping (ShortcutAction) -> Void) {
        self.handler = handler
        current = shortcuts
        if !suspended { register() }
    }

    /// While a shortcut is being recorded in Settings the keys must reach the recorder, not fire.
    func suspend(_ on: Bool) {
        suspended = on
        if on { unregister() } else { register() }
    }

    /// Coordinates a single active recorder at a time so two controls never overlap event monitors
    /// or prematurely resume global shortcuts.
    func beginRecording(id: UUID, cancel: @escaping () -> Void) {
        if let prev = activeRecorder, prev.id != id {
            activeRecorder = nil
            prev.cancel()
        }
        activeRecorder = (id, cancel)
        suspend(true)
    }

    func endRecording(id: UUID) {
        guard activeRecorder?.id == id else { return }
        activeRecorder = nil
        suspend(false)
    }

    private func register() {
        unregister()
        var taken = Set<ShortcutAction>()
        for (i, action) in ShortcutAction.allCases.enumerated() {
            guard let combo = current[action.rawValue] else { continue }
            let id = EventHotKeyID(signature: OSType(0x454B_4752), id: UInt32(i + 1)) // "EKGR"
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(combo.keyCode, combo.modifiers, id, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                refs.append(ref)
                actions[id.id] = action
            } else {
                taken.insert(action)
            }
        }
        if taken != self.taken { self.taken = taken }
    }

    private func unregister() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        actions = [:]
    }

    private func fire(_ id: UInt32) {
        guard let action = actions[id] else { return }
        handler?(action)
    }
}

// MARK: - Turning a key press into a KeyCombo

extension KeyCombo {
    /// The combo for a key-down event, or nil if it has no ⌘, ⌃ or ⌥ (plain keys would clash with typing).
    /// Function keys are allowed on their own.
    static func from(_ e: NSEvent) -> KeyCombo? {
        let f = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var mods: UInt32 = 0
        var text = ""
        if f.contains(.control) { mods |= control; text += "⌃" }
        if f.contains(.option) { mods |= option; text += "⌥" }
        if f.contains(.shift) { mods |= shift; text += "⇧" }
        if f.contains(.command) { mods |= command; text += "⌘" }
        let code = UInt32(e.keyCode)
        let isFunctionKey = Self.functionKeys[code] != nil
        guard mods & (control | option | command) != 0 || isFunctionKey else { return nil }
        return KeyCombo(keyCode: code, modifiers: mods, display: text + keyName(code, e))
    }

    private static let functionKeys: [UInt32: String] = [
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
    ]

    private static func keyName(_ code: UInt32, _ e: NSEvent) -> String {
        if let f = functionKeys[code] { return f }
        switch Int(code) {
        case kVK_Space: return "Space"
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Delete: return "⌫"
        case kVK_ForwardDelete: return "⌦"
        case kVK_Escape: return "⎋"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        case kVK_Home: return "↖"
        case kVK_End: return "↘"
        case kVK_PageUp: return "⇞"
        case kVK_PageDown: return "⇟"
        default: return (e.charactersIgnoringModifiers ?? "?").uppercased()
        }
    }
}

// MARK: - Recorder

/// Click, then press the new shortcut. Esc cancels; Delete removes the shortcut.
struct ShortcutRecorder: View {
    @Binding var combo: KeyCombo?
    var label: String
    @State private var recording = false
    @State private var monitor: Any?
    @State private var recorderID = UUID()
    @Environment(\.theme) private var t

    var body: some View {
        HStack(spacing: 6) {
            recorderButton
            if combo != nil, !recording {
                Button { combo = nil } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(t.muted)
                    .help("Remove shortcut")
                    .accessibilityLabel("Remove shortcut for \(label)")
            }
        }
        .onDisappear { stop() }
    }

    private var title: String { recording ? "Type shortcut…" : (combo?.display ?? "Record shortcut") }

    private var recorderButton: some View {
        Button { recording ? stop() : start() } label: {
            Text(title).font(.system(size: 13, weight: combo == nil || recording ? .regular : .medium)).monospacedDigit()
                .frame(minWidth: 118)
        }
        .accessibilityLabel("\(label) shortcut")
        .accessibilityValue(recording ? "Recording. Press the new shortcut." : (combo?.display ?? "None"))
        .buttonStyle(.plain)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .foregroundStyle(recording ? t.ctaInk(for: t.focus) : (combo == nil ? t.muted : t.fg))
        .background(recording ? t.focus.opacity(t.dark ? 0.24 : 0.18) : t.bentoBg, in: Capsule())
        .overlay(Capsule().strokeBorder(recording ? t.controlColor : t.rim2, lineWidth: recording ? 1.5 : 1))
    }

    private func start() {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        recording = true
        HotKeys.shared.beginRecording(id: recorderID) { stop() }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            let plain = e.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
            if e.keyCode == 53 { stop(); return nil }                                   // Esc cancels
            if plain, e.keyCode == 51 || e.keyCode == 117 { combo = nil; stop(); return nil } // Delete removes
            if let c = KeyCombo.from(e) { combo = c; stop() } else { NSSound.beep() }
            return nil
        }
    }

    private func stop() {
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
        if recording {
            recording = false
            HotKeys.shared.endRecording(id: recorderID)
        }
    }
}

extension AppModel {
    /// A binding to one action's shortcut, for the recorder.
    func shortcutBinding(_ action: ShortcutAction) -> Binding<KeyCombo?> {
        Binding(get: { self.settings.shortcut(for: action) },
                set: { self.settings.setShortcut($0, for: action) })
    }
}
