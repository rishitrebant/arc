import SwiftUI

/// Buttons and info on the open cards that you can switch off, in
/// Settings → Cards.
enum CardElement: String, CaseIterable, Identifiable {

    // Music
    case musicShuffle, musicLibrary, musicVolume, musicAirPlay
    // Timer and Pomodoro
    case timerSoundBar, timerSkipBreak
    // Bluetooth
    case bluetoothDisconnect
    // Calendar
    case calendarJoin

    var id: String { rawValue }

    enum Card: String, CaseIterable, Identifiable {
        case music = "Music"
        case timer = "Timer & Pomodoro"
        case bluetooth = "Bluetooth"
        case calendar = "Calendar"

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .music: return "music.note"
            case .timer: return "timer"
            case .bluetooth: return "headphones"
            case .calendar: return "calendar"
            }
        }

        var tint: Color {
            switch self {
            case .music: return Color(red: 0.95, green: 0.30, blue: 0.40)
            case .timer: return Color(red: 1.0, green: 0.62, blue: 0.04)
            case .bluetooth: return Color(red: 0.30, green: 0.78, blue: 0.45)
            case .calendar: return Color(red: 0.95, green: 0.35, blue: 0.30)
            }
        }
    }

    var card: Card {
        switch self {
        case .musicShuffle, .musicLibrary, .musicVolume, .musicAirPlay: return .music
        case .timerSoundBar, .timerSkipBreak: return .timer
        case .bluetoothDisconnect: return .bluetooth
        case .calendarJoin: return .calendar
        }
    }

    var title: String {
        switch self {
        case .musicShuffle: return "Shuffle button"
        case .musicLibrary: return "Library button"
        case .musicVolume: return "Volume slider"
        case .musicAirPlay: return "AirPlay button"
        case .timerSoundBar: return "Focus sound controls"
        case .timerSkipBreak: return "Skip break button"
        case .bluetoothDisconnect: return "Disconnect button"
        case .calendarJoin: return "Join / Open button"
        }
    }

    var detail: String {
        switch self {
        case .musicShuffle: return "Turn shuffle on or off."
        case .musicLibrary: return "Jump to your Apple Music library."
        case .musicVolume: return "The volume row at the bottom. The card gets shorter without it."
        case .musicAirPlay: return "Pick where the sound plays."
        case .timerSoundBar: return "Rain, ocean and other sounds during a Pomodoro. The card gets shorter without it."
        case .timerSkipBreak: return "End a break early and start focusing."
        case .bluetoothDisconnect: return "The ✕ that disconnects the device."
        case .calendarJoin: return "Join a meeting, or open the event."
        }
    }

    var symbol: String {
        switch self {
        case .musicShuffle: return "shuffle"
        case .musicLibrary: return "music.note.list"
        case .musicVolume: return "speaker.wave.2.fill"
        case .musicAirPlay: return "airplayaudio"
        case .timerSoundBar: return "waveform"
        case .timerSkipBreak: return "forward.end.fill"
        case .bluetoothDisconnect: return "xmark"
        case .calendarJoin: return "video.fill"
        }
    }
}

final class CardOptions: ObservableObject {

    static let shared = CardOptions()

    private static let key = "hiddenCardElements"

    @Published private var hidden: Set<String>

    private init() {
        hidden = Set(UserDefaults.standard.stringArray(forKey: Self.key) ?? [])
    }

    func on(_ element: CardElement) -> Bool {
        !hidden.contains(element.rawValue)
    }

    func set(_ element: CardElement, on: Bool) {

        withAnimation(.smooth(duration: 0.25)) {
            if on { hidden.remove(element.rawValue) } else { hidden.insert(element.rawValue) }
        }

        UserDefaults.standard.set(Array(hidden), forKey: Self.key)
    }

    /// For sizes, which are read where there's no view to observe.
    static func isOn(_ element: CardElement) -> Bool {
        !(UserDefaults.standard.stringArray(forKey: key) ?? []).contains(element.rawValue)
    }

    func resetAll() {
        hidden = []
        UserDefaults.standard.removeObject(forKey: Self.key)
    }
}
