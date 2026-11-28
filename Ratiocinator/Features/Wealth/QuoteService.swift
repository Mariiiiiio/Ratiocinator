import Foundation

struct Quote: Sendable {
    let symbol: String
    let price: Double
    let currency: String
}

struct SymbolSearchResult: Identifiable, Sendable {
    let symbol: String
    let name: String
    let assetType: Holding.AssetType
    let exchange: String
    var id: String { symbol }
}

/// Read-only market-quote client backed by Yahoo Finance's public endpoints.
/// One provider covers every market the user asked for: 台股 `2330.TW`, 美股
/// `AAPL`, 港股 `0700.HK`, 日股 `7203.T`, 加密貨幣 `BTC-USD`, etc. Sends only the
/// ticker / search string — no personal or financial data leaves the device.
///
/// // ponytail: unofficial API (no SLA). Every caller falls back to the manual
/// price, so an outage just means stale prices, never a broken app. Prices are
/// in each instrument's native currency — no FX conversion yet (TWD assumed in UI).
final class QuoteService: @unchecked Sendable {
    static let shared = QuoteService()

    private let session: URLSession
    init(session: URLSession = .shared) { self.session = session }

    enum QuoteError: Error { case badSymbol, noData }

    func fetchPrice(symbol: String) async throws -> Quote {
        let s = symbol.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty,
              let encoded = s.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(encoded)?interval=1d&range=1d")
        else { throw QuoteError.badSymbol }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")  // Yahoo rejects empty UA
        let (data, _) = try await session.data(for: req)
        return try Self.parsePrice(from: data, fallbackSymbol: s)
    }

    /// FX rate of `code` → TWD (e.g. USD → 31.6). TWD/empty → 1 with no network.
    /// Best-effort + non-throwing: on a fetch failure it falls back to the LAST
    /// SUCCESSFUL rate (persisted) rather than 1.0 — a 1.0 fallback would be a
    /// wrong unit (≈30× understatement for USD), not merely stale.
    /// // ponytail: current rate only, no historical FX; first-ever-offline → 1.
    func rateToTWD(_ code: String) async -> Double {
        let c = code.trimmingCharacters(in: .whitespaces).uppercased()
        guard !c.isEmpty, c != "TWD" else { return 1 }
        let key = "ratiocinator.fx.\(c)"
        if let quote = try? await fetchPrice(symbol: "\(c)TWD=X"), quote.price > 0 {
            UserDefaults.standard.set(quote.price, forKey: key)
            return quote.price
        }
        let cached = UserDefaults.standard.double(forKey: key)
        return cached > 0 ? cached : 1
    }

    func search(_ query: String) async throws -> [SymbolSearchResult] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty,
              let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://query1.finance.yahoo.com/v1/finance/search?q=\(encoded)&quotesCount=10&newsCount=0")
        else { return [] }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await session.data(for: req)
        return Self.parseSearch(from: data)
    }

    // MARK: - Pure parsing (testable without network)

    static func parsePrice(from data: Data, fallbackSymbol: String) throws -> Quote {
        let resp = try JSONDecoder().decode(ChartResponse.self, from: data)
        guard let meta = resp.chart.result?.first?.meta, let price = meta.regularMarketPrice else {
            throw QuoteError.noData
        }
        return Quote(symbol: meta.symbol ?? fallbackSymbol, price: price, currency: meta.currency ?? "")
    }

    static func parseSearch(from data: Data) -> [SymbolSearchResult] {
        guard let resp = try? JSONDecoder().decode(SearchResponse.self, from: data) else { return [] }
        return resp.quotes.compactMap { (q) -> SymbolSearchResult? in
            guard let symbol = q.symbol, !symbol.isEmpty else { return nil }
            return SymbolSearchResult(
                symbol: symbol,
                name: q.shortname ?? q.longname ?? symbol,
                assetType: Self.assetType(from: q.quoteType),
                exchange: q.exchange ?? ""
            )
        }
    }

    static func assetType(from quoteType: String?) -> Holding.AssetType {
        switch quoteType?.uppercased() {
        case "ETF":            return .etf
        case "MUTUALFUND":     return .fund
        case "CRYPTOCURRENCY": return .crypto
        case "EQUITY":         return .stock
        default:               return .other
        }
    }

    // MARK: - JSON shapes

    private struct ChartResponse: Decodable {
        let chart: Chart
        struct Chart: Decodable {
            let result: [Result]?
            struct Result: Decodable {
                let meta: Meta
                struct Meta: Decodable {
                    let currency: String?
                    let symbol: String?
                    let regularMarketPrice: Double?
                }
            }
        }
    }

    private struct SearchResponse: Decodable {
        let quotes: [Q]
        struct Q: Decodable {
            let symbol: String?
            let shortname: String?
            let longname: String?
            let quoteType: String?
            let exchange: String?
        }
    }
}
