import AuthenticationServices
import Foundation

/// Wraps `ASAuthorizationAppleIDProvider` for one-tap Sign in with Apple.
///
/// The view exposes a `SignInWithAppleButton`; on success the controller hands
/// the credential here, where we extract the stable userIdentifier and any
/// first-time-only name/email, then publish via `AuthCoordinator`.
@MainActor
final class SignInWithAppleService: NSObject {

    enum SignInError: LocalizedError {
        case canceled
        case missingUserIdentifier
        case providerError(String)

        var errorDescription: String? {
            switch self {
            case .canceled:               return "登入已取消"
            case .missingUserIdentifier:  return "Apple 未提供使用者識別碼"
            case .providerError(let m):   return m
            }
        }
    }

    /// Initiates the Sign in with Apple flow programmatically.
    /// Prefer this when triggering from non-button paths; the SwiftUI button is the primary UI.
    func signIn() async throws -> UserSession {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]

        return try await withCheckedThrowingContinuation { continuation in
            let controller = ASAuthorizationController(authorizationRequests: [request])
            let delegate = SignInDelegate(continuation: continuation)
            controller.delegate = delegate
            controller.presentationContextProvider = delegate
            // Hold delegate alive for the duration of the async call
            objc_setAssociatedObject(controller, &Self.delegateKey, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            controller.performRequests()
        }
    }

    /// Maps an `ASAuthorization` result (e.g. from SwiftUI's SignInWithAppleButton) to a `UserSession`.
    func session(from authorization: ASAuthorization) throws -> UserSession {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            throw SignInError.missingUserIdentifier
        }
        let id = credential.user
        let name: String? = {
            guard let n = credential.fullName,
                  let formatted = PersonNameComponentsFormatter().string(for: n),
                  !formatted.isEmpty else { return nil }
            return formatted
        }()
        return UserSession(id: id, name: name, email: credential.email, signedInAt: Date())
    }

    /// Verifies the persisted Apple userIdentifier is still valid (e.g. user hasn't
    /// revoked the app from Settings → Apple ID → Password & Security).
    func currentCredentialState(userID: String) async -> ASAuthorizationAppleIDProvider.CredentialState {
        await withCheckedContinuation { continuation in
            ASAuthorizationAppleIDProvider().getCredentialState(forUserID: userID) { state, _ in
                continuation.resume(returning: state)
            }
        }
    }

    private static var delegateKey: UInt8 = 0
}

// MARK: - Delegate

@MainActor
private final class SignInDelegate: NSObject,
                                    ASAuthorizationControllerDelegate,
                                    ASAuthorizationControllerPresentationContextProviding {
    let continuation: CheckedContinuation<UserSession, Error>

    init(continuation: CheckedContinuation<UserSession, Error>) {
        self.continuation = continuation
    }

    func authorizationController(controller: ASAuthorizationController,
                                  didCompleteWithAuthorization authorization: ASAuthorization) {
        do {
            let session = try SignInWithAppleService().session(from: authorization)
            continuation.resume(returning: session)
        } catch {
            continuation.resume(throwing: error)
        }
    }

    func authorizationController(controller: ASAuthorizationController,
                                  didCompleteWithError error: any Error) {
        if let asError = error as? ASAuthorizationError, asError.code == .canceled {
            continuation.resume(throwing: SignInWithAppleService.SignInError.canceled)
        } else {
            continuation.resume(throwing: SignInWithAppleService.SignInError.providerError(error.localizedDescription))
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scene = UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene
        return scene?.keyWindow ?? UIWindow()
    }
}
