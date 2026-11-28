import SwiftUI

struct FixedIncomeSummaryCard: View {
    @Environment(\.locale) private var locale

    let incomes: [FixedIncomeService.ActiveFixedIncome]
    let monthlyTotal: Double
    let hideAmounts: Bool
    let onTogglePrivacy: () -> Void

    private var upcomingPreview: [FixedIncomeService.ActiveFixedIncome] {
        Array(incomes.prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Text("固定收入")
                    .font(.headline)
                Spacer()
                Button(action: onTogglePrivacy) {
                    Image(systemName: hideAmounts ? "eye.slash" : "eye")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(DesignTokens.Color.surfaceElevated))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(LocalizedStringKey(hideAmounts ? "顯示金額" : "隱藏金額")))

                NavigationLink {
                    FixedIncomeListView()
                } label: {
                    HStack(spacing: 2) {
                        Text(LocalizedStringKey(incomes.isEmpty ? "新增" : "管理"))
                            .font(.subheadline)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                    }
                    .foregroundStyle(DesignTokens.Color.accent)
                }
            }

            if incomes.isEmpty {
                emptyState
            } else {
                hero
                if !upcomingPreview.isEmpty {
                    Divider()
                    VStack(spacing: DesignTokens.Spacing.sm) {
                        ForEach(upcomingPreview) { income in
                            previewRow(income)
                        }
                    }
                }
            }
        }
        .cardStyle()
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("本月預計收入")
                .font(.caption)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            Text(String.privateAmount(monthlyTotal.twdString(locale: locale), hidden: hideAmounts))
                .font(DesignTokens.Typography.amountHero(size: 26))
                .foregroundStyle(DesignTokens.Color.income)
            Text(RatiocinatorL10n.itemCount(incomes.count, singular: "active source", plural: "active sources", zhUnit: "個使用中", locale: locale))
                .font(.caption2)
                .foregroundStyle(DesignTokens.Color.textTertiary)
        }
    }

    private func previewRow(_ active: FixedIncomeService.ActiveFixedIncome) -> some View {
        let income = active.income
        return HStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: active.category?.sfSymbol ?? "arrow.down.circle")
                .font(.caption)
                    .foregroundStyle(active.category.map { Color(hex: $0.color) } ?? DesignTokens.Color.income)
            Text(income.name.localizedCategoryName(locale: locale))
                .font(.subheadline.weight(.medium))
            Spacer()
            if let days = active.daysUntilPosting {
                Text(RatiocinatorL10n.daysLabel(days, locale: locale))
                    .font(.caption2)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }
            Text(String.privateAmount(income.amount.twdString(locale: locale), hidden: hideAmounts))
                .font(DesignTokens.Typography.amountInline(size: 13))
                .foregroundStyle(DesignTokens.Color.income)
        }
    }

    private var emptyState: some View {
        NavigationLink {
            FixedIncomeListView()
        } label: {
            HStack(spacing: DesignTokens.Spacing.md) {
                Image(systemName: "arrow.down.circle")
                    .font(.title3)
                    .foregroundStyle(DesignTokens.Color.income)
                VStack(alignment: .leading, spacing: 2) {
                    Text("設定每月固定收入")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                    Text("薪資、接案、配息等可自動入帳")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                }
                Spacer()
            }
            .padding(.vertical, DesignTokens.Spacing.sm)
        }
        .buttonStyle(.plain)
    }
}
