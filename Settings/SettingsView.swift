import SwiftUI

// The tab contents below are hosted by `SettingsWindowController` (one
// `NSHostingController` per tab inside an `NSTabViewController` with the
// toolbar tab style), not by a SwiftUI `Settings` scene — macOS 14+
// blocks opening that scene from AppKit code.
//
// Every tab is a native grouped `Form` (the System Settings look) inside
// a window of one fixed size, so a long tab scrolls instead of growing
// the window past the screen.

// MARK: - Shared building blocks

/// A row's title with a quiet explanation beneath it.
private struct SettingLabel: View {

    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            if let detail {
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A toggle with a title and an explanation: text on the left, the switch
/// on the right.
private struct SettingToggle: View {

    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {

        HStack(alignment: .center, spacing: 14) {

            SettingLabel(title: title, detail: detail)

            Spacer(minLength: 12)

            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(Color(red: 0.30, green: 0.85, blue: 0.45))
        }
    }
}

/// A slider whose default sits in the middle, marked with a small dot.
/// The handle snaps to the dot and ticks as it lands, like Apple's own —
/// and Reset slides it straight back there.
private struct CenteredSlider: View {

    @Binding var value: Double
    let range: ClosedRange<Double>
    let center: Double

    private let trackHeight: CGFloat = 4
    private let handle: CGFloat = 18

    var body: some View {

        GeometryReader { proxy in

            let travel = max(1, proxy.size.width - handle)
            let span = range.upperBound - range.lowerBound
            let fraction = (value - range.lowerBound) / span
            let centerX = handle / 2 + travel * (center - range.lowerBound) / span

            ZStack(alignment: .leading) {

                Capsule()
                    .fill(Color.secondary.opacity(0.25))
                    .frame(height: trackHeight)

                // The dot: where the default is.
                Circle()
                    .fill(Color.secondary.opacity(0.7))
                    .frame(width: 5, height: 5)
                    .position(x: centerX, y: proxy.size.height / 2 + 13)

                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: handle / 2 + travel * fraction, height: trackHeight)

                Circle()
                    .fill(Color.white)
                    .frame(width: handle, height: handle)
                    .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
                    .offset(x: travel * fraction)
            }
            .frame(height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in

                        let raw = range.lowerBound + span * Double((drag.location.x - handle / 2) / travel)
                        let clamped = min(max(raw, range.lowerBound), range.upperBound)

                        // Close to the middle: land exactly on it.
                        let snapped = abs(clamped - center) < span * 0.035 ? center : clamped

                        if snapped == center, value != center {
                            NSHapticFeedbackManager.defaultPerformer.perform(
                                .alignment,
                                performanceTime: .now
                            )
                        }

                        value = snapped
                    }
            )
            .animation(.smooth(duration: 0.25), value: value)
        }
        .frame(height: 28)
    }
}

/// The page every tab sits on: a scroll of cards.
private struct SettingsPage<Content: View>: View {

    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                content
            }
            .padding(.horizontal, 26)
            .padding(.top, 8)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
    }
}

/// A setting with a choice: the explanation on the left, the pop-up menu on
/// the right at its natural size. Stands in for SwiftUI's `Picker` in this
/// file.
private struct Picker<SelectionValue: Hashable, Content: View, Label: View>: View {

    @Binding var selection: SelectionValue
    let content: Content
    let label: Label

    init(
        selection: Binding<SelectionValue>,
        @ViewBuilder content: () -> Content,
        @ViewBuilder label: () -> Label
    ) {
        self._selection = selection
        self.content = content()
        self.label = label()
    }

    var body: some View {

        HStack(alignment: .center, spacing: 14) {

            label

            Spacer(minLength: 12)

            SwiftUI.Picker(selection: $selection) {
                content
            } label: {
                EmptyView()
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        }
    }
}

extension Picker where Label == Text {

    init(_ title: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content, label: { Text(title) })
    }
}

/// A titled card of settings. This stands in for SwiftUI's `Section` in this
/// file, so every tab's sections become cards without being rewritten.
private struct Section<Content: View, Header: View>: View {

    let header: Header
    let content: Content

    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) {
        self.header = header()
        self.content = content()
    }

    var body: some View {

        VStack(alignment: .leading, spacing: 9) {

            header
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 6)

            VStack(alignment: .leading, spacing: 18) {
                content
            }
            .pickerStyle(.menu)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.8)
            )
        }
    }
}

extension Section where Header == Text {

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.init(content: content, header: { Text(title) })
    }
}

extension Section where Header == EmptyView {

    init(@ViewBuilder content: () -> Content) {
        self.init(content: content, header: { EmptyView() })
    }
}

// MARK: - General

struct GeneralSettingsTab: View {

    @State private var launchAtLogin = AppSettings.launchAtLoginEnabled
    @AppStorage(AppSettings.Key.alwaysShowMenuBarIcon)
    private var alwaysShowIcon = AppSettings.Default.alwaysShowMenuBarIcon
    @AppStorage(AppSettings.Key.hapticsEnabled)
    private var haptics = AppSettings.Default.hapticsEnabled
    @AppStorage(AppSettings.Key.showDockIcon)
    private var showDockIcon = AppSettings.Default.showDockIcon
    @AppStorage(AppSettings.Key.globalShortcutsEnabled)
    private var shortcuts = AppSettings.Default.globalShortcutsEnabled

