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
    /// Empty `query` returns the most-used merchants overall.
    func suggestions(matching query: String, limit: Int = 5) async throws -> [MerchantSuggestion] {
        try await db.read { db in
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            let likePattern = trimmed.isEmpty ? "%" : "%\(Self.escapeLike(trimmed))%"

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
                    GROUP BY merchantName
                    ORDER BY lastUsed DESC, freq DESC
                    LIMIT ?
                """,
                arguments: [likePattern, limit]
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

    private static func escapeLike(_ input: String) -> String {
        input.replacingOccurrences(of: "\\", with: "\\\\")
             .replacingOccurrences(of: "%", with: "\\%")
             .replacingOccurrences(of: "_", with: "\\_")
    }
}
