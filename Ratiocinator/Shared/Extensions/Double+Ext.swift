import Foundation

extension Double {
    var twdString: String {
        twdString(locale: AppLanguage.currentLocale)
    }

    /// Formats in the user's home/display currency (Settings → 幣別). Despite the
    /// legacy name this is NOT hard-coded to TWD. // ponytail: name kept to avoid
    /// churning ~90 call sites; read it as "home-currency string".
    func twdString(locale: Locale) -> String {
        AppCurrency.current.format(self, locale: locale)
    }

    /// Format as money in an explicit currency (USD, HKD, JPY, …) — used for
    /// per-holding native amounts. Always honours the given code, independent of
    /// the home-currency setting.
    func money(_ currency: String, locale: Locale) -> String {
        let code = currency.trimmingCharacters(in: .whitespaces).isEmpty ? "TWD" : currency.uppercased()
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        if code == "TWD" { formatter.currencySymbol = "NT$" }
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = (code == "JPY" || code == "TWD") ? 0 : 2
        formatter.locale = locale.ratiocinatorUsesEnglish ? Locale(identifier: "en_US") : Locale(identifier: "zh_TW")
        return formatter.string(from: NSNumber(value: self)) ?? "\(code) \(self)"
    }

    var compactTWD: String {
        compactTWD(locale: AppLanguage.currentLocale)
    }

    func compactTWD(locale: Locale) -> String {
        let symbol = AppCurrency.current.symbol
        switch abs(self) {
        case 1_000_000...: return String(format: "%@%.1fM", symbol, self / 1_000_000)
        case 10_000...:
            return locale.ratiocinatorUsesEnglish
                ? String(format: "%@%.1fK", symbol, self / 1_000)
                : String(format: "%@%.1f萬", symbol, self / 10_000)
        default: return twdString(locale: locale)
        }
    }
}
