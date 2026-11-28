import Charts
import SwiftUI

/// 資產總覽 — the 理財 module is a pure portfolio tracker: 理財總資產 = the market
/// value of investment holdings, plus unrealized / realized P&L. There is no cash
/// ledger; holdings are logged on the 投資 page, not funded from 記帳.
/// // ponytail: cash / 內部轉帳 model retired (caused confusing negative cash when
/// buys were recorded without funding) and its dormant services deleted; recover
/// from git history if a funded-wallet model is ever wanted again.
struct WealthOverviewView: View {
    @Environment(\.locale) private var locale
    @Environment(\.moduleAccent) private var accent

    @State private var totals = InvestmentService.PortfolioTotals()
    @State private var snapshots: [DailySnapshot] = []

    private let investmentService = InvestmentService.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.lg) {
                    totalCard
                    if snapshots.count >= 2 {
                        trendCard
                    }
                }
                .padding(DesignTokens.Spacing.lg)
            }
            .navigationTitle("資產總覽")
            .navigationBarTitleDisplayMode(.inline)
            .task { await reload() }
            .refreshable { await reload() }
            .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorInvestmentsChanged)) { _ in Task { await reload() } }
        }
    }

    private var totalCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Text(locale.ratiocinatorUsesEnglish ? "Finance Wallet" : "理財總資產")
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Text(totals.marketValue.twdString(locale: locale))
                    .font(DesignTokens.Typography.amountHero(size: 36))
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .contentTransition(.numericText())
            }

            if totals.marketValue == 0 && totals.realizedPnL == 0 {
                Text(locale.ratiocinatorUsesEnglish
                     ? "Record holdings on the 投資 tab — their market value and P&L appear here."
                     : "在「投資」頁記錄持倉，這裡會顯示市值與損益。")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textTertiary)
            } else {
                Divider()
                pnlRow(label: locale.ratiocinatorUsesEnglish ? "Unrealized" : "未實現損益",
                       icon: "chart.line.uptrend.xyaxis", value: totals.unrealizedPnL)
                pnlRow(label: locale.ratiocinatorUsesEnglish ? "Realized" : "已實現損益",
                       icon: "checkmark.seal", value: totals.realizedPnL)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    /// 資產走勢 — daily net-worth snapshots (taken on app startup) as a line.
    private var trendCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                Text(locale.ratiocinatorUsesEnglish ? "Net Worth Trend" : "資產走勢")
                    .font(.headline)
                Spacer()
                Text(locale.ratiocinatorUsesEnglish ? "past 90 days" : "近 90 天")
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }

            Chart(snapshots) { snapshot in
                if let day = NetWorthSnapshotService.day(from: snapshot) {
                    LineMark(
                        x: .value("Date", day, unit: .day),
                        y: .value("NetWorth", snapshot.netWorth)
                    )
                    .foregroundStyle(accent)
                    .interpolationMethod(.monotone)
                    AreaMark(
                        x: .value("Date", day, unit: .day),
                        y: .value("NetWorth", snapshot.netWorth)
                    )
                    .foregroundStyle(accent.opacity(0.12).gradient)
                    .interpolationMethod(.monotone)
                }
            }
            .frame(height: 140)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                        .font(.caption2)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisValueLabel().font(.caption2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private func pnlRow(label: String, icon: String, value: Double) -> some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            Image(systemName: icon).font(.body).foregroundStyle(accent).frame(width: 30)
            Text(label).font(.subheadline)
            Spacer()
            Text(signedTWD(value))
                .font(DesignTokens.Typography.amountInline())
                .foregroundStyle(pnlColor(value))
        }
    }

    /// "+NT$X" / "-NT$X" / "NT$0" — twdString already handles the magnitude.
    private func signedTWD(_ v: Double) -> String {
        let magnitude = abs(v).twdString(locale: locale)
        if v > 0 { return "+\(magnitude)" }
        if v < 0 { return "-\(magnitude)" }
        return magnitude
    }

    private func pnlColor(_ v: Double) -> Color {
        if v > 0 { return DesignTokens.Color.income }
        if v < 0 { return DesignTokens.Color.expense }
        return DesignTokens.Color.textPrimary
    }

    private func reload() async {
        do {
            let summaries = try await investmentService.holdingsWithStats()
            totals = await investmentService.totalsInHomeCurrency(summaries)
        } catch {
            totals = InvestmentService.PortfolioTotals()
        }
        snapshots = (try? await NetWorthSnapshotService.shared.history(days: 90)) ?? []
    }
}
