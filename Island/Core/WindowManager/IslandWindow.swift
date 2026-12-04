import AppKit

/// A borderless, non-activating overlay window anchored to the notch.
///
/// Per PRODUCT.md's "Window Behaviour": no dock icon, no title bar, no
/// traffic lights, no focus stealing, no independent movement, no resizing
/// by the user. This window is a system surface, not an application window.
final class IslandWindow: NSPanel {

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar + 1          // stays above the menu bar / notch UI
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        isMovable = false
        // Starting state doesn't matter much — `WindowManager` corrects it
        // immediately after creating this window (see `updateClickThrough`)
        // and keeps it continuously in sync with live cursor position from
        // then on. Starting `true` (click-through) just matches the more
        // common resting case, where most of this window's bounds aren't
        // over the visible pill.
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }

    /// The island never takes keyboard focus — clicking it must not pull
    /// typing away from the app you're in — EXCEPT while the launcher is
    /// showing a number field the user can type into. The launcher turns
    /// this on for those pages and off again when they go away.
    static var allowsKeyboardFocus = false

    override var canBecomeKey: Bool { Self.allowsKeyboardFocus }
    override var canBecomeMain: Bool { false }

    /// Liquid Glass (and other controls) draw their flat "inactive" look in a
    /// window that isn't key — which this one never is, by design, so the
    /// glass only appeared once the island was clicked into focus. Report
    /// as active so it looks right at all times. This is only what the
    /// window *says*: keyboard focus still stays with the app you're in.
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }

    // AppKit decides "does this window look active?" with these (private)
    // selectors, not only `isKeyWindow`. Answering yes keeps controls and
    // Liquid Glass in their lit state in a window that is never key.
    @objc(hasKeyAppearance) var hasKeyAppearance: Bool { true }
    @objc(hasMainAppearance) var hasMainAppearance: Bool { true }
    @objc(_hasKeyAppearance) var underscoreHasKeyAppearance: Bool { true }
    @objc(_hasMainAppearance) var underscoreHasMainAppearance: Bool { true }
    @objc(_hasActiveControls) var hasActiveControls: Bool { true }
}
