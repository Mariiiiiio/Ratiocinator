import XCTest
@testable import Countin

final class PaymentScreenshotParserTests: XCTestCase {

    // 傳統銀行推播格式（特店 + 末四碼 + 完整日期）
    func testBankNotificationStyle() {
        let text = """
        國泰世華銀行
        您的信用卡(末四碼1234)於2026/07/12 18:03消費新臺幣1,250元
        特店：誠品書店
        """
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertEqual(result.amount, 1250)
        XCTAssertEqual(result.merchantName, "誠品書店")
        XCTAssertEqual(result.cardLast4, "1234")
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: result.date!)
        XCTAssertEqual(comps.year, 2026)
        XCTAssertEqual(comps.month, 7)
        XCTAssertEqual(comps.day, 12)
        XCTAssertEqual(comps.hour, 18)
        XCTAssertEqual(comps.minute, 3)
    }

    // 「於○○消費」句型 + NT$ 金額
    func test於Merchant句型() {
        let text = "您的卡片*5678 於全家便利商店消費 NT$89"
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertEqual(result.amount, 89)
        XCTAssertEqual(result.merchantName, "全家便利商店")
        XCTAssertEqual(result.cardLast4, "5678")
    }

    // LINE Pay 風格（金額：）
    func testLinePayStyle() {
        let text = """
        LINE Pay 付款完成
        金額：120元
        商店：路易莎咖啡
        """
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertEqual(result.amount, 120)
        XCTAssertEqual(result.merchantName, "路易莎咖啡")
        XCTAssertNil(result.cardLast4)
    }

    // 「於{日期}消費」不可把日期誤認成商家
    func testDatelikeMerchantRejected() {
        let text = "您的信用卡於07/12 18:03消費NT$250"
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertEqual(result.amount, 250)
        XCTAssertNil(result.merchantName)
        let comps = Calendar.current.dateComponents([.month, .day, .hour], from: result.date!)
        XCTAssertEqual(comps.month, 7)
        XCTAssertEqual(comps.day, 12)
        XCTAssertEqual(comps.hour, 18)
    }

    // Apple Pay 錢包通知：商家自己一行，金額在下一行
    func testApplePayStyleMerchantOnOwnLine() {
        let text = """
        錢包
        全聯福利中心
        NT$358
        持卡人本人的信用卡
        """
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertEqual(result.amount, 358)
        XCTAssertEqual(result.merchantName, "全聯福利中心")
    }

    // 台新式：金額後面接逗號再商家（無「特店」關鍵字）
    func testMerchantAfterAmountOnSameLine() {
        let text = "【台新銀行】您的信用卡於07/13 12:01消費NT$250,全家便利商店,已入帳"
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertEqual(result.amount, 250)
        XCTAssertEqual(result.merchantName, "全家便利商店")
    }

    // 什麼都沒有 → hasAnyField = false
    func testNoFields() {
        let result = PaymentScreenshotParser.parse(text: "下午3:00 天氣晴")
        XCTAssertFalse(result.hasAnyField)
        XCTAssertNil(result.amount)
        XCTAssertNil(result.merchantName)
    }
}
