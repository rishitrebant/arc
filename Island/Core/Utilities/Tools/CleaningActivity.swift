import SwiftUI
import Combine
import AppKit
import ApplicationServices

/// Keyboard Cleaning Mode: every key press is swallowed so the keyboard
/// can be wiped down. The island shows the countdown, and a button to
/// unlock early; it unlocks by itself when time runs out.
///
/// Blocking keys needs the Accessibility permission (an event tap); the
/// first start asks for it.
@MainActor
final class CleaningActivity: ObservableObject {

    static let kind: ActivityKind = .cleaning

    @Published private(set) var isActive = false
    @Published private(set) var secondsLeft = 0

    private let isActiveSubject = CurrentValueSubject<Bool, Never>(false)

    var isActivePublisher: AnyPublisher<Bool, Never> {
        isActiveSubject.eraseToAnyPublisher()
    }

    /// Where Keyboard Cleaning Mode is: counting 3-2-1 before it locks,
    /// locked, or just finished (a tick shows briefly).
    enum Phase: Equatable {
        case idle
        case countdown(Int)
        case locked
        case done
    }

    @Published private(set) var phase: Phase = .idle

    private static let duration: TimeInterval = 90
    private static let countdownFrom = 3

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var endDate: Date?
    private var timer: Timer?
    private var doneWork: DispatchWorkItem?

    /// Starts Keyboard Cleaning Mode: a 3-2-1 first (time to take your
    /// hands off), then the lock. Returns false (after asking macOS for
    /// the permission) when it isn't allowed to yet.
    @discardableResult
    func start() -> Bool {

        guard !isActive else { return true }

        // Swallowing keys system-wide needs the Accessibility permission.
        // Without it, ask — and take the person straight to the switch.
        guard AXIsProcessTrusted() else {

            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)

            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }

            return false
        }

        doneWork?.cancel()

        secondsLeft = Int(Self.duration)

        withAnimation(.smooth(duration: 0.3)) {
            phase = .countdown(Self.countdownFrom)
        }

        isActive = true
        isActiveSubject.send(true)

        var count = Self.countdownFrom

        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] timer in
            Task { @MainActor in

                guard let self else { return }

                count -= 1

                if count > 0 {
                    withAnimation(.smooth(duration: 0.3)) { self.phase = .countdown(count) }
                } else {
                    timer.invalidate()
                    self.beginLock()
                }
            }
        }

        timer.tolerance = timer.timeInterval * 0.25
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        return true
    }

    /// The countdown reached zero: lock the keys.
    private func beginLock() {

        // Allowed, yet macOS refused the tap: don't pretend it's locked.
        guard installTap() else {
            finish(showTick: false)
            return
        }

        endDate = Date().addingTimeInterval(Self.duration)
        secondsLeft = Int(Self.duration)

        withAnimation(.smooth(duration: 0.3)) { phase = .locked }

        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }

        timer.tolerance = timer.timeInterval * 0.25
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Unlock early (or cancel the countdown): no tick.
    func stop() {
        finish(showTick: false)
    }

    private func finish(showTick: Bool) {

        timer?.invalidate()
        timer = nil

        removeTap()

        guard isActive else { return }

        guard showTick else {
            phase = .idle
            isActive = false
            isActiveSubject.send(false)
            return
        }

        // Time's up: stay a moment longer with a tick.
        withAnimation(.smooth(duration: 0.3)) { phase = .done }

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.phase = .idle
            self.isActive = false
            self.isActiveSubject.send(false)
        }

        doneWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: work)
    }

    private func tick() {

        guard let endDate else { return }

        let remaining = endDate.timeIntervalSinceNow

        if remaining <= 0 {
            finish(showTick: true)
        } else {
            secondsLeft = Int(remaining.rounded(.up))
        }
    }

    // MARK: - Event tap

    private func installTap() -> Bool {

        var mask: CGEventMask = 0

        for type in [CGEventType.keyDown, .keyUp, .flagsChanged] {
            mask |= CGEventMask(1) << CGEventMask(type.rawValue)
        }

        // NSSystemDefined (14): the media and volume keys.
        mask |= CGEventMask(1) << 14

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, _ in

                // macOS switches a tap off if it's slow; leave that alone.
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    return Unmanaged.passUnretained(event)
                }

                // Swallow the key.
                return nil
            },
            userInfo: nil
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        self.tap = tap
        self.source = source

        return true
    }

    private func removeTap() {

        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }

        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }

        tap = nil
        source = nil
    }

    // MARK: - Activity

    func didBecomeActive() {}

    func didResignActive() {}

    var shadowAccent: Color? { Color(red: 0.35, green: 0.78, blue: 0.98) }

    var compactSize: CGSize {
        CGSize(
            width: DesignTokens.StatusPillMetrics.compactWidth + 20,
            height: DesignTokens.StatusPillMetrics.compactHeight
        )
    }

    var expandedSize: CGSize {
        // The notch's own height, a little air, one 44pt row, then padding.
        CGSize(
            width: DesignTokens.DeviceCard.width,
            height: DesignTokens.Shape.collapsedNotchHeight + 4 + 44 + 12
        )
    }

    @ViewBuilder
    func islandView(isExpanded: Bool) -> some View {
        CleaningIslandView(activity: self, isExpanded: isExpanded)
    }
}

