import Foundation
import SwiftUI

enum AppConstants {
    enum Sync {
        static let reviewThreshold: Double = 0.7   // Confidence below this → ReviewQueue
        static let autoConfirmThreshold: Double = 0.85
        static let bgRefreshMinInterval: TimeInterval = 15 * 60  // 15 minutes
        static let maxMessagesPerSync = 200
        static let maxRetryCount = 3
        static let fuzzyDedupWindowSeconds: TimeInterval = 300   // 5 minutes
    }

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
        static let encryptionKey    = "com.countin.app.encryptionKey"
        static let gmailAccessToken = "com.countin.gmail.accessToken"
    }

    enum UserDefaultsKeys {
        static let lastSyncWatermark = "com.countin.lastSyncWatermark"
        static let hasCompletedOnboarding = "com.countin.hasCompletedOnboarding"
        static let selectedCurrency = "com.countin.selectedCurrency"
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
