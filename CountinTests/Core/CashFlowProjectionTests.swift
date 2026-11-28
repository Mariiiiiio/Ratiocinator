import XCTest
@testable import Countin

/// Pure projection + stress-classification math (no DB).
final class CashFlowProjectionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_750_000_000)  // fixed reference
    private func day(_ n: Int) -> Date { now.addingTimeInterval(Double(n) * 86_400) }

    private func projection(start: Double, _ events: [CashEvent]) -> CashFlowProjection {
        CashFlowProjection(startBalance: start, now: now, horizonDays: 90,
                           events: events.sorted { $0.date < $1.date })
    }

    func test_trough_andWaterLevels() {
        let p = projection(start: 100_000, [
            CashEvent(date: day(5), amount: 20_000, label: "薪資"),
            CashEvent(date: day(40), amount: -50_000, label: "保費"),
        ])
        XCTAssertEqual(p.trough.balance, 70_000, accuracy: 0.5)
        XCTAssertEqual(p.waterLevel(daysAhead: 30), 120_000, accuracy: 0.5)
        XCTAssertEqual(p.waterLevel(daysAhead: 60), 70_000, accuracy: 0.5)
        XCTAssertEqual(p.trough.cause, "保費")
    }

    func test_green_whenComfortablyAboveLine() {
        let p = projection(start: 100_000, [
            CashEvent(date: day(5), amount: 30_000, label: "薪資"),
            CashEvent(date: day(10), amount: -5_000, label: "訂閱"),
        ])
        let a = p.assess(purchase: 10_000, emergencyFund: 20_000)
        XCTAssertEqual(a.level, .green)
        // safe-to-spend = no-purchase trough (100k) − fund (20k). The trough already
        // nets the -5k bill, so it must NOT be subtracted again.
        XCTAssertEqual(a.safeToSpend, 80_000, accuracy: 0.5)
        XCTAssertNil(a.shortfallBelowFund)
    }

    /// Regression: comfortFloor used to double-subtract near-term bills, so a user
    /// with a big upcoming bill saw an understated (sometimes zero) safe-to-spend.
    func test_safeToSpend_doesNotDoubleCountNearTermBills() {
        let p = projection(start: 100_000, [
            CashEvent(date: day(10), amount: -40_000, label: "信用卡"),
        ])
        // trough already reflects the -40k bill (= 60k); spendable above the fund = 40k.
        XCTAssertEqual(p.safeToSpend(emergencyFund: 20_000), 40_000, accuracy: 0.5)
    }

    /// Regression: YELLOW used to be unreachable when no bills fell in the next 30
    /// days (band width = 30-day bills = 0). Now a purchase that eats the cushion
    /// or halves living grades YELLOW even with no scheduled outflows.
    func test_yellow_reachableWithoutNearTermBills() {
        let p = projection(start: 60_000, [])
        let a = p.assess(purchase: 35_000, emergencyFund: 20_000)
        XCTAssertEqual(a.level, .yellow)
    }

    /// Regression: water levels must not flip with the wall-clock hour. A bill
    /// stamped 09:00 exactly 30 days out is included whether the app opens at 6am
    /// or 2pm on the same day.
    func test_waterLevel_dayGranularity_stableAcrossRunHour() {
        let cal = Calendar.current
        let early = cal.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 6))!
        let late = cal.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 14))!
        let billDate = cal.date(byAdding: .day, value: 30, to: cal.startOfDay(for: early))!
            .addingTimeInterval(9 * 3600)   // exactly 30 days out, 09:00
        let events = [CashEvent(date: billDate, amount: -5_000, label: "bill")]
        let pEarly = CashFlowProjection(startBalance: 100_000, now: early, horizonDays: 90, events: events)
        let pLate = CashFlowProjection(startBalance: 100_000, now: late, horizonDays: 90, events: events)
        XCTAssertEqual(pEarly.waterLevel(daysAhead: 30), pLate.waterLevel(daysAhead: 30), accuracy: 0.5)
        XCTAssertEqual(pEarly.waterLevel(daysAhead: 30), 95_000, accuracy: 0.5)
    }

    func test_yellow_whenAboveFundButBelowComfort() {
        let p = projection(start: 60_000, [
            CashEvent(date: day(15), amount: -10_000, label: "訂閱"),
        ])
        // comfortFloor = 20k + 10k = 30k. Trough after buy = 35k − 10k = 25k (≥20k, <30k).
        let a = p.assess(purchase: 25_000, emergencyFund: 20_000)
        XCTAssertEqual(a.level, .yellow)
        XCTAssertNil(a.shortfallBelowFund)
    }

    func test_red_whenTroughDipsBelowEmergencyFund() {
        let p = projection(start: 50_000, [
            CashEvent(date: day(20), amount: -18_000, label: "年度保費"),
        ])
        let a = p.assess(purchase: 32_900, emergencyFund: 20_000)
        XCTAssertEqual(a.level, .red)
        XCTAssertNotNil(a.shortfallBelowFund)
        XCTAssertNotNil(a.firstShortfallDate)
        // trough = (50k − 32.9k) then −18k = −900
        XCTAssertEqual(a.troughBalance, -900, accuracy: 0.5)
    }

    func test_noShortfall_whenAlwaysAboveFund() {
        let p = projection(start: 100_000, [])
        XCTAssertNil(p.firstShortfall(emergencyFund: 10_000))
        XCTAssertEqual(p.safeToSpend(emergencyFund: 10_000), 90_000, accuracy: 0.5)
    }
}

// MARK: - Burn-rate trimming (task: exclude one-off large purchases)

final class TrimmedDailyAverageTests: XCTestCase {

    func testEmptyAndZeroDays() {
        XCTAssertEqual(TransactionRepository.trimmedDailyAverage(amounts: [], days: 60), 0)
        XCTAssertEqual(TransactionRepository.trimmedDailyAverage(amounts: [100], days: 0), 0)
    }

    func testSmallSampleNotTrimmed() {
        // 10 entries — the NT$60k outlier stays (too few samples to call it one).
        let amounts = Array(repeating: 100.0, count: 9) + [60_000]
        let avg = TransactionRepository.trimmedDailyAverage(amounts: amounts, days: 60)
        XCTAssertEqual(avg, (900 + 60_000) / 60, accuracy: 0.01)
    }

    func testLargeOutlierTrimmedAt20Plus() {
        // 39 daily coffees + one NT$60k laptop → laptop (top 5% = 2 entries,
        // ceil(40*0.05)=2) is dropped along with the next largest coffee.
        let amounts = Array(repeating: 100.0, count: 39) + [60_000]
        let avg = TransactionRepository.trimmedDailyAverage(amounts: amounts, days: 60)
        XCTAssertEqual(avg, 3_800 / 60, accuracy: 0.01)   // 38 coffees kept
        XCTAssertLessThan(avg, 100)                        // nowhere near 1,063/day
    }
}