extension CleaningActivity: Activity {}

private struct CleaningIslandView: View {

    @ObservedObject var activity: CleaningActivity
    let isExpanded: Bool

    private let tint = Color(red: 0.35, green: 0.78, blue: 0.98)
    private let doneTint = Color(red: 0.30, green: 0.85, blue: 0.45)

    private var isDone: Bool { activity.phase == .done }

    private var countdown: Int? {
        if case .countdown(let n) = activity.phase { return n }
        return nil
    }

    var body: some View {

        IslandMorphSurface(
            isExpanded: isExpanded,
            compactSize: activity.compactSize,
            expandedSize: activity.expandedSize
        ) {
            HStack(spacing: 0) {

                if isDone {
                    AnimatedTick(color: doneTint)
                        .frame(width: 20, height: 20)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(tint)
                        .frame(width: 20)
                }

                Spacer(minLength: 0)

                Text(compactLabel)
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(isDone ? doneTint : tint)
                    .contentTransition(.numericText(countsDown: true))
            }
            .padding(.horizontal, 12)
        } expanded: {
            VStack(spacing: 0) {

                // Just clear of the notch, whatever its size.
                Color.clear.frame(height: DesignTokens.Shape.collapsedNotchHeight + 4)

                HStack(spacing: 14) {

                    ZStack {
                        if isDone {
                            AnimatedTick(color: doneTint)
                        } else if let countdown {
                            Text("\(countdown)")
                                .font(.system(size: 28, weight: .semibold, design: .rounded))
                                .foregroundStyle(tint)
                                .contentTransition(.numericText(countsDown: true))
                        } else {
                            Image(systemName: "keyboard")
                                .font(.system(size: 26, weight: .regular))
                                .foregroundStyle(tint)
                        }
                    }
                    .frame(width: 40, height: 40)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(DesignTokens.Color.primaryText)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(DesignTokens.Color.secondaryText)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)

                    if !isDone {
                        Button {
                            activity.stop()
                        } label: {
                            Text(countdown == nil ? "Unlock" : "Cancel")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 14)
                                .frame(height: 30)
                                .background(Capsule().fill(tint))
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
                .padding(.horizontal, 22)
                .frame(height: 44)

                Spacer(minLength: 0)
            }
        }
    }

    private var title: String {
        if isDone { return "Keyboard unlocked" }
        if countdown != nil { return "Locking keyboard" }
        return "Keyboard locked"
    }

    private var subtitle: String {
        if isDone { return "All clean" }
        if let countdown { return "Locks in \(countdown)…" }
        return "Wipe it down — unlocks in \(format(activity.secondsLeft))"
    }

    private var compactLabel: String {
        if isDone { return "Done" }
        if let countdown { return "\(countdown)" }
        return format(activity.secondsLeft)
    }

    private func format(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

/// A checkmark that draws itself in.
private struct AnimatedTick: View {

    let color: Color

    @State private var progress: CGFloat = 0

    var body: some View {

        TickShape()
            .trim(from: 0, to: progress)
            .stroke(color, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
            .padding(3)
            .onAppear {
                withAnimation(.easeOut(duration: 0.45)) { progress = 1 }
            }
    }
}

private struct TickShape: Shape {

    func path(in rect: CGRect) -> Path {

        var path = Path()

        path.move(to: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.midY + rect.height * 0.05))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.38, y: rect.maxY - rect.height * 0.12))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.06, y: rect.minY + rect.height * 0.14))

        return path
    }
}
