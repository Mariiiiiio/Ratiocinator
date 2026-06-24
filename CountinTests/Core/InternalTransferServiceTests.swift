import XCTest
@testable import Countin

final class InternalTransferServiceTests: XCTestCase {

    func test_makeTransfer_toFinance_isInvestmentDepositDebit() {
        let tx = InternalTransferService.makeTransfer(direction: .toFinance, amount: 5_000)
        XCTAssertEqual(tx.type, .investmentDeposit)
        XCTAssertEqual(tx.direction, .debit)
        XCTAssertEqual(tx.amount, 5_000)
        XCTAssertEqual(tx.id, tx.contentHash)
    }

    func test_makeTransfer_toAccounting_isInvestmentWithdrawCredit() {
        let tx = InternalTransferService.makeTransfer(direction: .toAccounting, amount: 3_000)
        XCTAssertEqual(tx.type, .investmentWithdraw)
        XCTAssertEqual(tx.direction, .credit)
        XCTAssertEqual(tx.amount, 3_000)
    }

    // Two-wallet model: a 記帳→理財 transfer reduces the 記帳 balance and increases
    // 理財 cash, and is excluded from income/expense analysis.
    func test_transfer_movesBetweenWallets_excludedFromIncomeExpense() async throws {
        let db = try DatabaseManager.makeInMemory()
        try await db.write { db in
            try DBTransaction(type: .income, amount: 10_000, direction: .credit,
                              transactionDate: Date(), isConfirmed: true,
                              contentHash: UUID().uuidString).insert(db)
            try InternalTransferService.makeTransfer(direction: .toFinance, amount: 4_000).insert(db)
        }
        let txRepo = TransactionRepository(db: db)

        // 記帳 wallet = 10,000 income − 4,000 moved to 理財 = 6,000.
        let accounting = try await txRepo.cumulativeSurplus()
        XCTAssertEqual(accounting, 6_000)

        // 理財 cash = 4,000 transferred in.
        let financeCash = try await FinanceWalletService(db: db).cashBalance()
        XCTAssertEqual(financeCash, 4_000)

        // The transfer is NOT counted as income.
        let now = Date(); let cal = Calendar.current
        let income = try await txRepo.monthlyTotal(
            year: cal.component(.year, from: now), month: cal.component(.month, from: now),
            types: [.income, .refund])
        XCTAssertEqual(income, 10_000)
    }

    // 理財 cash also reflects investment buys/sells.
    func test_financeCash_reflectsTradesAndTransfers() async throws {
        let db = try DatabaseManager.makeInMemory()
        try await db.write { db in
            try InternalTransferService.makeTransfer(direction: .toFinance, amount: 10_000).insert(db)
            try Holding(id: "h1", symbol: "2330", name: "台積電", assetType: .stock, currentPrice: 600).insert(db)
            try InvestmentTrade(holdingId: "h1", side: .buy, quantity: 10, price: 600, fee: 50, tradeDate: Date()).insert(db)
        }
        // 10,000 in − (10×600 + 50) buy = 3,950 cash left.
        let cash = try await FinanceWalletService(db: db).cashBalance()
        XCTAssertEqual(cash, 3_950)
    }
}
