import ScreenSaver
import SwiftUI
import AppKit
import CoreImage

// ARC's screen saver: a big clock, and what's playing. Display only — a
// screen saver can't take clicks. What's playing comes from the ARC app,
// which posts it as a distributed notification (the saver runs in its own
// sandboxed process and can't reach ARC's music code directly).

private let stateName = Notification.Name("com.island.arc.nowPlaying")
private let requestName = Notification.Name("com.island.arc.nowPlaying.request")

// MARK: - Model

final class SaverModel: ObservableObject {

    static let shared = SaverModel()

    @Published var title = ""
    @Published var artist = ""
    @Published var artwork: NSImage?
    @Published var isPlaying = false
    /// The artwork, softened once when it arrives (never per frame).
    @Published var background: NSImage?
    /// Three colours taken from the album art — what the background drifts through.
    @Published var palette: [Color] = SaverModel.defaultPalette

    static let defaultPalette: [Color] = [
        Color(red: 0.20, green: 0.28, blue: 0.75),
        Color(red: 0.42, green: 0.30, blue: 0.80),
        Color(red: 0.10, green: 0.45, blue: 0.80)
    ]

    var elapsed: Double = 0
    var duration: Double = 0
    var sentAt = Date()

    private init() {

        DistributedNotificationCenter.default().addObserver(
            forName: stateName, object: nil, queue: .main
        ) { [weak self] note in
            self?.apply(note.userInfo)
        }

        // Ask ARC for the current state right away — and again every few
        // seconds, so a display whose saver started late (or missed the
        // first answer) still catches up.
        requestState()

        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.requestState()
        }
    }

    private func requestState() {
        DistributedNotificationCenter.default().postNotificationName(
            requestName, object: nil, userInfo: nil, deliverImmediately: true
        )
    }

    private func apply(_ info: [AnyHashable: Any]?) {

        guard let info else { return }

        let newTitle = info["title"] as? String ?? ""

        if newTitle != title {
            artwork = nil
            background = nil
            palette = Self.defaultPalette
        }

        title = newTitle
        artist = info["artist"] as? String ?? ""
        isPlaying = info["isPlaying"] as? Bool ?? false
        elapsed = info["elapsed"] as? Double ?? 0
        duration = info["duration"] as? Double ?? 0
        sentAt = Date()

        if let data = info["art"] as? Data, let image = NSImage(data: data) {
            artwork = image
            palette = Self.colours(from: image)
            background = Self.softened(image)
        }
    }

    /// The artwork with a light blur and a touch more colour: it fills the
    /// screen without showing its pixels. Done once per song.
    private static func softened(_ image: NSImage) -> NSImage? {

        guard
            let tiff = image.tiffRepresentation,
            let input = CIImage(data: tiff)
        else { return image }

        let blurred = input
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 10])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.15])
            .cropped(to: input.extent)

        let rep = NSCIImageRep(ciImage: blurred)
        let output = NSImage(size: rep.size)
        output.addRepresentation(rep)

        return output
    }

    /// Three lively colours from different parts of the artwork.
    private static func colours(from image: NSImage) -> [Color] {

        guard
            let tiff = image.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiff),
            bitmap.pixelsWide > 4, bitmap.pixelsHigh > 4
        else { return defaultPalette }

        let points: [(CGFloat, CGFloat)] = [(0.22, 0.25), (0.78, 0.30), (0.50, 0.80)]

        let colours: [Color] = points.map { x, y in

            let sample = bitmap.colorAt(
                x: Int(x * CGFloat(bitmap.pixelsWide)),
                y: Int(y * CGFloat(bitmap.pixelsHigh))
            )?.usingColorSpace(.deviceRGB)

            guard let sample else { return Color.gray }

            var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
            sample.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)

            // Lifted and saturated, so it glows rather than muddies.
            return Color(
                hue: Double(hue),
                saturation: Double(min(1, saturation * 1.25 + 0.1)),
                brightness: Double(min(0.95, max(0.5, brightness * 1.1)))
            )
        }

        return colours
    }

    /// Where the song is now, carried on from the last update.
    func position(at date: Date) -> Double {
        guard isPlaying else { return elapsed }
        return min(duration, elapsed + date.timeIntervalSince(sentAt))
    }
}

// MARK: - View

/// Full-screen artwork with a small Now Playing card. No clock: macOS
/// draws its own on the lock screen, and a second one only got in the way.
private struct SaverRoot: View {

    @ObservedObject var model: SaverModel
    let isPreview: Bool