    var body: some View {
        SettingsPage {

            Section("Startup") {

                SettingToggle(
                    title: "Launch ARC at login",
                    isOn: $launchAtLogin
                )
                .onChange(of: launchAtLogin) { _, wanted in
                    let applied = AppSettings.setLaunchAtLogin(wanted)
                    if !applied { launchAtLogin = AppSettings.launchAtLoginEnabled }
                }
            }

            Section("Dock") {

                SettingToggle(
                    title: "Show ARC in the Dock",
                    detail: "Turn this off and ARC keeps running from the menu bar, with no Dock icon. Open these settings from the menu bar icon.",
                    isOn: $showDockIcon
                )
            }

            Section("Menu bar") {

                SettingToggle(
                    title: "Always show the menu bar icon",
                    detail: "By default the icon only appears while an external display is connected. If it's hidden, opening ARC again from the Dock, Spotlight or Finder brings up these settings.",
                    isOn: $alwaysShowIcon
                )
                .onChange(of: alwaysShowIcon) { _, _ in
                    NotificationCenter.default.post(name: AppSettings.didChange, object: nil)
                }
            }

            Section("Feedback and shortcuts") {

                SettingToggle(
                    title: "Haptic feedback",
                    detail: "A subtle trackpad tap when the island opens, a new activity appears, or you press a button.",
                    isOn: $haptics
                )

                SettingToggle(
                    title: "Global keyboard shortcuts",
                    detail: "Turns every keyboard shortcut on or off. Choose which keys do what in Shortcuts.",
                    isOn: $shortcuts
                )
            }
        }
    }
}

// MARK: - Launcher

struct LauncherSettingsTab: View {

    @AppStorage(AppSettings.Key.launcherOpensOnHover)
    private var launcherOnHover = AppSettings.Default.launcherOpensOnHover
    @AppStorage(AppSettings.Key.launcherTrigger)
    private var launcherTrigger = AppSettings.Default.launcherTrigger
    @AppStorage(AppSettings.Key.activityOwnsHover)
    private var activityOwnsHover = AppSettings.Default.activityOwnsHover
    @AppStorage(AppSettings.Key.openClipboardOnPaste)
    private var clipboardOnPaste = AppSettings.Default.openClipboardOnPaste
    @AppStorage(AppSettings.Key.showBatteryRings)
    private var batteryRings = AppSettings.Default.showBatteryRings
    @AppStorage(AppSettings.Key.calendarDefaultView)
    private var calendarView = AppSettings.Default.calendarDefaultView
    @ObservedObject private var notes = NoteStore.shared
    @State private var confirmClearNotes = false

    var body: some View {
        SettingsPage {

            Section("Tools") {

                Picker(selection: $calendarView) {
                    Text("Month").tag("month")
                    Text("Week").tag("week")
                    Text("Day").tag("day")
                } label: {
                    SettingLabel(
                        title: "Calendar opens on",
                        detail: "The view the launcher's Calendar starts in. You can still switch between Day, Week and Month once it's open."
                    )
                }

            }

            Section("Opening") {

                Picker(selection: $launcherTrigger) {
                    ForEach(LauncherTrigger.allCases, id: \.rawValue) { trigger in
                        Text(trigger.title).tag(trigger.rawValue)
                    }
                } label: {
                    SettingLabel(
                        title: "Open the launcher by",
                        detail: "Click the notch, or only the very top edge of the screen near the center — so a click on the notch never opens it by accident. Off turns the launcher menu off completely, including ⌃⌥Space."
                    )
                }

                SettingToggle(
                    title: "Open the launcher when I hover over the notch",
                    detail: "Rest the cursor on the notch (or the top edge, if that's selected above) and the launcher opens by itself — no click.",
                    isOn: $launcherOnHover
                )
                .disabled(launcherTrigger == LauncherTrigger.off.rawValue)

                SettingToggle(
                    title: "Hover opens what's playing; click opens the launcher",
                    detail: "While music, a timer or anything else is on the island, resting the cursor on it opens that card, and only a click on the notch opens the launcher. Off lets the notch hover open the launcher even then.",
                    isOn: $activityOwnsHover
                )

                SettingToggle(
                    title: "Open the clipboard when I paste",
                    detail: "Pressing ⌘V also opens the clipboard in the launcher. macOS asks for Input Monitoring permission the first time — ARC only watches for ⌘V, and you may need to reopen ARC after allowing it. ⌥V opens the clipboard without it.",
                    isOn: $clipboardOnPaste
                )
                .disabled(launcherTrigger == LauncherTrigger.off.rawValue)

                if clipboardOnPaste, !PasteMonitor.hasAccess {

                    HStack {

                        Text("ARC doesn't have Input Monitoring access yet, so ⌘V can't be seen.")
                            .font(.callout)
                            .foregroundStyle(.secondary)

                        Spacer()

                        Button("Open Settings…") {
                            NSWorkspace.shared.open(
                                URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!
                            )
                        }
                    }
                }

            }

            Section("Home page") {

                SettingToggle(
                    title: "Battery rings",
                    detail: "Small rings in the top corner for this Mac and every connected device that reports a battery — AirPods, a mouse, headphones. Devices that don't report one (some speakers) can't be shown.",
                    isOn: $batteryRings
                )
            }

            Section("Notes") {

                HStack {
                    SettingLabel(
                        title: "Saved notes",
                        detail: "\(notes.notes.count) on this Mac. Notes live only in ARC's own storage."
                    )
                    Spacer()
                    Button("Clear All…", role: .destructive) { confirmClearNotes = true }
                        .disabled(notes.notes.isEmpty)
                }
                .confirmationDialog(
                    "Delete all notes?",
                    isPresented: $confirmClearNotes
                ) {
                    Button("Delete All Notes", role: .destructive) { notes.clearAll() }
                } message: {
                    Text("This also unpins the note in the notch. It can't be undone.")
                }
            }

        }
    }
}

// MARK: - Display

struct DisplaySettingsTab: View {

