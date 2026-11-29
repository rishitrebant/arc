import Foundation

/// Shuffle for Apple Music and Spotify: reads it, flips it.
@MainActor
final class ShuffleControl: ObservableObject {

    @Published private(set) var isOn = false

    private func scripts(for app: MusicApp) -> (read: String, toggle: String) {

        switch app {

        case .appleMusic:
            return (
                "tell application \"Music\" to return shuffle enabled",
                "tell application \"Music\" to set shuffle enabled to not shuffle enabled"
            )

        case .spotify:
            return (
                "tell application \"Spotify\" to return shuffling",
                "tell application \"Spotify\" to set shuffling to not shuffling"
            )
        }
    }

    func refresh(for app: MusicApp?) async {

        guard let app else { return }

        if case .success(let text) = await AppleScriptRunner.run(scripts(for: app).read) {
            isOn = text == "true"
        }
    }

    func toggle(for app: MusicApp?) {

        guard let app else { return }

        // Flip it on screen at once; the app's own answer follows.
        isOn.toggle()

        Task {
            _ = await AppleScriptRunner.run(scripts(for: app).toggle)
            await refresh(for: app)
        }
    }
}
