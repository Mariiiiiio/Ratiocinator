import XCTest
@testable import Countin

final class InternalTransferServiceTests: XCTestCase {

    func test_makeLegs_pairsOutAndInCorrectly() {
        let cash = Account(bankName: "現金", accountType: .cash, currentBalance: 10_000)
        let broker = Account(bankName: "永豐證券", accountType: .investment, currentBalance: 0)

        let legs = InternalTransferService.makeLegs(from: cash, to: broker, amount: 5_000)

        // Out leg: debit from source.
        XCTAssertEqual(legs.out.type, .internalTransfer)
        XCTAssertEqual(legs.out.direction, .debit)
        XCTAssertEqual(legs.out.accountId, cash.id)
        XCTAssertEqual(legs.out.amount, 5_000)
        XCTAssertEqual(legs.out.categoryId, "cat_transfer")

        // In leg: credit to destination.
        XCTAssertEqual(legs.into.type, .internalTransfer)
        XCTAssertEqual(legs.into.direction, .credit)
        XCTAssertEqual(legs.into.accountId, broker.id)
        XCTAssertEqual(legs.into.amount, 5_000)

        // Distinct rows.
        XCTAssertNotEqual(legs.out.id, legs.into.id)
    }

    // A transfer is neutral to the books: internalTransfer is excluded from
    // cumulativeSurplus, so moving money between accounts doesn't change it.
    func test_internalTransfer_excludedFromCumulativeSurplus() async throws {
        let db = try DatabaseManager.makeInMemory()
        try await db.write { db in
            try DBTransaction(type: .income, amount: 8_000, direction: .credit,
                              transactionDate: Date(), isConfirmed: true,
                              contentHash: UUID().uuidString).insert(db)
            try DBTransaction(type: .internalTransfer, amount: 5_000, direction: .debit,
                              transactionDate: Date(), isConfirmed: true,
                              contentHash: UUID().uuidString).insert(db)
            try DBTransaction(type: .internalTransfer, amount: 5_000, direction: .credit,
                              transactionDate: Date(), isConfirmed: true,
                              contentHash: UUID().uuidString).insert(db)
        }

        let surplus = try await TransactionRepository(db: db).cumulativeSurplus()
        XCTAssertEqual(surplus, 8_000)  // only the income counts; transfer legs ignored
    }
}
