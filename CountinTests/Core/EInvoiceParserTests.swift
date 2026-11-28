import XCTest
@testable import Countin

final class EInvoiceParserTests: XCTestCase {

    /// 10 + 7 + 4 + 8 + 8 + 8 + 8 + 24 = 77-char header.
    private func header(
        number: String = "AB12345678",
        rocDate: String = "1150702",
        total: UInt64 = 260
    ) -> String {
        let salesHex = String(format: "%08x", total)
        let totalHex = String(format: "%08x", total)
        return number + rocDate + "1234" + salesHex + totalHex
            + "00000000" + "12345678" + String(repeating: "X", count: 24)
    }

    func testParseHeaderOnly() {
        let result = EInvoiceParser.parse(header())
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.invoiceNumber, "AB12345678")
        XCTAssertEqual(result?.totalAmount, 260)
        XCTAssertEqual(result?.sellerTaxId, "12345678")
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: result!.date)
        XCTAssertEqual(comps.year, 2026)   // 民國 115
        XCTAssertEqual(comps.month, 7)
        XCTAssertEqual(comps.day, 2)
    }

    func testParseWithItems() {
        let qr = header() + ":**********:2:2:1:拿鐵:1:65:可頌:2:45"
        let result = EInvoiceParser.parse(qr)
        XCTAssertEqual(result?.items.count, 2)
        XCTAssertEqual(result?.items[0].name, "拿鐵")
        XCTAssertEqual(result?.items[1].quantity, 2)
        XCTAssertEqual(result?.items[1].unitPrice, 45)
        XCTAssertEqual(result?.itemsSummary, "拿鐵、可頌")
    }

    func testRightQRRejected() {
        XCTAssertNil(EInvoiceParser.parse("**繼續品項:1:30"))
    }

    func testGarbageRejected() {
        XCTAssertNil(EInvoiceParser.parse("hello"))
        XCTAssertNil(EInvoiceParser.parse(""))
        // Bad date
        XCTAssertNil(EInvoiceParser.parse(header(rocDate: "1159999")))
    }
}
