import SwiftUI

/// Single selectable category pill. Three sizes:
///   - `.sm` for inline tags
///   - `.md` for the AddTransaction picker (default)
///   - `.lg` for the category-management list
struct CategoryChip: View {
    @Environment(\.locale) private var locale

    let category: Category
    let isSelected: Bool
    var size: Size = .md
    let action: () -> Void

    enum Size {
        case sm, md, lg

        var iconFont: Font {
            switch self {
            case .sm: return .caption
            case .md: return .footnote
            case .lg: return .body
            }
        }
        var labelFont: Font {
            switch self {
            case .sm: return DesignTokens.Typography.caption
            case .md: return DesignTokens.Typography.footnote.weight(.medium)
            case .lg: return DesignTokens.Typography.body
            }
        }
        var hPadding: CGFloat {
            switch self {
            case .sm: return DesignTokens.Spacing.sm
            case .md: return DesignTokens.Spacing.md
            case .lg: return DesignTokens.Spacing.lg
            }
        }
        var vPadding: CGFloat {
            switch self {
            case .sm: return DesignTokens.Spacing.xs
            case .md: return DesignTokens.Spacing.sm
            case .lg: return DesignTokens.Spacing.md
            }
        }
    }

    var body: some View {
        Button {
            HapticFeedback.selection.play()
            action()
        } label: {
            HStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: category.sfSymbol)
                    .font(size.iconFont)
                Text(category.displayName(locale: locale))
                    .font(size.labelFont)
            }
            .padding(.horizontal, size.hPadding)
            .padding(.vertical, size.vPadding)
            .foregroundStyle(isSelected ? Color(hex: category.color) : DesignTokens.Color.textPrimary)
            .background(
                Capsule()
                    .fill(isSelected
                          ? Color(hex: category.color).opacity(0.15)
                          : DesignTokens.Color.surfaceElevated)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isSelected ? Color(hex: category.color) : Color.clear,
                        lineWidth: 1.5
                    )
            )
        }
        .buttonStyle(.pressable)
    }
}
