import SwiftUI

struct SettingsView: View {
    @AppStorage(AppLanguage.storageKey) private var languageRawValue = AppLanguage.system.rawValue
    @State private var showBalanceAdjustment = false
    @State private var showTransfer = false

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
                    Button {
                        showBalanceAdjustment = true
                    } label: {
                        Label("帳務校正", systemImage: "equal.circle")
                    }
                    .tint(DesignTokens.Color.textPrimary)
                    Button {
                        showTransfer = true
                    } label: {
                        Label("內部轉帳", systemImage: "arrow.left.arrow.right")
                    }
                    .tint(DesignTokens.Color.textPrimary)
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

                Section("關於") {
                    LabeledContent("版本", value: "1.0.0")
                    LabeledContent("資料儲存") {
                        Text("iCloud Private Database")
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
            .sheet(isPresented: $showTransfer) {
                InternalTransferView()
            }
        }
    }
}
