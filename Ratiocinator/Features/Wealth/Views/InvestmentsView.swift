import SwiftUI

/// 投資 — portfolio of holdings with derived cost / market value / P&L (manual
/// prices), plus entry points to record trades and view the full trade log.
struct InvestmentsView: View {
    @Environment(\.locale) private var locale
    @Environment(\.moduleAccent) private var accent

    @State private var vm = InvestmentsViewModel()
    @State private var showAddTrade = false
    @State private var showTradeLog = false
    @State private var showTradeJournal = false
    @State private var detailTarget: Holding?

    var body: some View {
        NavigationStack {
            Group {
                if vm.summaries.isEmpty && !vm.isLoading {
                    ContentUnavailableView {
                        Label(locale.ratiocinatorUsesEnglish ? "No Holdings" : "尚無持倉", systemImage: "chart.line.uptrend.xyaxis")
                    } description: {
                        Text(locale.ratiocinatorUsesEnglish
                             ? "Record a trade to start tracking stocks, ETFs, funds or crypto."
                             : "記錄一筆交易，開始追蹤股票、ETF、基金或加密貨幣。")
                    } actions: {
                        Button(locale.ratiocinatorUsesEnglish ? "Record Trade" : "記錄交易") { showAddTrade = true }
                            .buttonStyle(.borderedProminent)
                            .tint(accent)
                    }
                } else {
                    List {
                        summarySection
                        Section(locale.ratiocinatorUsesEnglish ? "Holdings" : "持倉") {
                            ForEach(vm.summaries) { summary in
                                Button { detailTarget = summary.holding } label: { row(summary) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("投資")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showTradeLog = true } label: { Image(systemName: "list.bullet.rectangle") }
                        .disabled(vm.summaries.isEmpty)
                        .accessibilityLabel(Text(locale.ratiocinatorUsesEnglish ? "Trade log" : "交易紀錄"))
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button { showTradeJournal = true } label: { Image(systemName: "book.closed") }
                        .accessibilityLabel(Text(locale.ratiocinatorUsesEnglish ? "Trade journal" : "交易日誌"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if vm.isRefreshing {
                        ProgressView()
                    } else {
                        Button { Task { await vm.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                            .disabled(vm.summaries.isEmpty)
                            .accessibilityLabel(Text(locale.ratiocinatorUsesEnglish ? "Refresh prices" : "更新報價"))
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAddTrade = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel(Text(locale.ratiocinatorUsesEnglish ? "Record trade" : "記錄交易"))
                }
            }
            .task {
                await vm.load()
                await vm.refresh()   // auto-pull live prices on open
            }
            .refreshable { await vm.refresh() }
            .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorInvestmentsChanged)) { _ in
                Task { await vm.load() }
            }
            .sheet(isPresented: $showAddTrade) {
                AddTradeView { Task { await vm.load() } }
            }
            .sheet(isPresented: $showTradeLog) {
                NavigationStack { TradeLogView() }
            }
            .sheet(isPresented: $showTradeJournal) {
                TradeJournalListView()
            }
            .sheet(item: $detailTarget) { holding in
                NavigationStack { HoldingDetailView(holding: holding) }
            }
        }
    }

    @ViewBuilder
    private var summarySection: some View {
        Section {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                Text(locale.ratiocinatorUsesEnglish ? "Market Value" : "總市值")
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Text(vm.totals.marketValue.twdString(locale: locale))
                    .font(DesignTokens.Typography.amountHero(size: 30))
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                HStack(spacing: DesignTokens.Spacing.md) {
                    pnlMetric(title: locale.ratiocinatorUsesEnglish ? "Unrealized" : "未實現損益", value: vm.totals.unrealizedPnL)
                    pnlMetric(title: locale.ratiocinatorUsesEnglish ? "Realized" : "已實現損益", value: vm.totals.realizedPnL)
                }
                if hasForeign {
                    Text(locale.ratiocinatorUsesEnglish ? "Totals in TWD; foreign holdings converted at current FX."
                                                   : "總額為台幣；外幣持倉以即時匯率換算。")
                        .font(.caption2)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, DesignTokens.Spacing.xs)
        }
    }

    private func pnlMetric(title: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(DesignTokens.Color.textSecondary)
            Text(signedTWD(value))
                .font(DesignTokens.Typography.amountInline())
                .foregroundStyle(pnlColor(value))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ s: InvestmentService.HoldingSummary) -> some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
            ZStack {
                Circle().fill(accent.opacity(0.15)).frame(width: 40, height: 40)
                Image(systemName: s.holding.assetType.sfSymbol).foregroundStyle(accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(s.holding.name).font(.subheadline.weight(.medium))
                Text("\(s.holding.symbol) · \(formatQty(s.stats.quantity)) \(locale.ratiocinatorUsesEnglish ? "shares" : "股")")
                    .font(.caption).foregroundStyle(DesignTokens.Color.textSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(s.stats.marketValue.money(s.holding.currency, locale: locale))
                    .font(DesignTokens.Typography.amountInline())
                Text("\(signedMoney(s.stats.unrealizedPnL, s.holding.currency)) (\(percent(s.stats.unrealizedReturn)))")
                    .font(.caption2)
                    .foregroundStyle(pnlColor(s.stats.unrealizedPnL))
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Formatting helpers

    private var hasForeign: Bool {
        vm.summaries.contains { let c = $0.holding.currency; return !c.isEmpty && c != "TWD" }
    }

    private func pnlColor(_ v: Double) -> Color {
        if abs(v) < 0.005 { return DesignTokens.Color.textSecondary }
        return v > 0 ? DesignTokens.Color.income : DesignTokens.Color.expense
    }

    private func signedTWD(_ v: Double) -> String {
        (v > 0 ? "+" : v < 0 ? "−" : "") + abs(v).twdString(locale: locale)
    }

    private func signedMoney(_ v: Double, _ currency: String) -> String {
        (v > 0 ? "+" : v < 0 ? "−" : "") + abs(v).money(currency, locale: locale)
    }

    private func percent(_ frac: Double) -> String {
        (frac >= 0 ? "+" : "−") + String(format: "%.1f%%", abs(frac) * 100)
    }

    private func formatQty(_ q: Double) -> String {
        q.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(q)) : String(format: "%.4g", q)
    }
}
