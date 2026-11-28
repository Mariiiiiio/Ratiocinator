import Foundation

/// CSV export / import for the transactions ledger.
///
/// Export writes every confirmed transaction; import accepts the same format
/// (or a subset of its columns) and dedupes by a deterministic content hash,
/// so importing the same file twice never creates duplicates.
///
/// Serialization / parsing are pure static functions — unit-testable without a DB.
final class TransactionCSVService: @unchecked Sendable {

    static let shared = TransactionCSVService()

    static let header = "date,type,direction,amount,currency,originalAmount,originalCurrency,category,merchant,items,note"

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    // MARK: - Export

    /// Serialize transactions into CSV text. `categoryNames` maps id → name.
    static func serialize(_ transactions: [DBTransaction], categoryNames: [String: String]) -> String {
        var lines = [header]
        for tx in transactions {
            let fields = [
                dateFormatter.string(from: tx.transactionDate),
                tx.type.rawValue,
                tx.direction.rawValue,
                String(tx.amount),
                tx.currency,
                tx.originalAmount.map { String($0) } ?? "",
                tx.originalCurrency ?? "",
                tx.categoryId.flatMap { categoryNames[$0] } ?? "",
                tx.merchantName ?? "",
                tx.items ?? "",
                tx.description ?? ""
            ]
            lines.append(fields.map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    private static func escape(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") {
            return "\"\(field.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return field
    }

    /// Export all confirmed transactions to a temp CSV file and return its URL.
    func exportAll() async throws -> URL {
        let txs = try await TransactionRepository().findConfirmed(limit: 100_000, offset: 0)
        let cats = try await CategoryRepository().findOrdered()
        let names = Dictionary(uniqueKeysWithValues: cats.map { ($0.id, $0.name) })
        let csv = Self.serialize(txs, categoryNames: names)

        let stamp = Self.dateFormatter.string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: " ", with: "_")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Ratiocinator-\(stamp).csv")
        try csv.data(using: .utf8)?.write(to: url)
        return url
    }

    // MARK: - Import

    struct ParsedRow: Sendable, Equatable {
        var date: Date
        var type: String
        var amount: Double
        var merchant: String?
        var categoryName: String?
        var note: String?
        var items: String?
    }

    struct ImportResult: Sendable {
        var imported = 0
        var skippedDuplicates = 0
        var skippedInvalid = 0
    }

    /// Parse CSV text into rows. Columns are matched by header name, so both
    /// our full export format and a minimal `date,type,amount,merchant,category,note`
    /// file work. Unknown types default to expense.
    static func parse(_ text: String) -> [ParsedRow] {
        let rows = parseRaw(text)
        guard let headerRow = rows.first else { return [] }
        let cols = headerRow.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        func idx(_ name: String) -> Int? { cols.firstIndex(of: name) }
        guard let dateIdx = idx("date"), let amountIdx = idx("amount") else { return [] }
        let typeIdx = idx("type")
        let merchantIdx = idx("merchant")
        let categoryIdx = idx("category")
        let noteIdx = idx("note")
        let itemsIdx = idx("items")

        var result: [ParsedRow] = []
        for row in rows.dropFirst() {
            guard row.count > max(dateIdx, amountIdx) else { continue }
            guard let date = parseDate(row[dateIdx]),
                  let amount = Double(row[amountIdx].trimmingCharacters(in: .whitespaces)),
                  amount > 0 else { continue }
            func field(_ i: Int?) -> String? {
                guard let i, i < row.count else { return nil }
                let v = row[i].trimmingCharacters(in: .whitespaces)
                return v.isEmpty ? nil : v
            }
            result.append(ParsedRow(
                date: date,
                type: field(typeIdx) ?? "expense",
                amount: amount,
                merchant: field(merchantIdx),
                categoryName: field(categoryIdx),
                note: field(noteIdx),
                items: field(itemsIdx)
            ))
        }
        return result
    }

    private static func parseDate(_ raw: String) -> Date? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        if let d = dateFormatter.date(from: s) { return d }
        for format in ["yyyy-MM-dd", "yyyy/MM/dd", "yyyy/M/d"] {
            let f = DateFormatter()
            f.dateFormat = format
            f.locale = Locale(identifier: "en_US_POSIX")
            if let d = f.date(from: s) { return d }
        }
        return nil
    }

    /// Minimal CSV tokenizer with quoted-field support ("" as escaped quote).
    static func parseRaw(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var field = ""
        var row: [String] = []
        var inQuotes = false
        var iterator = text.makeIterator()
        var pending: Character?

        func endField() { row.append(field); field = "" }
        func endRow() {
            endField()
            if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
            row = []
        }

        while let c = pending ?? iterator.next() {
            pending = nil
            if inQuotes {
                if c == "\"" {
                    if let next = iterator.next() {
                        if next == "\"" { field.append("\"") } else { inQuotes = false; pending = next }
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(c)
                }
            } else {
                switch c {
                case "\"": inQuotes = true
                case ",": endField()
                case "\n": endRow()
                case "\r": break
                default: field.append(c)
                }
            }
        }
        endRow()
        return rows
    }

    /// Deterministic hash so re-importing the same file skips existing rows.
    static func importHash(_ row: ParsedRow) -> String {
        let stamp = dateFormatter.string(from: row.date)
        return "csv-\(stamp)|\(row.type)|\(row.amount)|\(row.merchant ?? "")"
    }

    /// Import parsed rows: resolve category by name (fallback: classifier),
    /// dedupe by content hash, create confirmed manual transactions.
    func importRows(_ rows: [ParsedRow]) async throws -> ImportResult {
        let txRepo = TransactionRepository()
        let cats = try await CategoryRepository().findOrdered()
        let byName = Dictionary(cats.map { ($0.name, $0.id) }, uniquingKeysWith: { a, _ in a })

        var result = ImportResult()
        for row in rows {
            let type = TransactionType(rawValue: row.type) ?? .expense
            let hash = Self.importHash(row)
            if let _ = try await txRepo.findByContentHash(hash) {
                result.skippedDuplicates += 1
                continue
            }
            let categoryId = row.categoryName.flatMap { byName[$0] }
                ?? ClassificationService.shared.classify(merchantName: row.merchant, type: type)
            let direction: TransactionDirection = (type == .income || type == .refund) ? .credit : .debit
            let tx = DBTransaction(
                accountId: nil,
                cardId: nil,
                categoryId: categoryId,
                type: type,
                amount: row.amount,
                currency: "TWD",
                direction: direction,
                merchantName: row.merchant,
                description: row.note,
                items: row.items,
                transactionDate: row.date,
                isConfirmed: true,
                confidenceScore: 1.0,
                parsingTier: .manual,
                contentHash: hash,
                bankCode: nil,
                cardLast4: nil
            )
            do {
                _ = try await txRepo.create(tx)
                result.imported += 1
            } catch {
                result.skippedInvalid += 1
            }
        }
        return result
    }
}
