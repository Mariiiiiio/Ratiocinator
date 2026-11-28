import Foundation

/// Curated list of common subscription services in Taiwan.
///
/// Prices are intentionally conservative defaults:
/// - Taiwan official TWD prices are stored as exact TWD amounts where available.
/// - USD-billed services use the official monthly USD price converted at a
///   practical NT$32/USD planning rate, then rounded to a clean NT$ amount.
///   Actual card statements can vary with exchange rate and foreign transaction fee.
struct SubscriptionPreset: Identifiable, Sendable {
    let id: String       // also used as display name
    let name: String
    let defaultAmount: Double
    let cycle: Subscription.Cycle
    let icon: String     // SF Symbol
    let url: String?

    init(
        name: String,
        defaultAmount: Double,
        cycle: Subscription.Cycle = .monthly,
        icon: String,
        url: String? = nil
    ) {
        self.id = name
        self.name = name
        self.defaultAmount = defaultAmount
        self.cycle = cycle
        self.icon = icon
        self.url = url
    }
}

enum SubscriptionPresets {
    /// Common subscriptions in Taiwan, ordered roughly by popularity.
    static let all: [SubscriptionPreset] = [
        // AI / productivity
        .init(name: "ChatGPT Plus",      defaultAmount: 650,  icon: "brain",                url: "https://chatgpt.com"), // USD 20/mo
        .init(name: "Claude Pro",        defaultAmount: 650,  icon: "sparkles",             url: "https://claude.ai"),   // USD 20/mo
        .init(name: "GitHub Copilot Pro", defaultAmount: 320, icon: "chevron.left.slash.chevron.right", url: "https://github.com/features/copilot"), // USD 10/mo
        .init(name: "Notion Plus",       defaultAmount: 320,  icon: "doc.text",             url: "https://notion.so"),   // USD 10/mo

        // Streaming
        .init(name: "YouTube Premium",   defaultAmount: 199,  icon: "play.rectangle",       url: "https://youtube.com/premium"),
        .init(name: "YouTube Premium Lite", defaultAmount: 119, icon: "play.rectangle",     url: "https://youtube.com/premium"),
        .init(name: "Disney+ Standard",  defaultAmount: 285,  icon: "play.tv.fill",         url: "https://disneyplus.com"),
        .init(name: "Disney+ Premium",   defaultAmount: 335,  icon: "play.tv.fill",         url: "https://disneyplus.com"),
        .init(name: "Netflix Standard",  defaultAmount: 390,  icon: "play.tv",              url: "https://netflix.com"),

        // Music
        .init(name: "Spotify Individual", defaultAmount: 168, icon: "music.note",           url: "https://spotify.com"),
        .init(name: "Apple Music",       defaultAmount: 165,  icon: "music.note",           url: "https://music.apple.com"),
        .init(name: "KKBOX",             defaultAmount: 159,  icon: "music.quarternote.3",  url: "https://kkbox.com"),

        // Apple
        .init(name: "iCloud+ 200GB",     defaultAmount: 90,   icon: "icloud",               url: "https://apple.com/icloud"),
        .init(name: "iCloud+ 2TB",       defaultAmount: 300,  icon: "icloud.fill",          url: "https://apple.com/icloud"),
        .init(name: "Apple One",         defaultAmount: 295,  icon: "apple.logo",           url: "https://apple.com/apple-one"),

        // Cloud / tools
        .init(name: "Microsoft 365",     defaultAmount: 219,  icon: "doc.fill",             url: "https://microsoft.com/microsoft-365"),
        .init(name: "Google One",        defaultAmount: 65,   icon: "externaldrive",        url: "https://one.google.com"),
        .init(name: "Adobe Creative Cloud", defaultAmount: 1680, icon: "paintbrush",        url: "https://adobe.com"),
        .init(name: "Figma",             defaultAmount: 480,  icon: "rectangle.stack",      url: "https://figma.com"),
        .init(name: "Dropbox",           defaultAmount: 320,  icon: "cube.box",             url: "https://dropbox.com"),

        // Lifestyle
        .init(name: "World Gym",         defaultAmount: 1188, icon: "figure.strengthtraining.functional", url: nil),
        .init(name: "中華電信",          defaultAmount: 599,  icon: "antenna.radiowaves.left.and.right", url: nil),
        .init(name: "Costco 會員",       defaultAmount: 1500, cycle: .yearly, icon: "cart", url: "https://costco.com.tw"),
    ]
}
