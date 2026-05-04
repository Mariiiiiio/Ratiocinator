import Foundation

/// Tier 2: Rule-based parsing using general financial text patterns.
/// Handles emails that don't match specific templates (confidence: 0.5–0.84).
final class RuleEngineParser: @unchecked Sendable {

    // MARK: - Amount Patterns

    private let amountPatterns: [String] = [
        "NT\\$?\\s*([0-9,]+(?:\\.[0-9]{1,2})?)",
        "NTD\\s*([0-9,]+(?:\\.[0-9]{1,2})?)",
        "TWD\\s*([0-9,]+(?:\\.[0-9]{1,2})?)",
        "\\$\\s*([0-9,]+(?:\\.[0-9]{1,2})?)",
        "新台幣\\s*([0-9,]+(?:\\.[0-9]{1,2})?)\\s*元",
        "金額[：: ]*([0-9,]+(?:\\.[0-9]{1,2})?)"
    ]

    private let datePatterns: [String] = [
        "([0-9]{4}/[0-9]{1,2}/[0-9]{1,2}(?:[T ][0-9]{2}:[0-9]{2})?)",
        "([0-9]{4}-[0-9]{1,2}-[0-9]{1,2}(?:T[0-9]{2}:[0-9]{2})?)",
        "([0-9]{4}年[0-9]{1,2}月[0-9]{1,2}日)",
        "([0-9]{2}/[0-9]{2}/[0-9]{4})"
    ]

    private let cardPatterns: [String] = [
        "末[四4]碼[：: ]*([0-9]{4})",
        "[Xx*]{4,}([0-9]{4})",
        "卡號[：: ]*[0-9*X-]*([0-9]{4})"
    ]

    // MARK: - Type Keyword Rules (ordered by specificity)

    private let typeRules: [(keywords: [String], type: TransactionType, direction: TransactionDirection)] = [
        (["信用卡繳款", "繳卡費", "繳信用卡"],    .creditCardPayment, .debit),
        (["投資入金", "申購", "轉入投資"],         .investmentDeposit, .debit),
        (["薪資", "薪水", "工資"],                .income, .credit),
        (["退款", "退刷", "退費"],                .refund, .credit),
        (["手續費", "服務費"],                    .fee, .debit),
        (["提款", "提現", "ATM提款"],             .withdrawal, .debit),
        (["轉帳", "匯款", "轉入", "轉出"],        .internalTransfer, .debit),
        (["入帳", "存入", "存款"],                .income, .credit),
        (["刷卡", "消費", "扣款"],                .creditCardCharge, .debit),
    ]

    // MARK: - Parse

    func parse(
        body: String,
        subject: String,
        fromAddress: String,
        bankCode: String?,
        receivedAt: Date
    ) -> ParserResult? {
        var breakdown = ConfidenceBreakdown()
        var rawFields: [String: String] = [:]

        let combinedText = subject + "\n" + body
        let templateParser = TemplateParser()

        // Amount
        guard let amount = extractFirstMatch(patterns: amountPatterns, in: combinedText, parser: templateParser) else {
            return nil  // No amount = can't build a useful result
        }
        breakdown.hasAmount = true
        rawFields["amount"] = String(amount)

        // Date
        let transactionDate: Date
        if let dateStr = extractFirstMatchString(patterns: datePatterns, in: combinedText),
           let parsed = parseDate(dateStr) {
            transactionDate = parsed
            breakdown.hasDate = true
        } else {
            transactionDate = receivedAt
        }

        // Card last4
        let cardLast4 = extractFirstMatchString(patterns: cardPatterns, in: combinedText)
        if cardLast4 != nil { breakdown.hasCardOrAccount = true }

        // Bank info
        if bankCode != nil { breakdown.hasBank = true }

        // Transaction type from keywords
        let (transactionType, direction) = detectTypeAndDirection(from: combinedText)
        breakdown.hasType = transactionType != .unknown

        let hash = ParserResult.generateHash(
            bankCode: bankCode,
            amount: amount,
            date: transactionDate,
            cardLast4: cardLast4,
            merchantName: nil
        )

        return ParserResult(
            bankCode: bankCode,
            templateId: nil,
            transactionType: transactionType,
            amount: amount,
            currency: "TWD",
            direction: direction,
            merchantName: nil,
            description: String(combinedText.prefix(100)),
            transactionDate: transactionDate,
            cardLast4: cardLast4,
            accountLast4: nil,
            confidenceScore: breakdown.score,
            parsingTier: .ruleEngine,
            rawFields: rawFields,
            contentHash: hash
        )
    }

    // MARK: - Helpers

    private func extractFirstMatch(patterns: [String], in text: String, parser: TemplateParser) -> Double? {
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            if let match = regex.firstMatch(in: text, range: range),
               match.numberOfRanges > 1 {
                let captureRange = match.range(at: 1)
                if let swiftRange = Range(captureRange, in: text) {
                    let str = String(text[swiftRange])
                    return parser.parseAmount(str)
                }
            }
        }
        return nil
    }

    private func extractFirstMatchString(patterns: [String], in text: String) -> String? {
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            if let match = regex.firstMatch(in: text, range: range),
               match.numberOfRanges > 1 {
                let captureRange = match.range(at: 1)
                if let swiftRange = Range(captureRange, in: text) {
                    return String(text[swiftRange]).trimmingCharacters(in: .whitespaces)
                }
            }
        }
        return nil
    }

    private func detectTypeAndDirection(from text: String) -> (TransactionType, TransactionDirection) {
        for rule in typeRules {
            for keyword in rule.keywords {
                if text.contains(keyword) {
                    return (rule.type, rule.direction)
                }
            }
        }
        return (.unknown, .debit)
    }

    private func parseDate(_ str: String) -> Date? {
        let formats = ["yyyy/MM/dd HH:mm", "yyyy/MM/dd", "yyyy-MM-dd", "yyyy年MM月dd日", "MM/dd/yyyy"]
        for format in formats {
            let f = DateFormatter()
            f.dateFormat = format
            f.locale = Locale(identifier: "zh_TW")
            f.timeZone = TimeZone(identifier: "Asia/Taipei")
            if let d = f.date(from: str) { return d }
        }
        return nil
    }
}
