import Foundation

/// Detects and handles duplicate transactions.
/// Primary: exact contentHash match.
/// Secondary: fuzzy time+amount match → sends to ReviewQueue as duplicate suspect.
final class DeduplicationService: @unchecked Sendable {

    static let shared = DeduplicationService()

    private let transactionRepo = TransactionRepository()

    private init() {}

    // MARK: - Exact Duplicate Check

    /// Returns true if an identical transaction already exists (by contentHash).
    func checkExactDuplicate(contentHash: String) async throws -> Bool {
        let existing = try await transactionRepo.findByContentHash(contentHash)
        return existing != nil
    }

    // MARK: - Fuzzy Duplicate Check

    struct FuzzyCheckResult: Sendable {
        let isSuspect: Bool
        let existingTransactionId: String?
        let similarity: Double
    }

    /// Returns fuzzy match candidates within a 5-minute window with same amount.
    func checkFuzzyDuplicate(
        amount: Double,
        date: Date,
        bankCode: String?,
        windowSeconds: TimeInterval = 300
    ) async throws -> FuzzyCheckResult {
        let candidates = try await transactionRepo.findPotentialDuplicates(
            amount: amount,
            date: date,
            windowSeconds: windowSeconds,
            bankCode: bankCode
        )

        guard !candidates.isEmpty else {
            return FuzzyCheckResult(isSuspect: false, existingTransactionId: nil, similarity: 0)
        }

        // Find closest time match
        let closest = candidates.min(by: {
            abs($0.transactionDate.timeIntervalSince(date)) < abs($1.transactionDate.timeIntervalSince(date))
        })!

        let timeDiff = abs(closest.transactionDate.timeIntervalSince(date))
        // Similarity: 1.0 = exact time, 0.5 = 5 minutes away
        let similarity = max(0, 1.0 - timeDiff / windowSeconds)

        return FuzzyCheckResult(
            isSuspect: similarity > 0.5,
            existingTransactionId: closest.id,
            similarity: similarity
        )
    }
}
