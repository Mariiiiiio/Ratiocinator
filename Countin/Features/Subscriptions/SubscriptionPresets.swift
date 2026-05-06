import Foundation

/// Curated list of common subscription services in Taiwan, with sensible
/// default amounts. Tapping a preset pre-fills the form; the user can still
/// edit any field (amounts vary by plan tier).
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
    /// Amounts are starting-tier defaults — users will overwrite if on a
    /// different plan (e.g. ChatGPT Pro NT$6,500 vs Plus NT$650).
    static let all: [SubscriptionPreset] = [
        // AI / productivity
        .init(name: "ChatGPT Plus",      defaultAmount: 650,  icon: "brain",                url: "https://chatgpt.com"),
        .init(name: "Claude Pro",        defaultAmount: 650,  icon: "sparkles",             url: "https://claude.ai"),
        .init(name: "GitHub Copilot",    defaultAmount: 320,  icon: "chevron.left.slash.chevron.right", url: "https://github.com/features/copilot"),
        .init(name: "Notion",            defaultAmount: 320,  icon: "doc.text",             url: "https://notion.so"),

        // Streaming
        .init(name: "Netflix",           defaultAmount: 270,  icon: "play.tv",              url: "https://netflix.com"),
        .init(name: "Disney+",           defaultAmount: 270,  icon: "play.tv.fill",         url: "https://disneyplus.com"),
        .init(name: "YouTube Premium",   defaultAmount: 179,  icon: "play.rectangle",       url: "https://youtube.com/premium"),

        // Music
        .init(name: "Spotify",           defaultAmount: 149,  icon: "music.note",           url: "https://spotify.com"),
        .init(name: "Apple Music",       defaultAmount: 170,  icon: "music.note",           url: "https://music.apple.com"),
        .init(name: "KKBOX",             defaultAmount: 149,  icon: "music.quarternote.3",  url: "https://kkbox.com"),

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