    var body: some View {

        GeometryReader { proxy in

            let unit = proxy.size.height / 100

            ZStack {

                background(size: proxy.size)

                // Shade at the bottom, where the card sits.
                LinearGradient(
                    colors: [.clear, .black.opacity(0.55)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                if !model.title.isEmpty {

                    // Moves a hair every second, so nothing is fixed in
                    // place for hours. Only this small view redraws.
                    TimelineView(.periodic(from: .now, by: 1)) { context in

                        let minute = context.date.timeIntervalSinceReferenceDate / 60

                        NowPlayingCard(model: model, unit: unit, date: context.date)
                            .offset(x: sin(minute / 3.1) * unit * 2, y: cos(minute / 4.3) * unit * 1.2)
                    }
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, unit * 9)
                    .transition(.opacity)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .animation(.easeInOut(duration: 0.6), value: model.title)
        }
        .background(Color.black)
    }

    @ViewBuilder
    private func background(size: CGSize) -> some View {

        if let image = model.background ?? model.artwork {

            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .overlay(Color.black.opacity(0.22))
                .clipped()

        } else {

            LinearGradient(
                colors: [
                    model.palette[0].opacity(0.55),
                    Color(red: 0.03, green: 0.04, blue: 0.10)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}

/// The Now Playing card, as in Apple Music: liquid glass, title and artist
/// centred, then the progress with elapsed and remaining time.
private struct NowPlayingCard: View {

    @ObservedObject var model: SaverModel
    let unit: CGFloat
    let date: Date

    var body: some View {

        let position = model.position(at: date)
        let progress = model.duration > 0 ? CGFloat(min(1, position / model.duration)) : 0

        VStack(spacing: unit * 1.1) {

            VStack(spacing: unit * 0.15) {

                Text(model.title)
                    .font(.system(size: unit * 2.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(model.artist)
                    .font(.system(size: unit * 2.1, weight: .medium))
                    .foregroundStyle(.white.opacity(0.66))
                    .lineLimit(1)
            }

            if model.duration > 0 {

                HStack(spacing: unit * 1.0) {

                    Text(clock(position))

                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.25))
                        Capsule()
                            .fill(.white.opacity(0.92))
                            .frame(width: unit * 22 * progress)
                    }
                    .frame(width: unit * 22, height: unit * 0.55)

                    Text("-" + clock(max(0, model.duration - position)))
                }
                .font(.system(size: unit * 1.45, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.62))
            }
        }
        .frame(width: unit * 34)
        .padding(.horizontal, unit * 2.2)
        .padding(.vertical, unit * 2.0)
        .overlay(alignment: .topTrailing) {
            Bars(isPlaying: model.isPlaying, unit: unit)
                .padding(unit * 1.6)
        }
        .modifier(LiquidGlass(radius: unit * 3.4))
        .environment(\.colorScheme, .dark)
    }

    private func clock(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Liquid Glass where macOS has it; frosted material before.
private struct LiquidGlass: ViewModifier {

    let radius: CGFloat

    func body(content: Content) -> some View {

        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(shape.fill(.ultraThinMaterial))
                .overlay(shape.strokeBorder(.white.opacity(0.25), lineWidth: 0.6))
        }
    }
}

/// The small level bars beside the title: smooth, and still when paused.
/// They redraw on their own, so nothing else is touched.
private struct Bars: View {

    let isPlaying: Bool
    let unit: CGFloat

    var body: some View {

        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !isPlaying)) { context in

            let t = context.date.timeIntervalSinceReferenceDate

            HStack(alignment: .center, spacing: unit * 0.35) {

                ForEach(0..<4, id: \.self) { index in

                    let level = isPlaying
                        ? 0.3 + 0.7 * abs(sin(t * (2.2 + Double(index) * 0.7) + Double(index) * 1.3))
                        : 0.25

                    Capsule()
                        .fill(.white.opacity(0.75))
                        .frame(width: unit * 0.4, height: unit * 2.4 * level)
                }
            }
            .frame(height: unit * 2.4)
        }
    }
}

// MARK: - ScreenSaverView

@objc(ARCSaverView)
final class ARCSaverView: ScreenSaverView {

    private var host: NSHostingView<SaverRoot>?

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        setUp(isPreview: isPreview)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp(isPreview: false)
    }

    private func setUp(isPreview: Bool) {

        wantsLayer = true
        animationTimeInterval = 1

        let host = NSHostingView(rootView: SaverRoot(model: .shared, isPreview: isPreview))
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        addSubview(host)

        self.host = host
    }

    // SwiftUI does the drawing.
    override func animateOneFrame() {}
}
