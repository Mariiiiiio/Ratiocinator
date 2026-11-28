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
    // 「消費…已入帳」兩類關鍵字都有 → 支出優先
    func testMerchantAfterAmountOnSameLine() {
        let text = "【台新銀行】您的信用卡於07/13 12:01消費NT$250,全家便利商店,已入帳"
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertEqual(result.amount, 250)
        XCTAssertEqual(result.merchantName, "全家便利商店")
        XCTAssertFalse(result.isIncome)
    }

    // 「商家名稱」完整標籤：冒號可省略、值可換行
    func testMerchantNameLabelWithoutColon() {
        let text = """
        交易明細
        商家名稱
        星巴克信義店
        金額：150元
        """
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertEqual(result.merchantName, "星巴克信義店")
        XCTAssertEqual(result.amount, 150)
        XCTAssertFalse(result.isIncome)
    }

    // 入帳/存入類字樣（且無出帳類字樣）→ 收入
    func testIncomeDetection() {
        let text = """
        存款入帳通知
        您的帳戶已存入 NT$5,000
        """
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertEqual(result.amount, 5000)
        XCTAssertTrue(result.isIncome)
    }

    // 全支付交易明細（實際案例）：「收款方」是商家、「實付金額」是支出證據,
    // 不可因「收款」二字誤判成收入
    func testPXPayStyleDetailScreen() {
        let text = """
        交易明細 | 條碼載具
        NT$ 258
        交易時間 2026/07/15 18:47
        收款方 全聯福利中心(台中文華)
        全點折抵 0
        實付金額 NT$ 258
        獲得優惠券 查看
        """
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertEqual(result.amount, 258)
        XCTAssertEqual(result.merchantName, "全聯福利中心(台中文華)")
        XCTAssertFalse(result.isIncome)
        XCTAssertTrue(result.looksLikeTransaction)
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour], from: result.date!)
        XCTAssertEqual(comps.month, 7)
        XCTAssertEqual(comps.day, 15)
        XCTAssertEqual(comps.hour, 18)
    }

    // 廣告簡訊（實際案例）：有「199元」但沒有任何交易證據 → 守門擋下
    func testAdSMSRejectedByEvidenceGate() {
        let text = """
        【三商炸雞】限時下殺！4.4折 7塊炸雞199元至7/31；
        新品-是拉差泡菜豬排炸刈包 59元至8/12線上購：bsms.tw/ysQFUp
        """
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertFalse(result.looksLikeTransaction)
    }

    // 真交易截圖都必須通過守門（回歸保護）
    func testEvidenceGatePassesRealFormats() {
        let samples = [
            "您的信用卡(末四碼1234)於2026/07/12 18:03消費新臺幣1,250元",
            "LINE Pay 付款完成\n金額：120元\n商店：路易莎咖啡",
            "存款入帳通知\n您的帳戶已存入 NT$5,000",
            "錢包\n全聯福利中心\nNT$358\n持卡人本人的信用卡",
            "您的帳戶已轉出 NT$2,000",
            "ATM提款 NT$3,000",
            "租金補貼撥款 NT$4,800 已存入您的帳戶",
        ]
        for sample in samples {
            XCTAssertTrue(PaymentScreenshotParser.parse(text: sample).looksLikeTransaction,
                          "should pass gate: \(sample.prefix(20))")
        }
    }

    // 退款通知含「消費」字樣，仍必須判收入（三層優先序：退款 > 支出 > 入帳）
    func testRefundBeatsExpenseKeywords() {
        let text = "您的信用卡消費退款 NT$100 已入帳"
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertEqual(result.amount, 100)
        XCTAssertTrue(result.isIncome)
    }

    // 轉出/提款 → 支出
    func testOutflowKeywordsAreExpense() {
        for text in ["您的帳戶已轉出 NT$2,000", "ATM提領 NT$3,000"] {
            XCTAssertFalse(PaymentScreenshotParser.parse(text: text).isIncome, text)
        }
    }

    // 撥款/獎金/配息 → 收入
    func testInflowKeywordsAreIncome() {
        for text in ["租金補貼撥款 NT$4,800", "年終獎金 NT$60,000 已匯入", "現金股利配息 NT$1,200"] {
            XCTAssertTrue(PaymentScreenshotParser.parse(text: text).isIncome, text)
        }
    }

    // 完整簡訊畫面（實際案例）：上方另一則補貼簡訊含「撥款」,
    // 下方是含「199元」的廣告 — 區域評分必須讓兩者互不污染,整張拒絕
    func testFullSMSScreenWithSubsidyMessageRejected() {
        let text = """
        您115年度租金補貼審查資格符合
        假,五月款項撥款日期為4月30日,簡訊僅為通知服務,
        實際結果皆以正式公文為準。
        Today 11:05 AM
        【三商炸雞】限時下殺!4.4折
        7塊炸雞199元至7/31;
        新品-是拉差泡菜豬排炸刈包 59元至8/12線上購:
        bsms.tw/ysQFUp
        """
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertFalse(result.looksLikeTransaction)
    }

    // OCR 把左右欄拆成兩列時（收款方 ↘ 下一列是「全點折抵」標籤）,
    // 寧可商家掛空,也不能抓到下一個標籤
    func testColumnSplitOCRDoesNotStealNextLabel() {
        let text = """
        收款方
        全點折抵
        實付金額 NT$ 258
        """
        let result = PaymentScreenshotParser.parse(text: text)
        XCTAssertEqual(result.amount, 258)
        XCTAssertNil(result.merchantName)
        XCTAssertFalse(result.isIncome)
        XCTAssertTrue(result.looksLikeTransaction)
    }

    // 版面重建：左右雙欄（標籤/值 y 相近、x 不同）要併回同一列並按 x 排序
    func testReconstructRowsMergesTwoColumnLayout() {
        let items: [(text: String, box: CGRect)] = [
            ("收款方", CGRect(x: 0.05, y: 0.60, width: 0.15, height: 0.03)),
            ("NT$ 258", CGRect(x: 0.30, y: 0.80, width: 0.40, height: 0.05)),
            ("全聯福利中心(台中文華)", CGRect(x: 0.45, y: 0.605, width: 0.45, height: 0.03)),
        ]
        let rows = PaymentScreenshotParser.reconstructRows(items)
        XCTAssertEqual(rows, ["NT$ 258", "收款方 全聯福利中心(台中文華)"])
    }

    // 什麼都沒有 → hasAnyField = false
    func testNoFields() {
        let result = PaymentScreenshotParser.parse(text: "下午3:00 天氣晴")
        XCTAssertFalse(result.hasAnyField)
        XCTAssertNil(result.amount)
        XCTAssertNil(result.merchantName)
    }
}
