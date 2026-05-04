import AppIntents

struct CountinShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddTransactionIntent(),
            phrases: [
                "在 \(.applicationName) 記一筆",
                "用 \(.applicationName) 記帳",
                "在 \(.applicationName) 新增交易",
                "Add a transaction in \(.applicationName)",
                "Log expense in \(.applicationName)",
            ],
            shortTitle: "記一筆消費",
            systemImageName: "plus.circle.fill"
        )
    }

    static let shortcutTileColor: ShortcutTileColor = .teal
}
