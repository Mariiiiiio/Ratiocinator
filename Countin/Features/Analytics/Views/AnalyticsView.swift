import SwiftUI

struct AnalyticsView: View {
    @State private var vm = AnalyticsViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    SegmentedTimeRangePicker(selection: $vm.range)
                        .padding(.top, DesignTokens.Spacing.sm)

                    hero
                        .padding(.horizontal, DesignTokens.Spacing.lg)

                    SpendingTrendChart(daily: vm.daily, timeRangeName: vm.range.displayName)
                        .padding(.horizontal, DesignTokens.Spacing.lg)

                    CategoryBreakdownChart(breakdown: vm.breakdown)
                        .padding(.horizontal, DesignTokens.Spacing.lg)

                    TopMerchantsList(merchants: vm.topMerchants)
                        .padding(.horizontal, DesignTokens.Spacing.lg)
                }
                .padding(.bottom, DesignTokens.Spacing.xl)
            }
            .navigationTitle("分析")
            .refreshable { await vm.load() }
            .task(id: vm.range) { await vm.load() }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text("\(vm.range.displayName) 總支出")
                .font(.subheadline)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            Text(vm.total.twdString)
                .font(DesignTokens.Typography.amountHero(size: 40))
                .foregroundStyle(DesignTokens.Color.textPrimary)

            if let delta = vm.delta, delta.previous > 0 {
                deltaPill(delta)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    @ViewBuilder
    private func deltaPill(_ delta: AnalyticsService.SpendingDelta) -> some View {
        let pct = delta.percentChange ?? 0
        let isUp = delta.change > 0
        let color: Color = isUp ? DesignTokens.Color.expense : DesignTokens.Color.income
        HStack(spacing: 4) {
            Image(systemName: isUp ? "arrow.up.right" : "arrow.down.right")
                .font(.caption.weight(.bold))
            Text("\(isUp ? "+" : "−")\(Int(abs(pct) * 100))%")
                .font(.caption.weight(.semibold))
            Text("vs 上期")
                .font(.caption)
                .foregroundStyle(DesignTokens.Color.textSecondary)
        }
        .padding(.horizontal, DesignTokens.Spacing.sm)
        .padding(.vertical, 4)
        .background(Capsule().fill(color.opacity(0.15)))
        .foregroundStyle(color)
        .padding(.top, 2)
    }
}
