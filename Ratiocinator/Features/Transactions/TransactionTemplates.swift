import Foundation

/// Pinned quick-entry templates (早餐 65、通勤 30…), shown as chips at the top
/// of the add sheet. Stored as self-contained values in UserDefaults — no
/// foreign keys, so deleting the source transaction can't break a template.
/// // ponytail: UserDefaults JSON, cap 6. A table + management UI only if
/// users outgrow this.
struct TransactionTemplate: Codable, Identifiable, Equatable, Sendable {
    var id: String = UUID().uuidString
    var typeRaw: String
    var categoryId: String?
    var amount: Double
    var merchantName: String?
    var items: String?
    var note: String?

    /// Chip label: merchant (or category-less fallback) + integer amount.
    var label: String {
        let name = merchantName ?? note ?? "範本"
        return "\(name) \(Int(amount))"
    }
}

enum TransactionTemplateStore {
    static let key = "ratiocinator.transactionTemplates"
    static let maxCount = 6

    static func load() -> [TransactionTemplate] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let templates = try? JSONDecoder().decode([TransactionTemplate].self, from: data)
        else { return [] }
        return templates
    }

    private static func save(_ templates: [TransactionTemplate]) {
        if let data = try? JSONEncoder().encode(templates) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    /// Pin a transaction as a template. Newest first, deduped by
    /// (merchant, amount, type), capped at `maxCount`.
    static func pin(_ tx: DBTransaction) {
        var templates = load()
        templates.removeAll {
            $0.merchantName == tx.merchantName && $0.amount == tx.amount && $0.typeRaw == tx.type.rawValue
        }
        templates.insert(TransactionTemplate(
            typeRaw: tx.type.rawValue,
            categoryId: tx.categoryId,
            amount: tx.amount,
            merchantName: tx.merchantName,
            items: tx.items,
            note: tx.description
        ), at: 0)
        save(Array(templates.prefix(maxCount)))
    }

    static func remove(_ template: TransactionTemplate) {
        save(load().filter { $0.id != template.id })
    }
}
