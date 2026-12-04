import SwiftUI

extension View {

    /// A button's surface in Liquid Glass (macOS 26+), reacting to touch and
    /// the pointer the way Apple's own glass buttons do; the soft fill it
    /// had before on older systems. `tint` colours the glass for a primary
    /// action.
    @ViewBuilder
    func glassButtonSurface<S: Shape>(_ shape: S, tint: Color? = nil) -> some View {

        if #available(macOS 26.0, *), AppSettings.liquidGlassEnabled {

            if let tint {
                self.glassEffect(.regular.tint(tint).interactive(), in: shape)
            } else {
                self.glassEffect(.regular.interactive(), in: shape)
            }

        } else {
            self.background(shape.fill(tint ?? DesignTokens.Color.deviceIconBackground))
        }
    }
}
