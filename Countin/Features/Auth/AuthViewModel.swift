import Foundation
import Observation
import AuthenticationServices

@Observable
@MainActor
final class AuthViewModel: NSObject {
    var isLoading = false
    var errorMessage: String?
    var privacySheetVisible = false

    private let authService = AuthService.shared
    private let tokenManager = TokenManager.shared
    private let userRepository: (any Repository)?  // injected for user creation

    weak var appState: AppState?

    override init() {
        self.userRepository = nil
        super.init()
    }

    // MARK: - Sign In

    func signIn() {
        isLoading = true
        errorMessage = nil

        Task {
            do {
                let tokenSet = try await authService.signIn(presentationContext: self)
                // Persist user record in DB
                try await createOrUpdateUser(email: tokenSet.userEmail)
                appState?.currentUserEmail = tokenSet.userEmail
                appState?.isAuthenticated = true
                AppLogger.auth.info("User signed in: \(tokenSet.userEmail)")
            } catch AuthError.userCancelled {
                // No error message for cancellation
            } catch {
                errorMessage = error.localizedDescription
                AppLogger.auth.error("Sign in failed: \(error)")
            }
            isLoading = false
        }
    }

    // MARK: - Sign Out

    func signOut() {
        do {
            try authService.signOut()
            appState?.isAuthenticated = false
            appState?.currentUserEmail = ""
            AppLogger.auth.info("User signed out")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Check Existing Session

    func checkExistingSession() {
        if tokenManager.isAuthenticated {
            appState?.currentUserEmail = tokenManager.currentEmail
            appState?.isAuthenticated = true
        }
    }

    // MARK: - User Record

    private func createOrUpdateUser(email: String) async throws {
        let db = DatabaseManager.shared
        let exists = try await db.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM users WHERE email = ?", arguments: [email]) ?? 0 > 0
        }
        if !exists {
            let user = User(email: email, displayName: email.components(separatedBy: "@").first)
            try await db.write { db in try user.insert(db) }
        }
    }
}

// MARK: - ASWebAuthenticationPresentationContextProviding

extension AuthViewModel: ASWebAuthenticationPresentationContextProviding {
    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        DispatchQueue.main.sync {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first { $0.isKeyWindow } ?? UIWindow()
        }
    }
}
