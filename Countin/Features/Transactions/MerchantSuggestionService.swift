import Foundation
@preconcurrency import GRDB

/// Suggests merchant names from the user's history as they type.
/// Ranking: most-recently-used first, then most-frequent.
struct MerchantSuggestion: Identifiable, Sendable, Hashable {
    let name: String
    let lastUsed: Date
    let frequency: Int
    var id: String { name }
}

final class MerchantSuggestionService: @unchecked Sendable {

    static let shared = MerchantSuggestionService()

    private let db: DatabaseManager

    init(db: DatabaseManager = .shared) {
        self.db = db
    }

    /// Returns suggestions whose name contains `query` (case-insensitive).
    /// Empty `query` returns the most-used merchants overall. Pass `types`
    /// to restrict to a transaction-type universe (e.g. income sources), and
    /// `categoryId` to restrict to merchants used in that category (智慧建議).
    func suggestions(matching query: String, limit: Int = 5, types: [String]? = nil, categoryId: String? = nil) async throws -> [MerchantSuggestion] {
        try await db.read { db in
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            let likePattern = trimmed.isEmpty ? "%" : "%\(Self.escapeLike(trimmed))%"

            var typeClause = ""
            var args: [DatabaseValueConvertible] = [likePattern]
            if let types, !types.isEmpty {
                typeClause = " AND type IN (\(types.map { _ in "?" }.joined(separator: ",")))"
                args.append(contentsOf: types)
            }
            if let categoryId {
                typeClause += " AND categoryId = ?"
                args.append(categoryId)
            }
            args.append(limit)

            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT merchantName,
                           MAX(transactionDate) AS lastUsed,
                           COUNT(*) AS freq
                    FROM transactions
                    WHERE merchantName IS NOT NULL
                      AND merchantName <> ''
                      AND merchantName LIKE ? ESCAPE '\\'
                      \(typeClause)
                    GROUP BY merchantName
                    ORDER BY lastUsed DESC, freq DESC
                    LIMIT ?
                """,
                arguments: StatementArguments(args)
            )

            return rows.compactMap { row in
                guard let name: String = row["merchantName"],
                      let lastUsed: Date = row["lastUsed"],
                      let freq: Int = row["freq"]
                else { return nil }
                return MerchantSuggestion(name: name, lastUsed: lastUsed, frequency: freq)
            }
        }
    }

    /// Distinct items previously bought at `merchant`, most recent first.
    /// The free-text items column is split on common separators (、 ， , / space)
    /// so "拿鐵、可頌" yields two chips.
    func itemSuggestions(forMerchant merchant: String, limit: Int = 8) async throws -> [String] {
        let trimmed = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let rows: [String] = try await db.read { db in
            try String.fetchAll(
                db,
                sql: """
                    SELECT items FROM transactions
                    WHERE merchantName = ?
                      AND items IS NOT NULL AND items <> ''
                    ORDER BY transactionDate DESC
                    LIMIT 30
                """,
                arguments: [trimmed]
            )
        }
        var seen = Set<String>()
        var result: [String] = []
        for raw in rows {
            let parts = raw.split(whereSeparator: { "、，,/ ".contains($0) })
            for part in parts {
                let item = String(part).trimmingCharacters(in: .whitespaces)
                guard !item.isEmpty, !seen.contains(item) else { continue }
                seen.insert(item)
                result.append(item)
                if result.count >= limit { return result }
            }
        }
        return result
    }

    private static func escapeLike(_ input: String) -> String {
        input.replacingOccurrences(of: "\\", with: "\\\\")
             .replacingOccurrences(of: "%", with: "\\%")
             .replacingOccurrences(of: "_", with: "\\_")
    }
}
