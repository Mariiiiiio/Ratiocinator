import Foundation

extension Double {
    var twdString: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "TWD"
        formatter.currencySymbol = "NT$"
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 0
        formatter.locale = Locale(identifier: "zh_TW")
        return formatter.string(from: NSNumber(value: self)) ?? "NT$\(Int(self))"
    }

    var compactTWD: String {
        switch abs(self) {
        case 1_000_000...: return String(format: "NT$%.1fM", self / 1_000_000)
        case 10_000...:    return String(format: "NT$%.1f萬", self / 10_000)
        default:           return twdString
        }
    }
}
