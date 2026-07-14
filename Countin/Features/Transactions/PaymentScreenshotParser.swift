import Foundation
import Vision

/// Fields recovered from a bank / Apple Pay / LINE Pay 刷卡通知截圖.
struct PaymentScreenshotResult: Sendable {
    var amount: Double?
    var merchantName: String?
    var date: Date?
    var cardLast4: String?
    var rawText: String

    /// Enough to be worth pre-filling the form.
    var hasAnyField: Bool { amount != nil || merchantName != nil }
}

/// Vision OCR + regex extraction for payment-notification screenshots.
/// OCR is the only async part; `parse(text:)` is pure and unit-tested.
enum PaymentScreenshotParser {

    static func parse(imageData: Data) async throws -> PaymentScreenshotResult {
        let text = try await recognizeText(imageData)
        return parse(text: text)
    }

    // MARK: - OCR

    private static func recognizeText(_ data: Data) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hant", "en-US"]
            request.usesLanguageCorrection = true
            try VNImageRequestHandler(data: data).perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            return lines.joined(separator: "\n")
        }.value
    }

    // MARK: - Text extraction (pure)

    static func parse(text: String) -> PaymentScreenshotResult {
        PaymentScreenshotResult(
            amount: extractAmount(text),
            merchantName: extractMerchant(text),
            date: extractDate(text),
            cardLast4: extractCardLast4(text),
            rawText: text
        )
    }

    // ponytail: TWD-only heuristics tuned for 台灣銀行/Apple Pay/LINE Pay 通知;
    // add per-bank templates if users report misses.
    private static func extractAmount(_ text: String) -> Double? {
        let patterns = [
            #"(?:NT\$|NTD|TWD|新臺幣|新台幣)\s*([0-9][0-9,]*(?:\.[0-9]+)?)"#,
            #"金額\s*[:：]?\s*([0-9][0-9,]*(?:\.[0-9]+)?)\s*元?"#,
            #"([0-9][0-9,]*(?:\.[0-9]+)?)\s*元"#,
            #"\$\s*([0-9][0-9,]*(?:\.[0-9]+)?)"#,
        ]
        for pattern in patterns {
            if let raw = firstCapture(pattern, in: text),
               let value = Double(raw.replacingOccurrences(of: ",", with: "")),
               value > 0 {
                return value
            }
        }
        return nil
    }

    private static func extractMerchant(_ text: String) -> String? {
        let patterns = [
            // 特店:誠品書店 / 商店名稱:全家 / 消費店家:...
            #"(?:特店|商店名稱|消費店家|商店|商家|店家)\s*[:：]\s*([^\n,，。;；]{1,30})"#,
            // 於全家便利商店消費 (leading char class rejects 於07/12… date forms)
            #"於\s*([^\s0-9,，。;；/][^\n,，。;；]{0,29}?)\s*(?:消費|刷卡|交易|支出)"#,
        ]
        for pattern in patterns {
            if let raw = firstCapture(pattern, in: text) {
                let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { return name }
            }
        }
        return merchantNearAmount(text)
    }

    /// No labeled merchant found — fall back to the text around the amount:
    /// the rest of the amount's line (台新式「…消費NT$250,全家便利商店」),
    /// the line above (Apple Pay 通知：商家自己一行、金額在下一行), then the
    /// line below. Boilerplate (銀行名/卡號/時間/通知樣板字) is filtered out.
    private static func merchantNearAmount(_ text: String) -> String? {
        let amountPattern = #"(?:NT\$|NTD|TWD|新臺幣|新台幣|\$)\s*[0-9][0-9,]*(?:\.[0-9]+)?(?:\s*元)?|[0-9][0-9,]*(?:\.[0-9]+)?\s*元"#
        guard let regex = try? Regex(amountPattern) else { return nil }

        let lines = text.components(separatedBy: .newlines)
        guard let index = lines.firstIndex(where: { $0.firstMatch(of: regex) != nil }) else { return nil }

        var rawCandidates: [String] = []
        if let match = lines[index].firstMatch(of: regex) {
            rawCandidates.append(String(lines[index][match.range.upperBound...]))  // same line, after amount
        }
        if index > 0 { rawCandidates.append(lines[index - 1]) }
        if index + 1 < lines.count { rawCandidates.append(lines[index + 1]) }
        if let match = lines[index].firstMatch(of: regex) {
            rawCandidates.append(String(lines[index][..<match.range.lowerBound])) // same line, before amount (usually boilerplate)
        }

        let segments = rawCandidates.flatMap {
            $0.components(separatedBy: CharacterSet(charactersIn: ",，、;；。"))
        }
        return segments.compactMap(merchantish).first
    }

    /// Cleans a candidate line-segment and returns it if it plausibly IS a
    /// merchant name (not notification boilerplate, dates, or numbers).
    private static func merchantish(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \t-–—·:：()（）【】"))
        guard (2...30).contains(name.count) else { return nil }
        let boilerplate = #"銀行|信用卡|簽帳|金融卡|末四碼|末4碼|卡號|尾號|持卡人|Apple Pay|LINE Pay|Pay|錢包|付款|消費|刷卡|交易|通知|入帳|請確認|累積|金額|時間|[0-9]{1,2}:[0-9]{2}|20[0-9]{2}[/\-.]"#
        if let regex = try? Regex(boilerplate), name.firstMatch(of: regex) != nil { return nil }
        let digitCount = name.unicodeScalars.filter { CharacterSet.decimalDigits.contains($0) }.count
        guard digitCount * 2 < name.count else { return nil }
        return name
    }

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
