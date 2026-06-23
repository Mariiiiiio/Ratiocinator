import Foundation
import GRDB

/// 理財錢包 — its cash is purely derived: money transferred in from 記帳, minus
/// money transferred back, minus investment buys, plus investment sells. Total
/// 理財 assets = this cash + holdings' market value.
final class FinanceWalletService: @unchecked Sendable {
    static let shared = FinanceWalletService()

    private let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    /// 理財 cash = (轉入 − 轉回) + (賣出 − 買入), all fee-inclusive.
    func cashBalance() async throws -> Double {
        try await db.read { db in
            let transferRows = try Row.fetchAll(db, sql: """
                SELECT COALESCE(SUM(CASE
                    WHEN type = 'investmentDeposit'  THEN amount
                    WHEN type = 'investmentWithdraw' THEN -amount
                    ELSE 0 END), 0) AS net
                FROM transactions WHERE isConfirmed = 1
            """)
            let transfersNet = transferRows.first?["net"] as? Double ?? 0

            let tradeRows = try Row.fetchAll(db, sql: """
                SELECT COALESCE(SUM(CASE
                    WHEN side = 'sell' THEN quantity * price - fee
                    ELSE -(quantity * price + fee) END), 0) AS net
                FROM investmentTrades
            """)
            let tradesNet = tradeRows.first?["net"] as? Double ?? 0

            return transfersNet + tradesNet
        }
    }

    /// Total 理財 assets = cash + market value of all holdings.
    func totalAssets() async throws -> Double {
        async let cash = cashBalance()
        async let market = InvestmentService.shared.totalMarketValue()
        return try await cash + market
    }
}
