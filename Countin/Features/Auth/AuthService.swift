import Foundation
import AuthenticationServices

/// Handles Google OAuth 2.0 sign-in using ASWebAuthenticationSession.
final class AuthService: NSObject, @unchecked Sendable {
    static let shared = AuthService()

    private let tokenManager = TokenManager.shared

    private override init() {}

    // MARK: - Sign In

    func signIn(presentationContext: ASWebAuthenticationPresentationContextProviding) async throws -> OAuthTokenSet {
        let state = UUID().uuidString
        let authURL = GoogleOAuthConfig.buildAuthURL(state: state)

        // Open Safari-based OAuth flow
        let callbackURL = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            let session = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: "com.googleusercontent.apps.931488794562-61c71gc5sebn1n9da93j4rhbmnu2h2jl"
            ) { callbackURL, error in
                if let error = error {
                    let authError = error as? ASWebAuthenticationSessionError
                    if authError?.code == .canceledLogin {
                        continuation.resume(throwing: AuthError.userCancelled)
                    } else {
                        continuation.resume(throwing: AuthError.oauthFailed(error.localizedDescription))
                    }
                    return
                }
                guard let url = callbackURL else {
                    continuation.resume(throwing: AuthError.oauthFailed("No callback URL"))
                    return
                }
                continuation.resume(returning: url)
            }
            session.presentationContextProvider = presentationContext
            session.prefersEphemeralWebBrowserSession = false
            session.start()
        }

        // Extract authorization code
        guard
            let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
            let code = components.queryItems?.first(where: { $0.name == "code" })?.value
        else {
            throw AuthError.oauthFailed("Authorization code not found in callback")
        }

        // Exchange code for tokens
        return try await exchangeCodeForTokens(code: code)
    }

    // MARK: - Sign Out

    func signOut() throws {
        try tokenManager.clearTokens()
    }

    // MARK: - Code Exchange

    private func exchangeCodeForTokens(code: String) async throws -> OAuthTokenSet {
        var request = URLRequest(url: GoogleOAuthConfig.tokenEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let params: [String: String] = [
            "code": code,
            "client_id": GoogleOAuthConfig.clientID,
            "redirect_uri": GoogleOAuthConfig.redirectURI,
            "grant_type": "authorization_code"
        ]
        request.httpBody = params
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw AuthError.oauthFailed("Token exchange HTTP error")
        }

        let json = try JSONDecoder().decode(TokenExchangeResponse.self, from: data)
        let userEmail = try await fetchUserEmail(accessToken: json.accessToken)

        let tokenSet = OAuthTokenSet(
            accessToken: json.accessToken,
            refreshToken: json.refreshToken,
            expiresAt: Date().addingTimeInterval(Double(json.expiresIn)),
            userEmail: userEmail
        )
        try tokenManager.save(tokenSet)
        return tokenSet
    }

    private func fetchUserEmail(accessToken: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://www.googleapis.com/oauth2/v3/userinfo")!)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await URLSession.shared.data(for: request)
        let info = try JSONDecoder().decode(UserInfoResponse.self, from: data)
        return info.email
    }
}

// MARK: - Response Models

private struct TokenExchangeResponse: Codable {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Int

    enum CodingKeys: String, CodingKey {
        case accessToken  = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn    = "expires_in"
    }
}

private struct UserInfoResponse: Codable {
    let email: String
    let name: String?
}
