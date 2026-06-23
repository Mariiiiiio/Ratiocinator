import SwiftUI

/// A single holding: derived stats, an editable manual current price, and its
/// trade history.
struct HoldingDetailView: View {
    @Environment(\.locale) private var locale
    @Environment(\.moduleAccent) private var accent

    let holding: Holding

    @State private var trades: [InvestmentTrade] = []
    @State private var currentPrice: Double = 0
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
            }
        }
        .task { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .countinInvestmentsChanged)) { _ in
            Task { await load() }
        }
        .sheet(isPresented: $showAddTrade) {
            AddTradeView(presetHolding: holding) { Task { await load() } }
        }
    }

    private var statsSection: some View {
        Section {
            statRow(locale.countinUsesEnglish ? "Quantity" : "持有數量", value: formatQty(stats.quantity))
            statRow(locale.countinUsesEnglish ? "Avg cost" : "平均成本", value: stats.averageCost.twdString(locale: locale))
            statRow(locale.countinUsesEnglish ? "Cost basis" : "投入成本", value: stats.costBasis.twdString(locale: locale))
            statRow(locale.countinUsesEnglish ? "Market value" : "市值", value: stats.marketValue.twdString(locale: locale))
            statRow(locale.countinUsesEnglish ? "Unrealized" : "未實現損益", value: signedTWD(stats.unrealizedPnL), color: pnlColor(stats.unrealizedPnL))
            statRow(locale.countinUsesEnglish ? "Realized" : "已實現損益", value: signedTWD(stats.realizedPnL), color: pnlColor(stats.realizedPnL))
        } header: {
            Text("\(holding.symbol) · \(holding.assetType.displayName(locale: locale))")
        }
    }

    private var priceSection: some View {
        Section(locale.countinUsesEnglish ? "Current Price (manual)" : "現價（手動更新）") {
            HStack {
                TextField("0", value: $currentPrice, format: .number)
                    .keyboardType(.decimalPad)
                Button(locale.countinUsesEnglish ? "Update" : "更新") {
                    Task { await updatePrice() }
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
            }
        }
    }

    private var tradesSection: some View {
        Section(locale.countinUsesEnglish ? "Trades" : "交易紀錄") {
            if trades.isEmpty {
                Text(locale.countinUsesEnglish ? "No trades yet" : "尚無交易")
                    .font(.subheadline).foregroundStyle(DesignTokens.Color.textSecondary)
            } else {
                ForEach(trades) { trade in
                    tradeRow(trade)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                Task { await delete(trade.id) }
                                HapticFeedback.warning.play()
                            } label: { Label(locale.countinUsesEnglish ? "Delete" : "刪除", systemImage: "trash") }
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
                Text("\(formatQty(trade.quantity)) × \(trade.price.twdString(locale: locale))")
                    .font(.caption).foregroundStyle(DesignTokens.Color.textSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(trade.cashFlow.twdString(locale: locale))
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
        currentPrice = currentPrice == 0 ? holding.currentPrice : currentPrice
        do {
            trades = try await tradeRepo.findForHolding(holding.id)
            if let fresh = try await holdingRepo.findById(holding.id) {
                currentPrice = fresh.currentPrice
            }
        } catch { self.error = error.localizedDescription }
    }

    private func updatePrice() async {
        do {
            try await holdingRepo.updatePrice(holding.id, currentPrice: currentPrice)
            HapticFeedback.success.play()
        } catch { self.error = error.localizedDescription }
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
        (v > 0 ? "+" : v < 0 ? "−" : "") + abs(v).twdString(locale: locale)
    }
    private func formatQty(_ q: Double) -> String {
        q.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(q)) : String(format: "%.4g", q)
    }
}
