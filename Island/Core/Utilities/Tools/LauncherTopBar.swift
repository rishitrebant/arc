import SwiftUI

/// The strip along the top of the launcher's home page, either side of the
/// notch: the system volume on the left; on the right, how long until the
/// next water reminder and today's active time.
struct LauncherTopBar: View {

    @ObservedObject var activity: LauncherActivity

    @ObservedObject private var layout = LauncherLayout.shared
    @StateObject private var volume = SystemVolumeControl()
    @StateObject private var brightness = BrightnessControl()
    @ObservedObject private var bluetooth: BluetoothActivity

    @AppStorage(AppSettings.Key.showBatteryRings)
    private var showBatteryRings = AppSettings.Default.showBatteryRings

    init(activity: LauncherActivity) {
        self.activity = activity
        self._bluetooth = ObservedObject(wrappedValue: activity.bluetooth)
    }

    /// Devices first, this Mac last (so it sits in the far corner).
    private var orderedRings: [LauncherActivity.BatteryItem] {
        let items = activity.batteryItems
        return Array(items.filter { $0.address != nil }.prefix(2)) + items.filter { $0.address == nil }
    }

    var body: some View {

        HStack(spacing: 0) {

            // Left of the notch.
            HStack(spacing: 8) {

                ForEach(layout.topLeft) { item in
                    view(for: item, side: .left)
                }

                Spacer(minLength: 0)
            }
            .frame(width: 100)

            Spacer(minLength: DesignTokens.FileDropMetrics.notchWidth)

            // Right of the notch, outward: whatever you put there; the
            // batteries sit in the far corner.
            HStack(spacing: 6) {

                ForEach(layout.topRight) { item in
                    view(for: item, side: .right)
                }
            }
            .frame(width: 100)
        }
        .padding(.horizontal, DesignTokens.LauncherMetrics.edgePadding)
        .frame(height: DesignTokens.FileDropMetrics.notchKeepClearHeight)
        .onAppear {
            volume.refresh()
            brightness.refresh()
        }
    }
}

extension LauncherTopBar {

    @ViewBuilder
    fileprivate func view(for item: TopBarItem, side: LauncherLayout.Side) -> some View {

        switch item {

        case .volume:
            if volume.isAvailable { VolumeSlider(volume: volume) }

        case .brightness:
            if brightness.isAvailable { BrightnessSlider(brightness: brightness) }

        case .water:
            if let water = activity.water {
                WaterCountdown(water: water).padding(.leading, 4)
            }

        case .batteries:
            if side == .right { Spacer(minLength: 0) }

            if showBatteryRings {
                ForEach(orderedRings) { item in
                    BatteryDot(item: item)
                }
            }
        }
    }
}

/// A speaker and a thin level bar you can drag.
private struct VolumeSlider: View {

    @ObservedObject var volume: SystemVolumeControl

    private let width: CGFloat = 62

    private var symbol: String {
        if volume.level <= 0.001 { return "speaker.slash.fill" }
        if volume.level < 0.34 { return "speaker.wave.1.fill" }
        if volume.level < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    var body: some View {

        HStack(spacing: 8) {

            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DesignTokens.Color.secondaryText)
                .frame(width: 16)
                .contentTransition(.symbolEffect(.replace))

            ZStack(alignment: .leading) {

                Capsule().fill(Color.white.opacity(0.18))

                Capsule()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: max(4, width * volume.level))
            }
            .frame(width: width, height: 4)
            .frame(height: 22)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        volume.set(value.location.x / width)
                    }
            )
            .accessibilityLabel("Volume")
            .accessibilityValue("\(Int(volume.level * 100)) percent")
        }
        .animation(.easeOut(duration: 0.1), value: volume.level)
    }
}

/// A sun and a thin level bar you can drag.
private struct BrightnessSlider: View {

    @ObservedObject var brightness: BrightnessControl

    private let width: CGFloat = 62

    var body: some View {

        HStack(spacing: 8) {

            Image(systemName: brightness.level < 0.4 ? "sun.min.fill" : "sun.max.fill")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DesignTokens.Color.secondaryText)
                .frame(width: 16)

            ZStack(alignment: .leading) {

                Capsule().fill(Color.white.opacity(0.18))

                Capsule()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: max(4, width * brightness.level))
            }
            .frame(width: width, height: 4)
            .frame(height: 22)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        brightness.setLevel(value.location.x / width)
                    }
            )
            .accessibilityLabel("Brightness")
            .accessibilityValue("\(Int(brightness.level * 100)) percent")
        }
        .animation(.easeOut(duration: 0.1), value: brightness.level)
    }
}

/// A ring that empties as the next water reminder gets closer. Absent
/// while the reminder is off.
private struct WaterCountdown: View {

    @ObservedObject var water: WaterActivity

    var body: some View {

        if let next = water.nextReminder {

            TimelineView(.periodic(from: .now, by: 15)) { context in

                let remaining = max(0, next.timeIntervalSince(context.date))
                let fraction = min(1, remaining / WaterActivity.interval)

                // Just a ring: full right after a reminder, emptying until
                // the next one.
                ZStack {

                    Circle()
                        .stroke(WaterActivity.accent.opacity(0.25), lineWidth: 2.4)

                    Circle()
                        .trim(from: 0, to: max(0.02, fraction))
                        .stroke(WaterActivity.accent, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                        .rotationEffect(.degrees(-90))

                    Image(systemName: "drop.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(WaterActivity.accent)
                }
                .frame(width: 20, height: 20)
                .help("Next water reminder")
            }
        }
    }
}


/// One device (or this Mac) as a small ring: its icon inside, its charge
/// around it. Red at 20% or less. Hover for the name and number.
private struct BatteryDot: View {

    let item: LauncherActivity.BatteryItem

    private var tint: Color {
        item.percent <= 20 ? DesignTokens.Color.lowBatteryAccent : DesignTokens.Color.chargingAccent
    }

    var body: some View {

        ZStack {

            Circle()
                .stroke(Color.white.opacity(0.16), lineWidth: 2.4)

            Circle()
                .trim(from: 0, to: max(0.02, min(1, Double(item.percent) / 100)))
                .stroke(tint, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                .rotationEffect(.degrees(-90))

            Image(systemName: item.symbolName)
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(DesignTokens.Color.primaryText)
        }
        .frame(width: 20, height: 20)
        .help("\(item.name) — \(item.percent)%")
        .accessibilityLabel("\(item.name), \(item.percent) percent")
    }
}
