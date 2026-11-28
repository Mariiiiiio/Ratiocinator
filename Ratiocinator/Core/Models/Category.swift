import Foundation
import GRDB

struct Category: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "categories"

    var id: String
    var name: String
    var icon: String?           // SF Symbol name
    var colorHex: String?
    var transactionType: String?  // Maps to TransactionType.rawValue
    var parentId: String?
    var isSystem: Bool
    var sortOrder: Int
    var createdAt: Date

    var color: String { colorHex ?? "#AAAAAA" }
    var sfSymbol: String { icon ?? "questionmark.circle" }
}
