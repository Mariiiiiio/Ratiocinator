import XCTest
@testable import Countin

final class QuoteServiceTests: XCTestCase {

    func test_parsePrice_extractsRegularMarketPrice() throws {
        let json = """
        {"chart":{"result":[{"meta":{"currency":"TWD","symbol":"2330.TW","regularMarketPrice":950.0}}],"error":null}}
        """.data(using: .utf8)!
        let quote = try QuoteService.parsePrice(from: json, fallbackSymbol: "2330.TW")
        XCTAssertEqual(quote.symbol, "2330.TW")
        XCTAssertEqual(quote.price, 950.0)
        XCTAssertEqual(quote.currency, "TWD")
    }

    func test_parsePrice_throwsWhenNoResult() {
        let json = #"{"chart":{"result":null,"error":{"code":"Not Found"}}}"#.data(using: .utf8)!
        XCTAssertThrowsError(try QuoteService.parsePrice(from: json, fallbackSymbol: "BOGUS"))
    }

    func test_parseSearch_mapsSymbolsAndAssetTypes() {
        let json = """
        {"quotes":[
          {"symbol":"AAPL","shortname":"Apple Inc.","quoteType":"EQUITY","exchange":"NMS"},
          {"symbol":"0050.TW","longname":"Yuanta Taiwan Top 50 ETF","quoteType":"ETF","exchange":"TAI"},
          {"symbol":"BTC-USD","shortname":"Bitcoin USD","quoteType":"CRYPTOCURRENCY","exchange":"CCC"},
          {"shortname":"missing symbol"}
        ]}
        """.data(using: .utf8)!
        let results = QuoteService.parseSearch(from: json)
        XCTAssertEqual(results.count, 3)   // the symbol-less entry is dropped
        XCTAssertEqual(results[0].symbol, "AAPL")
        XCTAssertEqual(results[0].assetType, .stock)
        XCTAssertEqual(results[1].assetType, .etf)
        XCTAssertEqual(results[1].name, "Yuanta Taiwan Top 50 ETF")
        XCTAssertEqual(results[2].assetType, .crypto)
    }

    func test_money_formatsByCurrency() {
        let twd = Double(2_515).money("TWD", locale: Locale(identifier: "en"))
        XCTAssertTrue(twd.contains("NT$"))
        let usd = Double(297.01).money("USD", locale: Locale(identifier: "en"))
        XCTAssertTrue(usd.contains("$"))
        XCTAssertTrue(usd.contains("297"))
        // empty currency falls back to TWD
        XCTAssertTrue(Double(100).money("", locale: Locale(identifier: "en")).contains("NT$"))
    }

    func test_assetTypeMapping() {
        XCTAssertEqual(QuoteService.assetType(from: "MUTUALFUND"), .fund)
        XCTAssertEqual(QuoteService.assetType(from: "equity"), .stock)
        XCTAssertEqual(QuoteService.assetType(from: nil), .other)
        XCTAssertEqual(QuoteService.assetType(from: "FUTURE"), .other)
    }
}
