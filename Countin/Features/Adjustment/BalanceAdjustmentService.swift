import Foundation

/// 帳務校正 — reconciles the book balance with the user's actual balance.
///
/// The book balance is `TransactionRepository.cumulativeSurplus()` (lifetime
/// income − expense). When the user enters their real balance, this posts a
/// single correction transaction tagged `cat_adjustment`: an income record when
/// actual > book, an expense record when actual < book. This keeps the books in
/// step with reality while preserving a full, traceable history rather than
/// silently editing a balance.
/// // ponytail: global book balance; becomes per-account once 我的錢包 lands
final class BalanceAdjustmentService: @unchecked Sendable {
    static let shared = BalanceAdjustmentService()
    static let categoryId = "cat_adjustment"

    private let txRepo: TransactionRepository

    init(txRepo: TransactionRepository = TransactionRepository()) {
        self.txRepo = txRepo
    }

    /// Current book balance = lifetime income − expense.
    func currentBookBalance() async throws -> Double {
        try await txRepo.cumulativeSurplus()
    }

    /// Pure: the correction transaction needed to move `book` to `actual`, or
    /// nil when they already match (within 1 cent). Income when actual > book,
    /// expense when actual < book. Kept pure so it's unit-testable without a DB.
    static func adjustmentTransaction(book: Double, actual: Double, now: Date = Date(),
                                      label: String = "帳務校正") -> DBTransaction? {
        let diff = actual - book
        guard abs(diff) >= 0.01 else { return nil }
        return DBTransaction(
            categoryId: categoryId,
            type: .balanceAdjustment,
            amount: abs(diff),
            direction: diff > 0 ? .credit : .debit,
            description: label,
            transactionDate: now,
            isConfirmed: true,
            confidenceScore: 1.0,
            parsingTier: .manual,
            contentHash: UUID().uuidString
        )
    }

    /// Posts the correction transaction. Returns the applied diff (actual − book),
    /// or nil when no adjustment was needed.
    @discardableResult
    func adjust(toActual actual: Double, now: Date = Date(), label: String = "帳務校正") async throws -> Double? {
        let book = try await txRepo.cumulativeSurplus()
        guard let tx = Self.adjustmentTransaction(book: book, actual: actual, now: now, label: label) else { return nil }
        _ = try await txRepo.create(tx)
        return actual - book
    }
}
