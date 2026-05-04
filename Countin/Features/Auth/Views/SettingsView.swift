import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var authVM = AuthViewModel()
    @State private var showSignOutAlert = false
    @State private var showPrivacy = false

    var body: some View {
        NavigationStack {
            List {
                Section("帳號") {
                    HStack {
                        Image(systemName: "envelope.circle.fill")
                            .foregroundColor(.blue)
                            .font(.title2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(appState.currentUserEmail)
                                .font(.subheadline.weight(.medium))
                            Text("Gmail 已連結")
                                .font(.caption)
                                .foregroundColor(.green)
                        }
                    }
                    .padding(.vertical, 4)

                    Button(role: .destructive) {
                        showSignOutAlert = true
                    } label: {
                        Label("中斷 Gmail 連結", systemImage: "link.badge.minus")
                    }
                }

                Section("資料") {
                    NavigationLink(destination: SyncLogView()) {
                        Label("同步記錄", systemImage: "clock.arrow.circlepath")
                    }
                    Button(action: { Task { _ = try? await SyncCoordinator.shared.performFullSync(triggeredBy: .manual) } }) {
                        Label("立即同步", systemImage: "arrow.clockwise")
                    }
                }

                Section("隱私與安全") {
                    Button(action: { showPrivacy = true }) {
                        Label("隱私政策", systemImage: "hand.raised.fill")
                    }
                    LabeledContent("資料儲存") {
                        Text("僅限本裝置")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    LabeledContent("加密方式") {
                        Text("AES-256-GCM")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Section {
                    LabeledContent("版本", value: "1.0.0")
                }
            }
            .navigationTitle("設定")
            .alert("中斷連結", isPresented: $showSignOutAlert) {
                Button("取消", role: .cancel) {}
                Button("確認中斷", role: .destructive) {
                    authVM.appState = appState
                    authVM.signOut()
                }
            } message: {
                Text("將清除 Gmail 授權及所有本地資料，確定要繼續嗎？")
            }
            .sheet(isPresented: $showPrivacy) {
                PrivacyExplainerView()
            }
        }
    }
}
