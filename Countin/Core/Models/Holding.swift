import Foundation
@preconcurrency import GRDB

/// An investable instrument the user holds or tracks (stock / ETF / fund /
/// crypto). Position size, cost basis and P&L are DERIVED from its trades — only
/// the manually-maintained `currentPrice` lives here (no live price feed).
struct Holding: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "holdings"

    enum AssetType: String, Codable, Sendable, CaseIterable, Identifiable {
        case stock
        case etf
        case fund
        case crypto
        case other
        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .stock:  return "股票"
            case .etf:    return "ETF"
            case .fund:   return "基金"
            case .crypto: return "加密貨幣"
            case .other:  return "其他"
            }
        }
        var sfSymbol: String {
            switch self {
            case .stock:  return "building.2"
            case .etf:    return "chart.bar"
            case .fund:   return "chart.pie"
            case .crypto: return "bitcoinsign.circle"
            case .other:  return "square.stack.3d.up"
            }
        }
    }

    var id: String
    var symbol: String      // 代號，e.g. 2330 / VOO / BTC
    var name: String        // 名稱，e.g. 台積電
    var assetType: AssetType
    var currentPrice: Double   // 手動維護的現價
    var currency: String
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        symbol: String,
        name: String,
        assetType: AssetType,
        currentPrice: Double = 0,
        currency: String = "TWD",
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.symbol = symbol
        self.name = name
        self.assetType = assetType
        self.currentPrice = currentPrice
        self.currency = currency
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
