import XCTest
@testable import Countin

final class BalanceAdjustmentServiceTests: XCTestCase {

    func test_currentBookBalance_isIncomeMinusExpense() async throws {
        let db = try DatabaseManager.makeInMemory()
        try await db.write { db in
            try DBTransaction(type: .income, amount: 5_000, direction: .credit,
                              transactionDate: Date(), isConfirmed: true,
                              contentHash: UUID().uuidString).insert(db)
            try DBTransaction(type: .expense, amount: 2_000, direction: .debit,
                              transactionDate: Date(), isConfirmed: true,
                              contentHash: UUID().uuidString).insert(db)
        }

        let service = BalanceAdjustmentService(txRepo: TransactionRepository(db: db))
        let book = try await service.currentBookBalance()
        XCTAssertEqual(book, 3_000)
    }

    func test_adjustmentTransaction_actualAboveBook_postsCreditAdjustment() throws {
        let tx = try XCTUnwrap(BalanceAdjustmentService.adjustmentTransaction(book: 3_000, actual: 3_500))
        XCTAssertEqual(tx.type, .balanceAdjustment)
        XCTAssertEqual(tx.direction, .credit)
        XCTAssertEqual(tx.amount, 500)
        XCTAssertEqual(tx.categoryId, "cat_adjustment")
    }

    func test_adjustmentTransaction_actualBelowBook_postsDebitAdjustment() throws {
        let tx = try XCTUnwrap(BalanceAdjustmentService.adjustmentTransaction(book: 3_000, actual: 2_000))
        XCTAssertEqual(tx.type, .balanceAdjustment)
        XCTAssertEqual(tx.direction, .debit)
        XCTAssertEqual(tx.amount, 1_000)
    }

    func test_adjustmentTransaction_equal_returnsNil() {
        XCTAssertNil(BalanceAdjustmentService.adjustmentTransaction(book: 3_000, actual: 3_000))
    }

    // The whole point: after an adjustment, book balance == the entered actual,
    // and the adjustment is NOT counted as monthly income/expense.
    func test_adjustment_movesBookBalance_butNotMonthlyTotals() async throws {
        let db = try DatabaseManager.makeInMemory()
        try await db.write { db in
            try DBTransaction(type: .income, amount: 5_000, direction: .credit,
                              transactionDate: Date(), isConfirmed: true,
                              contentHash: UUID().uuidString).insert(db)
            try DBTransaction(type: .expense, amount: 2_000, direction: .debit,
                              transactionDate: Date(), isConfirmed: true,
                              contentHash: UUID().uuidString).insert(db)
            // Debit adjustment of 1,000 (actual 2,000 vs book 3,000).
            try DBTransaction(categoryId: "cat_adjustment", type: .balanceAdjustment,
                              amount: 1_000, direction: .debit,
                              transactionDate: Date(), isConfirmed: true,
                              contentHash: UUID().uuidString).insert(db)
        }
        let repo = TransactionRepository(db: db)
        let now = Date(); let cal = Calendar.current
        // Book reflects the adjustment: 5000 - 2000 - 1000 = 2000.
        let book = try await repo.cumulativeSurplus()
        XCTAssertEqual(book, 2_000)
        // Monthly expense excludes the adjustment (only the real 2,000 expense).
        let expense = try await repo.monthlyTotal(
            year: cal.component(.year, from: now),
            month: cal.component(.month, from: now),
            types: [.expense, .creditCardCharge]
        )
        XCTAssertEqual(expense, 2_000)
    }
}
