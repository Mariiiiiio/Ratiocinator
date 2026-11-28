import Foundation

/// Derived position statistics for a holding, computed from its trade history
/// using the **average-cost** method (standard for TW retail). Pure + testable.
struct HoldingStats: Sendable, Equatable {
    var quantity: Double       // 持有數量
    var costBasis: Double      // 剩餘投入成本（含手續費）
    var averageCost: Double    // 平均成本
    var marketValue: Double    // 市值 = 數量 × 現價
    var unrealizedPnL: Double  // 未實現損益 = 市值 − 成本
    var realizedPnL: Double    // 已實現損益（累積）

    /// Unrealized return on remaining cost, as a fraction (0.1 = +10%).
    var unrealizedReturn: Double { costBasis > 0 ? unrealizedPnL / costBasis : 0 }

    static func compute(trades: [InvestmentTrade], currentPrice: Double) -> HoldingStats {
        let sorted = trades.sorted { $0.tradeDate < $1.tradeDate }
        var qty = 0.0
        var cost = 0.0
        var realized = 0.0

        for t in sorted {
            switch t.side {
            case .buy:
                cost += t.quantity * t.price + t.fee
                qty += t.quantity
            case .sell:
                // Can't sell more than held — clamp so phantom shares don't
                // inflate realized P&L or drive cost/qty negative.
                let sellQty = min(t.quantity, qty)
                guard sellQty > 0 else { continue }
                let avg = qty > 0 ? cost / qty : 0
                let proceeds = sellQty * t.price - t.fee
                let costRemoved = avg * sellQty
                realized += proceeds - costRemoved
                cost -= costRemoved
                qty -= sellQty
            }
        }
        // Absorb float residue from net-zero sells, but keep real tiny (e.g.
        // satoshi-scale) balances — threshold well below the smallest unit.
        if qty <= 0.000000001 { qty = 0; cost = 0 }
        let avg = qty > 0 ? cost / qty : 0
        let marketValue = qty * currentPrice
        return HoldingStats(
            quantity: qty,
            costBasis: cost,
            averageCost: avg,
            marketValue: marketValue,
            unrealizedPnL: marketValue - cost,
            realizedPnL: realized
        )
    }
}

/// Domain logic for the 投資 feature: holdings with derived stats, portfolio
/// totals, and recording trades (creating the holding on first buy).
final class InvestmentService: @unchecked Sendable {
    static let shared = InvestmentService()

    private let holdingRepo: HoldingRepository
    private let tradeRepo: InvestmentTradeRepository

    init(holdingRepo: HoldingRepository = HoldingRepository(),
         tradeRepo: InvestmentTradeRepository = InvestmentTradeRepository()) {
        self.holdingRepo = holdingRepo
        self.tradeRepo = tradeRepo
    }

    struct HoldingSummary: Identifiable, Sendable {
        let holding: Holding
        let stats: HoldingStats
        var id: String { holding.id }
    }

    struct PortfolioTotals: Sendable {
        var marketValue: Double = 0
        var costBasis: Double = 0
        var unrealizedPnL: Double = 0
        var realizedPnL: Double = 0
    }

    /// All holdings with derived stats, sorted by market value (largest first).
    func holdingsWithStats() async throws -> [HoldingSummary] {
        let holdings = try await holdingRepo.findAll()
        guard !holdings.isEmpty else { return [] }
        let trades = try await tradeRepo.findAll()
        let byHolding = Dictionary(grouping: trades) { $0.holdingId }
        return holdings
            .map { HoldingSummary(holding: $0, stats: HoldingStats.compute(trades: byHolding[$0.id] ?? [], currentPrice: $0.currentPrice)) }
            .sorted { $0.stats.marketValue > $1.stats.marketValue }
    }

    func totals(_ summaries: [HoldingSummary]) -> PortfolioTotals {
        summaries.reduce(into: PortfolioTotals()) { acc, s in
            acc.marketValue += s.stats.marketValue
            acc.costBasis += s.stats.costBasis
            acc.unrealizedPnL += s.stats.unrealizedPnL
            acc.realizedPnL += s.stats.realizedPnL
        }
    }

