import SwiftUI

/// Everything that can sit on the launcher's home row or in its Tools menu.
enum LauncherItem: String, CaseIterable, Identifiable, Codable {

    case clock, pomodoro, clipboard, notes, library
    case camera, copyText, calendar, colorPicker, screenshot
    case activity, teleprompter, cleanKeys, keepAwake

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clock: return "Clock"
        case .pomodoro: return "Pomodoro"
        case .clipboard: return "Clipboard"
        case .notes: return "Notes"
        case .library: return "Music"
        case .camera: return "Camera"
        case .copyText: return "Copy Text"
        case .calendar: return "Calendar"
        case .colorPicker: return "Color Picker"
        case .screenshot: return "Screenshot"
        case .activity: return "Activity"
        case .teleprompter: return "Teleprompter"
        case .cleanKeys: return "Clean Keys"
        case .keepAwake: return "Keep Awake"
        }
    }

    /// The name as it fits under a button in a five-wide grid.
    var gridTitle: String {
        switch self {
        case .teleprompter: return "Prompter"
        case .keepAwake: return "Keep Awake"
        default: return title
        }
    }

    var symbol: String {
        switch self {
        case .clock: return "clock.fill"
        case .pomodoro: return "brain.head.profile"
        case .clipboard: return "doc.on.clipboard.fill"
        case .notes: return "note.text"
        case .library: return "music.note.list"
        case .camera: return "camera.fill"
        case .copyText: return "text.viewfinder"
        case .calendar: return "calendar"
        case .colorPicker: return "eyedropper"
        case .screenshot: return "camera.viewfinder"
        case .activity: return "waveform.path.ecg"
        case .teleprompter: return "text.alignleft"
        case .cleanKeys: return "keyboard"
        case .keepAwake: return "cup.and.saucer.fill"
        }
    }

    var tint: Color {
        switch self {
        case .clock: return DesignTokens.Color.timerAccent
        case .pomodoro: return DesignTokens.Color.pomodoroAccent
        case .clipboard: return DesignTokens.Color.capsLockAccent
        case .notes: return NoteActivity.accent
        case .library: return Color(red: 1, green: 0.27, blue: 0.4)
        case .camera: return Color(red: 0.35, green: 0.78, blue: 0.98)
        case .copyText: return Color(red: 0.04, green: 0.52, blue: 1)
        case .calendar: return DesignTokens.Color.calendarAccent
        case .colorPicker: return Color(red: 1, green: 0.27, blue: 0.4)
        case .screenshot: return Color(red: 0.19, green: 0.82, blue: 0.35)
        case .activity: return DesignTokens.Color.chargingAccent
        case .teleprompter: return Color(red: 1, green: 0.62, blue: 0.04)
        case .cleanKeys: return Color(red: 0.69, green: 0.32, blue: 0.87)
        case .keepAwake: return Color(red: 1, green: 0.62, blue: 0.04)
        }
    }

    /// The line under its name when it's a tile in the Tools menu.
    var subtitle: String {
        switch self {
        case .clock: return "Timer & stopwatch"
        case .pomodoro: return "Focus & break"
        case .clipboard: return "Recent copies"
        case .notes: return "Quick notes"
        case .library: return "Your library"
        case .camera: return "Mirror"
        case .copyText: return "From the screen"
        case .calendar: return "Week & month"
        case .colorPicker: return "From the screen"
        case .screenshot: return "To clipboard"
        case .activity: return "System"
        case .teleprompter: return "Scrolling script"
        case .cleanKeys: return "Locks 90 s"
        case .keepAwake: return "Off"
        }
    }
}

/// What can sit in the launcher's top strip, either side of the notch.
enum TopBarItem: String, CaseIterable, Identifiable, Codable {

    case volume, brightness, water, batteries

    var id: String { rawValue }

    /// Room it takes in its half of the strip (which holds 100).
    var width: CGFloat {
        switch self {
        case .volume, .brightness: return 86
        case .water: return 24
        case .batteries: return 72
        }
    }

    var title: String {
        switch self {
        case .volume: return "Volume"
        case .brightness: return "Brightness"
        case .water: return "Water ring"
        case .batteries: return "Batteries"
        }
    }

    var symbol: String {
        switch self {
        case .volume: return "speaker.wave.2.fill"
        case .brightness: return "sun.max.fill"
        case .water: return "drop.fill"
        case .batteries: return "battery.75percent"
        }
    }
}

/// Which items are on the launcher's home row, which are in its Tools
/// menu, and (the rest) which are hidden. Chosen in Settings → Customise.
@MainActor
final class LauncherLayout: ObservableObject {

    static let shared = LauncherLayout()

    /// Room on the home row, besides the Tools tile that's always there.
    static let homeCapacity = 4
    static let toolsCapacity = 10

    enum Place: String, CaseIterable {
        case home, tools, hidden
    }

    private static let key = "launcherLayout"

    private struct Saved: Codable {
        var home: [LauncherItem]
        var tools: [LauncherItem]
        var topLeft: [TopBarItem]?
        var topRight: [TopBarItem]?
    }

    static let defaultHome: [LauncherItem] = [.pomodoro, .clipboard, .copyText]

    static let defaultTools: [LauncherItem] = [
        .camera, .calendar, .screenshot, .activity,
        .cleanKeys, .keepAwake, .clock, .notes
    ]

    /// The order of the four drop windows (Convert, AirDrop, Shelf, Compress).
    @Published private(set) var dropOrder: [FileDropActivity.Zone] = FileDropActivity.Zone.defaultOrder

    private static let dropKey = "dropZoneOrder"

