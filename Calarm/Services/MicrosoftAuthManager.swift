//
//  MicrosoftAuthManager.swift
//  Calarm
//

import Combine
import Foundation

/// Opens Microsoft's sign-in page and returns the redirect URL it lands on.
/// `OutlookWebSignIn` is the real one (`ASWebAuthenticationSession`); tests pass a fake.
@MainActor
protocol OutlookSignInPresenting: AnyObject {
    func authorize(url: URL, callbackScheme: String) async throws -> URL
}

/// Where the Outlook refresh token lives. The keychain in the app; memory in tests, since a
/// macOS test runner has no keychain entitlement.
@MainActor
protocol RefreshTokenStoring: AnyObject {
    func string(forKey key: String) -> String?
    func setString(_ value: String?, forKey key: String)
}

@MainActor
final class KeychainRefreshTokenStore: RefreshTokenStoring {
    func string(forKey key: String) -> String? { KeychainStore.string(forKey: key) }
    func setString(_ value: String?, forKey key: String) { _ = KeychainStore.setString(value, forKey: key) }
}

/// Outlook sign-in: the OAuth 2.0 authorization-code flow with PKCE, run in
/// `ASWebAuthenticationSession`, against the Microsoft identity platform.
///
/// Hand-rolled rather than MSAL. MSAL needs a keychain-sharing entitlement and a URL-scheme
/// handoff through the app delegate; this needs neither, because `ASWebAuthenticationSession`
/// receives its own callback. The flow is the standard public-client one Microsoft
/// documents, so nothing here is MSAL-only.
@MainActor
final class MicrosoftAuthManager: ObservableObject {
    @Published private(set) var isConfigured = false
    @Published private(set) var isSignedIn = false
    @Published private(set) var accountName: String?

    enum Key {
        static let refreshToken = "outlook.refreshToken"
    }

    private let session: URLSession
    private let tokenStore: RefreshTokenStoring
    private let presenter: OutlookSignInPresenting
    private let clock: () -> Date
    private let clientIDProvider: () -> String?
    private var accessToken: String?
    private var accessTokenExpiry: Date?
    private var refreshTask: Task<String, Error>?

    init(
        presenter: OutlookSignInPresenting,
        session: URLSession = .shared,
        tokenStore: RefreshTokenStoring? = nil,
        now: @escaping () -> Date = Date.init,
        clientID: @escaping () -> String? = { MicrosoftOAuthConfig.clientID }
    ) {
        self.presenter = presenter
        self.session = session
        self.tokenStore = tokenStore ?? KeychainRefreshTokenStore()
        self.clock = now
        self.clientIDProvider = clientID
    }

    /// Restoring is synchronous, from the keychain, so the first sync after a cold launch
    /// already sees the account. GoogleSignIn's asynchronous restore is what made the
    /// Google path need `retainedGoogleEvents`.
    func configure() {
        isConfigured = clientIDProvider() != nil
        isSignedIn = isConfigured && tokenStore.string(forKey: Key.refreshToken) != nil
    }

    func setAccountName(_ name: String?) {
        accountName = name
    }

    func signIn() async throws -> String? {
        guard let clientID = clientIDProvider() else { throw OutlookCalendarAPIError.notConfigured }
        let verifier = MicrosoftOAuthConfig.makeCodeVerifier()
        let state = UUID().uuidString
        guard let url = MicrosoftOAuthConfig.authorizeURL(
            clientID: clientID,
            codeChallenge: MicrosoftOAuthConfig.codeChallenge(for: verifier),
            state: state
        ) else { throw OutlookCalendarAPIError.invalidResponse }

        let callback = try await presenter.authorize(url: url, callbackScheme: MicrosoftOAuthConfig.redirectScheme)
        let code = try MicrosoftOAuthConfig.authorizationCode(from: callback, expectedState: state)
        let tokens = try await requestTokens([
            "client_id": clientID,
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": MicrosoftOAuthConfig.redirectURI,
            "code_verifier": verifier,
            "scope": MicrosoftOAuthConfig.scopes.joined(separator: " "),
        ])
        guard let refresh = tokens.refreshToken else {
            throw OutlookCalendarAPIError.authFailed("no refresh token returned")
        }
        tokenStore.setString(refresh, forKey: Key.refreshToken)
        store(tokens)
        isSignedIn = true
        let name = MicrosoftOAuthConfig.accountName(fromIDToken: tokens.idToken)
        accountName = name
        return name
    }

