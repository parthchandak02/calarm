//
//  OutlookWebSignIn.swift
//  Calarm
//
//  The one UIKit piece of Outlook sign-in: Microsoft's page in an
//  `ASWebAuthenticationSession`, which receives its own callback.
//

import AuthenticationServices
import Foundation
import UIKit

@MainActor
final class OutlookWebSignIn: NSObject, OutlookSignInPresenting {
    private var webSession: ASWebAuthenticationSession?

    func authorize(url: URL, callbackScheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let webSession = ASWebAuthenticationSession(
                url: url,
                callback: .customScheme(callbackScheme)
            ) { [weak self] callbackURL, error in
                Task { @MainActor in self?.webSession = nil }
                if let callbackURL {
                    continuation.resume(returning: callbackURL)
                } else if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    continuation.resume(throwing: OutlookCalendarAPIError.cancelled)
                } else {
                    continuation.resume(throwing: OutlookCalendarAPIError.authFailed(error?.localizedDescription ?? "no callback"))
                }
            }
            webSession.presentationContextProvider = self
            self.webSession = webSession
            if !webSession.start() {
                self.webSession = nil
                continuation.resume(throwing: OutlookCalendarAPIError.authFailed("could not open the sign-in page"))
            }
        }
    }
}

extension OutlookWebSignIn: ASWebAuthenticationPresentationContextProviding {
    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}

extension OutlookCalendarService {
    /// The app's Outlook service: real sign-in sheet, keychain, network.
    convenience init() {
        self.init(authManager: MicrosoftAuthManager(presenter: OutlookWebSignIn()))
    }
}
