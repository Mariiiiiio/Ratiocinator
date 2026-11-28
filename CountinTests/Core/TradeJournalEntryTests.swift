import XCTest
@testable import Countin

final class TradeJournalEntryTests: XCTestCase {

    // 100 進場、90 止損（風險 10）、120 目標（回報 20）→ 1:2
    func test_riskRewardRatio_basic() {
        let ratio = TradeJournalEntry.riskRewardRatio(entry: 100, stop: 90, target: 120)
        XCTAssertEqual(ratio, 2.0)
    }

    func test_riskRewardRatio_zeroRisk_returnsNil() {
        XCTAssertNil(TradeJournalEntry.riskRewardRatio(entry: 100, stop: 100, target: 120))
    }

    // 最大虧損 5000 元 ÷ 每股風險 10 元 = 500 股
    func test_suggestedPositionSize_basic() {
        let size = TradeJournalEntry.suggestedPositionSize(maxLossAmount: 5_000, entry: 100, stop: 90)
        XCTAssertEqual(size, 500)
    }

    func test_suggestedPositionSize_zeroRisk_returnsNil() {
        XCTAssertNil(TradeJournalEntry.suggestedPositionSize(maxLossAmount: 5_000, entry: 100, stop: 100))
    }

    func test_entry_computesRatiosAndPositionSize() {
        let entry = TradeJournalEntry(
            symbol: "2330", name: "台積電", entryPrice: 100,
            stopLoss: 90, target1: 120, target2: 140, maxLossAmount: 5_000
        )
        XCTAssertEqual(entry.riskRewardRatio1, 2.0)
        XCTAssertEqual(entry.riskRewardRatio2, 4.0)
        XCTAssertEqual(entry.suggestedPositionSize, 500)
    }

    func test_entry_missingFields_computesNil() {
        let entry = TradeJournalEntry(symbol: "2330", name: "台積電", entryPrice: 100)
        XCTAssertNil(entry.riskRewardRatio1)
        XCTAssertNil(entry.suggestedPositionSize)
    }

    func test_closingOut_setsPostExitFieldsAndClosedAt() {
        let entry = TradeJournalEntry(symbol: "2330", name: "台積電", entryPrice: 100)
        XCTAssertFalse(entry.isClosed)

        let closed = entry.closingOut(
            result: .profit, followedPlan: true, emotion: .calm, lessonsLearned: "耐心等待目標價")

        XCTAssertTrue(closed.isClosed)
        XCTAssertEqual(closed.result, .profit)
        XCTAssertEqual(closed.followedPlan, true)
        XCTAssertEqual(closed.emotion, .calm)
        XCTAssertEqual(closed.lessonsLearned, "耐心等待目標價")
        XCTAssertNotNil(closed.closedAt)
    }
}
