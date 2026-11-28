import Foundation
import Vision

/// Fields recovered from a bank / Apple Pay / LINE Pay 刷卡通知截圖.
struct PaymentScreenshotResult: Sendable {
    var amount: Double?
    var merchantName: String?
    var date: Date?
    var cardLast4: String?
    /// 入帳/存入/轉入等關鍵字 → 收入；出帳/消費/刷卡等（或兩者皆有）→ 支出。
    /// 只看「中選金額 ±3 列」的視窗，避免畫面上其他訊息污染判斷。
    var isIncome: Bool = false
    /// 守門檢查：中選金額的區域評分達門檻才 true（自動記錄的前提）。
    /// 沒有它，任何含「N元」的截圖（廣告、聊天）都會被當成交易。
    var looksLikeTransaction: Bool = false
    var rawText: String

    /// Enough to be worth pre-filling the form.
    var hasAnyField: Bool { amount != nil || merchantName != nil }
}

/// Vision OCR + 金額錨定式解析。
///
/// 架構（2026-07 重構）：
///   1. OCR 不再把觀測串成一維文字 — 依 bounding box 重建「列」，
///      左右雙欄（標籤 值）會併回同一列，標籤/值的配對不再斷裂。
///   2. 金額錨定：每個金額候選依「標籤明確度 + 周圍 ±3 列的交易證據
///      − 周圍 ±2 列的行銷字樣」評分，取最高分；低於門檻整張拒絕。
///      聊天/簡訊畫面裡別則訊息的關鍵字距離超出視窗，污染不到判斷。
///   3. 收支方向、商家 fallback 都以中選金額的列為錨點。
///
/// OCR 是唯一 async 的部分；`parse(text:)`（每行視為一列）供單元測試。
enum PaymentScreenshotParser {

    static func parse(imageData: Data) async throws -> PaymentScreenshotResult {
        let rows = try await recognizeRows(imageData)
        return parse(rows: rows)
    }

    /// 測試入口：每一行當成版面上的一列。
    static func parse(text: String) -> PaymentScreenshotResult {
        let rows = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return parse(rows: rows)
    }

    static func parse(rows: [String]) -> PaymentScreenshotResult {
        let joined = rows.joined(separator: "\n")
        let anchor = bestAmountCandidate(in: rows)
        let directionWindow = anchor.map { contextWindow(rows, center: $0.row, radius: 3) }
        return PaymentScreenshotResult(
            amount: anchor?.value,
            merchantName: extractMerchant(rows, anchorRow: anchor?.row),
            date: extractDate(joined),
            cardLast4: extractCardLast4(joined),
            isIncome: directionWindow.map(inferIsIncome) ?? false,
            looksLikeTransaction: (anchor?.score ?? Int.min) >= acceptScore,
            rawText: joined
        )
    }

    // MARK: - OCR（2D 版面重建）

