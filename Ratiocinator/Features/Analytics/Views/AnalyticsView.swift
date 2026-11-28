import SwiftUI

struct AnalyticsView: View {
    @Environment(\.locale) private var locale
    @State private var vm = AnalyticsViewModel()
    @State private var drillCategory: AnalyticsService.CategoryTotal?
    @State private var drillMerchant: AnalyticsService.MerchantTotal?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    SegmentedTimeRangePicker(selection: $vm.range)
                        .padding(.top, DesignTokens.Spacing.sm)

                    Picker("", selection: $vm.scope) {
                        Text(locale.ratiocinatorUsesEnglish ? "Expenses" : "支出")
                            .tag(AnalyticsService.Scope.expense)
                        Text(locale.ratiocinatorUsesEnglish ? "Income" : "收入")
                            .tag(AnalyticsService.Scope.income)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, DesignTokens.Spacing.lg)

                    hero
                        .padding(.horizontal, DesignTokens.Spacing.lg)

                    if let preview = vm.currentMonthPreview {
                        MonthlyReportSummaryCard(
                            report: preview,
                            title: "本月預覽",
                            subtitle: "截至目前的即時分析",
                            detailTitle: preview.previewTitle(locale: locale)
                        )
                        .padding(.horizontal, DesignTokens.Spacing.lg)
                    }

                    if let report = vm.latestMonthlyReport {
                        MonthlyReportSummaryCard(report: report)
                            .padding(.horizontal, DesignTokens.Spacing.lg)
                    }

                    NavigationLink {
                        MonthlyReportListView()
                    } label: {
                        HStack {
                            Label("月報歷史", systemImage: "doc.text.magnifyingglass")
                                .font(.headline)
                            Spacer()
                            Text("查看 / 重算")
                                .font(.subheadline)
                                .foregroundStyle(DesignTokens.Color.textSecondary)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(DesignTokens.Color.textTertiary)
                        }
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .cardStyle()
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, DesignTokens.Spacing.lg)

                    SpendingTrendChart(
                        daily: vm.daily,
                        timeRangeName: vm.range.displayName(locale: locale),
                        tint: scopeColor,
                        isIncome: vm.scope == .income
                    )
                    .padding(.horizontal, DesignTokens.Spacing.lg)

                    CategoryBreakdownChart(
                        breakdown: vm.breakdown,
                        onDrill: { drillCategory = $0 }
                    )
                    // Rebuild the donut per range/scope instead of animating
                    // sectors across unrelated datasets (the crash-prone path
                    // when ranges are switched rapidly mid-transition).
                    .id("donut-\(vm.range.id)-\(vm.scope.rawValue)")
                    .padding(.horizontal, DesignTokens.Spacing.lg)

                    TopMerchantsList(
                        merchants: vm.topMerchants,
                        tint: scopeColor,
                        isIncome: vm.scope == .income,
                        onDrill: { drillMerchant = $0 }
                    )
                    .padding(.horizontal, DesignTokens.Spacing.lg)
                }
                .padding(.bottom, DesignTokens.Spacing.xl)
            }
            .navigationTitle("分析")
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { await vm.load() }
            .task(id: "\(vm.range.id)-\(vm.scope.rawValue)") { await vm.load() }
            .navigationDestination(item: $drillCategory) { slice in
                // Uncategorized (nil id) can't be filtered — shows the full list.
                TransactionListView(initialCategoryId: slice.categoryId, initialMonth: drillMonthFilter)
            }
            .navigationDestination(item: $drillMerchant) { merchant in
                TransactionListView(initialSearch: merchant.name, initialMonth: drillMonthFilter)
            }
        }
    }

    /// Map the analytics range onto the list's month filter. Week/year/custom
    /// don't correspond to a single month — fall back to 全部.
    private var drillMonthFilter: TransactionListViewModel.MonthFilter {
        switch vm.range {
        case .thisMonth: return .current
        case .lastMonth: return .last
        default: return .all
        }
    }

    private var scopeColor: Color {
        vm.scope == .income ? DesignTokens.Color.income : DesignTokens.Color.expense
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(vm.scope == .income
                 ? (locale.ratiocinatorUsesEnglish ? "\(vm.range.displayName(locale: locale)) Total Income" : "\(vm.range.displayName(locale: locale)) 總收入")
                 : (locale.ratiocinatorUsesEnglish ? "\(vm.range.displayName(locale: locale)) Total Expenses" : "\(vm.range.displayName(locale: locale)) 總支出"))
                .font(.subheadline)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            Text(vm.total.twdString(locale: locale))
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
        // More spending = red, more income = green (and vice versa).
        let isGood = vm.scope == .income ? isUp : !isUp
        let color: Color = isGood ? DesignTokens.Color.income : DesignTokens.Color.expense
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
