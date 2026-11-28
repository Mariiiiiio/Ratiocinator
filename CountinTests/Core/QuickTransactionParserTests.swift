import XCTest
@testable import Countin

final class QuickTransactionParserTests: XCTestCase {

    func test_parseExpenseWithMerchantItemAndAmount() throws {
        let result = try QuickTransactionParser.parse("全家 咖啡 45")

        XCTAssertEqual(result.type, .expense)
        XCTAssertEqual(result.amount, 45)
        XCTAssertEqual(result.sourceName, "全家")
        XCTAssertEqual(result.items, "咖啡")
        XCTAssertEqual(result.direction, .debit)
    }

    func test_parseIncomeWithSourceAndAmount() throws {
        let result = try QuickTransactionParser.parse("薪資 50000")

        XCTAssertEqual(result.type, .income)
        XCTAssertEqual(result.amount, 50_000)
        XCTAssertEqual(result.sourceName, "薪資")
        XCTAssertNil(result.items)
        XCTAssertEqual(result.direction, .credit)
    }

    func test_parseExpenseUsesLastNumberAsAmount() throws {
        let result = try QuickTransactionParser.parse("停車 2 小時 80")

        XCTAssertEqual(result.type, .expense)
        XCTAssertEqual(result.amount, 80)
        XCTAssertEqual(result.sourceName, "停車")
        XCTAssertEqual(result.items, "2 小時")
    }
}
