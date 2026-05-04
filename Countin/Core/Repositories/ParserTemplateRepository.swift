import Foundation
import GRDB

final class ParserTemplateRepository: Repository, @unchecked Sendable {
    typealias Model = ParserTemplate

    let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    func findActive(bankCode: String? = nil) async throws -> [ParserTemplate] {
        try await db.read { db in
            var request = ParserTemplate
                .filter(Column("isActive") == true)
                .order(Column("priority").desc)
            if let bankCode {
                request = request.filter(Column("bankCode") == bankCode)
            }
            return try request.fetchAll(db)
        }
    }

    func incrementSuccess(_ id: String) async throws {
        try await db.write { db in
            try db.execute(
                sql: "UPDATE parserTemplates SET successCount = successCount + 1 WHERE id = ?",
                arguments: [id]
            )
        }
    }

    func incrementFail(_ id: String) async throws {
        try await db.write { db in
            try db.execute(
                sql: "UPDATE parserTemplates SET failCount = failCount + 1 WHERE id = ?",
                arguments: [id]
            )
        }
    }

    func upsertFromBundle(_ bundle: BankTemplateBundle) async throws {
        try await db.write { db in
            let now = Date()
            for entry in bundle.templates {
                let bodyPatternsJson = (try? String(
                    data: JSONEncoder().encode(entry.bodyPatterns), encoding: .utf8)
                ) ?? "[]"
                let fieldMappingsJson = (try? String(
                    data: JSONEncoder().encode(entry.fieldMappings), encoding: .utf8)
                ) ?? "{}"

                try db.execute(
                    sql: """
                        INSERT OR REPLACE INTO parserTemplates
                        (id, bankCode, bankName, templateName, senderPattern,
                         subjectPattern, bodyPatternsJson, fieldMappingsJson,
                         transactionType, priority, isActive, version,
                         successCount, failCount, createdAt, updatedAt)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, 0, 0, ?, ?)
                    """,
                    arguments: [
                        entry.id,
                        bundle.bankCode,
                        bundle.bankName,
                        entry.name,
                        bundle.senderPatterns.first ?? "",
                        entry.subjectPattern,
                        bodyPatternsJson,
                        fieldMappingsJson,
                        entry.transactionType,
                        entry.priority ?? 0,
                        1,
                        now,
                        now
                    ]
                )
            }
        }
    }
}
