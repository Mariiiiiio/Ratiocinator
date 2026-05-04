import Foundation

/// Tier 3: Last-resort keyword extraction.
/// Returns best-effort result with low confidence (< 0.5) for unknown formats.
final class KeywordParser: @unchecked Sendable {

    private let broadAmountPattern = "([0-9]{1,3}(?:,[0-9]{3})*(?:\\.[0-9]{1,2})?)"

    func parse(
        body: String,
        subject: String,
        fromAddress: String,
        bankCode: String?,
        receivedAt: Date
    ) -> ParserResult? {
        let combined = subject + " " + body

        // Find any monetary value >= 1
        guard let amount = findLargestAmount(in: combined), amount >= 1 else {
            return nil
        }

        let hash = ParserResult.generateHash(
            bankCode: bankCode,
            amount: amount,
            date: receivedAt,
            cardLast4: nil,
            merchantName: nil
        )

        return ParserResult(
            bankCode: bankCode,
            templateId: nil,
            transactionType: .unknown,
            amount: amount,
            currency: "TWD",
            direction: .debit,
            merchantName: nil,
            description: String(subject.prefix(80)),
            transactionDate: receivedAt,
            cardLast4: nil,
            accountLast4: nil,
            confidenceScore: 0.2,
            parsingTier: .keyword,
            rawFields: ["amount": String(amount)],
            contentHash: hash
        )
    }

    private func findLargestAmount(in text: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: broadAmountPattern) else { return nil }
        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        let matches = regex.matches(in: text, range: range)

        return matches.compactMap { match -> Double? in
            let range = match.range(at: 1)
            guard let swiftRange = Range(range, in: text) else { return nil }
            let str = String(text[swiftRange]).replacingOccurrences(of: ",", with: "")
            return Double(str)
        }
        .filter { $0 >= 10 && $0 <= 10_000_000 }  // sanity bounds
        .max()
    }
}
