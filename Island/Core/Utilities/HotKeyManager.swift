import AppKit
import Carbon.HIToolbox

extension Notification.Name {
    /// Opens the launcher if it's closed, closes it if it's open.
    static let islandToggleLauncher = Notification.Name("IslandToggleLauncher")

    /// Plays the notch glow's one-off first-launch fade.
    static let islandIntroGlow = Notification.Name("IslandIntroGlow")

    /// Opens the launcher on its clipboard page.
    static let islandOpenClipboard = Notification.Name("IslandOpenClipboard")

    /// Opens the launcher on its notes page, ready for a new note.
    static let islandOpenNotes = Notification.Name("IslandOpenNotes")

    /// Pins the newest note to the notch, or unpins the pinned one.
    static let islandTogglePinnedNote = Notification.Name("IslandTogglePinnedNote")

    /// Opens whatever now owns the island to its expanded card.
    static let islandExpandNow = Notification.Name("IslandExpandNow")

    /// The volume changed while something is on the island: open it and
    /// show a volume bar at the bottom, instead of a separate pill.
    static let islandVolumeOnActivity = Notification.Name("IslandVolumeOnActivity")

    /// Opens the launcher on its Apple Music library page.
    static let islandOpenLibrary = Notification.Name("IslandOpenLibrary")

    /// The launcher's panel changed height (page change, a clock started).
    static let islandLauncherLayoutChanged = Notification.Name("IslandLauncherLayoutChanged")

    /// Starts the stopwatch if it isn't running, stops it if it is.
    static let islandToggleStopwatch = Notification.Name("IslandToggleStopwatch")
}

/// System-wide keyboard shortcuts.
///
/// Uses Carbon's `RegisterEventHotKey`, which — unlike a global key
/// monitor — needs NO Accessibility or Input Monitoring permission and
/// works while any app is in front.
///
/// | Shortcut | Action |
/// |----------|--------|
/// | ⌃⌥Space  | open / close the launcher |
/// | ⌃⌥T      | start a timer (the last length you used) |
/// | ⌃⌥S      | start / stop the stopwatch |
/// | ⌃⌥P      | start a 25/5 pomodoro |
/// | ⌥V       | open the clipboard |
/// | ⌃⌥N      | write a quick note |
/// | ⌃⌥U      | pin / unpin a note |
@MainActor
final class HotKeyManager {

    private var hotKeyRefs: [EventHotKeyRef] = []
    private var handlerRef: EventHandlerRef?
    private var defaultsObserver: NSObjectProtocol?

    /// Four-character code identifying this app's hot keys.
    private static let signature: OSType = 0x49534C44   // "ISLD"

    func start() {

        installHandlerIfNeeded()

        lastToggle = AppSettings.globalShortcutsEnabled
        syncRegistration()

        // Follow the Settings toggle live.
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.syncIfToggleChanged() }
        }

        // And edits made in Settings → Shortcuts.
        NotificationCenter.default.addObserver(
            forName: .islandShortcutsChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.syncRegistration() }
        }
    }

    // MARK: - Registration

    private var lastToggle: Bool?

    /// Defaults change constantly; only the master toggle matters here.
    private func syncIfToggleChanged() {

        let now = AppSettings.globalShortcutsEnabled

        guard now != lastToggle else { return }

        lastToggle = now
        syncRegistration()
    }

    private func syncRegistration() {

        // Everything off first; then what's wanted, if anything.
        hotKeyRefs.forEach { UnregisterEventHotKey($0) }
        hotKeyRefs.removeAll()

        guard AppSettings.globalShortcutsEnabled, !ShortcutStore.shared.isRecording else { return }

        for (index, action) in ShortcutAction.allCases.enumerated() {

            guard let combo = ShortcutStore.shared.combo(for: action) else { continue }

            var ref: EventHotKeyRef?

            let status = RegisterEventHotKey(
                UInt32(combo.keyCode),
                combo.modifiers,
                EventHotKeyID(signature: Self.signature, id: UInt32(index + 1)),
                GetApplicationEventTarget(),
                0,
                &ref
            )

            if status == noErr, let ref {
                hotKeyRefs.append(ref)
            }
        }
    }

    private func installHandlerIfNeeded() {

        guard handlerRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ -> OSStatus in

                var hotKeyID = EventHotKeyID()

                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )

                guard status == noErr else { return status }

                let id = hotKeyID.id

                // Carbon delivers on the main thread.
                MainActor.assumeIsolated {
                    let actions = ShortcutAction.allCases
                    let index = Int(id) - 1
                    if actions.indices.contains(index) { actions[index].perform() }
                }

                return noErr
            },
            1,
            &eventType,
            nil,
            &handlerRef
        )
    }
}
