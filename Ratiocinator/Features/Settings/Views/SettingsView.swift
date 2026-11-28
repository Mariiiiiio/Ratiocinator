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
    @State private var isScanningScreenshots = false
    @State private var scanRangeStart = Calendar.current.startOfDay(for: Date())
    @State private var scanRangeEnd = Date()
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
                        Label(locale.ratiocinatorUsesEnglish ? "Auto-log Card Payments" : "刷卡自動記帳教學",
                              systemImage: "wand.and.stars")
                    }

                    Toggle(isOn: $quickLogReminder) {
                        HStack {
                            Text(locale.ratiocinatorUsesEnglish
                                 ? "Daily reminder (reply to log)"
                                 : "每日記帳提醒（回覆即記帳）")
                            InfoDot(text: locale.ratiocinatorUsesEnglish
                                    ? "A daily notification you can reply to directly — type “全家 咖啡 65” on the notification and it's logged without opening the app."
                                    : "每天提醒一次，直接在通知上回覆「全家 咖啡 65」就記完一筆，不用開 App。")
                        }
                    }
                    .onChange(of: quickLogReminder) { _, _ in
                        Task { await QuickLogNotificationService.shared.reschedule() }
                    }

                    Toggle(isOn: $screenshotAutoScan) {
                        HStack {
                            Text(locale.ratiocinatorUsesEnglish
                                 ? "Auto-detect payment screenshots"
                                 : "自動偵測刷卡截圖")
                            InfoDot(text: locale.ratiocinatorUsesEnglish
                                    ? "Around the chosen time, today's payment-notification screenshots are scanned and logged automatically in the background (you'll get a summary notification). iOS decides the exact run moment; if it doesn't run, opening the app after that time catches up — once per day. The button scans immediately; nothing is ever logged twice."
                                    : "到了設定時間，會自動在背景找出「當日」的刷卡通知截圖並直接記錄，完成後以通知告知筆數。實際執行時機由 iOS 決定；若背景沒執行到，超過該時間後打開 App 會自動補記（每天最多一次）。也可用按鈕立即掃描，同一張截圖不會重複記帳。")
                        }
                    }
                    .onChange(of: screenshotAutoScan) { _, isOn in
                        Task { await screenshotToggleChanged(isOn) }
                    }
                    if screenshotAutoScan {
                        Picker(locale.ratiocinatorUsesEnglish ? "Daily scan time" : "每日掃描時間",
                               selection: $screenshotScanHour) {
                            ForEach(0..<24, id: \.self) { h in
                                Text(String(format: "%02d:00", h)).tag(h)
                            }
                        }
                        .onChange(of: screenshotScanHour) { _, _ in
                            ScreenshotInboxService.shared.scheduleNextBackgroundScan()
                        }

                        // 手動掃描範圍：預設今日,可回掃過去日期。
                        DatePicker(locale.ratiocinatorUsesEnglish ? "Scan from" : "掃描起始日",
                                   selection: $scanRangeStart,
                                   in: ...Date(),
                                   displayedComponents: .date)
                            .onChange(of: scanRangeStart) { _, newStart in
                                if newStart > scanRangeEnd { scanRangeEnd = newStart }
                            }
                        DatePicker(locale.ratiocinatorUsesEnglish ? "Scan to" : "掃描結束日",
                                   selection: $scanRangeEnd,
                                   in: scanRangeStart...Date(),
                                   displayedComponents: .date)

                        Button {
                            isScanningScreenshots = true
                            Task {
                                defer { isScanningScreenshots = false }
                                await runManualScan()
                            }
                        } label: {
                            HStack {
                                Label(manualScanButtonTitle, systemImage: "sparkle.magnifyingglass")
                                if isScanningScreenshots { Spacer(); ProgressView() }
                            }
                        }
                        .tint(DesignTokens.Color.textPrimary)
                        .disabled(isScanningScreenshots)
                    }
                }

                Section {
                    Picker("顯示幣別", selection: $currencyRawValue) {
                        ForEach(AppCurrency.allCases) { currency in
                            Text(LocalizedStringKey(currency.titleKey))
                                .tag(currency.rawValue)
                        }
                    }
                } header: {
                    HStack {
                        Text("幣別")
                        InfoDot(text: "切換後所有金額會以此幣別顯示。不會換算既有紀錄的數字。")
                    }
                }

                Section {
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
                            Label(locale.ratiocinatorUsesEnglish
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
                } header: {
                    HStack {
                        Text("資料")
                        InfoDot(text: locale.ratiocinatorUsesEnglish
                                ? "A full database backup is written daily to Files → On My iPhone → Ratiocinator → Backups (newest 7 kept). CSV export/import covers spreadsheets and moving from other apps; duplicate rows are skipped on import."
                                : "App 每天會自動把完整資料庫備份到「檔案」→ 我的 iPhone → Ratiocinator → Backups（保留最近 7 份）。CSV 匯出/匯入用於試算表與從其他 App 搬家，匯入時重複列自動略過。")
                    }
                }

                Section {
                    Toggle("App 鎖（Face ID / 密碼）", isOn: $appLockEnabled)
                        .disabled(!AppLock.isAvailable)
                } header: {
                    HStack {
                        Text("隱私與安全")
                        InfoDot(text: AppLock.isAvailable
                                ? (locale.ratiocinatorUsesEnglish
                                   ? "When on, unlocking with Face ID or your passcode is required on launch and on return to foreground."
                                   : "開啟後，App 啟動或回到前景時需要 Face ID 或裝置密碼解鎖。")
                                : (locale.ratiocinatorUsesEnglish
                                   ? "This device has no passcode or biometrics — App Lock is unavailable."
                                   : "此裝置未設定密碼或生物辨識，無法使用 App 鎖。"))
                    }
                }

                Section {
                    Toggle("智慧建議", isOn: $smartSuggestions)
                } header: {
                    HStack {
                        Text("記帳體驗")
                        InfoDot(text: locale.ratiocinatorUsesEnglish
                                ? "Merchant suggestions follow the selected category, and item suggestions list what you previously bought at that merchant."
                                : "開啟後，商家建議會依你選的分類顯示（該分類消費過的商家），商品建議會依商家列出曾買過的品項。")
                    }
                }

                Section {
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
                } header: {
                    HStack {
                        Text("提醒時間")
                        InfoDot(text: locale.ratiocinatorUsesEnglish
                                ? "Subscription, trial, loan-due and monthly-report reminders all arrive at this hour."
                                : "訂閱扣款、試用到期、借還款到期與月報提醒都會在這個時間送達。")
                    }
                }

                Section {
                    Picker("語言", selection: $languageRawValue) {
                        ForEach(AppLanguage.allCases) { language in
                            Text(LocalizedStringKey(language.titleKey))
                                .tag(language.rawValue)
                        }
                    }
                } header: {
                    HStack {
                        Text("介面語言")
                        InfoDot(text: "切換後會立即套用到已完成在地化的介面文字。")
                    }
                }

                if CloudKitSyncEngine.isCloudKitAvailable {
                    Section {
                        LabeledContent("30 天一般使用") {
                            Text("約 0.3–1.0 MB")
                                .font(.caption)
                                .foregroundStyle(DesignTokens.Color.textSecondary)
                        }
                    } header: {
                        HStack {
                            Text("同步容量估算")
                            InfoDot(text: "以每日 10 筆交易、少量預算/訂閱/固定收入估算。實際 iCloud 用量會因 CloudKit 索引與同步 metadata 略有浮動。")
                        }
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

    private var isScanRangeToday: Bool {
        Calendar.current.isDateInToday(scanRangeStart) && Calendar.current.isDateInToday(scanRangeEnd)
    }

    private var manualScanButtonTitle: String {
        if isScanRangeToday {
            return locale.ratiocinatorUsesEnglish ? "Scan Today's Screenshots Now" : "立即掃描今天的截圖"
        }
        return locale.ratiocinatorUsesEnglish ? "Scan Selected Range Now" : "立即掃描選定範圍"
    }

    /// 手動掃描:依選定起訖日（含首尾整日）掃描並自動記錄。
    private func runManualScan() async {
        let cal = Calendar.current
        let start = cal.startOfDay(for: scanRangeStart)
        // 結束日若是今天,只掃到現在;否則掃到該日 23:59:59。
        let end = cal.isDateInToday(scanRangeEnd)
            ? Date()
            : (cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: scanRangeEnd)) ?? scanRangeEnd)
        let imported = await ScreenshotInboxService.shared.scanAndAutoImport(from: start, to: end)
        dataMessage = locale.ratiocinatorUsesEnglish
            ? (imported > 0
               ? "Auto-logged \(imported) payment screenshot(s)."
               : "No new payment screenshots found in the selected range.")
            : (imported > 0
               ? "已自動記錄 \(imported) 筆刷卡截圖。"
               : "選定範圍內沒有找到新的刷卡截圖。")
    }

    /// 開啟自動偵測時請求相簿權限（拒絕就把開關撥回去）。
    private func screenshotToggleChanged(_ isOn: Bool) async {
        if isOn {
            let granted = await ScreenshotInboxService.shared.requestAuthorization()
            guard granted else {
                screenshotAutoScan = false
                dataMessage = locale.ratiocinatorUsesEnglish
                    ? "Photo library access is required. Enable it in Settings → Privacy → Photos."
                    : "需要相簿存取權限，請到「設定 → 隱私權 → 照片」開啟。"
                return
            }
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
                dataMessage = locale.ratiocinatorUsesEnglish
                ? "No importable rows found (date and amount columns required)."
                : "找不到可匯入的資料列（需含 date 與 amount 欄位）。"
                return
            }
            let result = try await TransactionCSVService.shared.importRows(rows)
            dataMessage = locale.ratiocinatorUsesEnglish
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
