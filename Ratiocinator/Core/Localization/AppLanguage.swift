import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case zhHant
    case english

    static let storageKey = "ratiocinator.appLanguage"

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .system: "跟隨系統"
        case .zhHant: "繁體中文"
        case .english: "English"
        }
    }

    var locale: Locale? {
        switch self {
        case .system: nil
        case .zhHant: Locale(identifier: "zh-Hant")
        case .english: Locale(identifier: "en")
        }
    }
}
