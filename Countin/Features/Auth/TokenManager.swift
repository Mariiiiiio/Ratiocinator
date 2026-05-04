import Foundation

struct OAuthTokenSet: Sendable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    let userEmail: String
}

final class TokenManager: @unchecked Sendable {
    static let shared = TokenManager()

    private let keychain = KeychainService.shared

    private init() {}

    // MARK: - Persist

    func save(_ tokenSet: OAuthTokenSet) throws {
        try keychain.saveString(tag: KeychainService.Tags.gmailAccessToken, value: tokenSet.accessToken)
        try keychain.saveString(tag: KeychainService.Tags.gmailRefreshToken, value: tokenSet.refreshToken)
        try keychain.saveString(tag: KeychainService.Tags.gmailTokenExpiry, value: ISO8601DateFormatter().string(from: tokenSet.expiresAt))
        try keychain.saveString(tag: KeychainService.Tags.gmailUserEmail, value: tokenSet.userEmail)
    }

    func loadTokenSet() throws -> OAuthTokenSet? {
        guard
            let access  = try keychain.loadString(tag: KeychainService.Tags.gmailAccessToken),
            let refresh = try keychain.loadString(tag: KeychainService.Tags.gmailRefreshToken),
            let expiryStr = try keychain.loadString(tag: KeychainService.Tags.gmailTokenExpiry),
            let expiry  = ISO8601DateFormatter().date(from: expiryStr),
            let email   = try keychain.loadString(tag: KeychainService.Tags.gmailUserEmail)
        else { return nil }

        return OAuthTokenSet(
            accessToken: access,
            refreshToken: refresh,
            expiresAt: expiry,
            userEmail: email
        )
    }

    func clearTokens() throws {
        try keychain.delete(tag: KeychainService.Tags.gmailAccessToken)
        try keychain.delete(tag: KeychainService.Tags.gmailRefreshToken)
        try keychain.delete(tag: KeychainService.Tags.gmailTokenExpiry)
        try keychain.delete(tag: KeychainService.Tags.gmailUserEmail)
    }

    // MARK: - Valid access token (refresh if needed)

    func validAccessToken() async throws -> String {
        guard var tokenSet = try loadTokenSet() else {
            throw AuthError.notAuthenticated
        }

        // Refresh if expiring within 5 minutes
        if tokenSet.expiresAt.timeIntervalSinceNow < 300 {
            tokenSet = try await refreshTokens(refreshToken: tokenSet.refreshToken, email: tokenSet.userEmail)
        }

        return tokenSet.accessToken
    }

    // MARK: - Refresh

    private func refreshTokens(refreshToken: String, email: String) async throws -> OAuthTokenSet {
        var request = URLRequest(url: GoogleOAuthConfig.tokenEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let body = [
            "client_id": GoogleOAuthConfig.clientID,
            "grant_type": "refresh_token",
            "refresh_token": refreshToken
        ].map { "\($0.key)=\($0.value)" }.joined(separator: "&")
        request.httpBody = body.data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw AuthError.tokenRefreshFailed
        }

        let json = try JSONDecoder().decode(TokenRefreshResponse.self, from: data)
        let newSet = OAuthTokenSet(
            accessToken: json.accessToken,
            refreshToken: refreshToken,  // refresh token remains the same
            expiresAt: Date().addingTimeInterval(Double(json.expiresIn)),
            userEmail: email
        )
        try save(newSet)
        return newSet
    }

    var isAuthenticated: Bool {
        (try? loadTokenSet()) != nil
    }

    var currentEmail: String {
        (try? keychain.loadString(tag: KeychainService.Tags.gmailUserEmail)) ?? ""
    }
}

// MARK: - Response Models

private struct TokenRefreshResponse: Codable {
    let accessToken: String
    let expiresIn: Int

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case expiresIn = "expires_in"
    }
}

// MARK: - Auth Errors

enum AuthError: LocalizedError {
    case notAuthenticated
    case tokenRefreshFailed
    case oauthFailed(String)
    case userCancelled

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:     return "尚未登入 Google 帳號"
        case .tokenRefreshFailed:   return "Token 更新失敗，請重新登入"
        case .oauthFailed(let msg): return "Google 登入失敗：\(msg)"
        case .userCancelled:        return "使用者取消登入"
        }
    }
}