    @State private var mode = NotchDisplayMode.current
    @AppStorage(AppSettings.Key.expandedTopCorners)
    private var topCorners = AppSettings.Default.expandedTopCorners
    @AppStorage(AppSettings.Key.cornerRoundness)
    private var roundness = AppSettings.Default.cornerRoundness
    @AppStorage(AppSettings.Key.bounceAmount)
    private var bounce = AppSettings.Default.bounceAmount
    @AppStorage(AppSettings.Key.notchGlowEnabled)
    private var glowEnabled = AppSettings.Default.notchGlowEnabled
    @AppStorage(AppSettings.Key.notchGlowColor)
    private var glowColor = AppSettings.Default.notchGlowColor
    @AppStorage(AppSettings.Key.notchGlowIntensity)
    private var glowIntensity = AppSettings.Default.notchGlowIntensity
    @AppStorage(AppSettings.Key.notchGlowOnHover)
    private var glowOnHover = AppSettings.Default.notchGlowOnHover
    @AppStorage(AppSettings.Key.liquidGlassEnabled)
    private var liquidGlass = AppSettings.Default.liquidGlassEnabled
    @AppStorage(AppSettings.Key.hoverOpenDelay)
    private var openDelay = AppSettings.Default.hoverOpenDelay
    @AppStorage(AppSettings.Key.hoverCloseDelay)
    private var closeDelay = AppSettings.Default.hoverCloseDelay

    var body: some View {
        SettingsPage {

            Section("Hover timing") {

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        SettingLabel(
                            title: "Open delay",
                            detail: "How long the cursor rests on the island before it opens. Zero opens it at once."
                        )
                        Spacer()
                        Text(String(format: "%.2f s", openDelay))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Instant").font(.caption).foregroundStyle(.secondary)
                        CenteredSlider(value: $openDelay, range: 0...1.5, center: AppSettings.Default.hoverOpenDelay)
                        Text("Slow").font(.caption).foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        SettingLabel(
                            title: "Close delay",
                            detail: "How long the island stays open after the cursor leaves."
                        )
                        Spacer()
                        Text(String(format: "%.2f s", closeDelay))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Instant").font(.caption).foregroundStyle(.secondary)
                        CenteredSlider(value: $closeDelay, range: 0...2, center: AppSettings.Default.hoverCloseDelay)
                        Text("Slow").font(.caption).foregroundStyle(.secondary)
                    }
                }

                HStack {
                    Spacer()
                    Button("Reset") {
                        openDelay = AppSettings.Default.hoverOpenDelay
                        closeDelay = AppSettings.Default.hoverCloseDelay
                    }
                }
            }

            Section("Screens") {

                Picker(selection: $mode) {
                    ForEach(NotchDisplayMode.allCases, id: \.self) { mode in
                        Text(mode.menuTitle).tag(mode)
                    }
                } label: {
                    SettingLabel(
                        title: "Show ARC on",
                        detail: "The built-in display is the default. External monitors have no real notch, so ARC draws one there when you opt in."
                    )
                }
                .onChange(of: mode) { _, newValue in
                    NotchDisplayMode.current = newValue
                    NotificationCenter.default.post(name: AppSettings.didChange, object: nil)
                }
            }

            Section("Appearance") {

                SettingToggle(
                    title: "Liquid Glass",
                    detail: "Buttons, boxes, search fields and the timer pickers use Liquid Glass. Needs macOS 26 or later; turn off for plain soft-grey surfaces. Applies the next time something opens.",
                    isOn: $liquidGlass
                )

                Picker(selection: $topCorners) {
                    ForEach(ExpandedTopCorners.allCases, id: \.rawValue) { corners in
                        Text(corners.title).tag(corners.rawValue)
                    }
                } label: {
                    SettingLabel(
                        title: "Expanded top corners",
                        detail: "Rounded keeps the open island a floating card. Blended makes its top edge flat and sweeps it into the top of the screen, the way the compact pill meets the notch. Applies the next time the island opens."
                    )
                }
            }

            Section("Shape and motion") {

                VStack(alignment: .leading, spacing: 6) {
                    SettingLabel(
                        title: "Corner roundness",
                        detail: "How round the island's corners are, from nearly square to very round."
                    )
                    HStack {
                        Text("Sharp").font(.caption).foregroundStyle(.secondary)
                        CenteredSlider(value: $roundness, range: 0.3...1.7, center: 1)
                        Text("Round").font(.caption).foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    SettingLabel(
                        title: "Bounce",
                        detail: "How much the island overshoots and settles when it opens. Zero is a smooth glide."
                    )
                    HStack {
                        Text("None").font(.caption).foregroundStyle(.secondary)
                        CenteredSlider(value: $bounce, range: 0...0.6, center: 0.3)
                        Text("Lots").font(.caption).foregroundStyle(.secondary)
                    }
                }

                HStack {
                    Spacer()
                    Button("Reset") {
                        roundness = AppSettings.Default.cornerRoundness
                        bounce = AppSettings.Default.bounceAmount
                    }
                }
            }

            Section("Notch glow") {

                SettingToggle(
                    title: "Glow around the notch",
                    detail: "A soft glow around the notch while nothing else is on the island.",
                    isOn: $glowEnabled
                )

                SettingToggle(
                    title: "Glow when I hover over the notch",
                    detail: "The notch lights up while the cursor is on it, even with the glow above turned off.",
                    isOn: $glowOnHover
                )

                Picker("Glow colour", selection: $glowColor) {
                    ForEach(NotchGlowColor.allCases, id: \.rawValue) { option in
                        Text(option.title).tag(option.rawValue)
                    }
                }
                .disabled(!glowEnabled && !glowOnHover)

                Slider(value: $glowIntensity, in: 0.2...2) {
                    Text("Glow intensity")
                }
                .disabled(!glowEnabled && !glowOnHover)
            }
        }
    }
}

