import SwiftUI

/// 刷卡自動記帳教學：引導使用者在「捷徑」App 建立「交易」自動化，
/// 讓 Apple Pay 消費自動呼叫 LogCardPaymentIntent（記刷卡（自動化））。
struct ShortcutAutomationGuideView: View {
    @Environment(\.locale) private var locale
    @Environment(\.openURL) private var openURL

    private var en: Bool { locale.ratiocinatorUsesEnglish }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xl) {
                header
                stepsCard
                troubleshootingCard
                notesCard
                openShortcutsButton
            }
            .padding(DesignTokens.Spacing.lg)
        }
        .background(DesignTokens.Color.surfaceBackground)
        .navigationTitle(en ? "Auto-log Card Payments" : "刷卡自動記帳")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack(spacing: DesignTokens.Spacing.md) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 32))
                    .foregroundStyle(DesignTokens.Color.accent)
                Text(en ? "Log Apple Pay purchases automatically"
                        : "Apple Pay 刷卡，自動記進 Ratiocinator")
                    .font(.title3.weight(.semibold))
            }
            Text(en
                 ? "Set up a one-time “Transaction” automation in the Shortcuts app. After that, every Apple Pay purchase is logged with its amount and merchant — no need to open the app."
                 : "在「捷徑」App 建立一次「交易」自動化，之後每筆 Apple Pay 消費都會自動帶入金額與商家記進 Ratiocinator，完全不用打開 App。")
                .font(.subheadline)
                .foregroundStyle(DesignTokens.Color.textSecondary)
        }
    }

    // MARK: - Steps

    private var steps: [(String, String)] {
        en
        ? [
            ("Open the Shortcuts app", "Switch to the “Automation” tab at the bottom."),
            ("Create a new automation", "Tap “+” (or “New Automation”)."),
            ("Choose “Transaction”", "It's the Apple Pay / Wallet trigger."),
            ("Pick your cards", "Select the cards to track (all is fine), choose “Run Immediately”, then tap Next."),
            ("Add the action", "Search for “Ratiocinator” and choose “記刷卡（自動化）(Log Card Payment)”. Both of its fields are text fields, so variables always work."),
            ("Insert the Amount variable", "Tap the Amount text field — a bar appears above the keyboard. Tap “Select Variable” (or the magic-wand icon), then pick “Transaction Amount” under the Transaction trigger."),
            ("Insert the Merchant variable", "Tap the Merchant field the same way and pick “Merchant”."),
            ("Done", "Tap Done — pay with Apple Pay and the transaction appears in Ratiocinator automatically."),
        ]
        : [
            ("打開「捷徑」App", "切換到下方的「自動化」分頁。"),
            ("新增自動化", "點右上角「+」（或「新增自動化」）。"),
            ("選擇「交易」", "這是 Apple Pay／錢包的刷卡觸發器。"),
            ("選擇要追蹤的卡片", "可以全選，勾選「立即執行」後點「下一步」。"),
            ("加入動作", "搜尋「Ratiocinator」，選擇「記刷卡（自動化）」。這個動作的兩個欄位都是文字欄，一定可以插入變數。"),
            ("插入「交易金額」變數", "點「金額」文字欄 → 鍵盤上方會出現一列工具列 → 點「選取變數」（或魔法棒圖示）→ 在「交易」底下選「金額」。"),
            ("插入「商家」變數", "用同樣方式點「商家」欄 → 選取變數 → 選「商家」。"),
            ("完成", "點「完成」。之後用 Apple Pay 消費，交易就會自動出現在 Ratiocinator。"),
        ]
    }

    // MARK: - Troubleshooting

    private var troubleshootingCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Label(en ? "Troubleshooting" : "卡住了？疑難排解", systemImage: "questionmark.circle")
                .font(.subheadline.weight(.semibold))
            Text(en
                 ? "• Can't find the “記刷卡（自動化）” action? Shortcuts lists actions from the installed app version — update Ratiocinator to the latest build, then force-quit and reopen the Shortcuts app (indexing can take a moment).\n• Can't see the fields? Tap the “>” (expand arrow) on the action card to reveal its parameters.\n• No variable bar? Tap inside the text field first so the cursor appears — the bar sits right above the keyboard and may need a sideways swipe.\n• Can't find the “Transaction” trigger? Add at least one card to Apple Wallet first."
                 : "• 找不到「記刷卡（自動化）」動作？捷徑的動作清單來自「已安裝的 App 版本」— 請先把 Ratiocinator 更新到最新版，再把捷徑 App 滑掉重開（系統建索引可能需要一點時間）。\n• 看不到欄位？點動作卡片右側的「>」展開參數。\n• 鍵盤上方沒有變數列？先點一下文字欄讓游標出現，變數列就在鍵盤正上方，必要時左右滑動。\n• 找不到「交易」觸發器？錢包需要先加入至少一張卡片。")
                .font(.footnote)
                .foregroundStyle(DesignTokens.Color.textSecondary)
        }
        .padding(DesignTokens.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DesignTokens.Color.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
    }

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
                    Text("\(index + 1)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(DesignTokens.Color.accent))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.0)
                            .font(.subheadline.weight(.semibold))
                        Text(step.1)
                            .font(.footnote)
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                    }
                }
            }
        }
        .padding(DesignTokens.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DesignTokens.Color.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
    }

    // MARK: - Notes

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Label(en ? "Good to know" : "注意事項", systemImage: "info.circle")
                .font(.subheadline.weight(.semibold))
            Text(en
                 ? "• Works with any card added to Apple Wallet; the card itself doesn't matter.\n• Physical card swipes don't trigger the automation — use “Fill from Screenshot” on the add sheet instead: screenshot the bank's push notification and Ratiocinator reads the amount and merchant for you.\n• The automation runs on-device; nothing is sent anywhere."
                 : "• 只要卡片有加入 Apple 錢包都適用，不限銀行。\n• 實體卡直接刷不會觸發自動化 — 改用「記一筆」右上角的「從截圖帶入」：把銀行推播截圖下來，Ratiocinator 會自動辨識金額與商家。\n• 自動化完全在裝置上執行，資料不會外傳。")
                .font(.footnote)
                .foregroundStyle(DesignTokens.Color.textSecondary)
        }
        .padding(DesignTokens.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DesignTokens.Color.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
    }

    // MARK: - CTA

    private var openShortcutsButton: some View {
        Button {
            if let url = URL(string: "shortcuts://") {
                openURL(url)
            }
        } label: {
            Label(en ? "Open Shortcuts App" : "打開「捷徑」App", systemImage: "arrow.up.forward.app")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(DesignTokens.Color.accent)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
        .buttonStyle(.pressable)
    }
}