    private static func recognizeRows(_ data: Data) async throws -> [String] {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hant", "en-US"]
            request.usesLanguageCorrection = true
            try VNImageRequestHandler(data: data).perform([request])
            let items = (request.results ?? []).compactMap { observation -> (text: String, box: CGRect)? in
                guard let text = observation.topCandidates(1).first?.string else { return nil }
                return (text, observation.boundingBox)
            }
            return reconstructRows(items)
        }.value
    }

    /// 把 Vision 觀測依 y 座標歸列（左右雙欄的「標籤 值」併回同一列）、
    /// 列內按 x 排序。boundingBox 是 normalized、原點在左下。
    static func reconstructRows(_ items: [(text: String, box: CGRect)]) -> [String] {
        let sorted = items.sorted { $0.box.midY > $1.box.midY }  // 由上到下
        var rowGroups: [[(text: String, box: CGRect)]] = []
        for item in sorted {
            if let lastIndex = rowGroups.indices.last,
               let rowAnchor = rowGroups[lastIndex].first,
               abs(rowAnchor.box.midY - item.box.midY) < max(rowAnchor.box.height, item.box.height) * 0.6 {
                rowGroups[lastIndex].append(item)
            } else {
                rowGroups.append([item])
            }
        }
        return rowGroups.map { group in
            group.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ")
        }
    }

    // MARK: - 金額錨定與區域評分

    private struct AmountCandidate {
        let value: Double
        let row: Int
        let score: Int
    }

    /// 中選金額的分數達此門檻才視為交易。
    /// 標籤金額(4~5) 或 幣別金額(3)+證據(3) 都能過；
    /// 「N元」裸金額(1) 必須靠證據(+3) 才勉強及格。
    private static let acceptScore = 4

    /// 金額候選分層：標籤越明確，基礎分越高。
    private static let amountTiers: [(pattern: String, base: Int)] = [
        // 實付金額優先：有折抵/回饋時，別抓到折抵前的顯示金額
        (#"實付(?:金額)?\s*[:：]?\s*(?:NT\$|NTD|TWD|新臺幣|新台幣)?\s*([0-9][0-9,]*(?:\.[0-9]+)?)"#, 5),
        (#"(?:交易金額|金額)\s*[:：]?\s*(?:NT\$|NTD|TWD|新臺幣|新台幣)?\s*([0-9][0-9,]*(?:\.[0-9]+)?)\s*元?"#, 4),
        (#"(?:NT\$|NTD|TWD|新臺幣|新台幣)\s*([0-9][0-9,]*(?:\.[0-9]+)?)"#, 3),
        (#"([0-9][0-9,]*(?:\.[0-9]+)?)\s*元"#, 1),
        (#"\$\s*([0-9][0-9,]*(?:\.[0-9]+)?)"#, 1),
    ]

    private static func bestAmountCandidate(in rows: [String]) -> AmountCandidate? {
        var best: AmountCandidate?
        for (index, row) in rows.enumerated() {
            guard let (value, base) = amountInRow(row) else { continue }
            var score = base
            if matches(evidenceKeywords, in: contextWindow(rows, center: index, radius: 3)) { score += 3 }
            if matches(marketingKeywords, in: contextWindow(rows, center: index, radius: 2)) { score -= 4 }
            if best == nil || score > best!.score {
                best = AmountCandidate(value: value, row: index, score: score)
            }
        }
        return best
    }

    private static func amountInRow(_ row: String) -> (Double, Int)? {
        for tier in amountTiers {
            if let raw = firstCapture(tier.pattern, in: row),
               let value = Double(raw.replacingOccurrences(of: ",", with: "")),
               value > 0 {
                return (value, tier.base)
            }
        }
        return nil
    }

    private static func contextWindow(_ rows: [String], center: Int, radius: Int) -> String {
        guard !rows.isEmpty else { return "" }
        let lower = max(0, center - radius)
        let upper = min(rows.count - 1, center + radius)
        return rows[lower...upper].joined(separator: "\n")
    }

    private static func matches(_ pattern: String, in text: String) -> Bool {
        guard let regex = try? Regex(pattern) else { return false }
        return text.firstMatch(of: regex) != nil
    }

    // MARK: - 收支關鍵字規則（台灣銀行/支付 App 通知用語盤點）
    //
    // 三層優先序，順序不能換：
    //   1. 退款類 → 收入。退款通知常寫「您的消費退款已入帳」，
    //      含「消費」字樣，必須先於支出層判定。
    //   2. 支出類 → 支出。「消費…已入帳」兩類字都有時算支出。
    //   3. 入帳類 → 收入。
    //
    // 刻意排除的字（誤判來源）：
    //   「手續費」— 轉入通知也常見「手續費0元」；
    //   「支付」單獨兩字 — 全支付等 App 名稱會誤觸；
    //   「回饋」— 行銷文案最愛用（享10%回饋）；
    //   「匯款」單獨 — 匯款成功＝你匯出，方向不明。

    /// 退款/沖正類：反轉一筆消費，優先判收入。
    private static let refundKeywords = #"退款|退刷|退費|退稅"#

    /// 支出類：刷卡、扣款、轉出、提領、行動支付完成。
    /// 「實付」「收款方」是你在付錢的證據（全支付等明細頁用語）。
    private static let expenseKeywords =
        #"消費|刷卡|簽帳|扣款|扣繳|代扣|代繳|支出|出帳|付款|繳費|繳款|實付|收款方|轉出|提款|提領|支付成功|購買成功"#

    /// 入帳類：存入、轉入、撥款（補貼/貸款）、薪資、投資收益、發票中獎。
    /// 「收款(?!方)」避免被「收款方」（= 收你錢的商家）誤觸。
    private static let incomeKeywords =
        #"入帳|存入|轉入|匯入|進帳|撥款|收款(?!方)|收到款項|收到轉帳|收到匯款|薪資|薪水|獎金|股息|股利|配息|利息|中獎|補貼"#

    /// 交易證據關鍵字：金額候選 ±3 列內命中才加分（區域性，不看整張圖）。
    /// 刻意不含「餘額」（行銷文案的「點數餘額」會誤觸）。
    private static let evidenceKeywords =
        #"交易明細|交易時間|交易金額|交易成功|交易通知|交易序號|訂單編號|實付|消費|刷卡|簽帳|扣款|扣繳|代扣|代繳|付款|繳費|繳款|收款方|收款人|付款方式|特店|商家名稱|商店名稱|店家名稱|末四碼|末4碼|卡號|持卡人|信用卡|金融卡|授權碼|入帳|存入|轉入|轉出|轉帳|匯入|進帳|提款|提領|撥款|退款|退刷|退費|支付成功|購買成功|收到款項"#

    /// 行銷字樣（廣告特徵）：金額候選 ±2 列內命中就大扣分。
    /// 刻意不含「折」「優惠」單字 — 全點折抵/獲得優惠券是真交易畫面的常見字。
    private static let marketingKeywords =
        #"限時|下殺|特價|促銷|優惠碼|買一送一|回饋|廣告|退訂|線上購|活動"#

    /// 只吃「中選金額 ±3 列」的視窗文字，別則訊息污染不到。
    private static func inferIsIncome(_ windowText: String) -> Bool {
        if matches(refundKeywords, in: windowText) { return true }
        if matches(expenseKeywords, in: windowText) { return false }
        if matches(incomeKeywords, in: windowText) { return true }
        return false
    }

    // MARK: - 商家

    private static func extractMerchant(_ rows: [String], anchorRow: Int?) -> String? {
        // 1. 同列「標籤 值」：完整標籤冒號可省略；短標籤必須帶冒號。
        for row in rows {
            if let raw = firstCapture(
                #"(?:商家名稱|商店名稱|店家名稱|收款方|收款人)\s*[:：]?\s*([^\s,，。;；][^,，。;；]{0,29})"#, in: row
            ), let name = cleaned(raw) {
                return name
            }
            if let raw = firstCapture(
                #"(?:消費店家|特店|商店|商家|店家)\s*[:：]\s*([^,，。;；]{1,30})"#, in: row
            ), let name = cleaned(raw) {
                return name
            }
        }
        // 2. 標籤獨占一列 → 取下一列（OCR 欄位分家時的 fallback）。
        //    值必須通過 merchantish，避免抓到下一個標籤（例：收款方 ↘ 全點折抵）。
        for (index, row) in rows.enumerated() where index + 1 < rows.count {
            if matches(#"^\s*(?:商家名稱|商店名稱|店家名稱|收款方|收款人|消費店家|特店)\s*[:：]?\s*$"#, in: row),
               let name = merchantish(rows[index + 1]) {
                return name
            }
        }
        // 3. 「於全家便利商店消費」句型（開頭字元排除數字 → 於07/12 不會中）。
        for row in rows {
            if let raw = firstCapture(
                #"於\s*([^\s0-9,，。;；/][^,，。;；]{0,29}?)\s*(?:消費|刷卡|交易|支出)"#, in: row
            ), let name = cleaned(raw) {
                return name
            }
        }
        // 4. 金額鄰近列推斷（Apple Pay：商家自己一列、金額在下一列）。
        guard let anchorRow else { return nil }
        return merchantNearAmount(rows, anchorRow: anchorRow)
    }

    private static func cleaned(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    /// 沒有標籤時的 fallback：金額列的後段（台新式「…消費NT$250,全家便利商店」）、
    /// 上一列（Apple Pay）、下一列，最後才是金額列前段（多半是樣板字）。
    private static func merchantNearAmount(_ rows: [String], anchorRow: Int) -> String? {
        let amountPattern = #"(?:NT\$|NTD|TWD|新臺幣|新台幣|\$)\s*[0-9][0-9,]*(?:\.[0-9]+)?(?:\s*元)?|[0-9][0-9,]*(?:\.[0-9]+)?\s*元"#
        guard let regex = try? Regex(amountPattern) else { return nil }

        let row = rows[anchorRow]
        var rawCandidates: [String] = []
        if let match = row.firstMatch(of: regex) {
            rawCandidates.append(String(row[match.range.upperBound...]))   // 同列、金額之後
        }
        if anchorRow > 0 { rawCandidates.append(rows[anchorRow - 1]) }
        if anchorRow + 1 < rows.count { rawCandidates.append(rows[anchorRow + 1]) }
        if let match = row.firstMatch(of: regex) {
            rawCandidates.append(String(row[..<match.range.lowerBound]))   // 同列、金額之前
        }

        let segments = rawCandidates.flatMap {
            $0.components(separatedBy: CharacterSet(charactersIn: ",，、;；。"))
        }
        return segments.compactMap(merchantish).first
    }

    /// Cleans a candidate segment and returns it if it plausibly IS a
    /// merchant name (not notification boilerplate, UI labels, dates, numbers).
    private static func merchantish(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \t-–—·:：()（）【】"))
        guard (2...30).contains(name.count) else { return nil }
        let boilerplate = #"銀行|信用卡|簽帳|金融卡|末四碼|末4碼|卡號|尾號|持卡人|Apple Pay|LINE Pay|Pay|錢包|付款|消費|刷卡|交易|通知|入帳|存入|帳戶|轉入|轉出|請確認|累積|金額|時間|折抵|查看|條碼|載具|優惠|[0-9]{1,2}:[0-9]{2}|20[0-9]{2}[/\-.]"#
        if matches(boilerplate, in: name) { return nil }
        let digitCount = name.unicodeScalars.filter { CharacterSet.decimalDigits.contains($0) }.count
        guard digitCount * 2 < name.count else { return nil }
        return name
    }

    // MARK: - 卡號末四碼 / 日期（全文掃描即可，無歧義風險）

    private static func extractCardLast4(_ text: String) -> String? {
        let patterns = [
            #"(?:末四碼|末4碼|卡號末四碼|尾號)\s*[:：]?\s*([0-9]{4})"#,
            #"\*+([0-9]{4})"#,
        ]
        for pattern in patterns {
            if let last4 = firstCapture(pattern, in: text) { return last4 }
        }
        return nil
    }

    private static func extractDate(_ text: String) -> Date? {
        let calendar = Calendar.current
        // 2026/07/12 18:03、2026-07-12
        if let captures = captures(
            #"(20[0-9]{2})[/\-.]([0-9]{1,2})[/\-.]([0-9]{1,2})(?:\s+([0-9]{1,2}):([0-9]{2}))?"#,
            in: text
        ) {
            var comps = DateComponents()
            comps.year = captures[0].flatMap { Int($0) }
            comps.month = captures[1].flatMap { Int($0) }
            comps.day = captures[2].flatMap { Int($0) }
            comps.hour = captures[3].flatMap { Int($0) } ?? 12
            comps.minute = captures[4].flatMap { Int($0) } ?? 0
            return calendar.date(from: comps)
        }
        // 07/12 18:03 — 年份省略時視為今年；若因此落在未來，回推一年（12 月截圖 1 月才記）。
        if let captures = captures(#"([0-9]{1,2})/([0-9]{1,2})\s+([0-9]{1,2}):([0-9]{2})"#, in: text) {
            var comps = calendar.dateComponents([.year], from: Date())
            comps.month = captures[0].flatMap { Int($0) }
            comps.day = captures[1].flatMap { Int($0) }
            comps.hour = captures[2].flatMap { Int($0) }
            comps.minute = captures[3].flatMap { Int($0) }
            guard let date = calendar.date(from: comps) else { return nil }
            if date.timeIntervalSinceNow > 86_400 {
                return calendar.date(byAdding: .year, value: -1, to: date)
            }
            return date
        }
        return nil
    }

    // MARK: - Regex helpers

    /// First capture group of the first match, or nil.
    private static func firstCapture(_ pattern: String, in text: String) -> String? {
        captures(pattern, in: text)?.first ?? nil
    }

    /// All capture groups (1…) of the first match; nil when the pattern doesn't match.
    private static func captures(_ pattern: String, in text: String) -> [String?]? {
        guard let regex = try? Regex(pattern),
              let match = text.firstMatch(of: regex) else { return nil }
        return (1..<match.output.count).map { index in
            match.output[index].substring.map(String.init)
        }
    }
}
