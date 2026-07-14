import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.locale) private var locale
    @AppStorage(AppLanguage.storageKey) private var languageRawValue = AppLanguage.system.rawValue
    @AppStorage(AppCurrency.storageKey) private var currencyRawValue = AppCurrency.twd.rawValue
    @AppStorage(ReminderSettings.hourKey) private var reminderHour = 9
    @AppStorage(AddTransactionViewModel.smartSuggestionsKey) private var smartSuggestions = true
    @AppStorage(AppLock.enabledKey) private var appLockEnabled = false
    @AppStorage(QuickLogNotificationService.enabledKey) private var quickLogReminder = false
    @AppStorage(ScreenshotInboxService.enabledKey) private var screenshotAutoScan = false
    @AppStorage(ScreenshotInboxService.scanHourKey) private var screenshotScanHour = ScreenshotInboxService.defaultScanHour
    @State private var showBalanceAdjustment = false
    @State private var exportURL: URL?
    @State private var isExporting = false
    @State private var showImporter = false
    @State private var dataMessage: String?

    var body: some View {
        NavigationStack {
            List {
                AccountSection()

                Section("工具") {
                    NavigationLink {
                        LoanListView()
                    } label: {
                        Label("借還款", systemImage: "arrow.left.arrow.right.circle")
                    }
                    NavigationLink {
                        CategoryManageView()
                    } label: {
                        Label("分類管理", systemImage: "tag")
                    }
                    Button {
                        showBalanceAdjustment = true
                    } label: {
                        Label("帳務校正", systemImage: "equal.circle")
                    }
                    .tint(DesignTokens.Color.textPrimary)
                }

                Section("自動記帳") {
                    NavigationLink {
                        ShortcutAutomationGuideView()
                    } label: {
                        Label(locale.countinUsesEnglish ? "Auto-log Card Payments" : "刷卡自動記帳教學",
                              systemImage: "wand.and.stars")
                    }
                    Text(locale.countinUsesEnglish
                         ? "Set up a Shortcuts “Transaction” automation once — every Apple Pay purchase is then logged automatically."
                         : "在捷徑建立一次「交易」自動化，之後 Apple Pay 刷卡就會自動記一筆。")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textTertiary)

                    Toggle(locale.countinUsesEnglish
                           ? "Daily reminder (reply to log)"
                           : "每日記帳提醒（通知直接回覆記帳）",
                           isOn: $quickLogReminder)
                        .onChange(of: quickLogReminder) { _, _ in
                            Task { await QuickLogNotificationService.shared.reschedule() }
                        }
                    Text(locale.countinUsesEnglish
                         ? "A daily notification you can reply to directly — type “全家 咖啡 65” on the notification and it's logged without opening the app."
                         : "每天提醒一次，直接在通知上回覆「全家 咖啡 65」就記完一筆，不用開 App。")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textTertiary)

                    Toggle(locale.countinUsesEnglish
                           ? "Auto-detect payment screenshots"
                           : "自動偵測刷卡截圖",
                           isOn: $screenshotAutoScan)
                        .onChange(of: screenshotAutoScan) { _, isOn in
                            Task { await screenshotToggleChanged(isOn) }
                        }
                    if screenshotAutoScan {
                        Picker(locale.countinUsesEnglish ? "Daily scan time" : "每日掃描時間",
                               selection: $screenshotScanHour) {
                            ForEach(0..<24, id: \.self) { h in
                                Text(String(format: "%02d:00", h)).tag(h)
                            }
                        }
                        .onChange(of: screenshotScanHour) { _, _ in
                            ScreenshotInboxService.shared.scheduleNextBackgroundScan()
                        }
                    }
                    Text(locale.countinUsesEnglish
                         ? "Around the chosen time, new payment-notification screenshots are scanned and logged automatically in the background (you'll get a summary notification). iOS decides the exact run moment; if it doesn't run, opening the app after that time catches up — once per day."
                         : "到了設定時間，會自動在背景找出新的刷卡通知截圖並直接記錄，完成後以通知告知筆數。實際執行時機由 iOS 決定；若背景沒執行到，超過該時間後打開 App 會自動補記（每天最多一次）。")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }

                Section("幣別") {
                    Picker("顯示幣別", selection: $currencyRawValue) {
                        ForEach(AppCurrency.allCases) { currency in
                            Text(LocalizedStringKey(currency.titleKey))
                                .tag(currency.rawValue)
                        }
                    }
                    Text("切換後所有金額會以此幣別顯示。不會換算既有紀錄的數字。")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }

                Section("資料") {
                    Button {
                        isExporting = true
                        Task {
                            defer { isExporting = false }
                            do {
                                exportURL = try await TransactionCSVService.shared.exportAll()
                            } catch {
                                dataMessage = "匯出失敗：\(error.localizedDescription)"
                            }
                        }
                    } label: {
                        HStack {
                            Label("匯出交易 CSV", systemImage: "square.and.arrow.up")
                            if isExporting { Spacer(); ProgressView() }
                        }
                    }
                    .tint(DesignTokens.Color.textPrimary)
                    .disabled(isExporting)

                    if let url = exportURL {
                        ShareLink(item: url) {
                            Label(locale.countinUsesEnglish
                                  ? "Share export (\(url.lastPathComponent))"
                                  : "分享匯出檔（\(url.lastPathComponent)）",
                                  systemImage: "doc.text")
                        }
                    }

                    Button {
                        showImporter = true
                    } label: {
                        Label("匯入交易 CSV", systemImage: "square.and.arrow.down")
                    }
                    .tint(DesignTokens.Color.textPrimary)

                    Text(locale.countinUsesEnglish
                         ? "A full database backup is written daily to Files → On My iPhone → Countin → Backups (newest 7 kept). CSV export/import covers spreadsheets and moving from other apps; duplicate rows are skipped on import."
                         : "App 每天會自動把完整資料庫備份到「檔案」→ 我的 iPhone → Countin → Backups（保留最近 7 份）。CSV 匯出/匯入用於試算表與從其他 App 搬家，匯入時重複列自動略過。")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }

                Section("隱私與安全") {
                    Toggle("App 鎖（Face ID / 密碼）", isOn: $appLockEnabled)
                        .disabled(!AppLock.isAvailable)
                    Text(AppLock.isAvailable
                         ? (locale.countinUsesEnglish
                            ? "When on, unlocking with Face ID or your passcode is required on launch and on return to foreground."
                            : "開啟後，App 啟動或回到前景時需要 Face ID 或裝置密碼解鎖。")
                         : (locale.countinUsesEnglish
                            ? "This device has no passcode or biometrics — App Lock is unavailable."
                            : "此裝置未設定密碼或生物辨識，無法使用 App 鎖。"))
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }

                Section("記帳體驗") {
                    Toggle("智慧建議", isOn: $smartSuggestions)
                    Text(locale.countinUsesEnglish
                         ? "Merchant suggestions follow the selected category, and item suggestions list what you previously bought at that merchant."
                         : "開啟後，商家建議會依你選的分類顯示（該分類消費過的商家），商品建議會依商家列出曾買過的品項。")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }

                Section("提醒時間") {
                    Picker("每日提醒時間", selection: $reminderHour) {
                        ForEach(0..<24, id: \.self) { h in
                            Text(String(format: "%02d:00", h)).tag(h)
                        }
                    }
                    .onChange(of: reminderHour) { _, _ in
                        Task {
                            await SubscriptionNotificationService.shared.reschedule()
                            await MonthlyReportNotificationService.shared.scheduleNextMonthlyReminder()
                            await LoanNotificationService.shared.reschedule()
                            await QuickLogNotificationService.shared.reschedule()
                        }
                    }
                    Text(locale.countinUsesEnglish
                         ? "Subscription, trial, loan-due and monthly-report reminders all arrive at this hour."
                         : "訂閱扣款、試用到期、借還款到期與月報提醒都會在這個時間送達。")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }

                Section("介面語言") {
                    Picker("語言", selection: $languageRawValue) {
                        ForEach(AppLanguage.allCases) { language in
                            Text(LocalizedStringKey(language.titleKey))
                                .tag(language.rawValue)
                        }
                    }
                    Text("切換後會立即套用到已完成在地化的介面文字。")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                }

                if CloudKitSyncEngine.isCloudKitAvailable {
                    Section("同步容量估算") {
                        LabeledContent("30 天一般使用") {
                            Text("約 0.3–1.0 MB")
                                .font(.caption)
                                .foregroundStyle(DesignTokens.Color.textSecondary)
                        }
                        Text("以每日 10 筆交易、少量預算/訂閱/固定收入估算。實際 iCloud 用量會因 CloudKit 索引與同步 metadata 略有浮動。")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.textTertiary)
                    }
                }

                Section("關於") {
                    LabeledContent("版本", value: "1.0.0")
                    LabeledContent("資料儲存") {
                        Text(CloudKitSyncEngine.isCloudKitAvailable
                             ? "iCloud Private Database"
                             : "資料僅儲存於本機")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showBalanceAdjustment) {
                BalanceAdjustmentView()
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.commaSeparatedText, .plainText]
            ) { result in
                switch result {
                case .success(let url):
                    Task { await importCSV(from: url) }
                case .failure(let err):
                    dataMessage = "匯入失敗：\(err.localizedDescription)"
                }
            }
            .alert("資料", isPresented: .init(get: { dataMessage != nil }, set: { if !$0 { dataMessage = nil } })) {
                Button("好") { dataMessage = nil }
            } message: {
                Text(dataMessage ?? "")
            }
        }
    }

    /// 開啟自動偵測時請求相簿權限（拒絕就把開關撥回去），並重設掃描游標
    /// （只掃「開啟之後」的新截圖，不回掃整個相簿）。
    private func screenshotToggleChanged(_ isOn: Bool) async {
        if isOn {
            let granted = await ScreenshotInboxService.shared.requestAuthorization()
            guard granted else {
                screenshotAutoScan = false
                dataMessage = locale.countinUsesEnglish
                    ? "Photo library access is required. Enable it in Settings → Privacy → Photos."
                    : "需要相簿存取權限，請到「設定 → 隱私權 → 照片」開啟。"
                return
            }
            ScreenshotInboxService.shared.resetCursor()
        }
        ScreenshotInboxService.shared.scheduleNextBackgroundScan()
    }

    private func importCSV(from url: URL) async {
        let secured = url.startAccessingSecurityScopedResource()
        defer { if secured { url.stopAccessingSecurityScopedResource() } }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            let rows = TransactionCSVService.parse(text)
            guard !rows.isEmpty else {
                dataMessage = locale.countinUsesEnglish
                ? "No importable rows found (date and amount columns required)."
                : "找不到可匯入的資料列（需含 date 與 amount 欄位）。"
                return
            }
            let result = try await TransactionCSVService.shared.importRows(rows)
            dataMessage = locale.countinUsesEnglish
                ? "Import done: \(result.imported) added, \(result.skippedDuplicates) duplicates skipped"
                  + (result.skippedInvalid > 0 ? ", \(result.skippedInvalid) failed." : ".")
                : "匯入完成：新增 \(result.imported) 筆，略過重複 \(result.skippedDuplicates) 筆"
                  + (result.skippedInvalid > 0 ? "，失敗 \(result.skippedInvalid) 筆" : "。")
            HapticFeedback.success.play()
        } catch {
            dataMessage = "匯入失敗：\(error.localizedDescription)"
        }
    }
}
