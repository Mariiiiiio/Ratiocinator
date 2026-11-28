import SwiftUI

/// 投資交易紀錄 — all trades across holdings, filterable by asset type.
struct TradeLogView: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    @State private var trades: [InvestmentTrade] = []
    @State private var holdingsById: [String: Holding] = [:]
    @State private var filterType: Holding.AssetType?
    @State private var error: String?

    private let tradeRepo = InvestmentTradeRepository()
    private let holdingRepo = HoldingRepository()

    private var filtered: [InvestmentTrade] {
        guard let ft = filterType else { return trades }
        return trades.filter { holdingsById[$0.holdingId]?.assetType == ft }
    }

    var body: some View {
        Group {
            if trades.isEmpty {
                ContentUnavailableView(
                    locale.ratiocinatorUsesEnglish ? "No Trades" : "尚無交易",
                    systemImage: "list.bullet.rectangle"
                )
            } else if filtered.isEmpty {
                ContentUnavailableView {
                    Label(locale.ratiocinatorUsesEnglish ? "No Matches" : "沒有符合的交易", systemImage: "line.3.horizontal.decrease.circle")
                } description: {
                    Text(locale.ratiocinatorUsesEnglish ? "No trades of this type." : "沒有這個類型的交易。")
                } actions: {
                    Button(locale.ratiocinatorUsesEnglish ? "Show All" : "顯示全部") { filterType = nil }
                }
            } else {
                List {
                    ForEach(filtered) { trade in
                        row(trade)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
        .navigationTitle("投資交易紀錄")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { filterMenu }
            ToolbarItem(placement: .topBarLeading) {
                Button(locale.ratiocinatorUsesEnglish ? "Done" : "完成") { dismiss() }
            }
        }
        .task { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .ratiocinatorInvestmentsChanged)) { _ in
            Task { await load() }
        }
    }

    private var filterMenu: some View {
        Menu {
            Button {
                filterType = nil
            } label: {
                Label(locale.ratiocinatorUsesEnglish ? "All Types" : "全部類型", systemImage: filterType == nil ? "checkmark" : "")
            }
            ForEach(Holding.AssetType.allCases) { type in
                Button {
                    filterType = type
                } label: {
                    Label(type.displayName(locale: locale), systemImage: filterType == type ? "checkmark" : "")
                }
            }
        } label: {
            Image(systemName: filterType == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel(Text(locale.ratiocinatorUsesEnglish ? "Filter" : "篩選"))
    }

    private func row(_ trade: InvestmentTrade) -> some View {
        let holding = holdingsById[trade.holdingId]
        let cur = holding?.currency ?? "TWD"
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(holding?.name ?? trade.holdingId)
                    .font(.subheadline.weight(.medium))
                HStack(spacing: 4) {
                    Text(trade.side.displayName(locale: locale))
                        .foregroundStyle(trade.side == .buy ? DesignTokens.Color.income : DesignTokens.Color.expense)
                    Text("· \(formatQty(trade.quantity)) × \(trade.price.money(cur, locale: locale))")
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                }
                .font(.caption)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(trade.cashFlow.money(cur, locale: locale))
                    .font(DesignTokens.Typography.amountInline(size: 14))
                Text(trade.tradeDate.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption2).foregroundStyle(DesignTokens.Color.textTertiary)
            }
        }
        .padding(.vertical, 2)
    }

    private func load() async {
        do {
            async let t = tradeRepo.findAll()
            async let h = holdingRepo.findAll()
            let (loadedTrades, holdings) = try await (t, h)
            trades = loadedTrades
            holdingsById = Dictionary(uniqueKeysWithValues: holdings.map { ($0.id, $0) })
        } catch { self.error = error.localizedDescription }
    }

    private func formatQty(_ q: Double) -> String {
        q.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(q)) : String(format: "%.4g", q)
    }
}
