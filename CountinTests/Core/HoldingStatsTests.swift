import XCTest
@testable import Countin

final class HoldingStatsTests: XCTestCase {

    private func trade(_ side: InvestmentTrade.Side, _ qty: Double, _ price: Double,
                       fee: Double = 0, day: Int = 1) -> InvestmentTrade {
        let date = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: day)) ?? Date()
        return InvestmentTrade(holdingId: "h1", side: side, quantity: qty, price: price, fee: fee, tradeDate: date)
    }

    func test_singleBuy_costAndUnrealized() {
        let s = HoldingStats.compute(trades: [trade(.buy, 10, 100)], currentPrice: 120)
        XCTAssertEqual(s.quantity, 10)
        XCTAssertEqual(s.costBasis, 1_000)
        XCTAssertEqual(s.averageCost, 100)
        XCTAssertEqual(s.marketValue, 1_200)
        XCTAssertEqual(s.unrealizedPnL, 200)
        XCTAssertEqual(s.realizedPnL, 0)
    }

    func test_buyWithFee_raisesCostBasis() {
        let s = HoldingStats.compute(trades: [trade(.buy, 10, 100, fee: 20)], currentPrice: 100)
        XCTAssertEqual(s.costBasis, 1_020)
        XCTAssertEqual(s.averageCost, 102)
        XCTAssertEqual(s.unrealizedPnL, -20)   // market 1000 − cost 1020
    }

    func test_averageCostAcrossTwoBuys() {
        let s = HoldingStats.compute(trades: [trade(.buy, 10, 100, day: 1), trade(.buy, 10, 200, day: 2)], currentPrice: 200)
        XCTAssertEqual(s.quantity, 20)
        XCTAssertEqual(s.averageCost, 150)
        XCTAssertEqual(s.costBasis, 3_000)
    }

    func test_partialSell_realizesProfit_byAverageCost() {
        let s = HoldingStats.compute(trades: [trade(.buy, 10, 100, day: 1), trade(.sell, 5, 150, day: 2)], currentPrice: 150)
        XCTAssertEqual(s.quantity, 5)
        XCTAssertEqual(s.costBasis, 500)
        XCTAssertEqual(s.realizedPnL, 250)     // 5 × (150 − 100)
        XCTAssertEqual(s.marketValue, 750)
        XCTAssertEqual(s.unrealizedPnL, 250)
    }

    func test_sellAll_zeroesPosition() {
        let s = HoldingStats.compute(trades: [trade(.buy, 10, 100, day: 1), trade(.sell, 10, 130, day: 2)], currentPrice: 130)
        XCTAssertEqual(s.quantity, 0)
        XCTAssertEqual(s.costBasis, 0)
        XCTAssertEqual(s.realizedPnL, 300)
        XCTAssertEqual(s.unrealizedPnL, 0)
    }

    // Selling more than held must clamp to the held quantity — no phantom
    // shares inflating realized P&L, no negative cost basis.
    func test_sellMoreThanHeld_clampsToHeld() {
        let s = HoldingStats.compute(trades: [trade(.buy, 10, 100, day: 1), trade(.sell, 15, 150, day: 2)], currentPrice: 150)
        XCTAssertEqual(s.quantity, 0)
        XCTAssertEqual(s.costBasis, 0)
        XCTAssertEqual(s.realizedPnL, 500)   // only the 10 real shares: 10×(150−100)
    }

    // A sub-100-satoshi crypto balance must NOT be erased by the residue guard.
    func test_tinyCryptoBalance_survives() {
        let s = HoldingStats.compute(trades: [trade(.buy, 0.00000005, 60000)], currentPrice: 60000)
        XCTAssertEqual(s.quantity, 0.00000005, accuracy: 1e-12)
        XCTAssertGreaterThan(s.marketValue, 0)
    }

    // Trades must be applied in date order even if passed out of order.
    func test_tradesAppliedInDateOrder() {
        let s = HoldingStats.compute(trades: [trade(.sell, 5, 150, day: 2), trade(.buy, 10, 100, day: 1)], currentPrice: 100)
        XCTAssertEqual(s.quantity, 5)
        XCTAssertEqual(s.realizedPnL, 250)
    }
}
