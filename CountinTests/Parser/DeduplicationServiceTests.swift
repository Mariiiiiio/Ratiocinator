import XCTest
@testable import Countin

final class DeduplicationServiceTests: XCTestCase {

    func test_contentHash_sameInputs_sameHash() {
        let hash1 = ParserResult.generateHash(
            bankCode: "esun", amount: 299, date: fixedDate(),
            cardLast4: "1234", merchantName: "APPLE"
        )
        let hash2 = ParserResult.generateHash(
            bankCode: "esun", amount: 299, date: fixedDate(),
            cardLast4: "1234", merchantName: "APPLE"
        )
        XCTAssertEqual(hash1, hash2)
    }

    func test_contentHash_differentAmounts_differentHash() {
        let hash1 = ParserResult.generateHash(
            bankCode: "esun", amount: 299, date: fixedDate(),
            cardLast4: "1234", merchantName: "APPLE"
        )
        let hash2 = ParserResult.generateHash(
            bankCode: "esun", amount: 300, date: fixedDate(),
            cardLast4: "1234", merchantName: "APPLE"
        )
        XCTAssertNotEqual(hash1, hash2)
    }

    func test_contentHash_differentDays_differentHash() {
        let cal = Calendar.current
        let date1 = fixedDate()
        let date2 = cal.date(byAdding: .day, value: 1, to: date1)!

        let hash1 = ParserResult.generateHash(bankCode: "esun", amount: 299, date: date1, cardLast4: nil, merchantName: nil)
        let hash2 = ParserResult.generateHash(bankCode: "esun", amount: 299, date: date2, cardLast4: nil, merchantName: nil)
        XCTAssertNotEqual(hash1, hash2)
    }

    func test_contentHash_sameDayDifferentTime_sameHash() {
        // Transactions on same day should have the same hash (date granularity is day)
        let date1 = fixedDate(hour: 10)
        let date2 = fixedDate(hour: 22)
        let hash1 = ParserResult.generateHash(bankCode: "esun", amount: 299, date: date1, cardLast4: "1234", merchantName: nil)
        let hash2 = ParserResult.generateHash(bankCode: "esun", amount: 299, date: date2, cardLast4: "1234", merchantName: nil)
        XCTAssertEqual(hash1, hash2)
    }

    // MARK: - Helpers

    private func fixedDate(hour: Int = 12) -> Date {
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 4
        comps.day = 7
        comps.hour = hour
        return Calendar.current.date(from: comps)!
    }
}
