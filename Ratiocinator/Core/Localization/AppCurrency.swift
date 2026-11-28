import Foundation

/// User's home / display currency (Settings → 幣別).
///
/// This is a RELABEL setting: stored amounts carry no currency tag, so switching
/// does NOT FX-convert past entries — it changes how every amount is formatted.
/// Investment aggregates (computed in TWD) are re-expressed into this currency at
/// current FX. Per-holding native amounts keep their own currency.
/// // ponytail: 8 common currencies; add a case here if more are needed.
enum AppCurrency: String, CaseIterable, Identifiable {
    case twd, usd, jpy, eur, hkd, cny, gbp, krw

    static let storageKey = "ratiocinator.homeCurrency"

    /// Current selection from UserDefaults (defaults to TWD).
    static var current: AppCurrency {
        UserDefaults.standard.string(forKey: storageKey).flatMap(AppCurrency.init(rawValue:)) ?? .twd
    }

    var id: String { rawValue }
    var code: String { rawValue.uppercased() }

    /// Display symbol. CNY uses "CN¥" to disambiguate from JPY's "¥".
    var symbol: String {
        switch self {
        case .twd: "NT$"
        case .usd: "$"
        case .jpy: "¥"
        case .eur: "€"
        case .hkd: "HK$"
        case .cny: "CN¥"
        case .gbp: "£"
        case .krw: "₩"
        }
    }

    /// Currencies without minor units show 0 decimals.
    var fractionDigits: Int {
        switch self {
        case .twd, .jpy, .krw: 0
        default: 2
        }
    }

    /// Label for the settings picker (localized via Localizable.strings).
    var titleKey: String {
        switch self {
        case .twd: "新台幣 (NT$)"
        case .usd: "美元 ($)"
        case .jpy: "日圓 (¥)"
        case .eur: "歐元 (€)"
        case .hkd: "港幣 (HK$)"
        case .cny: "人民幣 (CN¥)"
        case .gbp: "英鎊 (£)"
        case .krw: "韓元 (₩)"
        }
    }

    /// Format a value in this currency.
    func format(_ value: Double, locale: Locale) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        formatter.currencySymbol = symbol
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = fractionDigits
        formatter.locale = locale.ratiocinatorUsesEnglish ? Locale(identifier: "en_US") : Locale(identifier: "zh_TW")
        return formatter.string(from: NSNumber(value: value)) ?? "\(symbol)\(Int(value))"
    }
}