    func signOut() {
        refreshTask?.cancel()
        refreshTask = nil
        tokenStore.setString(nil, forKey: Key.refreshToken)
        accessToken = nil
        accessTokenExpiry = nil
        isSignedIn = false
        accountName = nil
    }

    /// A valid access token, refreshed when it is within five minutes of expiry. Concurrent
    /// callers share one refresh: Microsoft rotates the refresh token on use, so two racing
    /// refreshes would leave one of them holding a token that was just replaced.
    func validAccessToken(forceRefresh: Bool = false) async throws -> String {
        if !forceRefresh, let accessToken, let accessTokenExpiry,
           accessTokenExpiry.timeIntervalSince(clock()) > 5 * 60 {
            return accessToken
        }
        if let refreshTask {
            return try await refreshTask.value
        }
        let task = Task { try await self.refreshAccessToken() }
        refreshTask = task
        defer { refreshTask = nil }
        return try await task.value
    }

    private func refreshAccessToken() async throws -> String {
        guard let clientID = clientIDProvider() else { throw OutlookCalendarAPIError.notConfigured }
        guard let refresh = tokenStore.string(forKey: Key.refreshToken) else {
            isSignedIn = false
            throw OutlookCalendarAPIError.notSignedIn
        }
        let tokens = try await requestTokens([
            "client_id": clientID,
            "grant_type": "refresh_token",
            "refresh_token": refresh,
            "scope": MicrosoftOAuthConfig.scopes.joined(separator: " "),
        ])
        if let rotated = tokens.refreshToken {
            tokenStore.setString(rotated, forKey: Key.refreshToken)
        }
        store(tokens)
        if accountName == nil {
            accountName = MicrosoftOAuthConfig.accountName(fromIDToken: tokens.idToken)
        }
        return tokens.accessToken
    }

    private func store(_ tokens: MicrosoftTokenResponse) {
        accessToken = tokens.accessToken
        accessTokenExpiry = clock().addingTimeInterval(TimeInterval(tokens.expiresIn ?? 3600))
    }

    private func requestTokens(_ form: [String: String]) async throws -> MicrosoftTokenResponse {
        var request = URLRequest(url: MicrosoftOAuthConfig.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formEncoded(form).data(using: .utf8)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw OutlookCalendarAPIError.invalidResponse }
        guard (200 ... 299).contains(http.statusCode) else {
            let failure = try? JSONDecoder().decode(MicrosoftTokenErrorResponse.self, from: data)
            if failure?.requiresSignIn == true {
                // The refresh token is dead. Keep the user's *wish* for Outlook (preferences)
                // so the schedule keeps its last Outlook events and says why, but stop
                // pretending to be signed in.
                tokenStore.setString(nil, forKey: Key.refreshToken)
                accessToken = nil
                isSignedIn = false
                throw OutlookCalendarAPIError.http(status: 401, message: failure?.errorDescription ?? "")
            }
            throw OutlookCalendarAPIError.authFailed(failure?.errorDescription ?? "HTTP \(http.statusCode)")
        }
        return try JSONDecoder().decode(MicrosoftTokenResponse.self, from: data)
    }

    nonisolated static func formEncoded(_ form: [String: String]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return form.keys.sorted().map { key in
            let value = form[key] ?? ""
            let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(k)=\(v)"
        }.joined(separator: "&")
    }
}
