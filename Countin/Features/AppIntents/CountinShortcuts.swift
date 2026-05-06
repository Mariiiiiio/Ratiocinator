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

        AppShortcut(
            intent: LogQuickExpenseIntent(),
            phrases: [
                "在 \(.applicationName) 快速記消費",
                "\(.applicationName) 快速記帳",
                "Quick log in \(.applicationName)",
            ],
            shortTitle: "快速記消費",
            systemImageName: "bolt.fill"
        )

        AppShortcut(
            intent: RepeatLastTransactionIntent(),
            phrases: [
                "在 \(.applicationName) 再記一次",
                "\(.applicationName) 重複上一筆",
                "Repeat last transaction in \(.applicationName)",
            ],
            shortTitle: "重複上一筆",
            systemImageName: "arrow.counterclockwise.circle.fill"
        )

        AppShortcut(
            intent: QuerySpendingIntent(),
            phrases: [
                "問 \(.applicationName) 我花了多少",
                "\(.applicationName) 本月支出",
                "How much did I spend in \(.applicationName)",
            ],
            shortTitle: "查詢支出",
            systemImageName: "chart.line.uptrend.xyaxis"
        )
    }

    static let shortcutTileColor: ShortcutTileColor = .teal
}
