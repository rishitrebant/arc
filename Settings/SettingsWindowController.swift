import AppKit
import SwiftUI

/// Owns the Settings window: an `NSTabViewController` using the
/// `.toolbar` tab style, which gives the standard preferences look (icon
/// tabs under the title bar, window title = selected tab). Built by hand
/// instead of using SwiftUI's `Settings` scene because macOS 14+ refuses
/// to open that scene from AppKit code ("Please use SettingsLink...") —
/// and this app's only entry points are an `NSStatusItem` menu and app
/// relaunch, neither of which can host a `SettingsLink`.
///
/// The window is ONE fixed size for every tab — a tab taller than that
/// scrolls inside it. (It used to resize itself to fit each tab, which
/// grew past the screen as the tabs filled up.) It can be minimised.
@MainActor
final class SettingsWindowController {

    static let shared = SettingsWindowController()

    private var window: NSWindow?

    private static let contentWidth: CGFloat = 620
    private static let preferredContentHeight: CGFloat = 520

    /// The content height, never more than the screen can show.
    private static var contentHeight: CGFloat {

        let available = (NSScreen.main ?? NSScreen.screens.first)?
            .visibleFrame.height ?? preferredContentHeight

        // Leave room for the title bar, the toolbar and a little air.
        return min(preferredContentHeight, max(320, available - 180))
    }

    func show() {
        if window == nil {
            window = makeWindow()
        }

        // The window may be minimised to the Dock — bring it back.
        if window?.isMiniaturized == true {
            window?.deminiaturize(nil)
        }

        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {

        let host = NSHostingController(rootView: SettingsRoot())
        host.sizingOptions = []

        let window = NSWindow(contentViewController: host)

        // A sidebar window: the title bar melts into the content and the
        // traffic lights sit over the sidebar.
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Settings"
        window.isReleasedWhenClosed = false
        window.setContentSize(
            NSSize(width: Self.windowWidth, height: Self.windowHeight)
        )
        window.center()

        return window
    }

    private static let windowWidth: CGFloat = 780

    private static var windowHeight: CGFloat {

        let available = (NSScreen.main ?? NSScreen.screens.first)?
            .visibleFrame.height ?? preferredContentHeight

        return min(580, max(380, available - 120))
    }
}

// MARK: - Sidebar layout

private enum SettingsSection: String, CaseIterable, Identifiable {

    case launcher, display, media, timers, devices, alerts, shelf, general, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .launcher: return "Launcher"
        case .display: return "Display"
        case .media: return "Media"
        case .timers: return "Timers"
        case .devices: return "Devices"
        case .alerts: return "Alerts"
        case .shelf: return "Shelf"
        case .general: return "General"
        case .about: return "About"
        }
    }

    var symbol: String {
        switch self {
        case .launcher: return "rectangle.grid.2x2.fill"
        case .display: return "sun.max.fill"
        case .media: return "music.note"
        case .timers: return "timer"
        case .devices: return "airpodspro"
        case .alerts: return "bell.badge.fill"
        case .shelf: return "tray.and.arrow.down.fill"
        case .general: return "gearshape.fill"
        case .about: return "info.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .launcher: return Color(red: 0.35, green: 0.50, blue: 0.95)
        case .display: return Color(red: 0.20, green: 0.65, blue: 0.95)
        case .media: return Color(red: 0.95, green: 0.30, blue: 0.40)
        case .timers: return Color(red: 1.0, green: 0.62, blue: 0.04)
        case .devices: return Color(red: 0.30, green: 0.78, blue: 0.45)
        case .alerts: return Color(red: 0.95, green: 0.40, blue: 0.35)
        case .shelf: return Color(red: 0.55, green: 0.40, blue: 0.90)
        case .general: return Color(white: 0.55)
        case .about: return Color(white: 0.45)
        }
    }

    /// The features group; General and About are pinned at the bottom.
    var isFeature: Bool { self != .general && self != .about }
}

private struct SettingsRoot: View {

    @State private var selection: SettingsSection = .launcher
    @State private var query = ""

    private var features: [SettingsSection] {
        SettingsSection.allCases.filter {
            $0.isFeature && (query.isEmpty || $0.title.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {

        HStack(spacing: 0) {

            sidebar
                .frame(width: 210)
                .background(.regularMaterial)

            Divider()

            VStack(spacing: 0) {

                HStack(spacing: 10) {
                    Image(systemName: selection.symbol)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(selection.tint)
                    Text(selection.title)
                        .font(.system(size: 20, weight: .bold))
                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .padding(.bottom, 4)

                page
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var sidebar: some View {

        VStack(alignment: .leading, spacing: 0) {

            // Room for the traffic lights.
            Color.clear.frame(height: 36)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search", text: $query)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.07)))
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            ScrollView {

                VStack(alignment: .leading, spacing: 2) {

                    Text("Features")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 4)

                    ForEach(features) { row($0) }
                }
                .padding(.horizontal, 8)
            }

            Spacer(minLength: 0)

            Divider()
                .padding(.horizontal, 16)
                .padding(.bottom, 6)

            VStack(alignment: .leading, spacing: 2) {
                row(.general)
                row(.about)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 12)
        }
    }

    private func row(_ section: SettingsSection) -> some View {

        Button {
            selection = section
        } label: {
            HStack(spacing: 10) {

                Image(systemName: section.symbol)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [section.tint.opacity(0.75), section.tint],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.25), lineWidth: 0.6)
                            )
                    )

                Text(section.title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(selection == section ? Color.white : Color.primary)

                Spacer()
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selection == section ? Color.accentColor : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var page: some View {

        switch selection {
        case .launcher: LauncherSettingsTab()
        case .display: DisplaySettingsTab()
        case .media: MediaSettingsTab()
        case .timers: TimerSettingsTab()
        case .devices: DevicesSettingsTab()
        case .alerts: AlertsSettingsTab()
        case .shelf: ShelfSettingsTab()
        case .general: GeneralSettingsTab()
        case .about: AboutSettingsTab()
        }
    }
}
