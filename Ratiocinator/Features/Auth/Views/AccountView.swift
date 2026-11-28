import SwiftUI

/// Signed-in user detail screen: shows current Firebase identity, lets anonymous
/// users upgrade to an email or Google account, and exposes sign-out / delete.
struct AccountView: View {
    @State private var auth = AuthCoordinator.shared
    @State private var showSignOutAlert = false
    @State private var showDeleteAlert = false
    @State private var showUpgradeSheet = false

    var body: some View {
        List {
            identitySection
            if isAnonymous {
                upgradeSection
            }
            actionsSection
        }
        .navigationTitle("帳號")
        .alert("登出 Ratiocinator？", isPresented: $showSignOutAlert) {
            Button("取消", role: .cancel) {}
            Button("登出", role: .destructive) {
                Task { await auth.signOut() }
            }
        } message: {
            Text("登出後本機記帳資料保留，重新登入相同帳號可繼續使用。")
        }
        .alert("刪除帳號？", isPresented: $showDeleteAlert) {
            Button("取消", role: .cancel) {}
            Button("永久刪除", role: .destructive) {
                Task { await auth.deleteAccount() }
            }
        } message: {
            Text("此操作會永久刪除您的 Firebase 帳號，無法復原。本機記帳資料會保留在本機。")
        }
        .sheet(isPresented: $showUpgradeSheet) {
            UpgradeAccountSheet()
        }
    }

    // MARK: - Sections

    private var identitySection: some View {
        Section("目前帳號") {
            if case .signedIn(let user) = auth.session {
                LabeledContent("狀態") {
                    Text(user.isAnonymous ? "訪客（匿名）" : "已登入")
                        .foregroundStyle(user.isAnonymous ? DesignTokens.Color.warning : DesignTokens.Color.income)
                }
                if let email = user.email {
                    LabeledContent("信箱", value: email)
                }
                if let name = user.displayName {
                    LabeledContent("名稱", value: name)
                }
                LabeledContent("UID") {
                    Text(user.uid)
                        .font(.caption.monospaced())
                        .foregroundStyle(DesignTokens.Color.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
    }

    @ViewBuilder
    private var upgradeSection: some View {
        Section {
            Button {
                showUpgradeSheet = true
            } label: {
                Label("連結為正式帳號", systemImage: "link.badge.plus")
            }
        } footer: {
            Text("您目前是匿名帳號 — 換手機或重灌就會遺失資料。建議連結 Email 或 Google 帳號保護資料。")
        }
    }

    private var actionsSection: some View {
        Section {
            Button(role: .destructive) {
                showSignOutAlert = true
            } label: {
                Label("登出", systemImage: "rectangle.portrait.and.arrow.right")
            }

            if !isAnonymous {
                Button(role: .destructive) {
                    showDeleteAlert = true
                } label: {
                    Label("永久刪除帳號", systemImage: "trash")
                }
            }
        }
    }

    private var isAnonymous: Bool {
        if case .signedIn(let u) = auth.session { return u.isAnonymous }
        return false
    }
}

/// Sheet for upgrading an anonymous account to email/password or Google.
private struct UpgradeAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var auth = AuthCoordinator.shared
    @State private var email = ""
    @State private var password = ""
    @State private var isSubmitting = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Email + 密碼") {
                    TextField("Email", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("密碼（6 字元以上）", text: $password)
                        .textContentType(.newPassword)
                    Button {
                        Task { await upgradeEmail() }
                    } label: {
                        if isSubmitting {
                            ProgressView()
                        } else {
                            Text("以 Email 連結")
                        }
                    }
                    .disabled(!canSubmitEmail || isSubmitting)
                }

                Section("Google") {
                    Button {
                        Task { await upgradeGoogle() }
                    } label: {
                        Label("以 Google 連結", systemImage: "g.circle.fill")
                    }
                    .disabled(isSubmitting)
                }

                if let err = auth.lastError {
                    Section {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.warning)
                    }
                }
            }
            .navigationTitle("連結帳號")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private var canSubmitEmail: Bool {
        email.contains("@") && password.count >= 6
    }

    private func upgradeEmail() async {
        isSubmitting = true
        defer { isSubmitting = false }
        await auth.upgradeAnonymousToEmail(email, password: password)
        if auth.lastError == nil { dismiss() }
    }

    private func upgradeGoogle() async {
        isSubmitting = true
        defer { isSubmitting = false }
        await auth.upgradeAnonymousToGoogle()
        if auth.lastError == nil { dismiss() }
    }
}
