import SwiftUI

/// Adds a subtle 0.97 scale-down on press, with a snappy spring release.
/// Used on tap targets that need stronger touch feedback than a flat highlight.
struct PressableScaleStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .animation(DesignTokens.Motion.microSpring, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableScaleStyle {
    static var pressable: PressableScaleStyle { PressableScaleStyle() }
}
