// State and actions of the Accounts screen: list, connect through the login sheet, disconnect.
import AuthenticationServices
import Foundation
import Observation

/// The backend calls AccountsModel needs (APIClient in the app, a fake in tests).
protocol AccountsAPI: Sendable {
    func accounts() async throws -> [Account]
    func startConnect(_ platform: Platform) async throws -> URL
    func completeConnect(handoff: String) async throws -> ConnectResult
    func disconnect(_ platform: Platform) async throws
}

extension APIClient: AccountsAPI {}

@MainActor
@Observable
final class AccountsModel {
    /// The URL scheme the backend redirects to when a login finishes (registered in project.yml).
    nonisolated static let callbackScheme = "confluo"

    /// At most one account per platform, Instagram first.
    private(set) var accounts: [Account] = []
    /// Shown in an alert; the view clears it when the alert is dismissed.
    var errorMessage: String?
    /// A non-error message, e.g. that a different account replaced the previous one.
    var notice: String?
    /// The platform whose connect/disconnect is in progress.
    private(set) var busyPlatform: Platform?

    private let api: any AccountsAPI
    private let authenticator: any WebAuthenticating
    private let onUnauthorized: @MainActor () -> Void

    init(api: any AccountsAPI, authenticator: any WebAuthenticating,
         onUnauthorized: @escaping @MainActor () -> Void) {
        self.api = api
        self.authenticator = authenticator
        self.onUnauthorized = onUnauthorized
    }

    func account(for platform: Platform) -> Account? {
        accounts.first { $0.platform == platform }
    }

    func load() async {
        do {
            accounts = try await api.accounts()
        } catch {
            show(error)
        }
    }

    /// start → login sheet → read the callback → redeem the handoff code.
    func connect(_ platform: Platform) async {
        busyPlatform = platform
        errorMessage = nil
        notice = nil
        defer { busyPlatform = nil }
        do {
            let loginURL = try await api.startConnect(platform)
            let callbackURL = try await authenticator.authenticate(url: loginURL, callbackScheme: Self.callbackScheme)
            switch ConnectCallback(url: callbackURL) {
            case .handoff(let code):
                let result = try await api.completeConnect(handoff: code)
                upsert(result.account)
                if result.replacedPrevious {
                    notice = "Connected \(result.account.handle). "
                        + "The previous \(platform.displayName) account and its posts were removed."
                }
            case .failure(let code):
                errorMessage = Self.message(forCallbackError: code, platform: platform)
            case nil:
                errorMessage = Self.message(forCallbackError: "failed", platform: platform)
            }
        } catch {
            show(error)
        }
    }

    func disconnect(_ platform: Platform) async {
        busyPlatform = platform
        errorMessage = nil
        notice = nil
        defer { busyPlatform = nil }
        do {
            try await api.disconnect(platform)
            accounts.removeAll { $0.platform == platform }
        } catch let APIError.server(code, _) where code == "not_connected" {
            // Already gone on the backend: the list was just out of date.
            accounts.removeAll { $0.platform == platform }
        } catch {
            show(error)
        }
    }

    /// The text for a `?error=` callback. A cancel (the user closed or denied the login) shows nothing.
    static func message(forCallbackError code: String, platform: Platform) -> String? {
        switch code {
        case "cancelled": nil
        case "expired": "The \(platform.displayName) login took too long. Please try again."
        default: "Couldn't connect \(platform.displayName). Please try again."
        }
    }

    private func show(_ error: any Error) {
        if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
            return  // The user closed the login sheet: no alert, nothing changes.
        }
        if error is CancellationError { return }
        guard let error = error as? APIError else {
            errorMessage = "Something went wrong. Please try again."
            return
        }
        if error == .unauthorized {
            onUnauthorized()
        } else {
            errorMessage = error.userMessage
        }
    }

    /// Replaces the row for the account's platform, or adds it in platform order.
    private func upsert(_ account: Account) {
        if let index = accounts.firstIndex(where: { $0.platform == account.platform }) {
            accounts[index] = account
        } else {
            accounts.append(account)
            let order = Platform.allCases
            accounts.sort { (order.firstIndex(of: $0.platform) ?? 0) < (order.firstIndex(of: $1.platform) ?? 0) }
        }
    }
}
