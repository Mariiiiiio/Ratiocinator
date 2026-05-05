import SwiftUI

struct SettingsView: View {
    var body: some View {
        NavigationStack {
            List {
                AccountSection()

                Section("管理") {
                    NavigationLink {
                        BudgetListView()
                    } label: {
                        Label("預算", systemImage: "target")
                    }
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
            .navigationTitle("設定")
        }
    }
}
