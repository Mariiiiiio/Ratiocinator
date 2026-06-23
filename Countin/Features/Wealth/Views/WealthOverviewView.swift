import SwiftUI

/// 資產總覽 — total assets across all accounts (cash / bank / e-payment /
/// investment) plus the market value of investment holdings, broken down by type.
struct WealthOverviewView: View {
    @Environment(\.locale) private var locale
    @Environment(\.moduleAccent) private var accent

    @State private var vm = WalletListViewModel()
    @State private var investmentValue: Double = 0

    private var totalAssets: Double { vm.totalAssets + investmentValue }

    private var rows: [(label: String, icon: String, total: Double)] {
        var r = vm.byType.map { group -> (label: String, icon: String, total: Double) in
            (group.type.displayName(locale: locale), group.type.sfSymbol,
             group.accounts.reduce(0) { $0 + $1.currentBalance })
        }
        if investmentValue != 0 {
            r.append((locale.countinUsesEnglish ? "Investments" : "投資",
                      "chart.line.uptrend.xyaxis", investmentValue))
        }
        return r
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    totalCard
                    if !rows.isEmpty { breakdownCard }
                }
                .padding(DesignTokens.Spacing.lg)
            }
            .navigationTitle("資產總覽")
            .task { await reload() }
            .onAppear { Task { await reload() } }
            .refreshable { await reload() }
            .onReceive(NotificationCenter.default.publisher(for: .countinAccountsChanged)) { _ in Task { await reload() } }
            .onReceive(NotificationCenter.default.publisher(for: .countinInvestmentsChanged)) { _ in Task { await reload() } }
        }
    }

    private var totalCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(locale.countinUsesEnglish ? "Total Assets" : "總資產")
                .font(.subheadline)
                .foregroundStyle(DesignTokens.Color.textSecondary)
            Text(totalAssets.twdString(locale: locale))
                .font(DesignTokens.Typography.amountHero(size: 36))
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .contentTransition(.numericText())
            if rows.isEmpty {
                Text(locale.countinUsesEnglish
                     ? "Add accounts or record investments to track your assets."
                     : "新增帳戶或記錄投資，即可統計資產。")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private var breakdownCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Text(locale.countinUsesEnglish ? "By Type" : "資產分佈")
                .font(.headline)
            ForEach(rows, id: \.label) { row in
                HStack(spacing: DesignTokens.Spacing.md) {
                    Image(systemName: row.icon)
                        .font(.body)
                        .foregroundStyle(accent)
                        .frame(width: 30)
                    Text(row.label)
                        .font(.subheadline)
                    Spacer()
                    Text(row.total.twdString(locale: locale))
                        .font(DesignTokens.Typography.amountInline())
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private func reload() async {
        await vm.load()
        do {
            investmentValue = try await InvestmentService.shared.totalMarketValue()
        } catch {
            investmentValue = 0
        }
    }
}
