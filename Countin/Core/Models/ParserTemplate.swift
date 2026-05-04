import Foundation
import GRDB

struct ParserTemplate: Codable, FetchableRecord, PersistableRecord, Identifiable, Sendable {
    static let databaseTableName = "parserTemplates"

    var id: String
    var bankCode: String
    var bankName: String
    var templateName: String
    var senderPattern: String      // Regex for from address
    var subjectPattern: String?    // Regex for subject
    var bodyPatternsJson: String   // JSON: [String] - array of regex patterns
    var fieldMappingsJson: String  // JSON: { "amount": 1, "date": 2, ... }
    var transactionType: String?   // Default TransactionType.rawValue
    var priority: Int
    var isActive: Bool
    var version: Int
    var successCount: Int
    var failCount: Int
    var createdAt: Date
    var updatedAt: Date

    // MARK: - Computed

    var bodyPatterns: [String] {
        guard let data = bodyPatternsJson.data(using: .utf8),
              let arr = try? JSONDecoder().decode([String].self, from: data)
        else { return [] }
        return arr
    }

    var fieldMappings: [String: Int] {
        guard let data = fieldMappingsJson.data(using: .utf8),
              let dict = try? JSONDecoder().decode([String: Int].self, from: data)
        else { return [:] }
        return dict
    }
}

// MARK: - Template Bundle (for JSON file loading)

struct BankTemplateBundle: Codable {
    var bankCode: String
    var bankName: String
    var senderPatterns: [String]
    var templates: [BankTemplateEntry]
}

struct BankTemplateEntry: Codable {
    var id: String
    var name: String
    var subjectPattern: String?
    var bodyPatterns: [String]
    var fieldMappings: [String: Int]
    var transactionType: String?
    var dateFormat: String?
    var priority: Int?
}
