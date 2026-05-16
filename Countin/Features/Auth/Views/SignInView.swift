import SwiftUI

/// Welcome / sign-in screen.
/// Three paths: Email (login + register), Google, or anonymous "先逛逛".
struct SignInView: View {
    @State private var auth = AuthCoordinator.shared
    @State private var mode: Mode = .signIn
    @State private var email = ""
    @State private var password = ""
    @State private var isSubmitting = false
    @FocusState private var focusedField: Field?

    enum Mode: String, CaseIterable, Identifiable {
        case signIn = "登入"
        case signUp = "註冊"
        var id: String { rawValue }
    }

    private enum Field { case email, password }

    var body: some View {
        ScrollView {
            VStack(spacing: DesignTokens.Spacing.lg) {
                header
                modePicker
                emailForm
                primaryButton
                if let err = auth.lastError {
                    Text(err)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Color.warning)
                        .multilineTextAlignment(.center)
                }
                orDivider
                googleButton
                anonymousButton
                privacyFootnote
            }
            .padding(.horizontal, DesignTokens.Spacing.xl)
            .padding(.top, DesignTokens.Spacing.xl)
            .padding(.bottom, DesignTokens.Spacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DesignTokens.Color.surfaceBackground.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Sections

    private var header: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            Image(systemName: "chart.line.uptrend.xyaxis.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(DesignTokens.Color.accent)
            Text("Countin")
                .font(DesignTokens.Typography.titleHero)
            Text("讓記帳變直覺")
                .font(DesignTokens.Typography.body)
                .foregroundStyle(DesignTokens.Color.textSecondary)
        }
        .padding(.bottom, DesignTokens.Spacing.md)
    }

    private var modePicker: some View {
        Picker("", selection: $mode) {
            ForEach(Mode.allCases) { m in
                Text(m.rawValue).tag(m)
            }
        }
        .pickerStyle(.segmented)
    }

    private var emailForm: some View {
        VStack(spacing: DesignTokens.Spacing.sm) {
            TextField("Email", text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedField, equals: .email)
                .submitLabel(.next)
                .onSubmit { focusedField = .password }
                .padding(.horizontal, DesignTokens.Spacing.md)
                .padding(.vertical, DesignTokens.Spacing.sm)
                .background(DesignTokens.Color.surfaceCard)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))

            SecureField("密碼", text: $password)
                .textContentType(mode == .signUp ? .newPassword : .password)
                .focused($focusedField, equals: .password)
                .submitLabel(.done)
                .onSubmit { Task { await submitEmail() } }
                .padding(.horizontal, DesignTokens.Spacing.md)
                .padding(.vertical, DesignTokens.Spacing.sm)
                .background(DesignTokens.Color.surfaceCard)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
    }

    private var primaryButton: some View {
        Button {
            Task { await submitEmail() }
        } label: {
            HStack {
                if isSubmitting {
                    ProgressView().tint(.white)
                } else {
                    Text(mode == .signIn ? "登入" : "建立帳號")
                        .font(.body.weight(.semibold))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(DesignTokens.Color.accent)
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
        }
        .disabled(!canSubmitEmail)
        .opacity(canSubmitEmail ? 1 : 0.5)
    }

    private var orDivider: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            Rectangle().fill(DesignTokens.Color.textTertiary.opacity(0.3)).frame(height: 1)
            Text("或").font(DesignTokens.Typography.caption).foregroundStyle(DesignTokens.Color.textTertiary)
            Rectangle().fill(DesignTokens.Color.textTertiary.opacity(0.3)).frame(height: 1)
        }
        .padding(.vertical, DesignTokens.Spacing.xs)
    }

    private var googleButton: some View {
        Button {
            Task {
                isSubmitting = true
                defer { isSubmitting = false }
                await auth.signInWithGoogle()
            }
        } label: {
            HStack(spacing: DesignTokens.Spacing.sm) {
                Image(systemName: "g.circle.fill")
                    .font(.title3)
                Text("以 Google 帳號繼續")
                    .font(.body.weight(.medium))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(DesignTokens.Color.surfaceCard)
            .foregroundStyle(DesignTokens.Color.textPrimary)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.input)
                    .stroke(DesignTokens.Color.textTertiary.opacity(0.25), lineWidth: 1)
            )
        }
        .disabled(isSubmitting)
    }

    private var anonymousButton: some View {
        Button {
            Task {
                isSubmitting = true
                defer { isSubmitting = false }
                await auth.signInAnonymously()
            }
        } label: {
            Text("先逛逛（之後再連結帳號）")
                .font(.subheadline)
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .underline()
        }
        .disabled(isSubmitting)
        .padding(.top, DesignTokens.Spacing.sm)
    }

    private var privacyFootnote: some View {
        Text("登入後您的記帳資料會同步到 Firebase，僅綁定您的帳號使用。")
            .font(DesignTokens.Typography.caption)
            .foregroundStyle(DesignTokens.Color.textTertiary)
            .multilineTextAlignment(.center)
            .padding(.top, DesignTokens.Spacing.md)
    }

    // MARK: - Actions

    private var canSubmitEmail: Bool {
        !isSubmitting
            && email.contains("@")
            && password.count >= 6
    }

    private func submitEmail() async {
        guard canSubmitEmail else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        focusedField = nil
        switch mode {
        case .signIn: await auth.signInWithEmail(email, password: password)
        case .signUp: await auth.signUpWithEmail(email, password: password)
        }
    }
}

#Preview("Light") {
    SignInView()
}

#Preview("Dark") {
    SignInView().preferredColorScheme(.dark)
}
