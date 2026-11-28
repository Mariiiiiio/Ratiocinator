import SwiftUI

/// Applies the standard "card" treatment: secondary background, rounded corners,
/// subtle shadow. Use on grouped content blocks (dashboard cards, settings sections,
/// transaction detail panels).
struct CardStyleModifier: ViewModifier {
    var padding: CGFloat = DesignTokens.Spacing.lg
    var radius: CGFloat = DesignTokens.Radius.card

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(DesignTokens.Color.surfaceCard)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(
                color: DesignTokens.Shadow.card.color,
                radius: DesignTokens.Shadow.card.radius,
                y: DesignTokens.Shadow.card.y
            )
    }
}

extension View {
    func cardStyle(padding: CGFloat = DesignTokens.Spacing.lg,
                   radius: CGFloat = DesignTokens.Radius.card) -> some View {
        modifier(CardStyleModifier(padding: padding, radius: radius))
    }
}
