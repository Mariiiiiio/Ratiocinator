import SwiftUI

/// Capsule progress bar for a budget, color-coded by usage:
///   < 80%  → income (green)
///   80–99% → warning (amber)
///   ≥ 100% → expense (red)
///
/// Width caps visually at 100% even when the underlying ratio exceeds it; the
/// over-budget state is communicated via color rather than overflow.
struct BudgetProgressBar: View {
    @Environment(\.locale) private var locale

    let progress: BudgetService.BudgetProgress
    var compact: Bool = false

    private var color: Color {
        if progress.isOverBudget { return DesignTokens.Color.expense }
        if progress.isWarning    { return DesignTokens.Color.warning }
        return DesignTokens.Color.income
    }

    private var clampedRatio: Double {
        min(1.0, progress.ratio)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack(spacing: DesignTokens.Spacing.sm) {
                if let category = progress.category {
                    Image(systemName: category.sfSymbol)
                        .font(.caption)
                        .foregroundStyle(Color(hex: category.color))
                }
                Text(progress.category?.displayName(locale: locale) ?? "全部支出".localizedCategoryName(locale: locale))
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text("\(Int(progress.ratio * 100))%")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(color)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(DesignTokens.Color.surfaceElevated)
                    Capsule()
                        .fill(color.gradient)
                        .frame(width: max(4, geo.size.width * clampedRatio))
                        .animation(DesignTokens.Motion.spring, value: clampedRatio)
                }
            }
            .frame(height: compact ? 6 : 8)

            if !compact {
                HStack {
                    Text(progress.spent.twdString(locale: locale))
                        .font(.caption)
                        .foregroundStyle(color)
                    Text(" / ")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                    Text(progress.budget.monthlyAmount.twdString(locale: locale))
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                    Spacer()
                    if progress.isOverBudget {
                        Text(locale.countinUsesEnglish
                             ? "Over by \((progress.spent - progress.budget.monthlyAmount).twdString(locale: locale))"
                             : "超支 \((progress.spent - progress.budget.monthlyAmount).twdString(locale: locale))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(DesignTokens.Color.expense)
                    }
                }
            }
        }
    }
}
