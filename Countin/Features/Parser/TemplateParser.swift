import Foundation

/// Tier 1: Template-based parsing using bank-specific regex patterns.
/// Highest accuracy (0.85–1.0 confidence) for known bank email formats.
final class TemplateParser: @unchecked Sendable {

    private var templates: [ParserTemplate] = []

    func loadTemplates(_ templates: [ParserTemplate]) {
        self.templates = templates.sorted { $0.priority > $1.priority }
    }

    // MARK: - Parse

    func parse(
        body: String,
        subject: String,
        fromAddress: String,
        bankCode: String?,
        receivedAt: Date
    ) -> ParserResult? {
        // Find matching templates
        let candidates = templates.filter { template in
            guard template.isActive else { return false }
            // Bank code filter (if known)
            if let bankCode, template.bankCode != bankCode { return false }
            // Sender pattern match
            if let regex = try? NSRegularExpression(pattern: template.senderPattern, options: .caseInsensitive) {
                let range = NSRange(fromAddress.startIndex..., in: fromAddress)
                return regex.firstMatch(in: fromAddress, range: range) != nil
            }
            return false
        }

        for template in candidates {
            if let result = tryParse(body: body, subject: subject, template: template, receivedAt: receivedAt) {
                return result
            }
        }
        return nil
    }

    // MARK: - Template Application

    private func tryParse(
        body: String,
        subject: String,
        template: ParserTemplate,
        receivedAt: Date
    ) -> ParserResult? {
        // Subject pattern check
        if let subjectPattern = template.subjectPattern {
            guard matchesRegex(subjectPattern, in: subject) else { return nil }
        }

        var breakdown = ConfidenceBreakdown()
        breakdown.templateMatched = true
        var rawFields: [String: String] = [:]

        let patterns = template.bodyPatterns
        let mappings = template.fieldMappings

        // Apply each pattern in order
        var captureGroups: [Int: String] = [:]
        var groupOffset = 0

        for patternStr in patterns {
            guard let regex = try? NSRegularExpression(pattern: patternStr, options: [.caseInsensitive]) else {
                continue
            }
            let nsBody = body as NSString
            let range = NSRange(location: 0, length: nsBody.length)
            if let match = regex.firstMatch(in: body, range: range) {
                for captureIdx in 1..<match.numberOfRanges {
                    let absoluteIdx = groupOffset + captureIdx
                    let captureRange = match.range(at: captureIdx)
                    if captureRange.location != NSNotFound,
                       let swiftRange = Range(captureRange, in: body) {
                        captureGroups[absoluteIdx] = String(body[swiftRange]).trimmingCharacters(in: .whitespaces)
                    }
                }
            }
            groupOffset += countCaptureGroups(in: patternStr)
        }

        // Map capture groups to fields
        for (fieldName, groupIdx) in mappings {
            if let value = captureGroups[groupIdx], !value.isEmpty {
                rawFields[fieldName] = value
            }
        }

        // Extract required fields
        guard let amountStr = rawFields["amount"],
              let amount = parseAmount(amountStr)
        else { return nil }

        breakdown.hasAmount = true

        let transactionDate: Date
        if let dateStr = rawFields["transactionDate"],
           let parsed = parseDate(dateStr) {
            transactionDate = parsed
            breakdown.hasDate = true
        } else {
            transactionDate = receivedAt
        }

        let merchantName = rawFields["merchantName"]?.sanitized()
        let cardLast4 = rawFields["cardLast4"]
        let accountLast4 = rawFields["accountLast4"]

        breakdown.hasBank = template.bankCode != ""
        breakdown.hasType = template.transactionType != nil
        breakdown.hasCardOrAccount = cardLast4 != nil || accountLast4 != nil

        let transactionType = TransactionType(rawValue: template.transactionType ?? "") ?? .unknown
        let direction: TransactionDirection = transactionType == .income || transactionType == .refund ? .credit : .debit
        let currency = rawFields["currency"] ?? "TWD"

        let hash = ParserResult.generateHash(
            bankCode: template.bankCode,
            amount: amount,
            date: transactionDate,
            cardLast4: cardLast4 ?? accountLast4,
            merchantName: merchantName
        )

        return ParserResult(
            bankCode: template.bankCode,
            templateId: template.id,
            transactionType: transactionType,
            amount: amount,
            currency: currency,
            direction: direction,
            merchantName: merchantName,
            description: nil,
            transactionDate: transactionDate,
            cardLast4: cardLast4,
            accountLast4: accountLast4,
            confidenceScore: breakdown.score,
            parsingTier: .template,
            rawFields: rawFields,
            contentHash: hash
        )
    }

    // MARK: - Helpers

    private func matchesRegex(_ pattern: String, in text: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return false }
        let range = NSRange(text.startIndex..., in: text)
        return regex.firstMatch(in: text, range: range) != nil
    }

    private func countCaptureGroups(in pattern: String) -> Int {
        var count = 0
        var isEscaped = false
        var inCharClass = false
        for char in pattern {
            if isEscaped { isEscaped = false; continue }
            if char == "\\" { isEscaped = true; continue }
            if char == "[" { inCharClass = true; continue }
            if char == "]" { inCharClass = false; continue }
            if !inCharClass && char == "(" { count += 1 }
        }
        return count
    }

    func parseAmount(_ str: String) -> Double? {
        let cleaned = str
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "NT", with: "")
            .replacingOccurrences(of: "NTD", with: "")
            .replacingOccurrences(of: "TWD", with: "")
            .trimmingCharacters(in: .whitespaces)
        return Double(cleaned)
    }

    private func parseDate(_ str: String) -> Date? {
        let formatters: [DateFormatter] = [
            "yyyy/MM/dd HH:mm",
            "yyyy/MM/dd",
            "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd",
            "yyyy年MM月dd日",
        ].map {
            let f = DateFormatter()
            f.dateFormat = $0
            f.locale = Locale(identifier: "zh_TW")
            f.timeZone = TimeZone(identifier: "Asia/Taipei")
            return f
        }

        // Handle partial dates like "04/07" (month/day) - assume current year
        let monthDayPattern = try? NSRegularExpression(pattern: "^([0-9]{2})/([0-9]{2})$")
        if let regex = monthDayPattern {
            let range = NSRange(str.startIndex..., in: str)
            if let _ = regex.firstMatch(in: str, range: range) {
                let year = Calendar.current.component(.year, from: Date())
                let fullStr = "\(year)/\(str)"
                let f = DateFormatter()
                f.dateFormat = "yyyy/MM/dd"
                f.timeZone = TimeZone(identifier: "Asia/Taipei")
                return f.date(from: fullStr)
            }
        }

        for formatter in formatters {
            if let date = formatter.date(from: str.trimmingCharacters(in: .whitespaces)) {
                return date
            }
        }
        return nil
    }
}

private extension String {
    func sanitized() -> String {
        trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .newlines).first ?? self
    }
}