// MARK: - Media

struct MediaSettingsTab: View {

    @AppStorage(AppSettings.Key.musicLingerSeconds)
    private var lingerSeconds = AppSettings.Default.musicLingerSeconds

    @AppStorage(AppSettings.Key.nextUpEnabled)
    private var nextUp = AppSettings.Default.nextUpEnabled

    @AppStorage(AppSettings.Key.youtubeControlsEnabled)
    private var youtubeEnabled = AppSettings.Default.youtubeControlsEnabled
    @AppStorage(AppSettings.Key.youtubeCompactIcon)
    private var compactIcon = AppSettings.Default.youtubeCompactIcon
    @AppStorage(AppSettings.Key.youtubeDetection)
    private var detection = AppSettings.Default.youtubeDetection

    private let lingerOptions: [(String, Double)] = [
        ("5 seconds", 5), ("10 seconds", 10), ("20 seconds", 20),
        ("30 seconds", 30), ("1 minute", 60)
    ]

    var body: some View {
        SettingsPage {

            Section("Music") {

                Picker(selection: $lingerSeconds) {
                    ForEach(lingerOptions, id: \.1) { Text($0.0).tag($0.1) }
                } label: {
                    SettingLabel(
                        title: "Stay after pausing",
                        detail: "How long the island stays up after playback pauses. It never closes while your cursor is on it. Also applies to YouTube."
                    )
                }

                SettingToggle(
                    title: "Show what's next",
                    detail: "A small card with the next song as one is about to end, with a button to skip to it. Works with Apple Music playlists (not when shuffled); Spotify doesn't share its queue.",
                    isOn: $nextUp
                )
            }

            Section("YouTube") {

                SettingToggle(
                    title: "Show YouTube controls",
                    detail: "A video playing in your browser gets the same island as Music: thumbnail, title, progress, and back 5 seconds, play / pause, forward 5 seconds.",
                    isOn: $youtubeEnabled
                )

                Picker(selection: $compactIcon) {
                    ForEach(YouTubeCompactIcon.allCases, id: \.rawValue) { icon in
                        Text(icon.title).tag(icon.rawValue)
                    }
                } label: {
                    SettingLabel(
                        title: "Compact pill shows",
                        detail: "What sits on the left of the pill while a video plays."
                    )
                }
                .disabled(!youtubeEnabled)

                Picker(selection: $detection) {
                    ForEach(YouTubeDetection.allCases, id: \.rawValue) { choice in
                        Text(choice.title).tag(choice.rawValue)
                    }
                } label: {
                    SettingLabel(
                        title: "Take over",
                        detail: "“YouTube only” checks your browser's tabs to confirm the video is on YouTube (macOS asks for Automation access to that browser). A browser that can't be checked, such as Firefox, is shown anyway."
                    )
                }
                .disabled(!youtubeEnabled)
            }
        }
    }
}

// MARK: - Timers

/// The quick-start durations shared by the menu bar and the Timers tab.
enum TimerPreset {

    static let all: [(title: String, seconds: TimeInterval)] = [
        ("1 minute", 60), ("5 minutes", 300), ("10 minutes", 600),
        ("15 minutes", 900), ("25 minutes", 1500), ("30 minutes", 1800),
        ("1 hour", 3600)
    ]

    /// `nil` starts a stopwatch. `TimerActivity` listens for this.
    static func start(_ seconds: TimeInterval?) {
        NotificationCenter.default.post(
            name: .islandStartTimer,
            object: nil,
            userInfo: seconds.map { ["kind": "countdown", "duration": $0] }
                ?? ["kind": "stopwatch"]
        )
    }

    static func startPomodoro(focus: TimeInterval, rest: TimeInterval) {
        NotificationCenter.default.post(
            name: .islandStartTimer,
            object: nil,
            userInfo: ["kind": "pomodoro", "duration": focus, "breakDuration": rest]
        )
    }
}

struct TimerSettingsTab: View {

    @AppStorage(AppSettings.Key.focusSound)
    private var focusSound = AppSettings.Default.focusSound
    @AppStorage(AppSettings.Key.focusSoundVolume)
    private var focusVolume = AppSettings.Default.focusSoundVolume

    @State private var customMinutes = 10
    @State private var focusMinutes = 25
    @State private var breakMinutes = 5

    var body: some View {
        SettingsPage {

            Section("Timer") {

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4),
                    alignment: .leading,
                    spacing: 8
                ) {
                    ForEach(TimerPreset.all, id: \.seconds) { preset in
                        Button(preset.title) { TimerPreset.start(preset.seconds) }
                            .frame(maxWidth: .infinity)
                    }
                }

                HStack(spacing: 8) {
                    Text("Custom")
                    Spacer()
                    TextField("", value: $customMinutes, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 56)
                    Stepper("", value: $customMinutes, in: 1...999)
                        .labelsHidden()
                    Text("min").foregroundStyle(.secondary)
                        .onChange(of: customMinutes) { _, value in
                            customMinutes = min(max(value, 1), 999)
                        }
                    Button("Start") {
                        TimerPreset.start(TimeInterval(min(max(customMinutes, 1), 999) * 60))
                    }
                }
            }

