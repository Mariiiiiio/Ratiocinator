import Foundation
import GRDB

/// // ponytail: no CloudKit metadata columns — journal not synced yet
/// (same call as loanRepayments); add CloudKit columns if multi-device matters.
final class TradeJournalRepository: Repository, @unchecked Sendable {
    typealias Model = TradeJournalEntry

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    func findAllOrdered() async throws -> [TradeJournalEntry] {
        try await db.read { db in
            try TradeJournalEntry.order(Column("createdAt").desc).fetchAll(db)
        }
    }

    /// Atomic close-out: writes the post-exit fields via the pure
    /// `closingOut` transform (mirrors Loan.applyingRepayment).
    func close(
        id: String,
        result: TradeJournalEntry.Result,
        followedPlan: Bool,
        emotion: TradeJournalEntry.Emotion?,
        lessonsLearned: String?
    ) async throws -> TradeJournalEntry? {
        try await db.write { db in
            guard let entry = try TradeJournalEntry.fetchOne(db, key: id) else { return nil }
            let closed = entry.closingOut(
                result: result, followedPlan: followedPlan,
                emotion: emotion, lessonsLearned: lessonsLearned)
            try closed.update(db)
            return closed
        }
    }
}
