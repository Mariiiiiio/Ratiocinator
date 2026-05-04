import Foundation
import CryptoKit

// MARK: - Parser Result

struct ParserResult: Sendable {
    let bankCode: String?
    let templateId: String?
    let transactionType: TransactionType
    let amount: Double
    let currency: String
    let direction: TransactionDirection
    let merchantName: String?
    let description: String?
    let transactionDate: Date
    let cardLast4: String?
    let accountLast4: String?
    let confidenceScore: Double  // 0.0 – 1.0
    let parsingTier: ParsingTier
    let rawFields: [String: String]
    let contentHash: String

    // MARK: - Content Hash Generation

    static func generateHash(
        bankCode: String?,
        amount: Double,
        date: Date,
        cardLast4: String?,
        merchantName: String?
    ) -> String {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let dateStr = "\(components.year ?? 0)\(components.month ?? 0)\(components.day ?? 0)"
        let amountStr = String(format: "%.2f", amount)
        let raw = "\(bankCode ?? "")|\(amountStr)|\(dateStr)|\(cardLast4 ?? "")|\(merchantName ?? "")"
        let hash = SHA256.hash(data: Data(raw.utf8))
        return hash.compactMap { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Confidence Score Components

struct ConfidenceBreakdown: Sendable {
    var hasAmount: Bool = false
    var hasDate: Bool = false
    var hasBank: Bool = false
    var hasType: Bool = false
    var hasCardOrAccount: Bool = false
    var templateMatched: Bool = false

    var score: Double {
        var total = 0.0
        var max = 0.0

        // Required fields (weight: 0.3 each)
        total += hasAmount ? 0.3 : 0
        total += hasDate   ? 0.3 : 0
        max += 0.6

        // Semi-required (weight: 0.15 each)
        total += hasBank   ? 0.15 : 0
        total += hasType   ? 0.15 : 0
        max += 0.3

        // Optional (weight: 0.05 each)
        total += hasCardOrAccount ? 0.05 : 0
        max += 0.05

        // Template bonus
        let bonus = templateMatched ? 0.15 : 0.0

        let base = max > 0 ? total / max : 0
        return min(1.0, base + bonus)
    }
}
