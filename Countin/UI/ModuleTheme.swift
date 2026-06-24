import SwiftUI

/// The active module's accent color, threaded through the environment so shared
/// screens (e.g. 我的錢包) pick up amber under 記帳 and teal under 理財.
private struct ModuleAccentKey: EnvironmentKey {
    static let defaultValue: Color = DesignTokens.Color.accent
}

extension EnvironmentValues {
    var moduleAccent: Color {
        get { self[ModuleAccentKey.self] }
        set { self[ModuleAccentKey.self] = newValue }
    }
}

extension View {
    /// Per-module page background: a full-page wash of the module's accent over
    /// the system background, plus a slightly stronger bloom at the top. Gives
    /// each module a clearly distinct page tone (warm 記帳 vs cool 理財). Screens
    /// with opaque lists must add `.scrollContentBackground(.hidden)` to reveal it.
    func moduleBackground(_ accent: Color) -> some View {
        background {
            ZStack {
                DesignTokens.Color.surfaceBackground
                accent.opacity(0.08)
                LinearGradient(
                    colors: [accent.opacity(0.28), accent.opacity(0)],
                    startPoint: .top,
                    endPoint: UnitPoint(x: 0.5, y: 0.4)
                )
            }
            .ignoresSafeArea()
        }
    }
}
