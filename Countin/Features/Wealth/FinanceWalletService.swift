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

    /// 理財 cash in TWD = (轉入 − 轉回, already TWD) + (賣出 − 買入, per holding
    /// currency, converted to TWD at current FX). // ponytail: current FX, not
    /// historical — fine for a personal wallet snapshot.
    func cashBalance() async throws -> Double {
        // Transfers are always TWD.
        let transfersNet: Double = try await db.read { db in
            let rows = try Row.fetchAll(db, sql: """
                SELECT COALESCE(SUM(CASE
                    WHEN type = 'investmentDeposit'  THEN amount
                    WHEN type = 'investmentWithdraw' THEN -amount
                    ELSE 0 END), 0) AS net
                FROM transactions WHERE isConfirmed = 1
            """)
            return rows.first?["net"] as? Double ?? 0
        }

        // Trade cashflow grouped by the holding's currency.
        let tradeNets: [(currency: String, net: Double)] = try await db.read { db in
            try Row.fetchAll(db, sql: """
                SELECT h.currency AS cur, COALESCE(SUM(CASE
                    WHEN t.side = 'sell' THEN t.quantity * t.price - t.fee
                    ELSE -(t.quantity * t.price + t.fee) END), 0) AS net
                FROM investmentTrades t JOIN holdings h ON t.holdingId = h.id
                GROUP BY h.currency
            """).map { ($0["cur"] as? String ?? "TWD", $0["net"] as? Double ?? 0) }
        }

        var tradesTWD = 0.0
        for entry in tradeNets {
            let rate = (try? await QuoteService.shared.rateToTWD(entry.currency)) ?? 1
            tradesTWD += entry.net * rate
        }
        return transfersNet + tradesTWD
    }

    /// Total 理財 assets = cash + market value of all holdings.
    func totalAssets() async throws -> Double {
        async let cash = cashBalance()
        async let market = InvestmentService.shared.totalMarketValue()
        return try await cash + market
    }
}
