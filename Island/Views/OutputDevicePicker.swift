import SwiftUI

struct AudioOutputPicker: View {

    @ObservedObject var manager:
        AudioOutputDeviceManager

    let onDismiss: () -> Void

    var body: some View {

        VStack(
            alignment: .leading,
            spacing: 8
        ) {

            Text("Output Device")
                .font(
                    .system(
                        size: 14,
                        weight: .semibold
                    )
                )
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 4)

            VStack(spacing: 7) {

                ForEach(manager.devices) { device in

                    Button {

                        manager.select(device)
                        onDismiss()

                    } label: {

                        HStack(spacing: 13) {

                            Image(
                                systemName:
                                    device.type.systemImage
                            )
                            .font(
                                .system(
                                    size: 18,
                                    weight: .medium
                                )
                            )
                            .frame(width: 25)

                            Text(device.name)
                                .font(
                                    .system(
                                        size: 15,
                                        weight: .semibold
                                    )
                                )
                                .lineLimit(1)

                            Spacer(minLength: 8)

                            if device.isActive {

                                Image(
                                    systemName:
                                        "checkmark"
                                )
                                .font(
                                    .system(
                                        size: 15,
                                        weight: .bold
                                    )
                                )
                            }
                        }
                        .foregroundStyle(
                            device.isActive
                                ? Color.black
                                : Color.white
                        )
                        .padding(.horizontal, 14)
                        .frame(height: 54)
                        .background {

                            RoundedRectangle(
                                cornerRadius: 15,
                                style: .continuous
                            )
                            .fill(
                                device.isActive
                                    ? Color.white.opacity(
                                        selectedOpacity(
                                            for: device
                                        )
                                    )
                                    : Color.white.opacity(
                                        0.10
                                    )
                            )
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 12)
        }
        .frame(width: 290)
        .background(.ultraThinMaterial)
        .clipShape(
            RoundedRectangle(
                cornerRadius: 22,
                style: .continuous
            )
        )
        .overlay {

            RoundedRectangle(
                cornerRadius: 22,
                style: .continuous
            )
            .stroke(
                Color.white.opacity(0.18),
                lineWidth: 1
            )
        }
    }

    private func selectedOpacity(
        for device: OutputDevice
    ) -> Double {

        let volume =
            device.volume ?? 0.5

        return 0.10 +
            (
                min(
                    max(volume, 0),
                    1
                )
                * 0.80
            )
    }
}

// MARK: - Output Picker Notifications

extension Notification.Name {

    static let islandOutputPickerWillPresent =
        Notification.Name(
            "IslandOutputPickerWillPresent"
        )

    /// A pop-up menu inside the island (a "Sound" or "Convert to" menu) just
    /// closed. Unlike the output picker, the island stays open afterwards.
    static let islandMenuDidEnd =
        Notification.Name(
            "IslandMenuDidEnd"
        )

    static let islandOutputPickerDidDismiss =
        Notification.Name(
            "IslandOutputPickerDidDismiss"
        )

    /// Posted by `WindowManager` when the user clicks anywhere outside
    /// every screen's expanded island rect while something is
    /// currently expanded — see `WindowManager.handlePotentialOutsideClick`.
    static let islandRequestCollapse =
        Notification.Name(
            "IslandRequestCollapse"
        )
}


/// Whether a pop-up menu is open anywhere in ARC. The island must not
/// close while you choose from one: the menu sits outside the island, so
/// the cursor "leaves" it, and picking an item is a click "elsewhere".
@MainActor
enum MenuTracking {

    private(set) static var depth = 0
    private static var lastEnd = Date.distantPast
    private static var installed = false

    /// True while a menu is open, and for a moment after it closes.
    static var isSuppressingCollapse: Bool {
        depth > 0 || Date().timeIntervalSince(lastEnd) < 0.8
    }

    static func install() {

        guard !installed else { return }
        installed = true

        let center = NotificationCenter.default

        center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                depth += 1
                center.post(name: .islandOutputPickerWillPresent, object: nil)
            }
        }

        center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                depth = max(0, depth - 1)
                lastEnd = Date()
                center.post(name: .islandMenuDidEnd, object: nil)
            }
        }
    }
}
