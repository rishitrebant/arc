import AppKit

/// Feeds ARC's screen saver what's playing.
///
/// The saver runs in its own sandboxed process, so it can't reach ARC's
/// music code. ARC posts the state as a distributed notification — when
/// the song or play state changes, every few seconds while playing, and
/// whenever the saver asks for it.
@MainActor
final class ScreenSaverBridge {

    private static let stateName = Notification.Name("com.island.arc.nowPlaying")
    private static let requestName = Notification.Name("com.island.arc.nowPlaying.request")

    private let music: MusicActivity

    private var timer: Timer?
    private var requestObserver: NSObjectProtocol?

    private var lastKey = ""
    private var artData: Data?
    private var artKey = ""

    init(music: MusicActivity) {

        self.music = music

        requestObserver = DistributedNotificationCenter.default().addObserver(
            forName: Self.requestName, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.post(force: true) }
        }

        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.post(force: false) }
        }

        timer.tolerance = timer.timeInterval * 0.25
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    deinit {
        timer?.invalidate()
        if let requestObserver {
            DistributedNotificationCenter.default().removeObserver(requestObserver)
        }
    }

    private func post(force: Bool) {

        // Off by default: nothing is shared until it's turned on.
        guard AppSettings.screenSaverEnabled else { return }

        let state = music.playbackState

        let key = "\(state?.title ?? "")|\(state?.artist ?? "")|\(state?.isPlaying == true)"

        // While playing, keep the position fresh; otherwise only on change.
        guard force || key != lastKey || state?.isPlaying == true else { return }

        lastKey = key

        var info: [String: Any] = [
            "title": state?.title ?? "",
            "artist": state?.artist ?? "",
            "isPlaying": state?.isPlaying ?? false,
            "elapsed": state?.elapsed ?? 0,
            "duration": state?.duration ?? 0
        ]

        // The artwork is only re-encoded when the song changes.
        if let state, let artwork = state.artwork {

            let newKey = "\(state.title)|\(state.artist)"

            if newKey != artKey {
                artKey = newKey
                artData = Self.jpeg(from: artwork, side: 900)
            }

            if let artData { info["art"] = artData }
        } else {
            artKey = ""
            artData = nil
        }

        DistributedNotificationCenter.default().postNotificationName(
            Self.stateName, object: nil, userInfo: info, deliverImmediately: true
        )
    }

    private static func jpeg(from image: NSImage, side: CGFloat) -> Data? {

        let size = CGSize(width: side, height: side)

        let scaled = NSImage(size: size)
        scaled.lockFocus()
        image.draw(in: CGRect(origin: .zero, size: size), from: .zero, operation: .copy, fraction: 1)
        scaled.unlockFocus()

        guard
            let tiff = scaled.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiff)
        else { return nil }

        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.7])
    }

    // MARK: - Install

    /// Copies the saver (bundled with the app) into ~/Library/Screen Savers
    /// and opens the Screen Saver settings. Returns a short message.
    static func installSaver() -> String {

        guard let source = Bundle.main.resourceURL?.appendingPathComponent("ARC.saver"),
              FileManager.default.fileExists(atPath: source.path)
        else {
            return "This build doesn't include the saver. Run ./scripts/build-saver.sh install."
        }

        let folder = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Screen Savers")

        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

            let destination = folder.appendingPathComponent("ARC.saver")
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.copyItem(at: source, to: destination)
        } catch {
            return "Couldn't install: \(error.localizedDescription)"
        }

        if let url = URL(string: "x-apple.systempreferences:com.apple.ScreenSaver-Settings.extension") {
            NSWorkspace.shared.open(url)
        }

        return "Installed. Choose ARC in Screen Saver."
    }
}
