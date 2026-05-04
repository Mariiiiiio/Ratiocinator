import Foundation

enum GoogleOAuthConfig {
    /// Replace with your actual Google Cloud Console iOS Client ID
    static let clientID = "931488794562-61c71gc5sebn1n9da93j4rhbmnu2h2jl.apps.googleusercontent.com"

    static let redirectURI = "com.googleusercontent.apps.931488794562-61c71gc5sebn1n9da93j4rhbmnu2h2jl:/oauthredirect"

    static let scopes = [
        "https://www.googleapis.com/auth/gmail.readonly",
        "email",
        "profile"
    ]

    static let authEndpoint = URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    static let tokenEndpoint = URL(string: "https://oauth2.googleapis.com/token")!
    static let revokeEndpoint = URL(string: "https://oauth2.googleapis.com/revoke")!

    static func buildAuthURL(state: String) -> URL {
        var components = URLComponents(url: authEndpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopes.joined(separator: " ")),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
            URLQueryItem(name: "state", value: state),
        ]
        return components.url!
    }
}
