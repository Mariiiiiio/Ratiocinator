import XCTest
@testable import Countin

final class TransactionCSVTests: XCTestCase {

    func testParseMinimalCSV() {
        let csv = """
        date,type,amount,merchant,category,note
        2026-07-01,expense,120,全家,餐飲,咖啡
        2026-07-02 08:30:00,income,50000,薪資,,
        """
        let rows = TransactionCSVService.parse(csv)
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0].amount, 120)
        XCTAssertEqual(rows[0].merchant, "全家")
        XCTAssertEqual(rows[0].categoryName, "餐飲")
        XCTAssertEqual(rows[1].type, "income")
        XCTAssertEqual(rows[1].amount, 50000)
    }

    func testQuotedFieldsAndEscapes() {
        let csv = """
        date,amount,merchant,note
        2026-07-01,99,"7-11, 信義店","含 ""折扣"" 一筆"
        """
        let rows = TransactionCSVService.parse(csv)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].merchant, "7-11, 信義店")
        XCTAssertEqual(rows[0].note, "含 \"折扣\" 一筆")
    }

    func testSerializeRoundTrip() {
        let tx = DBTransaction(
            categoryId: "cat_food",
            type: .expense,
            amount: 260,
            direction: .debit,
            merchantName: "一蘭拉麵",
            description: "含,逗號",
            items: "拉麵、蛋",
            transactionDate: Date(timeIntervalSince1970: 1_780_000_000),
            isConfirmed: true,
            contentHash: "h1"
        )
        let csv = TransactionCSVService.serialize([tx], categoryNames: ["cat_food": "餐飲"])
        let rows = TransactionCSVService.parse(csv)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].amount, 260)
        XCTAssertEqual(rows[0].merchant, "一蘭拉麵")
        XCTAssertEqual(rows[0].categoryName, "餐飲")
        XCTAssertEqual(rows[0].note, "含,逗號")
        XCTAssertEqual(rows[0].items, "拉麵、蛋")
    }

    func testImportHashIsDeterministic() {
        let row = TransactionCSVService.ParsedRow(
            date: Date(timeIntervalSince1970: 1_780_000_000),
            type: "expense", amount: 100, merchant: "全家",
            categoryName: nil, note: nil, items: nil
        )
        XCTAssertEqual(TransactionCSVService.importHash(row), TransactionCSVService.importHash(row))
    }

    func testInvalidRowsSkipped() {
        let csv = """
        date,amount
        not-a-date,100
        2026-07-01,abc
        2026-07-01,-5
        2026-07-01,300
        """
        let rows = TransactionCSVService.parse(csv)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].amount, 300)
    }
}