            Section("Pomodoro") {

                HStack(spacing: 8) {
                    Text("Focus")
                    Spacer()
                    TextField("", value: $focusMinutes, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 56)
                    Stepper("", value: $focusMinutes, in: 1...180)
                        .labelsHidden()
                    Text("min").foregroundStyle(.secondary)
                }
                .onChange(of: focusMinutes) { _, value in
                    focusMinutes = min(max(value, 1), 180)
                }

                HStack(spacing: 8) {
                    Text("Break")
                    Spacer()
                    TextField("", value: $breakMinutes, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 56)
                    Stepper("", value: $breakMinutes, in: 1...60)
                        .labelsHidden()
                    Text("min").foregroundStyle(.secondary)
                }
                .onChange(of: breakMinutes) { _, value in
                    breakMinutes = min(max(value, 1), 60)
                }

                Picker(selection: $focusSound) {
                    ForEach(FocusSound.allCases) { Text($0.title).tag($0.rawValue) }
                } label: {
                    SettingLabel(
                        title: "Focus sound",
                        detail: "Plays softly while a focus session runs, and stops for breaks."
                    )
                }

                if focusSound != FocusSound.off.rawValue {
                    HStack {
                        Text("Volume")
                        Slider(value: $focusVolume, in: 0.05...1)
                    }
                }

                HStack {
                    Spacer()
                    Button("Start Pomodoro") {
                        TimerPreset.startPomodoro(
                            focus: TimeInterval(focusMinutes * 60),
                            rest: TimeInterval(breakMinutes * 60)
                        )
                    }
                }
            }

            Section("Stopwatch") {

                HStack {
                    Text("Count up from zero")
                    Spacer()
                    Button("Start Stopwatch") { TimerPreset.start(nil) }
                }
            }
        }
    }
}

// MARK: - Devices & power

struct DevicesSettingsTab: View {

    @AppStorage(AppSettings.Key.showBluetoothAlert)
    private var showBluetooth = AppSettings.Default.showBluetoothAlert
    @AppStorage(AppSettings.Key.showAudioOutputChanges)
    private var showAudioOutput = AppSettings.Default.showAudioOutputChanges

    @AppStorage(AppSettings.Key.showChargingIndicator)
    private var showCharging = AppSettings.Default.showChargingIndicator
    @AppStorage(AppSettings.Key.showChargerDisconnectedAlert)
    private var showDisconnected = AppSettings.Default.showChargerDisconnectedAlert
    @AppStorage(AppSettings.Key.showLowBatteryAlert)
    private var showLowBattery = AppSettings.Default.showLowBatteryAlert
    @AppStorage(AppSettings.Key.lowBatteryTriggerPercent)
    private var lowBatteryPercent = AppSettings.Default.lowBatteryTriggerPercent

    var body: some View {
        SettingsPage {

            Section("Bluetooth audio") {

                SettingToggle(
                    title: "Show when speakers or headphones connect",
                    detail: "Includes AirPods, with their battery when macOS reports it. Hover over the card to disconnect. Mice and keyboards aren't included.",
                    isOn: $showBluetooth
                )
            }

            Section("Sound output") {

                SettingToggle(
                    title: "Show when the output device changes",
                    detail: "AirPods, AirPlay, a display or the built-in speakers.",
                    isOn: $showAudioOutput
                )
            }

            Section("Charging") {

                SettingToggle(
                    title: "Show when the charger is connected",
                    isOn: $showCharging
                )

                SettingToggle(
                    title: "Show when the charger is disconnected",
                    isOn: $showDisconnected
                )
            }

            Section("Low battery") {

                SettingToggle(
                    title: "Offer Low Power Mode when the battery is low",
                    detail: "Click the alert to turn Low Power Mode on (macOS asks for your password).",
                    isOn: $showLowBattery
                )

                HStack(spacing: 8) {
                    Text("Alert at")
                    Spacer()
                    TextField("", value: $lowBatteryPercent, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 56)
                        .onSubmit { clamp() }
                    Stepper("", value: $lowBatteryPercent, in: AppSettings.lowBatteryTriggerRange)
                        .labelsHidden()
                    Text("%").foregroundStyle(.secondary)
                }
                .disabled(!showLowBattery)
                // Clamp whenever the value changes, so a typed 150 or 0
                // snaps back into range instead of being stored.
                .onChange(of: lowBatteryPercent) { _, _ in clamp() }
            }
        }
    }

    private func clamp() {
        let range = AppSettings.lowBatteryTriggerRange
        let clamped = min(max(lowBatteryPercent, range.lowerBound), range.upperBound)
        if clamped != lowBatteryPercent {
            lowBatteryPercent = clamped
        }
    }
}

// MARK: - Alerts

struct AlertsSettingsTab: View {

    @AppStorage(AppSettings.Key.showCalendarAlerts)
    private var showCalendar = AppSettings.Default.showCalendarAlerts
    @AppStorage(AppSettings.Key.calendarLeadMinutes)
    private var calendarLead = AppSettings.Default.calendarLeadMinutes
    @AppStorage(AppSettings.Key.showPrivacyIndicators)
    private var showPrivacy = AppSettings.Default.showPrivacyIndicators
    @AppStorage(AppSettings.Key.showFocusChanges)
    private var showFocus = AppSettings.Default.showFocusChanges
    @AppStorage(AppSettings.Key.showCapsLockIndicator)
    private var showCapsLock = AppSettings.Default.showCapsLockIndicator
    @AppStorage(AppSettings.Key.showDownloadProgress)
    private var showDownloads = AppSettings.Default.showDownloadProgress
    @AppStorage(AppSettings.Key.waterReminderEnabled)
    private var waterReminder = AppSettings.Default.waterReminderEnabled
    @AppStorage(AppSettings.Key.waterIntervalMinutes)
    private var waterInterval = AppSettings.Default.waterIntervalMinutes
    @AppStorage(AppSettings.Key.volumeIndicatorEnabled)
    private var volumeIndicator = AppSettings.Default.volumeIndicatorEnabled
    @State private var saverMessage = ""
    @AppStorage(AppSettings.Key.screenSaverEnabled)
    private var screenSaverEnabled = AppSettings.Default.screenSaverEnabled

