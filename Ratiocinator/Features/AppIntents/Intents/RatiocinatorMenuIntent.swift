import AppIntents
import Foundation

struct RatiocinatorMenuIntent: AppIntent {
    static let title: LocalizedStringResource = "Ratiocinator 功能選單"

    static let description = IntentDescription(
        "開啟 Ratiocinator 的複雜模式功能選單，可選擇完整記帳、查詢、預算、訂閱與固定收入。",
        categoryName: "選單"
    )

    static let openAppWhenRun: Bool = true

    static var parameterSummary: some ParameterSummary {
        Summary("開啟 Ratiocinator 功能選單")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        UserDefaults.standard.set(true, forKey: ShortcutLaunchRequest.menuPendingKey)
        return .result(dialog: IntentDialog("已開啟 Ratiocinator 功能選單。"))
    }
}

enum ShortcutLaunchRequest {
    static let menuPendingKey = "ratiocinator.pendingShortcutMenu"
}
