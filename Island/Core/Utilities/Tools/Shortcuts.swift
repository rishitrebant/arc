import AppKit
import SwiftUI
import Carbon.HIToolbox

extension Notification.Name {

    /// Something asked the launcher to do something: userInfo["command"] is
    /// `copyText`, `screenshot`, `pickColor`, `cleanKeys`, or `page:<name>`.
    static let islandLauncherCommand = Notification.Name("IslandLauncherCommand")

    /// The shortcut set changed (edited in Settings): re-register them.
    static let islandShortcutsChanged = Notification.Name("IslandShortcutsChanged")
}

/// A key and its modifiers, in Carbon's terms (what `RegisterEventHotKey`
/// takes), plus how to show it.
struct KeyCombo: Codable, Equatable {

    var keyCode: Int
    var modifiers: UInt32
    var label: String

    var display: String {

        var text = ""

        if modifiers & UInt32(controlKey) != 0 { text += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { text += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { text += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { text += "⌘" }

        return text + label
    }

    /// From a key-down event; nil unless it has a real modifier.
    static func from(_ event: NSEvent) -> KeyCombo? {

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }

        // A bare letter would swallow typing everywhere.
        guard modifiers & UInt32(controlKey | optionKey | cmdKey) != 0 else { return nil }

        return KeyCombo(
            keyCode: Int(event.keyCode),
            modifiers: modifiers,
            label: label(for: event)
        )
    }

    private static func label(for event: NSEvent) -> String {

        switch Int(event.keyCode) {
        case kVK_Space: return "Space"
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        case kVK_F1...kVK_F20 where event.charactersIgnoringModifiers?.isEmpty ?? true:
            return "F\(event.keyCode)"
        default:
            return event.charactersIgnoringModifiers?.uppercased() ?? "?"
        }
    }
}

/// Everything a shortcut can do.
enum ShortcutAction: String, CaseIterable, Identifiable {

    case launcher, timer, stopwatch, pomodoro
    case clipboard, notes, pinNote
    case copyText, screenshot, colorPicker
    case cleanKeys, keepAwake
    case calendar, camera, activityMonitor, teleprompter, library, tools

    var id: String { rawValue }

    var title: String {
        switch self {
        case .launcher: return "Open or close the launcher"
        case .timer: return "Start a timer (last length)"
        case .stopwatch: return "Start or stop the stopwatch"
        case .pomodoro: return "Start a Pomodoro"
        case .clipboard: return "Open the clipboard"
        case .notes: return "Write a quick note"
        case .pinNote: return "Pin or unpin a note"
        case .copyText: return "Copy text from the screen"
        case .screenshot: return "Screenshot to clipboard"
        case .colorPicker: return "Pick a colour"
        case .cleanKeys: return "Lock the keyboard to clean it"
        case .keepAwake: return "Keep the Mac awake"
        case .calendar: return "Open the calendar"
        case .camera: return "Open the camera mirror"
        case .activityMonitor: return "Open system activity"
        case .teleprompter: return "Open the teleprompter"
        case .library: return "Open the Music library"
        case .tools: return "Open the Tools menu"
        }
    }

    var symbol: String {
        switch self {
        case .launcher: return "square.grid.2x2"
        case .timer: return "timer"
        case .stopwatch: return "stopwatch"
        case .pomodoro: return "brain.head.profile"
        case .clipboard: return "doc.on.clipboard"
        case .notes: return "note.text"
        case .pinNote: return "pin"
        case .copyText: return "text.viewfinder"
        case .screenshot: return "camera.viewfinder"
        case .colorPicker: return "eyedropper"
        case .cleanKeys: return "keyboard"
        case .keepAwake: return "cup.and.saucer"
        case .calendar: return "calendar"
        case .camera: return "camera"
        case .activityMonitor: return "waveform.path.ecg"
        case .teleprompter: return "text.alignleft"
        case .library: return "music.note.list"
        case .tools: return "square.grid.2x2"
        }
    }

    /// What it's set to until you change it. Several start unassigned, so
    /// they can't collide with another app's shortcuts.
    var defaultCombo: KeyCombo? {

        let ctrlOpt = UInt32(controlKey | optionKey)

        switch self {
        case .launcher: return KeyCombo(keyCode: kVK_Space, modifiers: ctrlOpt, label: "Space")
        case .timer: return KeyCombo(keyCode: kVK_ANSI_T, modifiers: ctrlOpt, label: "T")
        case .stopwatch: return KeyCombo(keyCode: kVK_ANSI_S, modifiers: ctrlOpt, label: "S")
        case .pomodoro: return KeyCombo(keyCode: kVK_ANSI_P, modifiers: ctrlOpt, label: "P")
        case .clipboard: return KeyCombo(keyCode: kVK_ANSI_V, modifiers: UInt32(optionKey), label: "V")
        case .notes: return KeyCombo(keyCode: kVK_ANSI_N, modifiers: ctrlOpt, label: "N")
        case .pinNote: return KeyCombo(keyCode: kVK_ANSI_U, modifiers: ctrlOpt, label: "U")
        case .copyText: return KeyCombo(keyCode: kVK_ANSI_C, modifiers: ctrlOpt, label: "C")
        default: return nil
        }
    }

    @MainActor
    func perform() {

        func command(_ name: String) {
            NotificationCenter.default.post(
                name: .islandLauncherCommand, object: nil, userInfo: ["command": name]
            )
        }

        switch self {

        case .launcher:
            NotificationCenter.default.post(name: .islandToggleLauncher, object: nil)
        case .timer:
            TimerPreset.start(TimeInterval(AppSettings.lastTimerSeconds))
        case .stopwatch:
            NotificationCenter.default.post(name: .islandToggleStopwatch, object: nil)
        case .pomodoro:
            TimerPreset.startPomodoro(focus: 25 * 60, rest: 5 * 60)
        case .clipboard:
            NotificationCenter.default.post(name: .islandOpenClipboard, object: nil)
        case .notes:
            NotificationCenter.default.post(name: .islandOpenNotes, object: nil)
        case .pinNote:
            NotificationCenter.default.post(name: .islandTogglePinnedNote, object: nil)
        case .copyText:
            command("copyText")
        case .screenshot:
            command("screenshot")
        case .colorPicker:
            if AppSettings.colorPickerEnabled { command("pickColor") }
        case .cleanKeys:
            command("cleanKeys")
        case .keepAwake:
            KeepAwake.shared.toggle()
        case .calendar:
            command("page:calendar")
        case .camera:
            command("page:camera")
        case .activityMonitor:
            command("page:activity")
        case .teleprompter:
            command("page:teleprompter")
        case .library:
            NotificationCenter.default.post(name: .islandOpenLibrary, object: nil)
        case .tools:
            command("page:tools")
        }
    }
}

/// The shortcuts you've set, kept across launches.
@MainActor
final class ShortcutStore: ObservableObject {

    static let shared = ShortcutStore()

    private struct Entry: Codable {
        var combo: KeyCombo?      // nil = turned off
    }

    private static let key = "customShortcuts"

    @Published private var overrides: [String: Entry] = [:]

    /// True while a shortcut is being recorded: the real ones are paused,
    /// so pressing one doesn't fire it.
    @Published var isRecording = false {
        didSet { NotificationCenter.default.post(name: .islandShortcutsChanged, object: nil) }
    }

    private init() {

        if
            let data = UserDefaults.standard.data(forKey: Self.key),
            let saved = try? JSONDecoder().decode([String: Entry].self, from: data)
        {
            overrides = saved
        }
    }

    func combo(for action: ShortcutAction) -> KeyCombo? {

        if let entry = overrides[action.rawValue] { return entry.combo }

        return action.defaultCombo
    }

    func isCustomised(_ action: ShortcutAction) -> Bool {
        overrides[action.rawValue] != nil
    }

    /// Sets a shortcut (nil turns it off). A combo another action had is
    /// taken from it.
    func set(_ combo: KeyCombo?, for action: ShortcutAction) {

        if let combo {
            for other in ShortcutAction.allCases where other != action && self.combo(for: other) == combo {
                overrides[other.rawValue] = Entry(combo: nil)
            }
        }

        overrides[action.rawValue] = Entry(combo: combo)
        persist()
    }

    func reset(_ action: ShortcutAction) {
        overrides[action.rawValue] = nil
        persist()
    }

    func resetAll() {
        overrides = [:]
        persist()
    }

    private func persist() {

        if let data = try? JSONEncoder().encode(overrides) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }

        NotificationCenter.default.post(name: .islandShortcutsChanged, object: nil)
    }
}