    private static func intervalTitle(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) minutes" }
        if minutes == 60 { return "1 hour" }
        if minutes % 60 == 0 { return "\(minutes / 60) hours" }
        return "\(minutes / 60) h \(minutes % 60) min"
    }

    var body: some View {
        SettingsPage {

            Section("Reminders") {

                SettingToggle(
                    title: "Drink water",
                    detail: "A small reminder in the island. No notification, so nothing to allow.",
                    isOn: $waterReminder
                )

                Picker(selection: $waterInterval) {
                    ForEach([15, 20, 30, 45, 60, 90, 120, 180], id: \.self) { minutes in
                        Text(Self.intervalTitle(minutes)).tag(minutes)
                    }
                } label: {
                    SettingLabel(
                        title: "Remind me every",
                        detail: "How often. The ring in the launcher counts down to the next one."
                    )
                }
                .disabled(!waterReminder)
            }

            Section("Calendar") {

                SettingToggle(
                    title: "Show upcoming meetings",
                    detail: "With a Join button when the event has a video link. ARC asks for calendar access the first time.",
                    isOn: $showCalendar
                )

                Picker("Tell me", selection: $calendarLead) {
                    ForEach([1, 5, 10, 15], id: \.self) { minutes in
                        Text("\(minutes) min before").tag(minutes)
                    }
                }
                .disabled(!showCalendar)
            }

            Section("Downloads") {

                SettingToggle(
                    title: "Show download progress",
                    detail: "Safari, Chrome and Firefox downloads to your Downloads folder. ARC asks for Downloads folder access the first time.",
                    isOn: $showDownloads
                )
            }

            Section("Screen saver") {

                SettingToggle(
                    title: "Share what's playing with the ARC screen saver",
                    detail: "Off by default. Install the saver, choose ARC in System Settings → Screen Saver, and turn this on so it can show the song.",
                    isOn: $screenSaverEnabled
                )

                HStack {

                    Text(saverMessage.isEmpty ? "Copies the ARC screen saver to your Mac." : saverMessage)
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button("Install screen saver") {
                        saverMessage = ScreenSaverBridge.installSaver()
                    }
                }
            }

            Section("System") {

                SettingToggle(
                    title: "Microphone, camera and screen recording",
                    detail: "Briefly shows when one turns on.",
                    isOn: $showPrivacy
                )

                SettingToggle(
                    title: "Focus",
                    detail: "Shows when a Focus turns on or off. macOS only says whether a Focus is on, not which one — and only if \"Focus Status\" is switched on for that Focus in System Settings → Focus.",
                    isOn: $showFocus
                )

                HStack {
                    Spacer()
                    Button("Open Focus Settings…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Focus-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }

                SettingToggle(
                    title: "Volume",
                    detail: "A small level pill when the volume changes.",
                    isOn: $volumeIndicator
                )

                SettingToggle(
                    title: "Caps Lock",
                    detail: "Shows whether it's on or off each time you press it.",
                    isOn: $showCapsLock
                )
            }
        }
    }
}

// MARK: - Shelf & clipboard

struct ShelfSettingsTab: View {

    @AppStorage(AppSettings.Key.shelfDurationSeconds)
    private var seconds = AppSettings.Default.shelfDurationSeconds
    @AppStorage(AppSettings.Key.keepClipboardHistory)
    private var clipboardHistory = AppSettings.Default.keepClipboardHistory
    @AppStorage(AppSettings.Key.fileDropMode)
    private var dropMode = AppSettings.Default.fileDropMode

    private let options: [(String, Double)] = [
        ("30 seconds", 30), ("1 minute", 60), ("2 minutes", 120),
        ("5 minutes", 300), ("15 minutes", 900), ("1 hour", 3600)
    ]

    var body: some View {
        SettingsPage {

            Section("Dragging files to the notch") {

                Picker(selection: $dropMode) {
                    ForEach(FileDropMode.allCases, id: \.rawValue) { mode in
                        Text(mode.title).tag(mode.rawValue)
                    }
                } label: {
                    SettingLabel(
                        title: "When I drag a file to the notch",
                        detail: "Convert changes its format, AirDrop sends it, Shelf keeps it for a while, and Compress zips it or makes it smaller — all on this Mac. Right-click a file on the shelf for the same choices."
                    )
                }

                DropPreview()
            }

            Section("File shelf") {

                Picker(selection: $seconds) {
                    ForEach(options, id: \.1) { Text($0.0).tag($0.1) }
                } label: {
                    SettingLabel(
                        title: "Keep files for",
                        detail: "How long a file waits on the shelf before it's put back where it came from. Applies to files dropped after you change this."
                    )
                }
            }

            Section("Clipboard") {

                SettingToggle(
                    title: "Keep clipboard history",
                    detail: "The launcher lists your last few copies so you can copy one again. History stays in memory only, is never saved to disk, and items from password managers are skipped.",
                    isOn: $clipboardHistory
                )
            }
        }
    }
}

// MARK: - About

struct AboutSettingsTab: View {

    @State private var checksAutomatically =
        UpdateController.shared.automaticallyChecksForUpdates

    @ObservedObject private var updates = UpdateController.shared
    @State private var showReport = false

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(short) (\(build))"
    }

    private var notchDescription: String {

        if let notch = DesignTokens.NotchMetrics.measured {
            return "Notch: \(Int(notch.width)) × \(Int(notch.height)) pt"
        }

        return "No notch detected — using a 179 × 32 pt stand-in"
    }

    var body: some View {
        VStack(spacing: 10) {

            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)

            Text("ARC")
                .font(.title.weight(.semibold))

            Text(version)
                .foregroundStyle(.secondary)

            Text("The notch, extended.")
                .foregroundStyle(.secondary)
                .padding(.top, 4)

            // What ARC measured on this Mac — useful when a pill doesn't
            // sit right on someone else's.
            Text(notchDescription)
                .font(.caption)
                .foregroundStyle(.tertiary)

            // An update is waiting: one button installs it and restarts.
            if let version = updates.availableVersion {

                Button {
                    UpdateController.shared.updateAndRestart()
                } label: {
                    Text(updates.isReadyToInstall
                         ? "Update to \(version) and Restart"
                         : "Update to \(version)")
                        .fontWeight(.semibold)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.top, 8)

                Text("ARC restarts by itself when it's done.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

            } else {

                Button("Check for Updates…") {
                    UpdateController.shared.checkForUpdates()
                }
                .padding(.top, 8)
            }

            Toggle("Check for updates automatically", isOn: $checksAutomatically)
                .toggleStyle(.checkbox)
                .onChange(of: checksAutomatically) { _, newValue in
                    UpdateController.shared.automaticallyChecksForUpdates = newValue
                }

            LicenseBox()
                .padding(.top, 12)

            Button("Report a Problem…") { showReport = true }
                .buttonStyle(.link)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $showReport) { BugReportSheet() }
    }
}

