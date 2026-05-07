import SwiftUI

/// Top-N merchants ranked by total spend in the range. Each row is a horizontal
/// bar whose width is proportional to the largest merchant's total.
struct TopMerchantsList: View {
    @Environment(\.locale) private var locale

    let merchants: [AnalyticsService.MerchantTotal]

    private var maxTotal: Double {
        merchants.map(\.total).max() ?? 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Text(locale.countinUsesEnglish ? "Top \(merchants.count) Merchants" : "熱門商家 Top \(merchants.count)")
                .font(.headline)

            if merchants.isEmpty {
                Text("此區間尚無商家紀錄")
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: DesignTokens.Spacing.md) {
                    ForEach(merchants) { merchant in
                        MerchantRow(
                            merchant: merchant,
                            relativeWidth: merchant.total / maxTotal
                        )
                    }
                }
            }
        }
        .cardStyle()
    }
}

private struct MerchantRow: View {
    @Environment(\.locale) private var locale

    let merchant: AnalyticsService.MerchantTotal
    let relativeWidth: Double

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack {
                Text(merchant.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: DesignTokens.Spacing.sm)
                Text(merchant.total.twdString(locale: locale))
                    .font(DesignTokens.Typography.amountInline(size: 14))
                    .foregroundStyle(DesignTokens.Color.expense)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(DesignTokens.Color.surfaceElevated)
                    Capsule()
                        .fill(DesignTokens.Color.expense.opacity(0.6))
                        .frame(width: max(8, geo.size.width * relativeWidth))
                }
            }
            .frame(height: 6)

            Text(locale.countinUsesEnglish ? "\(merchant.count) times" : "\(merchant.count) 次")
                .font(.caption2)
                .foregroundStyle(DesignTokens.Color.textTertiary)
        }
    }
}
