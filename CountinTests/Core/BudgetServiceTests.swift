import XCTest
@testable import Countin

final class BudgetServiceTests: XCTestCase {

    func test_budgetProgress_includesTransactionsCreatedBeforeBudget() async throws {
        let db = try DatabaseManager.makeInMemory()
        let service = BudgetService(
            db: db,
            budgetRepo: BudgetRepository(db: db),
            catRepo: CategoryRepository(db: db)
        )

        let transaction = DBTransaction(
            categoryId: "cat_food",
            type: .expense,
            amount: 120,
            direction: .debit,
            merchantName: "711",
            transactionDate: Date(),
            isConfirmed: true,
            contentHash: UUID().uuidString
        )

        try await db.write { db in
            try transaction.insert(db)
            try Budget(categoryId: nil, monthlyAmount: 1_000).insert(db)
            try Budget(categoryId: "cat_food", monthlyAmount: 500).insert(db)
        }

        let progresses = try await service.currentProgress()
        let totalBudget = try XCTUnwrap(progresses.first { $0.budget.categoryId == nil })
        let foodBudget = try XCTUnwrap(progresses.first { $0.budget.categoryId == "cat_food" })

        XCTAssertEqual(totalBudget.spent, 120)
        XCTAssertEqual(foodBudget.spent, 120)
    }
}
