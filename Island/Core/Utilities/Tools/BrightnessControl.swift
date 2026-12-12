import Foundation
import CoreGraphics

/// The built-in display's brightness, read and set through the system's
/// DisplayServices framework (private, so it's looked up at run time: where
/// it isn't there, the slider simply doesn't show).
@MainActor
final class BrightnessControl: ObservableObject {

    @Published private(set) var level: Double = 0.5
    @Published private(set) var isAvailable = false

    private typealias Get = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (UInt32, Float) -> Int32

    private let get: Get?
    private let set: Set?

    private var display: CGDirectDisplayID?

    init() {

        let handle = dlopen(
            "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
            RTLD_LAZY
        )

        get = handle
            .flatMap { dlsym($0, "DisplayServicesGetBrightness") }
            .map { unsafeBitCast($0, to: Get.self) }

        set = handle
            .flatMap { dlsym($0, "DisplayServicesSetBrightness") }
            .map { unsafeBitCast($0, to: Set.self) }

        refresh()
    }

    func refresh() {

        guard let get, let display = builtInDisplay() else {
            isAvailable = false
            return
        }

        var value: Float = 0

        if get(display, &value) == 0 {
            level = Double(min(max(value, 0), 1))
            isAvailable = true
        } else {
            isAvailable = false
        }
    }

    func setLevel(_ value: Double) {

        guard let set, let display = builtInDisplay() else { return }

        let clamped = min(max(value, 0), 1)

        if set(display, Float(clamped)) == 0 {
            level = clamped
        }
    }

    private func builtInDisplay() -> CGDirectDisplayID? {

        if let display { return display }

        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0

        CGGetOnlineDisplayList(16, &ids, &count)

        display = ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }

        return display
    }
}
