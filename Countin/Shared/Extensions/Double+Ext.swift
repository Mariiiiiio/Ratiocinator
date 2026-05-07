import Foundation

extension Double {
    var twdString: String {
        twdString(locale: AppLanguage.currentLocale)
    }

    func twdString(locale: Locale) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "TWD"
        formatter.currencySymbol = "NT$"
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 0
        formatter.locale = locale.countinUsesEnglish ? Locale(identifier: "en_US") : Locale(identifier: "zh_TW")
        return formatter.string(from: NSNumber(value: self)) ?? "NT$\(Int(self))"
    }

    var compactTWD: String {
        compactTWD(locale: AppLanguage.currentLocale)
    }

    func compactTWD(locale: Locale) -> String {
        switch abs(self) {
        case 1_000_000...: return String(format: "NT$%.1fM", self / 1_000_000)
        case 10_000...:
            return locale.countinUsesEnglish
                ? String(format: "NT$%.1fK", self / 1_000)
                : String(format: "NT$%.1f萬", self / 10_000)
        default: return twdString(locale: locale)
        }
    }
}
