import SwiftUI

/// Phase 2 placeholder. Polished account screen happens in Phase 6.
/// Renders the signed-in identity plus sign-out and delete-account actions.
struct AccountView: View {
    @State private var auth = AuthCoordinator.shared
    @State private var showSignOutAlert = false

    var body: some View {
        List {
            Section("帳號") {
                if case .signedIn(let user) = auth.session {
                    LabeledContent("名稱", value: user.displayName)
                    if let email = user.email {
                        LabeledContent("信箱", value: email)
                    }
                    LabeledContent("使用者 ID") {
                        Text(user.id)
                            .font(.caption.monospaced())
                            .foregroundStyle(DesignTokens.Color.textTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }

            Section {
                Button(role: .destructive) {
                    showSignOutAlert = true
                } label: {
                    Label("登出", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
        }
        .navigationTitle("帳號")
        .alert("登出 Countin？", isPresented: $showSignOutAlert) {
            Button("取消", role: .cancel) {}
            Button("登出", role: .destructive) {
                Task { await auth.signOut() }
            }
        } message: {
            Text("這只會清除本機登入狀態，不會刪除你的記帳資料或 iCloud 資料。重新登入後會再次同步。")
        }
    }
}
