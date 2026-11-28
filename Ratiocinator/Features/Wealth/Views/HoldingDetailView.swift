import SwiftUI

/// A single holding: derived stats, an editable manual current price, and its
/// trade history.
struct HoldingDetailView: View {
    @Environment(\.locale) private var locale
    @Environment(\.moduleAccent) private var accent

    let holding: Holding

    @State private var trades: [InvestmentTrade] = []
    @State private var currentPrice: Double = 0
    @State private var didInitPrice = false
    @State private var showAddTrade = false
    @State private var error: String?

    private let holdingRepo = HoldingRepository()
    private let tradeRepo = InvestmentTradeRepository()

    private var stats: HoldingStats {
        HoldingStats.compute(trades: trades, currentPrice: currentPrice)
    }

    var body: some View {
        List {
            statsSection
            priceSection
            tradesSection
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .navigationTitle(holding.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAddTrade = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel(Text(locale.ratiocinatorUsesEnglish ? "Record trade" : "記錄交易"))
            }
        }
        .task { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorInvestmentsChanged)) { _ in
            Task { await load() }
        }
        .sheet(isPresented: $showAddTrade) {
            AddTradeView(presetHolding: holding) { Task { await load() } }
        }
    }

    private var statsSection: some View {
        Section {
            statRow(locale.ratiocinatorUsesEnglish ? "Quantity" : "持有數量", value: formatQty(stats.quantity))
            statRow(locale.ratiocinatorUsesEnglish ? "Avg cost" : "平均成本", value: stats.averageCost.money(holding.currency, locale: locale))
            statRow(locale.ratiocinatorUsesEnglish ? "Cost basis" : "投入成本", value: stats.costBasis.money(holding.currency, locale: locale))
            statRow(locale.ratiocinatorUsesEnglish ? "Market value" : "市值", value: stats.marketValue.money(holding.currency, locale: locale))
            statRow(locale.ratiocinatorUsesEnglish ? "Unrealized" : "未實現損益", value: signedTWD(stats.unrealizedPnL), color: pnlColor(stats.unrealizedPnL))
            statRow(locale.ratiocinatorUsesEnglish ? "Realized" : "已實現損益", value: signedTWD(stats.realizedPnL), color: pnlColor(stats.realizedPnL))
        } header: {
            Text("\(holding.symbol) · \(holding.assetType.displayName(locale: locale))")
        }
    }

    private var priceSection: some View {
        Section {
            HStack {
                TextField("0", value: $currentPrice, format: .number)
                    .keyboardType(.decimalPad)
                Button { Task { await fetchLivePrice() } } label: {
                    Image(systemName: "arrow.down.circle")
                }
                .buttonStyle(.bordered)
                .tint(accent)
                .accessibilityLabel(Text(locale.ratiocinatorUsesEnglish ? "Fetch live price" : "抓取現價"))
                Button(locale.ratiocinatorUsesEnglish ? "Save" : "更新") {
                    Task { await updatePrice() }
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
            }
        } header: {
            Text(locale.ratiocinatorUsesEnglish ? "Current Price" : "現價")
        } footer: {
            Text(locale.ratiocinatorUsesEnglish ? "Tap ↓ to fetch the live price, or type it manually."
                                           : "點 ↓ 抓取即時報價，或手動輸入。")
        }
    }

    private var tradesSection: some View {
        Section(locale.ratiocinatorUsesEnglish ? "Trades" : "交易紀錄") {
            if trades.isEmpty {
                Text(locale.ratiocinatorUsesEnglish ? "No trades yet" : "尚無交易")
                    .font(.subheadline).foregroundStyle(DesignTokens.Color.textSecondary)
            } else {
                ForEach(trades) { trade in
                    tradeRow(trade)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                Task { await delete(trade.id) }
                                HapticFeedback.warning.play()
                            } label: { Label(locale.ratiocinatorUsesEnglish ? "Delete" : "刪除", systemImage: "trash") }
                        }
                }
            }
        }
    }

    private func tradeRow(_ trade: InvestmentTrade) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(trade.side.displayName(locale: locale))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(trade.side == .buy ? DesignTokens.Color.income : DesignTokens.Color.expense)
                Text("\(formatQty(trade.quantity)) × \(trade.price.money(holding.currency, locale: locale))")
                    .font(.caption).foregroundStyle(DesignTokens.Color.textSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(trade.cashFlow.money(holding.currency, locale: locale))
                    .font(DesignTokens.Typography.amountInline(size: 14))
                Text(trade.tradeDate.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption2).foregroundStyle(DesignTokens.Color.textTertiary)
            }
        }
    }

    private func statRow(_ label: String, value: String, color: Color? = nil) -> some View {
        HStack {
            Text(label).foregroundStyle(DesignTokens.Color.textSecondary)
            Spacer()
            Text(value).font(DesignTokens.Typography.amountInline(size: 15))
                .foregroundStyle(color ?? DesignTokens.Color.textPrimary)
        }
    }

    // MARK: - Actions

    private func load() async {
        do {
            trades = try await tradeRepo.findForHolding(holding.id)
            // Initialise the editable price once; don't clobber an in-progress
            // edit when a reload fires (e.g. after recording a trade).
            if !didInitPrice, let fresh = try await holdingRepo.findById(holding.id) {
                currentPrice = fresh.currentPrice
                didInitPrice = true
            }
        } catch { self.error = error.localizedDescription }
    }

    private func updatePrice() async {
        do {
            try await holdingRepo.updatePrice(holding.id, currentPrice: currentPrice)
            HapticFeedback.success.play()
        } catch { self.error = error.localizedDescription }
    }

    private func fetchLivePrice() async {
        if let quote = try? await QuoteService.shared.fetchPrice(symbol: holding.symbol), quote.price > 0 {
            currentPrice = quote.price
            await updatePrice()
        }
    }

    private func delete(_ id: String) async {
        do {
            try await tradeRepo.delete(id)
            await load()
        } catch { self.error = error.localizedDescription }
    }

    // MARK: - Formatting

    private func pnlColor(_ v: Double) -> Color {
        if abs(v) < 0.005 { return DesignTokens.Color.textSecondary }
        return v > 0 ? DesignTokens.Color.income : DesignTokens.Color.expense
    }
    private func signedTWD(_ v: Double) -> String {
        (v > 0 ? "+" : v < 0 ? "−" : "") + abs(v).money(holding.currency, locale: locale)
    }
    private func formatQty(_ q: Double) -> String {
        q.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(q)) : String(format: "%.4g", q)
    }
}
