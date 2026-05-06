import AppIntents
import Foundation

/// First-class transaction record for Siri / Shortcuts. Lets shortcuts iterate
/// over recent transactions and use them as inputs to other actions.
struct TransactionEntity: AppEntity, Identifiable {
    static let typeDisplayRepresentation: TypeDisplayRepresentation =
        TypeDisplayRepresentation(name: "交易")

    static let defaultQuery = TransactionEntityQuery()

    var id: String
    var amount: Double
    var direction: String      // "debit" | "credit"
    var merchantName: String?
    var categoryName: String?
    var transactionDate: Date
    var note: String?

    var displayRepresentation: DisplayRepresentation {
        let title = merchantName ?? categoryName ?? "交易"
        let signed = (direction == "credit" ? "+" : "-") + "NT$\(Int(amount).formatted())"
        let f = DateFormatter()
        f.dateFormat = "M/d HH:mm"
        return DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(signed) · \(f.string(from: transactionDate))"
        )
    }
}

extension TransactionEntity {
    init(from tx: DBTransaction, categoryName: String? = nil) {
        self.id = tx.id
        self.amount = tx.amount
        self.direction = tx.direction.rawValue
        self.merchantName = tx.merchantName
        self.categoryName = categoryName
        self.transactionDate = tx.transactionDate
        self.note = tx.description
    }
}

struct TransactionEntityQuery: EntityQuery {
    func entities(for identifiers: [TransactionEntity.ID]) async throws -> [TransactionEntity] {
        let txRepo = TransactionRepository()
        let catRepo = CategoryRepository()
        let cats = try await catRepo.findOrdered()
        let catMap = Dictionary(uniqueKeysWithValues: cats.map { ($0.id, $0.name) })
        var results: [TransactionEntity] = []
        for id in identifiers {
            if let tx = try await txRepo.findById(id) {
                let catName = tx.categoryId.flatMap { catMap[$0] }
                results.append(TransactionEntity(from: tx, categoryName: catName))
            }
        }
        return results
    }

    func suggestedEntities() async throws -> [TransactionEntity] {
        let txRepo = TransactionRepository()
        let catRepo = CategoryRepository()
        let recents = try await txRepo.findConfirmed(limit: 10, offset: 0)
        let cats = try await catRepo.findOrdered()
        let catMap = Dictionary(uniqueKeysWithValues: cats.map { ($0.id, $0.name) })
        return recents.map { TransactionEntity(from: $0, categoryName: $0.categoryId.flatMap { catMap[$0] }) }
    }
}
