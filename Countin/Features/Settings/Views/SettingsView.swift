import SwiftUI

struct SettingsView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("帳號") {
                    LabeledContent("登入狀態") {
                        Text("尚未登入")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("關於") {
                    LabeledContent("版本", value: "1.0.0")
                }
            }
            .navigationTitle("設定")
        }
    }
}
