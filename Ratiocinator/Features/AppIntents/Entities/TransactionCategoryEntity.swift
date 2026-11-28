import AppIntents
import Foundation

/// First-class category for Siri / Shortcuts. Lets users say "在 Ratiocinator 記
/// 100 元餐飲" and have Siri resolve "餐飲" to a real Category row.
struct TransactionCategoryEntity: AppEntity, Identifiable {
    static let typeDisplayRepresentation: TypeDisplayRepresentation =
        TypeDisplayRepresentation(name: "分類")

    static let defaultQuery = TransactionCategoryQuery()

    var id: String
    var name: String
    var iconName: String?
    var colorHex: String?
    var transactionType: String?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

extension TransactionCategoryEntity {
    init(from category: Category) {
        self.id = category.id
        self.name = category.name
        self.iconName = category.icon
        self.colorHex = category.colorHex
        self.transactionType = category.transactionType
    }
}

struct TransactionCategoryQuery: EntityQuery {
    func entities(for identifiers: [TransactionCategoryEntity.ID]) async throws -> [TransactionCategoryEntity] {
        let repo = CategoryRepository()
        let all = try await repo.findOrdered()
        let set = Set(identifiers)
        return all.filter { set.contains($0.id) }.map(TransactionCategoryEntity.init(from:))
    }

    func suggestedEntities() async throws -> [TransactionCategoryEntity] {
        let repo = CategoryRepository()
        return try await repo.findOrdered().map(TransactionCategoryEntity.init(from:))
    }
}
