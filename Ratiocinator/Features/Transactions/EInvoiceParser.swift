import Foundation

/// Offline parser for the LEFT QR code on Taiwan uniform e-invoices (統一發票).
///
/// Layout (財政部電子發票 QR code 規格): a fixed 77-char header —
/// 發票號碼(10) + 民國日期(7) + 隨機碼(4) + 銷售額(8, hex) + 總計額(8, hex) +
/// 買方統編(8) + 賣方統編(8) + 加密驗證(24) — followed by ":"-separated fields:
/// 營業人自訂(10) : 本QR品目數 : 總品目數 : 編碼參數 : then 品名:數量:單價 triplets.
///
/// Pure struct — fully unit-testable without a camera.
struct EInvoiceParseResult: Sendable, Equatable {
    var invoiceNumber: String
    var date: Date
    var totalAmount: Double
    var sellerTaxId: String
    var items: [Item]

    struct Item: Sendable, Equatable {
        var name: String
        var quantity: Double
        var unitPrice: Double
    }

    /// "品名、品名" summary for the AddTransaction items field.
    var itemsSummary: String {
        items.map(\.name).joined(separator: "、")
    }
}

enum EInvoiceParser {

    /// Parse the left-QR payload. Returns nil for anything that isn't a valid
    /// left QR (including the right QR, which starts with "**").
    static func parse(_ raw: String) -> EInvoiceParseResult? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.hasPrefix("**") else { return nil }   // right QR = item continuation only

        let segments = text.components(separatedBy: ":")
        guard let header = segments.first, header.count >= 77 else { return nil }

        func slice(_ start: Int, _ length: Int) -> String {
            let s = header.index(header.startIndex, offsetBy: start)
            let e = header.index(s, offsetBy: length)
            return String(header[s..<e])
        }

        let invoiceNumber = slice(0, 10)
        let rocDate = slice(10, 7)
        let totalHex = slice(29, 8)
        let sellerTaxId = slice(45, 8)

        // 民國 YYYMMDD → Date
        guard rocDate.count == 7,
              let rocYear = Int(rocDate.prefix(3)),
              let month = Int(rocDate.dropFirst(3).prefix(2)),
              let day = Int(rocDate.suffix(2)),
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        var comps = DateComponents()
        comps.year = rocYear + 1911
        comps.month = month
        comps.day = day
        comps.hour = 12
        guard let date = Calendar.current.date(from: comps) else { return nil }

        // 總計額 is zero-padded hex.
        guard let total = UInt64(totalHex, radix: 16), total > 0 else { return nil }

        // Item triplets start after: header, 營業人自訂區, 品目筆數, 總筆數, 編碼參數.
        var items: [EInvoiceParseResult.Item] = []
        if segments.count > 5 {
            let fields = Array(segments.dropFirst(5))
            var i = 0
            while i + 2 < fields.count {
                let name = fields[i].trimmingCharacters(in: .whitespaces)
                let qty = Double(fields[i + 1]) ?? 1
                let price = Double(fields[i + 2]) ?? 0
                if !name.isEmpty {
                    items.append(.init(name: name, quantity: qty, unitPrice: price))
                }
                i += 3
            }
        }

        return EInvoiceParseResult(
            invoiceNumber: invoiceNumber,
            date: date,
            totalAmount: Double(total),
            sellerTaxId: sellerTaxId,
            items: items
        )
    }
}
