import SwiftUI

/// Single source of truth for visual language: colors, spacing, radii, typography,
/// motion. UI components reference these tokens — never hardcode values in views.
///
/// Phase 1 establishes the baseline. Later phases build the component library on top.
enum DesignTokens {

    // MARK: - Color

    enum Color {
        /// Primary background of the app. System-aware (light/dark).
        static let surfaceBackground = SwiftUI.Color(.systemBackground)

        /// Secondary background — used for cards and grouped content.
        static let surfaceCard = SwiftUI.Color(.secondarySystemBackground)

        /// Tertiary background — used for nested cards or input fields.
        static let surfaceElevated = SwiftUI.Color(.tertiarySystemBackground)

        /// Default accent color (warm amber) — the 記帳 module's brand color.
        static let accent = SwiftUI.Color(hex: "#F4A536")

        /// 理財 module accent (calm blue-green / teal). Distinct from amber and
        /// from the warm income green so the finance module reads differently.
        static let financeAccent = SwiftUI.Color(hex: "#1796B4")

        /// Semantic colors for transactions
        static let expense = SwiftUI.Color(hex: "#F25C5C")
        static let income  = SwiftUI.Color(hex: "#3FAA6E")
        static let transfer = SwiftUI.Color(hex: "#5B8FCF")
        static let warning = SwiftUI.Color(hex: "#F39C12")

        /// Foreground hierarchy
        static let textPrimary   = SwiftUI.Color.primary
        static let textSecondary = SwiftUI.Color.secondary
        static let textTertiary  = SwiftUI.Color(.tertiaryLabel)

        /// Hairline borders
        static let border = SwiftUI.Color(.separator)
    }

    // MARK: - Spacing (4-pt grid)

    enum Spacing {
        static let xs:  CGFloat = 4
        static let sm:  CGFloat = 8
        static let md:  CGFloat = 12
        static let lg:  CGFloat = 16
        static let xl:  CGFloat = 24
        static let xxl: CGFloat = 32
    }

    // MARK: - Radius

    enum Radius {
        static let input: CGFloat = 8
        static let card:  CGFloat = 12
        static let sheet: CGFloat = 24
        static let pill:  CGFloat = 999
    }

    // MARK: - Typography

    enum Typography {
        /// Large numeric display (amounts on hero, charts).
        /// SF Pro Rounded feels friendly, not financial-cold. Tabular numerals on.
        static func amountHero(size: CGFloat = 36) -> Font {
            .system(size: size, weight: .bold, design: .rounded)
                .monospacedDigit()
        }

        /// Inline numeric (rows, cards).
        static func amountInline(size: CGFloat = 16) -> Font {
            .system(size: size, weight: .semibold, design: .rounded)
                .monospacedDigit()
        }

        static let titleHero    = Font.system(size: 34, weight: .bold, design: .rounded)
        static let title        = Font.system(.title2, design: .rounded).weight(.bold)
        static let headline     = Font.headline
        static let body         = Font.body
        static let footnote     = Font.footnote
        static let caption      = Font.caption
    }

    // MARK: - Motion

    enum Motion {
        /// Standard interaction spring: snappy but not jittery.
        static let spring: Animation = .spring(response: 0.4, dampingFraction: 0.8)

        /// Faster spring for micro-interactions (button press, chip selection).
        static let microSpring: Animation = .spring(response: 0.25, dampingFraction: 0.85)

        /// Linear cross-fade for chart range changes.
        static let crossFade: Animation = .easeInOut(duration: 0.25)

        /// Used when content slides into a sheet or row.
        static let sheetEntry: Animation = .spring(response: 0.45, dampingFraction: 0.78)

        /// Standard sub-second duration cap; nothing should exceed this for
        /// non-special-cased transitions.
        static let maxDuration: Double = 0.4
    }

    // MARK: - Shadow

    enum Shadow {
        static let card = ShadowStyle(color: .black.opacity(0.04), radius: 6, y: 2)
        static let elevated = ShadowStyle(color: .black.opacity(0.08), radius: 12, y: 4)

        struct ShadowStyle {
            let color: SwiftUI.Color
            let radius: CGFloat
            let y: CGFloat
        }
    }
}