/// Trial status, and where you enter the key from your purchase.
struct LicenseBox: View {

    @ObservedObject private var license = LicenseManager.shared
    @State private var key = ""

    private var summary: String {
        switch license.status {
        case .trial(let days): return "Free trial: \(days) day\(days == 1 ? "" : "s") left"
        case .trialEnded: return "Your free trial has ended"
        case .licensed(let plan, let renews):
            if let renews { return "Licensed (\(plan)) · until \(renews.formatted(date: .abbreviated, time: .omitted))" }
            return "Licensed (\(plan))"
        case .lapsed: return "Your licence needs renewing"
        }
    }

    var body: some View {
        VStack(spacing: 8) {

            Text(summary).font(.callout.weight(.medium))

            if case .licensed = license.status {

                Button("Sign Out This Mac") { Task { await license.deactivate() } }
                    .disabled(license.isBusy)

            } else {

                HStack {
                    TextField("Licence key", text: $key)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                    Button("Activate") { Task { await license.activate(key: key) } }
                        .disabled(license.isBusy || key.isEmpty)
                }

                Button("Buy ARC…") { NSWorkspace.shared.open(LicenseConfig.buyURL) }
                    .buttonStyle(.link)
            }

            if let message = license.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}


// MARK: - Shortcuts

struct ShortcutsSettingsTab: View {

    @ObservedObject private var store = ShortcutStore.shared

    var body: some View {
        SettingsPage {

            Section {

                ForEach(ShortcutAction.allCases) { action in
                    ShortcutRow(action: action)
                }

            } header: {
                Text("Click a shortcut, then press the keys you want. Esc cancels; Delete turns it off.")
                    .textCase(nil)
            }

            Section {
                HStack {
                    Spacer()
                    Button("Reset All to Defaults") { store.resetAll() }
                }
            }
        }
    }
}

private struct ShortcutRow: View {

    let action: ShortcutAction

    @ObservedObject private var store = ShortcutStore.shared

    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {

        HStack(spacing: 10) {

            Image(systemName: action.symbol)
                .frame(width: 20)
                .foregroundStyle(.secondary)

            Text(action.title)

            Spacer()

            if store.isCustomised(action) && !isRecording {
                Button {
                    store.reset(action)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(.borderless)
                .help("Back to the default")
            }

            Button {
                isRecording ? stopRecording() : startRecording()
            } label: {
                Text(label)
                    .monospacedDigit()
                    .frame(minWidth: 96)
            }
            .buttonStyle(.bordered)
            .tint(isRecording ? .accentColor : nil)
        }
        .onDisappear { stopRecording() }
    }

    private var label: String {

        if isRecording { return "Press keys…" }

        return store.combo(for: action)?.display ?? "Not set"
    }

    private func startRecording() {

        store.isRecording = true
        isRecording = true

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in

            switch Int(event.keyCode) {

            case 53:                       // Esc
                stopRecording()

            case 51, 117:                  // Delete
                store.set(nil, for: action)
                stopRecording()

            default:
                if let combo = KeyCombo.from(event) {
                    store.set(combo, for: action)
                    stopRecording()
                } else {
                    NSSound.beep()
                }
            }

            return nil
        }
    }

    private func stopRecording() {

        if let monitor { NSEvent.removeMonitor(monitor) }

        monitor = nil
        isRecording = false
        store.isRecording = false
    }
}


// MARK: - Customise

/// Arrange the launcher: drag a feature between the home row, the Tools
/// menu and "Not shown".
struct CustomiseSettingsTab: View {

    @ObservedObject private var layout = LauncherLayout.shared

    var body: some View {

        VStack(spacing: 0) {

            // Pinned: what's hidden. Drag out of it, or into it, from anywhere.
            CustomiseCanvas(part: .tray)
                .padding(.horizontal, 26)
                .padding(.vertical, 12)
                .frame(maxHeight: 190)

            Divider()

            SettingsPage {

                Section {
                    CustomiseCanvas(part: .layout)
                } header: {
                    Text("Layout — drag anything where you want it. Drop on the left half of another to go before it, the right half to go after.")
                }

                Section("Style") {
                    LauncherStylePicker()
                }

                Section {
                    HStack {
                        Spacer()
                        Button("Reset Layout") { layout.reset() }
                    }
                }
            }
        }
    }
}

// MARK: - Drop preview

/// What dragging a file to the notch looks like, in the two steps.
private struct DropPreview: View {

    var body: some View {

        HStack(alignment: .top, spacing: 14) {

            step(number: "1", title: "Drag a file to the notch") {
                HStack(spacing: 4) {
                    zone("arrow.triangle.2.circlepath", "Convert", Color(red: 1, green: 0.62, blue: 0.04))
                    zone("airplayaudio", "AirDrop", DesignTokens.Color.airDropAccent)
                    zone("tray.and.arrow.down.fill", "Shelf", Color(red: 0.55, green: 0.40, blue: 0.90))
                    zone("arrow.down.right.and.arrow.up.left", "Compress", Color(red: 0.19, green: 0.82, blue: 0.35))
                }
            }

            Image(systemName: "arrow.right")
                .foregroundStyle(.secondary)
                .padding(.top, 52)

            step(number: "2", title: "Choose what it becomes") {
                VStack(alignment: .leading, spacing: 6) {

                    HStack(spacing: 6) {
                        Image(systemName: "doc.richtext")
                            .foregroundStyle(.white)
                        Text("report.pdf")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("PDF")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.6))
                    }

                    HStack(spacing: 4) {
                        ForEach(["PNG", "JPEG", "Text", "PowerPoint"], id: \.self) { title in
                            Text(title)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 26)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.16)))
                        }
                    }
                }
                .padding(.horizontal, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private func step<Content: View>(number: String, title: String, @ViewBuilder content: () -> Content) -> some View {

        VStack(alignment: .leading, spacing: 8) {

            // The notch, with the panel hanging from it.
            VStack(spacing: 0) {

                Capsule()
                    .fill(Color.black)
                    .frame(width: 44, height: 7)

                content()
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(
                        UnevenRoundedRectangle(bottomLeadingRadius: 16, bottomTrailingRadius: 16, style: .continuous)
                            .fill(Color.black)
                    )
            }
            .frame(height: 96, alignment: .top)

            HStack(spacing: 6) {
                Text(number)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(Color.accentColor))
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func zone(_ symbol: String, _ title: String, _ tint: Color) -> some View {

        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(tint))
            Text(title)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.14)))
    }
}


