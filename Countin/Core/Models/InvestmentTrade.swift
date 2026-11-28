import Foundation
@preconcurrency import GRDB

/// A single buy or sell of a `Holding`. The source of truth for positions —
/// quantity, cost basis and realized/unrealized P&L are folded from these.
struct InvestmentTrade: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "investmentTrades"

    enum Side: String, Codable, Sendable, CaseIterable, Identifiable {
        case buy
        case sell
        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .buy:  return "買入"
            case .sell: return "賣出"
            }
        }
    }

    var id: String
    var holdingId: String
    var side: Side
    var quantity: Double
    var price: Double
    var fee: Double
    var tradeDate: Date
    var note: String?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        holdingId: String,
        side: Side,
        quantity: Double,
        price: Double,
        fee: Double = 0,
        tradeDate: Date = Date(),
        note: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.holdingId = holdingId
        self.side = side
        self.quantity = quantity
        self.price = price
        self.fee = fee
        self.tradeDate = tradeDate
        self.note = note
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Cash that left (buy) or arrived (sell) for this trade, fees included.
    var cashFlow: Double {
        switch side {
        case .buy:  return quantity * price + fee
        case .sell: return quantity * price - fee
        }
    }
}

extension Holding {
    static let trades = hasMany(InvestmentTrade.self)
}

extension InvestmentTrade {
    static let holding = belongsTo(Holding.self)
}
