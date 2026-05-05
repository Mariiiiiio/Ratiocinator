import AuthenticationServices
import SwiftUI

/// Phase 2 placeholder. Real onboarding/welcome design happens in Phase 6.
struct SignInView: View {
    @State private var auth = AuthCoordinator.shared

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.xl) {
            Spacer()

            VStack(spacing: DesignTokens.Spacing.md) {
                Image(systemName: "chart.line.uptrend.xyaxis.circle.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(DesignTokens.Color.accent)

                Text("Countin")
                    .font(DesignTokens.Typography.titleHero)

                Text("讓記帳變直覺")
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
            }

            Spacer()

            VStack(spacing: DesignTokens.Spacing.sm) {
                SignInWithAppleButton(.signIn) { request in
                    request.requestedScopes = [.fullName, .email]
                } onCompletion: { result in
                    switch result {
                    case .success(let authorization):
                        Task { await auth.handleSignIn(authorization: authorization) }
                    case .failure(let error):
                        auth.handleSignInError(error)
                    }
                }
                .signInWithAppleButtonStyle(.black)
                .frame(height: 50)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.input))

                Text("您的記帳資料將同步至您個人的 iCloud Private Database。Countin 不會看到您的資料。")
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Color.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.top, DesignTokens.Spacing.xs)

                #if DEBUG
                Button("略過登入（DEBUG）") {
                    Task { await auth.signInAsDebugUser() }
                }
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Color.textTertiary)
                .padding(.top, DesignTokens.Spacing.sm)
                #endif
            }
            .padding(.horizontal, DesignTokens.Spacing.xl)
            .padding(.bottom, DesignTokens.Spacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DesignTokens.Color.surfaceBackground.ignoresSafeArea())
    }
}

#Preview("Light") {
    SignInView()
}

#Preview("Dark") {
    SignInView()
        .preferredColorScheme(.dark)
}
