//
//  MicrosoftOAuthConfig.swift
//  Calarm
//

import CryptoKit
import Foundation

/// Outlook sign-in settings and the pure OAuth helpers behind them.
///
/// The client ID is not a secret (a public client has none), but it follows the Google
/// client into a gitignored xcconfig so a fresh clone builds with Outlook off rather than
/// pointed at someone else's app registration. scripts/setup-microsoft-oauth.sh writes it.
nonisolated enum MicrosoftOAuthConfig {
    static let infoPlistKey = "CalarmMicrosoftClientID"

    /// `common` admits both personal Microsoft accounts (Outlook.com, Hotmail, Live) and
    /// work or school accounts, which is what "Outlook" means to a user.
    static let authority = "https://login.microsoftonline.com/common/oauth2/v2.0"

    /// The shape Microsoft computes for an iOS platform registration from the bundle ID.
    /// Registered in the portal under Authentication → iOS / macOS.
    static let redirectScheme = "msauth.com.calarmapp.calarm"
    static let redirectURI = "\(redirectScheme)://auth"

    /// `Calendars.Read` is the least privilege that reads events for both account kinds.
    /// `offline_access` is what returns a refresh token; without it the user would sign in
    /// again every hour.
    static let scopes = ["openid", "profile", "email", "offline_access", "https://graph.microsoft.com/Calendars.Read"]

    static var clientID: String? {
        clientID(from: Bundle.main.object(forInfoDictionaryKey: infoPlistKey) as? String)
    }

    static var isConfigured: Bool { clientID != nil }

    /// A real client ID is a GUID. The unconfigured build leaves the xcconfig variable
    /// empty, or Info.plist holds the unexpanded `$(MICROSOFT_CLIENT_ID)`.
    static func clientID(from raw: String?) -> String? {
        let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard UUID(uuidString: value) != nil else { return nil }
        return value
    }

    static func authorizeURL(clientID: String, codeChallenge: String, state: String) -> URL? {
        var components = URLComponents(string: "\(authority)/authorize")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_mode", value: "query"),
            URLQueryItem(name: "scope", value: scopes.joined(separator: " ")),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "prompt", value: "select_account"),
        ]
        return components?.url
    }

    static var tokenURL: URL { URL(string: "\(authority)/token")! }

    // MARK: - PKCE (RFC 7636)

    static func makeCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        for index in bytes.indices {
            bytes[index] = UInt8.random(in: .min ... .max)
        }
        return base64URL(Data(bytes))
    }

    static func codeChallenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Reads the authorization code from the redirect, refusing one whose `state` does not
    /// match the request it answers.
    static func authorizationCode(from callback: URL, expectedState: String) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

        if let error = value("error") {
            if error == "access_denied" { throw OutlookCalendarAPIError.cancelled }
            throw OutlookCalendarAPIError.authFailed(value("error_description") ?? error)
        }
        guard value("state") == expectedState else {
            throw OutlookCalendarAPIError.authFailed("state mismatch")
        }
        guard let code = value("code"), !code.isEmpty else {
            throw OutlookCalendarAPIError.invalidResponse
        }
        return code
    }

    /// The account shown in Settings, read from the ID token. Only displayed, never trusted
    /// for access, so the signature is not checked.
    static func accountName(fromIDToken idToken: String?) -> String? {
        guard let idToken else { return nil }
        let parts = idToken.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var payload = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while payload.count % 4 != 0 { payload.append("=") }
        guard
            let data = Data(base64Encoded: payload),
            let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        for key in ["email", "preferred_username", "name"] {
            if let value = claims[key] as? String, !value.isEmpty { return value }
        }
        return nil
    }
}

nonisolated struct MicrosoftTokenResponse: Decodable {
    let accessToken: String
    let expiresIn: Int?
    let refreshToken: String?
    let idToken: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
        case idToken = "id_token"
    }
}

nonisolated struct MicrosoftTokenErrorResponse: Decodable {
    let error: String?
    let errorDescription: String?

    enum CodingKeys: String, CodingKey {
        case error
        case errorDescription = "error_description"
    }

    /// `invalid_grant` means the refresh token is dead (revoked, expired after 90 idle days,
    /// password changed). Only that ends the session; anything else may be transient.
    var requiresSignIn: Bool {
        error == "invalid_grant" || error == "interaction_required"
    }
}
