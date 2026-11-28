import AppIntents

/// 主要捷徑（2026-07 精簡）：快速記帳、記刷卡（自動化）、查詢支出/現金流/月報。
/// RatiocinatorMenuIntent 仍是可用動作（App 內功能選單流程依賴它），但不列在
/// App Shortcuts 裡。
struct RatiocinatorShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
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
            intent: LogCardPaymentIntent(),
            phrases: [
                "在 \(.applicationName) 記刷卡",
                "用 \(.applicationName) 記一筆刷卡",
                "Log card payment in \(.applicationName)",
            ],
            shortTitle: "記刷卡（自動化）",
            systemImageName: "creditcard.circle.fill"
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
