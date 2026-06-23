import Foundation

/// 內部轉帳 — the only money channel between the two wallets:
///   • 記帳 wallet balance = income − expense ± 帳務校正 − 轉入理財 + 轉回記帳
///   • 理財 wallet cash    = 轉入理財 − 轉回記帳 − 買入 + 賣出
///
/// A transfer is a single transaction (no separate accounts): `investmentDeposit`
/// (記帳→理財) or `investmentWithdraw` (理財→記帳). Both are excluded from
/// income/expense analysis but DO move each wallet's balance.
final class InternalTransferService: @unchecked Sendable {
    static let shared = InternalTransferService()

    enum Direction {
        case toFinance      // 記帳 → 理財（投資入金）
        case toAccounting   // 理財 → 記帳（投資出金）
    }

    private let txRepo: TransactionRepository

    init(txRepo: TransactionRepository = TransactionRepository()) {
        self.txRepo = txRepo
    }

    /// Pure: build the single transfer transaction. Testable without a DB.
    static func makeTransfer(direction: Direction, amount: Double,
                             date: Date = Date(), note: String? = nil) -> DBTransaction {
        let id = UUID().uuidString
        let type: TransactionType = direction == .toFinance ? .investmentDeposit : .investmentWithdraw
        let dir: TransactionDirection = direction == .toFinance ? .debit : .credit
        let flow = direction == .toFinance ? "記帳 → 理財" : "理財 → 記帳"
        let desc = (note?.isEmpty == false) ? "\(flow)・\(note!)" : flow
        return DBTransaction(
            id: id,
            type: type,
            amount: amount,
            direction: dir,
            description: desc,
            transactionDate: date,
            isConfirmed: true,
            confidenceScore: 1.0,
            parsingTier: .manual,
            contentHash: id
        )
    }

    @discardableResult
    func transfer(direction: Direction, amount: Double, date: Date = Date(), note: String? = nil) async throws -> Bool {
        guard amount > 0 else { return false }
        _ = try await txRepo.create(Self.makeTransfer(direction: direction, amount: amount, date: date, note: note))
        return true
    }
}
