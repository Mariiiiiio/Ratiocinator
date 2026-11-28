import XCTest
@testable import Countin

/// Exercises the exact save path the 投資 page's "+" (AddTradeView) runs:
/// recordTradeForNewHolding for a new instrument, recordTrade for an existing one.
final class InvestmentServiceTests: XCTestCase {

    private func service(_ db: DatabaseManager) -> InvestmentService {
        InvestmentService(holdingRepo: HoldingRepository(db: db),
                          tradeRepo: InvestmentTradeRepository(db: db))
    }

    func test_addTrade_newInstrument_createsHoldingAndShows() async throws {
        let db = try DatabaseManager.makeInMemory()
        let svc = service(db)

        // What AddTradeView.save() calls for a brand-new instrument.
        try await svc.recordTradeForNewHolding(
            symbol: "2330", name: "台積電", assetType: .stock, currency: "TWD",
            side: .buy, quantity: 10, price: 1_000, fee: 0)

        let summaries = try await svc.holdingsWithStats()
        XCTAssertEqual(summaries.count, 1)
        let s = try XCTUnwrap(summaries.first)
        XCTAssertEqual(s.holding.symbol, "2330")
        XCTAssertEqual(s.holding.name, "台積電")
        XCTAssertEqual(s.holding.currency, "TWD")
        XCTAssertEqual(s.stats.quantity, 10)
        XCTAssertEqual(s.stats.costBasis, 10_000)
    }

    func test_addTrade_existingHolding_accumulates() async throws {
        let db = try DatabaseManager.makeInMemory()
        let holdingRepo = HoldingRepository(db: db)
        let svc = InvestmentService(holdingRepo: holdingRepo,
                                    tradeRepo: InvestmentTradeRepository(db: db))

        try await svc.recordTradeForNewHolding(
            symbol: "VOO", name: "Vanguard S&P 500", assetType: .etf, currency: "USD",
            side: .buy, quantity: 2, price: 400, fee: 1)
        let found = try await holdingRepo.findBySymbol("VOO")
        let holding = try XCTUnwrap(found)

        // What AddTradeView.save() calls when an existing instrument is picked.
        try await svc.recordTrade(holdingId: holding.id, side: .buy, quantity: 3, price: 410, fee: 1)

        let summaries = try await svc.holdingsWithStats()
        XCTAssertEqual(summaries.count, 1)
        XCTAssertEqual(summaries[0].stats.quantity, 5)
    }
}
