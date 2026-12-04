import SwiftUI

/// The Timer's length: hours, minutes and seconds on three wheels you can
/// scroll or click, with the chosen row lit in the timer's colour on a glass
/// band. 1 m and 5 m jump straight to those lengths.
struct TimerWheelPicker: View {

    @Binding var seconds: Int

    private let tint = DesignTokens.Color.timerAccent
    private let rowHeight: CGFloat = 38

    private var hours: Binding<Int> {
        Binding(
            get: { seconds / 3600 },
            set: { seconds = $0 * 3600 + (seconds % 3600) }
        )
    }

    private var minutes: Binding<Int> {
        Binding(
            get: { (seconds % 3600) / 60 },
            set: { seconds = (seconds / 3600) * 3600 + $0 * 60 + (seconds % 60) }
        )
    }

    private var secs: Binding<Int> {
        Binding(
            get: { seconds % 60 },
            set: { seconds = (seconds / 60) * 60 + $0 }
        )
    }

    var body: some View {

        HStack(spacing: 16) {

            ZStack {

                // The band the chosen row sits on.
                GlassBand()
                    .frame(height: rowHeight + 4)

                HStack(spacing: 2) {

                    WheelColumn(range: 0...23, unit: "h", value: hours, tint: tint, rowHeight: rowHeight)

                    separator

                    WheelColumn(range: 0...59, unit: "m", value: minutes, tint: tint, rowHeight: rowHeight)

                    separator

                    WheelColumn(range: 0...59, unit: "s", value: secs, tint: tint, rowHeight: rowHeight)
                }
            }
            .frame(width: 270)

            VStack(spacing: 10) {

                preset("1m", 60)
                preset("5m", 300)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var separator: some View {
        Text(":")
            .font(.system(size: 20, weight: .semibold, design: .rounded))
            .foregroundStyle(DesignTokens.Color.secondaryText)
            .frame(width: 8)
    }

    private func preset(_ title: String, _ value: Int) -> some View {

        Button {
            withAnimation(.smooth(duration: 0.25)) { seconds = value }
        } label: {
            Text(title)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(DesignTokens.Color.primaryText)
                .frame(width: 44, height: 44)
                .glassButtonSurface(Circle(), tint: seconds == value ? tint : nil)
        }
        .buttonStyle(.plain)
    }
}

/// One wheel: scroll (trackpad or mouse wheel) and it settles on a value.
struct WheelColumn: View {

    let range: ClosedRange<Int>
    let unit: String
    @Binding var value: Int
    let tint: Color
    let rowHeight: CGFloat

    @State private var position: Int?

    var body: some View {

        ScrollView(.vertical, showsIndicators: false) {

            LazyVStack(spacing: 0) {

                ForEach(Array(range), id: \.self) { number in

                    let isSelected = number == (position ?? value)

                    HStack(alignment: .firstTextBaseline, spacing: 1) {

                        Text(String(format: "%02d", number))
                            .font(.system(size: isSelected ? 30 : 24, weight: .semibold, design: .rounded))
                            .monospacedDigit()

                        Text(unit)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(isSelected ? tint : DesignTokens.Color.secondaryText.opacity(0.55))
                    .frame(maxWidth: .infinity)
                    .frame(height: rowHeight)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.smooth(duration: 0.25)) { position = number }
                    }
                    .id(number)
                }
            }
            .scrollTargetLayout()
        }
        .scrollPosition(id: $position, anchor: .center)
        .scrollTargetBehavior(.viewAligned)
        .contentMargins(.vertical, rowHeight, for: .scrollContent)
        .frame(height: rowHeight * 3)
        // Fade the rows toward the top and bottom, like a wheel turning away.
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.32),
                    .init(color: .black, location: 0.68),
                    .init(color: .clear, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .onAppear { position = value }
        .onChange(of: position) { _, new in
            guard let new, new != value else { return }
            value = new
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        .onChange(of: value) { _, new in
            if position != new {
                withAnimation(.smooth(duration: 0.25)) { position = new }
            }
        }
    }
}

/// The band behind the chosen row: Liquid Glass on macOS 26, a soft fill
/// before it.
struct GlassBand: View {

    var body: some View {

        if #available(macOS 26.0, *), AppSettings.liquidGlassEnabled {
            Color.clear
                .glassEffect(.regular, in: Capsule())
        } else {
            Capsule().fill(Color.white.opacity(0.10))
        }
    }
}


/// The Pomodoro's lengths: focus and break minutes on two wheels, on the
/// same glass band as the Timer, in the Pomodoro's colour.
struct PomodoroWheelPicker: View {

    @Binding var focusMinutes: Int
    @Binding var breakMinutes: Int

    private let tint = DesignTokens.Color.pomodoroAccent
    private let rowHeight: CGFloat = 38

    var body: some View {

        VStack(spacing: 6) {

            HStack(spacing: 0) {
                label("Focus")
                label("Break")
            }

            ZStack {

                GlassBand()
                    .frame(height: rowHeight + 4)

                HStack(spacing: 0) {

                    WheelColumn(range: 1...180, unit: "min", value: $focusMinutes, tint: tint, rowHeight: rowHeight)

                    WheelColumn(range: 1...60, unit: "min", value: $breakMinutes, tint: tint, rowHeight: rowHeight)
                }
            }
        }
        .frame(width: 300)
        .frame(maxWidth: .infinity)
    }

    private func label(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(DesignTokens.Color.secondaryText)
            .frame(maxWidth: .infinity)
    }
}
