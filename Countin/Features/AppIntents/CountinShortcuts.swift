import AppIntents

struct CountinShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CountinMenuIntent(),
            phrases: [
                "開啟 \(.applicationName) 功能選單",
                "\(.applicationName) 功能選單",
                "Open \(.applicationName) menu",
            ],
            shortTitle: "功能選單",
            systemImageName: "list.bullet.circle.fill"
        )

        AppShortcut(
            intent: QuickLogIntent(),
            phrases: [
                "在 \(.applicationName) 快速記帳",
                "用 \(.applicationName) 快速記一筆",
                "\(.applicationName) 記一下",
                "Quick log with \(.applicationName)",
            ],
            shortTitle: "快速記帳",
            systemImageName: "bolt.circle.fill"
        )

        AppShortcut(
            intent: QuickLogPickCategoryIntent(),
            phrases: [
                "在 \(.applicationName) 記一筆並選類別",
                "\(.applicationName) 選類別記帳",
                "Quick log with category in \(.applicationName)",
            ],
            shortTitle: "快速記帳（選類別）",
            systemImageName: "tag.circle.fill"
        )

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
                "\(.applicationName) 快速支出",
                "Quick log in \(.applicationName)",
            ],
            shortTitle: "快速記消費",
            systemImageName: "bolt.fill"
        )

        AppShortcut(
            intent: QuickIncomeIntent(),
            phrases: [
                "在 \(.applicationName) 快速記收入",
                "\(.applicationName) 快速收入",
                "Quick income in \(.applicationName)",
            ],
            shortTitle: "快速記收入",
            systemImageName: "arrow.down.circle.fill"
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

        AppShortcut(
            intent: GetCashFlowIntent(),
            phrases: [
                "問 \(.applicationName) 本月現金流",
                "\(.applicationName) 本月剩多少",
                "Cash flow in \(.applicationName)",
            ],
            shortTitle: "查詢現金流",
            systemImageName: "chart.pie.fill"
        )

        AppShortcut(
            intent: GetMonthlyReportIntent(),
            phrases: [
                "問 \(.applicationName) 最新月報",
                "\(.applicationName) 月報",
                "Monthly report in \(.applicationName)",
            ],
            shortTitle: "查詢月報",
            systemImageName: "doc.text.magnifyingglass"
        )
    }

    static let shortcutTileColor: ShortcutTileColor = .teal
}