    /// Portfolio totals converted to TWD via current FX (each holding's stats
    /// are in its native currency). TWD-only portfolios make no network calls.
    func totalsTWD(_ summaries: [HoldingSummary]) async -> PortfolioTotals {
        let currencies = Set(summaries.map { $0.holding.currency })
        var rates: [String: Double] = [:]
        for c in currencies { rates[c] = await QuoteService.shared.rateToTWD(c) }
        return summaries.reduce(into: PortfolioTotals()) { acc, s in
            let r = rates[s.holding.currency] ?? 1
            acc.marketValue += s.stats.marketValue * r
            acc.costBasis += s.stats.costBasis * r
            acc.unrealizedPnL += s.stats.unrealizedPnL * r
            acc.realizedPnL += s.stats.realizedPnL * r
        }
    }

    /// Portfolio totals in the user's home currency. Reuses the →TWD rates:
    /// value_home = value_twd / (1 home in TWD).
    /// // ponytail: home == TWD → rate 1, returns the TWD totals unchanged.
    func totalsInHomeCurrency(_ summaries: [HoldingSummary]) async -> PortfolioTotals {
        let twd = await totalsTWD(summaries)
        let homeRate = await QuoteService.shared.rateToTWD(AppCurrency.current.code)
        guard homeRate > 0, homeRate != 1 else { return twd }
        return PortfolioTotals(
            marketValue: twd.marketValue / homeRate,
            costBasis: twd.costBasis / homeRate,
            unrealizedPnL: twd.unrealizedPnL / homeRate,
            realizedPnL: twd.realizedPnL / homeRate
        )
    }

    /// Total market value across all holdings in TWD — used by 資產總覽.
    func totalMarketValue() async throws -> Double {
        await totalsTWD(try await holdingsWithStats()).marketValue
    }

    /// Refresh every holding's `currentPrice` from live quotes (best-effort:
    /// failures leave the existing manual price untouched). Returns how many
    /// updated. // ponytail: per-symbol fetch; fine for a personal portfolio's size.
    @discardableResult
    func refreshPrices() async -> Int {
        let holdings = (try? await holdingRepo.findAll()) ?? []
        var updated = 0
        for holding in holdings {
            guard let quote = try? await QuoteService.shared.fetchPrice(symbol: holding.symbol),
                  quote.price > 0 else { continue }
            let currency = quote.currency.isEmpty ? holding.currency : quote.currency
            if (try? await holdingRepo.updateQuote(holding.id, currentPrice: quote.price, currency: currency)) != nil {
                updated += 1
            }
        }
        return updated
    }

    /// Record a trade against an existing holding.
    @discardableResult
    func recordTrade(holdingId: String, side: InvestmentTrade.Side, quantity: Double,
                     price: Double, fee: Double, date: Date = Date(), note: String? = nil) async throws -> InvestmentTrade {
        let trade = InvestmentTrade(holdingId: holdingId, side: side, quantity: quantity,
                                    price: price, fee: fee, tradeDate: date, note: note)
        return try await tradeRepo.create(trade)
    }

    /// Create a new instrument and record its first trade. `currentPrice`
    /// defaults to the trade price so unrealized P&L starts at zero.
    func recordTradeForNewHolding(symbol: String, name: String, assetType: Holding.AssetType,
                                  currency: String = "TWD",
                                  side: InvestmentTrade.Side, quantity: Double, price: Double,
                                  fee: Double, date: Date = Date(), note: String? = nil) async throws {
        let holding = Holding(symbol: symbol, name: name, assetType: assetType, currentPrice: price, currency: currency)
        _ = try await holdingRepo.create(holding)
        _ = try await recordTrade(holdingId: holding.id, side: side, quantity: quantity,
                                  price: price, fee: fee, date: date, note: note)
    }
}
