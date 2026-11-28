import Foundation

struct QuickTransactionParseResult: Sendable {
    var type: TransactionType
    var amount: Double
    var sourceName: String?
    var items: String?
    var note: String?
    var categoryId: String?

    var direction: TransactionDirection {
        type == .income || type == .refund ? .credit : .debit
    }
}

enum QuickTransactionParser {
    private static let incomeKeywords = [
        "薪資", "薪水", "工資", "收入", "接案", "配息", "股息", "分紅", "獎金", "退款", "家人轉帳"
    ]

    static func parse(_ rawInput: String) throws -> QuickTransactionParseResult {
        let raw = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { throw ParseError.emptyInput }

        let amountMatch = try lastAmountMatch(in: raw)
        guard let amountMatch else { throw ParseError.missingAmount }

        let amountText = (raw as NSString).substring(with: amountMatch.range)
            .replacingOccurrences(of: ",", with: "")
        guard let amount = Double(amountText), amount > 0 else {
            throw ParseError.invalidAmount
        }

        let textWithoutAmount = remove(range: amountMatch.range, from: raw)
        let type = inferType(from: textWithoutAmount)
        let tokens = textWithoutAmount
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)

        let parsed: QuickTransactionParseResult
        switch type {
        case .income:
            parsed = parseIncome(tokens: tokens, fallbackText: textWithoutAmount, amount: amount)
        default:
            parsed = parseExpense(tokens: tokens, fallbackText: textWithoutAmount, amount: amount)
        }
        return parsed
    }

    private static func parseExpense(
        tokens: [String],
        fallbackText: String,
        amount: Double
    ) -> QuickTransactionParseResult {
        let merchant = tokens.first ?? fallbackText.nonEmpty
        let items = tokens.count >= 2 ? tokens.dropFirst().joined(separator: " ") : nil
        let classifyText = [merchant, items].compactMap(\.self).joined(separator: " ")
        let categoryId = ClassificationService.shared.classify(
            merchantName: classifyText.nonEmpty,
            type: .expense
        )

        return QuickTransactionParseResult(
            type: .expense,
            amount: amount,
            sourceName: merchant,
            items: items?.nonEmpty,
            note: nil,
            categoryId: categoryId
        )
    }

    private static func parseIncome(
        tokens: [String],
        fallbackText: String,
        amount: Double
    ) -> QuickTransactionParseResult {
        let sourceIndex = tokens.firstIndex { token in
            incomeKeywords.contains { token.localizedCaseInsensitiveContains($0) }
        } ?? tokens.indices.first

        let source = sourceIndex.map { tokens[$0] } ?? fallbackText.nonEmpty
        let note = tokens
            .enumerated()
            .filter { index, _ in sourceIndex.map { index != $0 } ?? true }
            .map(\.element)
            .joined(separator: " ")
            .nonEmpty

        let classifyText = [source, note].compactMap(\.self).joined(separator: " ")
        let categoryId = ClassificationService.shared.classify(
            merchantName: classifyText.nonEmpty,
            type: .income
        )

        return QuickTransactionParseResult(
            type: .income,
            amount: amount,
            sourceName: source,
            items: nil,
            note: note,
            categoryId: categoryId
        )
    }

    private static func inferType(from text: String) -> TransactionType {
        let containsIncome = incomeKeywords.contains { keyword in
            text.localizedCaseInsensitiveContains(keyword)
        }
        return containsIncome ? .income : .expense
    }

    private static func lastAmountMatch(in text: String) throws -> NSTextCheckingResult? {
        let regex = try NSRegularExpression(pattern: #"(?<!\w)\d+(?:,\d{3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?"#)
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).last
    }

    private static func remove(range: NSRange, from text: String) -> String {
        var result = text
        if let swiftRange = Range(range, in: text) {
            result.removeSubrange(swiftRange)
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    enum ParseError: LocalizedError {
        case emptyInput
        case missingAmount
        case invalidAmount

        var errorDescription: String? {
            switch self {
            case .emptyInput:
                return "請輸入一筆記帳內容，例如：全家 咖啡 45。"
            case .missingAmount:
                return "找不到金額，請在內容中加入金額，例如：全家 咖啡 45。"
            case .invalidAmount:
                return "金額需大於 0。"
            }
        }
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
