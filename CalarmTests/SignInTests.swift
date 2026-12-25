import Combine
import XCTest
@testable import Calarm

/// Outlook sign-in (OAuth with PKCE, token refresh, sign-out) end to end against a stubbed
/// Microsoft token endpoint, and the Google connect and disconnect bookkeeping. The Google
/// sheet itself is the GoogleSignIn SDK's and is not re-tested here.
@MainActor
final class SignInTests: XCTestCase {
    private final class MemoryTokenStore: RefreshTokenStoring {
        var values: [String: String] = [:]
        func string(forKey key: String) -> String? { values[key] }
        func setString(_ value: String?, forKey key: String) { values[key] = value }
    }

    /// Plays Microsoft's sign-in page: answers with a code for the state it was given.
    private final class FakeSignInSheet: OutlookSignInPresenting {
        enum Behavior { case approve, cancel, wrongState, deny }
        var behavior: Behavior = .approve
        private(set) var openedURL: URL?

        func authorize(url: URL, callbackScheme: String) async throws -> URL {
            openedURL = url
            let state = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "state" }?.value ?? ""
            switch behavior {
            case .approve: return URL(string: "\(callbackScheme)://auth?code=the-code&state=\(state)")!
            case .wrongState: return URL(string: "\(callbackScheme)://auth?code=the-code&state=forged")!
            case .deny: return URL(string: "\(callbackScheme)://auth?error=access_denied&state=\(state)")!
            case .cancel: throw OutlookCalendarAPIError.cancelled
            }
        }
    }

    private var clock: TestClock!
    private var store: MemoryTokenStore!
    private var sheet: FakeSignInSheet!
    private var tokenCalls: [[String: String]] { RoutedURLProtocol.recordedRequests.filter { $0.url?.host == "login.microsoftonline.com" }.map(\.formFields) }

    override func setUp() async throws {
        TestPersistence.reset()
        RoutedURLProtocol.reset()
        clock = TestClock(Date(timeIntervalSince1970: 1_800_000_000))
        store = MemoryTokenStore()
        sheet = FakeSignInSheet()
    }

    override func tearDown() async throws {
        RoutedURLProtocol.reset()
        TestPersistence.reset()
    }

    private func manager(clientID: String? = "client-id") -> MicrosoftAuthManager {
        let manager = MicrosoftAuthManager(
            presenter: sheet,
            session: RoutedURLProtocol.session(),
            tokenStore: store,
            now: { [unowned self] in self.clock.now },
            clientID: { clientID }
        )
        manager.configure()
        return manager
    }

    /// An unsigned ID token carrying `email`, as Microsoft returns one.
    private func idToken(email: String) -> String {
        let payload = Data(#"{"email":"\#(email)"}"#.utf8).base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
        return "header.\(payload).signature"
    }

    private func tokenServer(
        access: String = "access-1",
        refresh: String? = "refresh-1",
        expiresIn: Int = 3600,
        email: String = "me@example.com"
    ) {
        RoutedURLProtocol.handler = { [idToken = idToken(email: email)] _ in
            let refreshField = refresh.map { #", "refresh_token": "\#($0)""# } ?? ""
            return .json(#"{"access_token": "\#(access)", "expires_in": \#(expiresIn)\#(refreshField), "id_token": "\#(idToken)"}"#)
        }
    }

    // MARK: - Sign in

    func testSignInRunsPKCEAndKeepsTheRefreshToken() async throws {
        tokenServer()
        let manager = manager()

        let account = try await manager.signIn()

        XCTAssertEqual(account, "me@example.com")
        XCTAssertTrue(manager.isSignedIn)
        XCTAssertEqual(store.values[MicrosoftAuthManager.Key.refreshToken], "refresh-1")

        let authorize = try XCTUnwrap(sheet.openedURL.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) })
        let query = Dictionary(uniqueKeysWithValues: (authorize.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(query["client_id"], "client-id")
        XCTAssertEqual(query["code_challenge_method"], "S256")
        let exchange = try XCTUnwrap(tokenCalls.first)
        XCTAssertEqual(exchange["grant_type"], "authorization_code")
        XCTAssertEqual(exchange["code"], "the-code")
        XCTAssertEqual(exchange["redirect_uri"], MicrosoftOAuthConfig.redirectURI)
        let verifier = try XCTUnwrap(exchange["code_verifier"])
        XCTAssertEqual(MicrosoftOAuthConfig.codeChallenge(for: verifier), query["code_challenge"], "the verifier must match the challenge sent")
    }

    func testSignInRefusesAForgedRedirect() async {
        tokenServer()
        sheet.behavior = .wrongState
        let manager = manager()

        await XCTAssertThrowsAsync(try await manager.signIn())
        XCTAssertFalse(manager.isSignedIn)
        XCTAssertTrue(tokenCalls.isEmpty, "the code was never exchanged")
    }

    func testCancelledOrDeniedSignInChangesNothing() async {
        tokenServer()
        let manager = manager()
        for behavior in [FakeSignInSheet.Behavior.cancel, .deny] {
            sheet.behavior = behavior
            do {
                _ = try await manager.signIn()
                XCTFail("expected cancel")
            } catch OutlookCalendarAPIError.cancelled {
            } catch {
                XCTFail("unexpected \(error)")
            }
        }
        XCTAssertFalse(manager.isSignedIn)
        XCTAssertNil(store.values[MicrosoftAuthManager.Key.refreshToken])
    }

    func testSignInWithoutARefreshTokenFails() async {
        tokenServer(refresh: nil)
        let manager = manager()

        await XCTAssertThrowsAsync(try await manager.signIn())
        XCTAssertFalse(manager.isSignedIn, "without a refresh token the next launch would be signed out")
    }

    func testUnconfiguredBuildCannotSignIn() async {
        let manager = manager(clientID: nil)
        XCTAssertFalse(manager.isConfigured)
        do {
            _ = try await manager.signIn()
            XCTFail("expected notConfigured")
        } catch OutlookCalendarAPIError.notConfigured {
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    // MARK: - Tokens

    func testRestoredSessionIsSignedInWithoutAPrompt() {
        store.values[MicrosoftAuthManager.Key.refreshToken] = "refresh-1"
        XCTAssertTrue(manager().isSignedIn)
        XCTAssertNil(sheet.openedURL)
    }

    func testAccessTokenIsReusedUntilFiveMinutesBeforeExpiry() async throws {
        store.values[MicrosoftAuthManager.Key.refreshToken] = "refresh-0"
        tokenServer(access: "access-1", refresh: "refresh-1", expiresIn: 3600)
        let manager = manager()

        let first = try await manager.validAccessToken()
        clock.advance(3600 - 6 * 60)
        let reused = try await manager.validAccessToken()
        XCTAssertEqual([first, reused], ["access-1", "access-1"])
        XCTAssertEqual(tokenCalls.count, 1)

        tokenServer(access: "access-2", refresh: "refresh-2")
        clock.advance(2 * 60)
        let refreshed = try await manager.validAccessToken()
        XCTAssertEqual(refreshed, "access-2")
        XCTAssertEqual(tokenCalls.last?["grant_type"], "refresh_token")
        XCTAssertEqual(tokenCalls.last?["refresh_token"], "refresh-1", "the rotated refresh token is the one used next")
        XCTAssertEqual(store.values[MicrosoftAuthManager.Key.refreshToken], "refresh-2")
    }

    func testForcedRefreshIgnoresTheCachedToken() async throws {
        store.values[MicrosoftAuthManager.Key.refreshToken] = "refresh-0"
        tokenServer()
        let manager = manager()
        _ = try await manager.validAccessToken()
        _ = try await manager.validAccessToken(forceRefresh: true)
        XCTAssertEqual(tokenCalls.count, 2)
    }

    func testConcurrentCallersShareOneRefresh() async throws {
        store.values[MicrosoftAuthManager.Key.refreshToken] = "refresh-0"
        tokenServer()
        let manager = manager()

        async let a = manager.validAccessToken()
        async let b = manager.validAccessToken()
        let tokens = try await [a, b]

        XCTAssertEqual(tokens, ["access-1", "access-1"])
        XCTAssertEqual(tokenCalls.count, 1, "two refreshes race Microsoft's refresh-token rotation")
    }

    func testDeadRefreshTokenSignsOut() async {
        store.values[MicrosoftAuthManager.Key.refreshToken] = "refresh-0"
        RoutedURLProtocol.handler = { _ in .json(#"{"error": "invalid_grant", "error_description": "AADSTS70008"}"#, status: 400) }
        let manager = manager()

        await XCTAssertThrowsAsync(try await manager.validAccessToken())
        XCTAssertFalse(manager.isSignedIn)
        XCTAssertNil(store.values[MicrosoftAuthManager.Key.refreshToken])
    }

    func testTransientTokenErrorKeepsTheSession() async {
        store.values[MicrosoftAuthManager.Key.refreshToken] = "refresh-0"
        RoutedURLProtocol.handler = { _ in .json(#"{"error": "temporarily_unavailable"}"#, status: 503) }
        let manager = manager()

        await XCTAssertThrowsAsync(try await manager.validAccessToken())
        XCTAssertTrue(manager.isSignedIn, "a Microsoft outage must not sign the user out")
        XCTAssertEqual(store.values[MicrosoftAuthManager.Key.refreshToken], "refresh-0")
    }

    func testSignOutForgetsEverything() async throws {
        tokenServer()
        let manager = manager()
        _ = try await manager.signIn()

        manager.signOut()

        XCTAssertFalse(manager.isSignedIn)
        XCTAssertNil(manager.accountName)
        XCTAssertNil(store.values[MicrosoftAuthManager.Key.refreshToken])
        await XCTAssertThrowsAsync(try await manager.validAccessToken())
    }

    // MARK: - Outlook connect

    func testConnectingOutlookRemembersTheAccountAndLoadsCalendars() async throws {
        RoutedURLProtocol.handler = { [idToken = idToken(email: "me@example.com")] request in
            if request.url?.host == "login.microsoftonline.com" {
                return .json(#"{"access_token": "a", "expires_in": 3600, "refresh_token": "r", "id_token": "\#(idToken)"}"#)
            }
            return .json(#"{"value": [{"id": "cal1", "name": "Calendar", "isDefaultCalendar": true}]}"#)
        }
        let service = OutlookCalendarService(authManager: manager(), api: OutlookCalendarAPIClient(session: RoutedURLProtocol.session()))

        try await service.connect()

        XCTAssertTrue(service.isConnected)
        XCTAssertEqual(service.connectedAccount, "me@example.com")
        XCTAssertEqual(service.availableCalendars.map(\.id), ["cal1"])
    }

    func testHalfFinishedDisconnectIsCompletedOnLaunch() {
        // A refresh token survived, but the user had disconnected: their wish wins.
        store.values[MicrosoftAuthManager.Key.refreshToken] = "stale"
        let service = OutlookCalendarService(authManager: manager())
        XCTAssertFalse(service.isConnected)
        XCTAssertNil(store.values[MicrosoftAuthManager.Key.refreshToken])
    }

    // MARK: - Google connect

    private final class FakeGoogleAuth: GoogleAuthProviding {
        var isSignedIn = true
        var userEmail: String? = "me@gmail.com"
        var isSignedInPublisher: AnyPublisher<Bool, Never> { Just(isSignedIn).eraseToAnyPublisher() }
        func configure() {}
        func restorePreviousSignIn() {}
        func signOut() { isSignedIn = false }
        func accessToken() async throws -> String { "t" }
    }

    func testConnectingGoogleRemembersTheAccountAndStartsAFreshSync() async throws {
        let preferences = GoogleCalendarPreferences()
        preferences.setSyncToken("old", for: "primary")
        RoutedURLProtocol.handler = { _ in .json(#"{"items": [{"id": "primary", "summary": "Me"}]}"#) }
        let service = GoogleCalendarService(
            authManager: FakeGoogleAuth(),
            api: GoogleCalendarAPIClient(session: RoutedURLProtocol.session()),
            preferences: preferences
        )

        try await service.completeConnect()

        XCTAssertTrue(service.isConnected)
        XCTAssertEqual(service.connectedEmail, "me@gmail.com")
        XCTAssertNil(preferences.syncToken(for: "primary"), "a new account must not reuse the old account's sync tokens")
        XCTAssertEqual(service.availableCalendars.map(\.id), ["primary"])
    }

    func testDisconnectingGoogleSignsOutAndForgets() {
        let preferences = GoogleCalendarPreferences()
        preferences.connectedEmail = "me@gmail.com"
        let auth = FakeGoogleAuth()
        let service = GoogleCalendarService(authManager: auth, preferences: preferences)

        service.disconnect()

        XCTAssertFalse(auth.isSignedIn)
        XCTAssertFalse(service.isConnected)
        XCTAssertFalse(service.isWanted)
        XCTAssertNil(preferences.connectedEmail)
    }
}

/// `XCTAssertThrowsError` for async expressions.
func XCTAssertThrowsAsync<T>(
    _ expression: @autoclosure () async throws -> T,
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    do {
        _ = try await expression()
        XCTFail("expected an error", file: file, line: line)
    } catch {}
}