    @Published private(set) var home: [LauncherItem]
    @Published private(set) var tools: [LauncherItem]

    /// The top strip: left of the notch, and right of it.
    @Published private(set) var topLeft: [TopBarItem] = [.volume]
    @Published private(set) var topRight: [TopBarItem] = [.water, .batteries]

    private init() {

        if let names = UserDefaults.standard.stringArray(forKey: Self.dropKey) {
            let zones = names.compactMap(FileDropActivity.Zone.init(rawValue:))
            if Set(zones) == Set(FileDropActivity.Zone.allCases), zones.count == FileDropActivity.Zone.allCases.count {
                dropOrder = zones
            }
        }

        if
            let data = UserDefaults.standard.data(forKey: Self.key),
            let saved = try? JSONDecoder().decode(Saved.self, from: data)
        {
            // Items added in a later version go to the Tools menu.
            let known = Set(saved.home + saved.tools)
            let newcomers = LauncherItem.allCases.filter { !known.contains($0) && Self.defaultTools.contains($0) }

            home = saved.home
            tools = saved.tools + newcomers

            // The Color Picker used to have an on/off switch (off by
            // default); now it's on or off by where you put it. A layout
            // saved with it in the Tools menu, from before, loses it unless
            // the switch was on.
            if !UserDefaults.standard.bool(forKey: "colorPickerEnabled") {
                tools.removeAll { $0 == .colorPicker }
            }
            topLeft = saved.topLeft ?? [.volume]
            topRight = saved.topRight ?? [.water, .batteries]

        } else {
            home = Self.defaultHome
            tools = Self.defaultTools
        }
    }

    var hidden: [LauncherItem] {
        LauncherItem.allCases.filter { !home.contains($0) && !tools.contains($0) }
    }

    func items(in place: Place) -> [LauncherItem] {
        switch place {
        case .home: return home
        case .tools: return tools
        case .hidden: return hidden
        }
    }

    /// Moves an item to a place, before another item (or at the end). Returns
    /// false when that place is full.
    @discardableResult
    func move(_ item: LauncherItem, to place: Place, before other: LauncherItem? = nil) -> Bool {

        let capacity: Int? = place == .home ? Self.homeCapacity : place == .tools ? Self.toolsCapacity : nil

        let alreadyThere = items(in: place).contains(item)

        if let capacity, !alreadyThere, items(in: place).count >= capacity { return false }

        withAnimation(.smooth(duration: 0.3)) { applyMove(item, to: place, before: other) }

        persist()
        return true
    }

    private func applyMove(_ item: LauncherItem, to place: Place, before other: LauncherItem?) {

        home.removeAll { $0 == item }
        tools.removeAll { $0 == item }

        func insert(into list: inout [LauncherItem]) {
            if let other, let index = list.firstIndex(of: other) {
                list.insert(item, at: index)
            } else {
                list.append(item)
            }
        }

        switch place {
        case .home: insert(into: &home)
        case .tools: insert(into: &tools)
        case .hidden: break
        }
    }

    // MARK: Top strip

    enum Side: String { case left, right }

    func topItems(in side: Side) -> [TopBarItem] {
        side == .left ? topLeft : topRight
    }

    /// Items not in either side of the strip.
    var topHidden: [TopBarItem] {
        TopBarItem.allCases.filter { !topLeft.contains($0) && !topRight.contains($0) }
    }

    static let sideWidth: CGFloat = 100

    func side(of item: TopBarItem) -> Side? {
        topLeft.contains(item) ? .left : topRight.contains(item) ? .right : nil
    }

    /// Puts a top-strip item on a side (nil = off), before another item. A
    /// side holds 100pt: if the item doesn't fit, whatever was there swaps
    /// over to the side the item came from.
    func moveTop(_ item: TopBarItem, to side: Side?, before other: TopBarItem? = nil) {

        let from = self.side(of: item)

        withAnimation(.smooth(duration: 0.3)) {

            topLeft.removeAll { $0 == item }
            topRight.removeAll { $0 == item }

            guard let side else { return }

            var target = topItems(in: side)

            let fits = target.reduce(item.width) { $0 + $1.width + 6 } <= Self.sideWidth

            if !fits {

                // Swap: the occupants go where the item came from.
                let displaced = target
                target = []

                if let from, from != side {
                    var back = topItems(in: from)
                    back.append(contentsOf: displaced)
                    set(back, on: from)
                }
            }

            if let other, let index = target.firstIndex(of: other) {
                target.insert(item, at: index)
            } else {
                target.append(item)
            }

            set(target, on: side)
        }

        persist()
    }

    private func set(_ items: [TopBarItem], on side: Side) {
        if side == .left { topLeft = items } else { topRight = items }
    }

    /// Moves a drop window before another (or last).
    func moveZone(_ zone: FileDropActivity.Zone, before other: FileDropActivity.Zone?) {

        withAnimation(.smooth(duration: 0.3)) {

            dropOrder.removeAll { $0 == zone }

            if let other, let index = dropOrder.firstIndex(of: other) {
                dropOrder.insert(zone, at: index)
            } else {
                dropOrder.append(zone)
            }
        }

        UserDefaults.standard.set(dropOrder.map(\.rawValue), forKey: Self.dropKey)
    }

    func reset() {
        dropOrder = FileDropActivity.Zone.defaultOrder
        UserDefaults.standard.removeObject(forKey: Self.dropKey)
        home = Self.defaultHome
        tools = Self.defaultTools
        topLeft = [.volume]
        topRight = [.water, .batteries]
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(Saved(home: home, tools: tools, topLeft: topLeft, topRight: topRight)) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
