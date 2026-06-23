import Foundation

/// 內部轉帳 — the bridge between 記帳 and 理財. Moves money between two accounts
/// as a paired (out / in) `internalTransfer`: excluded from income / expense /
/// analytics (and from cumulativeSurplus), so it never reads as spending or
/// earning. Both account balances are adjusted; total assets stay the same.
/// // ponytail: legs linked implicitly by same date+description, no pairedTransferId
/// (that column self-references transactions → circular FK). Add the link + a
/// paired-delete together when deleting one leg needs to find its partner.
final class InternalTransferService: @unchecked Sendable {
    static let shared = InternalTransferService()

    private let txRepo: TransactionRepository
    private let accountRepo: AccountRepository

    init(txRepo: TransactionRepository = TransactionRepository(),
         accountRepo: AccountRepository = AccountRepository()) {
        self.txRepo = txRepo
        self.accountRepo = accountRepo
    }

    /// Pure: build the paired out/in legs for a transfer. Kept pure so it's
    /// unit-testable without a DB.
    static func makeLegs(from source: Account, to dest: Account, amount: Double,
                         date: Date = Date(), note: String? = nil) -> (out: DBTransaction, into: DBTransaction) {
        let outId = UUID().uuidString
        let inId = UUID().uuidString
        let flow = "\(source.bankName) → \(dest.bankName)"
        let desc = (note?.isEmpty == false) ? "\(flow)・\(note!)" : flow

        let out = DBTransaction(
            id: outId, accountId: source.id, categoryId: "cat_transfer",
            type: .internalTransfer, amount: amount, direction: .debit,
            description: desc, transactionDate: date,
            isConfirmed: true, confidenceScore: 1.0, parsingTier: .manual, contentHash: outId
        )
        let into = DBTransaction(
            id: inId, accountId: dest.id, categoryId: "cat_transfer",
            type: .internalTransfer, amount: amount, direction: .credit,
            description: desc, transactionDate: date,
            isConfirmed: true, confidenceScore: 1.0, parsingTier: .manual, contentHash: inId
        )
        return (out, into)
    }

    @discardableResult
    func transfer(from source: Account, to dest: Account, amount: Double,
                  date: Date = Date(), note: String? = nil) async throws -> Bool {
        guard source.id != dest.id, amount > 0 else { return false }
        let legs = Self.makeLegs(from: source, to: dest, amount: amount, date: date, note: note)
        _ = try await txRepo.create(legs.out)
        _ = try await txRepo.create(legs.into)
        try await accountRepo.updateBalance(source.id, newBalance: source.currentBalance - amount)
        try await accountRepo.updateBalance(dest.id, newBalance: dest.currentBalance + amount)
        return true
    }
}
