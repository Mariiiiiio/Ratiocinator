import Foundation
import SwiftUI

enum AppConstants {
    enum Colors {
        static let expense     = Color(hex: "#FF4444")
        static let income      = Color(hex: "#44AA44")
        static let transfer    = Color(hex: "#4488BB")
        static let investment  = Color(hex: "#8844CC")
        static let creditPay   = Color(hex: "#FF8800")
        static let background  = Color(.systemBackground)
        static let secondaryBg = Color(.secondarySystemBackground)
        static let accent      = Color.blue
    }

    enum Keychain {
        static let encryptionKey = "com.ratiocinator.app.encryptionKey"
    }

    enum UserDefaultsKeys {
        static let hasCompletedOnboarding = "com.ratiocinator.hasCompletedOnboarding"
        static let selectedCurrency = "com.ratiocinator.selectedCurrency"
    }
}

// MARK: - Color Hex Initializer

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(.sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255)
    }
}