// MARK: - Cards

/// Which buttons and info each open card shows.
struct CardsSettingsTab: View {

    @ObservedObject private var options = CardOptions.shared

    var body: some View {
        SettingsPage {

            ForEach(CardElement.Card.allCases) { card in

                Section {

                    ForEach(CardElement.allCases.filter { $0.card == card }) { element in

                        HStack(alignment: .center, spacing: 12) {

                            Image(systemName: element.symbol)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 26, height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(card.tint)
                                )

                            SettingLabel(title: element.title, detail: element.detail)

                            Spacer(minLength: 12)

                            Toggle("", isOn: Binding(
                                get: { options.on(element) },
                                set: { options.set(element, on: $0) }
                            ))
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .tint(Color(red: 0.30, green: 0.85, blue: 0.45))
                        }
                    }

                } header: {
                    Label(card.rawValue, systemImage: card.symbol)
                }
            }

            Section {
                HStack {
                    Spacer()
                    Button("Show Everything Again") { options.resetAll() }
                }
            }
        }
    }
}


// MARK: - Privacy & Legal

struct LegalSettingsTab: View {

    private enum Document: String, CaseIterable, Identifiable {
        case privacy = "Privacy Policy"
        case terms = "Terms of Use"
        case notices = "Third-party notices"
        var id: String { rawValue }

        var text: String {
            switch self {
            case .privacy: return LegalText.privacy
            case .terms: return LegalText.terms
            case .notices: return LegalText.notices
            }
        }
    }

    @State private var document: Document = .privacy

    var body: some View {
        SettingsPage {

            Section {

                Picker(selection: $document) {
                    ForEach(Document.allCases) { Text($0.rawValue).tag($0) }
                } label: {
                    SettingLabel(
                        title: "Document",
                        detail: "These match this version of ARC. ARC collects no personal data and runs no servers."
                    )
                }

            }

            Section {
                LegalDocumentView(text: document.text)
            }
        }
    }
}

/// A small renderer for the legal documents: headings, bullets, paragraphs
/// and code blocks.
private struct LegalDocumentView: View {

    let text: String

    private struct Block: Identifiable {
        enum Kind { case title, heading, bullet, paragraph, code }
        let id = UUID()
        let kind: Kind
        let text: String
    }

    private var blocks: [Block] {

        var result: [Block] = []
        var code: [String]?

        for line in text.components(separatedBy: "\n") {

            if line.hasPrefix("```") {
                if let lines = code {
                    result.append(Block(kind: .code, text: lines.joined(separator: "\n")))
                    code = nil
                } else {
                    code = []
                }
                continue
            }

            if code != nil {
                code?.append(line)
            } else if line.hasPrefix("# ") {
                result.append(Block(kind: .title, text: String(line.dropFirst(2))))
            } else if line.hasPrefix("## ") {
                result.append(Block(kind: .heading, text: String(line.dropFirst(3))))
            } else if line.hasPrefix("- ") {
                result.append(Block(kind: .bullet, text: String(line.dropFirst(2))))
            } else if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                result.append(Block(kind: .paragraph, text: line))
            }
        }

        return result
    }

    private func styled(_ text: String) -> AttributedString {
        (try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(text)
    }

    var body: some View {

        VStack(alignment: .leading, spacing: 10) {

            ForEach(blocks) { block in

                switch block.kind {

                case .title:
                    Text(block.text).font(.system(size: 20, weight: .bold))

                case .heading:
                    Text(block.text)
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.top, 8)

                case .bullet:
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").foregroundStyle(.secondary)
                        Text(styled(block.text)).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.system(size: 13))

                case .paragraph:
                    Text(styled(block.text))
                        .font(.system(size: 13))
                        .fixedSize(horizontal: false, vertical: true)

                case .code:
                    Text(block.text)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.05)))
                }
            }
        }
        .textSelection(.enabled)
    }
}
