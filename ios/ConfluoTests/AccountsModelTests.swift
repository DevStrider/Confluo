// Checks the connect/disconnect flow of the Accounts screen with a fake backend and a fake login sheet.
import AuthenticationServices
import XCTest
@testable import Confluo

/// A fake backend for AccountsModel.
private actor FakeAccountsAPI: AccountsAPI {
    static let authorizeURL = URL(string: "https://mastodon.social/oauth/authorize?state=s")!

    var accountsResult: Result<[Account], APIError> = .success([])
    var completeResult: Result<ConnectResult, APIError> = .failure(.decoding)
    var disconnectError: APIError?
    private(set) var started: [Platform] = []
    private(set) var completedHandoffs: [String] = []
    private(set) var disconnected: [Platform] = []

    func set(accounts: Result<[Account], APIError>) { accountsResult = accounts }
    func set(complete: Result<ConnectResult, APIError>) { completeResult = complete }
    func set(disconnectError: APIError?) { self.disconnectError = disconnectError }

    func accounts() async throws -> [Account] { try accountsResult.get() }

    func startConnect(_ platform: Platform) async throws -> URL {
        started.append(platform)
        return Self.authorizeURL
    }

    func completeConnect(handoff: String) async throws -> ConnectResult {
        completedHandoffs.append(handoff)
        return try completeResult.get()
    }

    func disconnect(_ platform: Platform) async throws {
        disconnected.append(platform)
        if let disconnectError { throw disconnectError }
    }
}

/// A fake login sheet that returns a fixed callback URL or error.
@MainActor
private final class FakeAuthenticator: WebAuthenticating {
    var result: Result<URL, any Error>
    private(set) var calls: [(url: URL, scheme: String)] = []

    init(_ result: Result<URL, any Error>) { self.result = result }

    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        calls.append((url, callbackScheme))
        return try result.get()
    }
}

private func account(_ platform: Platform, handle: String, status: AccountStatus = .ok) -> Account {
    Account(platform: platform, handle: handle, displayName: handle, avatarUrl: nil,
            status: status, lastSyncedAt: nil, tokenExpiresAt: nil)
}

private func callback(_ query: String) -> URL { URL(string: "confluo://connect/done?\(query)")! }

@MainActor
final class AccountsModelTests: XCTestCase {
    private let instagram = account(.instagram, handle: "confluo_demo")
    private let mastodon = account(.mastodon, handle: "@confluo@mastodon.social")

    private func makeModel(api: FakeAccountsAPI, authenticator: FakeAuthenticator,
                           onUnauthorized: @escaping @MainActor () -> Void = {}) -> AccountsModel {
        AccountsModel(api: api, authenticator: authenticator, onUnauthorized: onUnauthorized)
    }

    func testLoadShowsAccounts() async {
        let api = FakeAccountsAPI()
        await api.set(accounts: .success([instagram, mastodon]))
        let model = makeModel(api: api, authenticator: FakeAuthenticator(.success(callback(""))))

        await model.load()

        XCTAssertEqual(model.accounts, [instagram, mastodon])
        XCTAssertNil(model.errorMessage)
    }

    func testConnectSuccessCompletesHandoff() async {
        let api = FakeAccountsAPI()
        await api.set(complete: .success(ConnectResult(account: mastodon, replacedPrevious: false)))
        let authenticator = FakeAuthenticator(.success(callback("handoff=one-time-code")))
        let model = makeModel(api: api, authenticator: authenticator)

        await model.connect(.mastodon)

        XCTAssertEqual(authenticator.calls.map(\.url), [FakeAccountsAPI.authorizeURL])
        XCTAssertEqual(authenticator.calls.map(\.scheme), ["confluo"])
        let handoffs = await api.completedHandoffs
        XCTAssertEqual(handoffs, ["one-time-code"])
        XCTAssertEqual(model.accounts, [mastodon])
        XCTAssertNil(model.errorMessage)
        XCTAssertNil(model.notice)
    }

    func testReconnectReplacesTheSamePlatformRow() async {
        let api = FakeAccountsAPI()
        await api.set(accounts: .success([instagram, account(.mastodon, handle: mastodon.handle, status: .reauthRequired)]))
        await api.set(complete: .success(ConnectResult(account: mastodon, replacedPrevious: false)))
        let model = makeModel(api: api, authenticator: FakeAuthenticator(.success(callback("handoff=h"))))
        await model.load()

        await model.connect(.mastodon)

        XCTAssertEqual(model.accounts, [instagram, mastodon])
    }

    func testCancelledLoginIsSilent() async {
        let api = FakeAccountsAPI()
        await api.set(accounts: .success([instagram]))
        let cancelled = ASWebAuthenticationSessionError(.canceledLogin)
        let model = makeModel(api: api, authenticator: FakeAuthenticator(.failure(cancelled)))
        await model.load()

        await model.connect(.mastodon)

        XCTAssertNil(model.errorMessage)
        XCTAssertNil(model.notice)
        XCTAssertEqual(model.accounts, [instagram])
        let handoffs = await api.completedHandoffs
        XCTAssertTrue(handoffs.isEmpty)
    }

    func testCallbackCancelledIsSilent() async {
        // The user pressed "Deny"/"Cancel" on the platform's own page.
        let api = FakeAccountsAPI()
        let model = makeModel(api: api, authenticator: FakeAuthenticator(.success(callback("error=cancelled"))))

        await model.connect(.instagram)

        XCTAssertNil(model.errorMessage)
        let handoffs = await api.completedHandoffs
        XCTAssertTrue(handoffs.isEmpty)
    }

    func testCallbackErrorExpiredShowsRetryMessage() async {
        let model = makeModel(api: FakeAccountsAPI(),
                              authenticator: FakeAuthenticator(.success(callback("error=expired"))))

        await model.connect(.instagram)

        XCTAssertEqual(model.errorMessage, "The Instagram login took too long. Please try again.")
    }

    func testCallbackErrorFailedShowsMessage() async {
        let model = makeModel(api: FakeAccountsAPI(),
                              authenticator: FakeAuthenticator(.success(callback("error=failed"))))

        await model.connect(.mastodon)

        XCTAssertEqual(model.errorMessage, "Couldn't connect Mastodon. Please try again.")
    }

    func testInvalidHandoffShowsServerMessage() async {
        let api = FakeAccountsAPI()
        await api.set(complete: .failure(.server(code: "invalid_handoff", message: "That login expired. Try again.")))
        let model = makeModel(api: api, authenticator: FakeAuthenticator(.success(callback("handoff=h"))))

        await model.connect(.mastodon)

        XCTAssertEqual(model.errorMessage, "That login expired. Try again.")
        XCTAssertTrue(model.accounts.isEmpty)
    }

    func testReplacedPreviousShowsNotice() async {
        let api = FakeAccountsAPI()
        await api.set(complete: .success(ConnectResult(account: instagram, replacedPrevious: true)))
        let model = makeModel(api: api, authenticator: FakeAuthenticator(.success(callback("handoff=h"))))

        await model.connect(.instagram)

        XCTAssertEqual(model.notice,
                       "Connected confluo_demo. The previous Instagram account and its posts were removed.")
        XCTAssertNil(model.errorMessage)
    }

    func testDisconnectRemovesAccount() async {
        let api = FakeAccountsAPI()
        await api.set(accounts: .success([instagram, mastodon]))
        let model = makeModel(api: api, authenticator: FakeAuthenticator(.success(callback(""))))
        await model.load()

        await model.disconnect(.instagram)

        XCTAssertEqual(model.accounts, [mastodon])
        let disconnected = await api.disconnected
        XCTAssertEqual(disconnected, [.instagram])
    }

    func testDisconnectFailureKeepsAccountAndShowsMessage() async {
        let api = FakeAccountsAPI()
        await api.set(accounts: .success([instagram]))
        await api.set(disconnectError: .unreachable)
        let model = makeModel(api: api, authenticator: FakeAuthenticator(.success(callback(""))))
        await model.load()

        await model.disconnect(.instagram)

        XCTAssertEqual(model.accounts, [instagram])
        XCTAssertEqual(model.errorMessage, APIError.unreachable.userMessage)
    }

    func testUnauthorizedReportsToSession() async {
        let api = FakeAccountsAPI()
        await api.set(accounts: .failure(.unauthorized))
        var signedOut = false
        let model = makeModel(api: api, authenticator: FakeAuthenticator(.success(callback(""))),
                              onUnauthorized: { signedOut = true })

        await model.load()

        XCTAssertTrue(signedOut)
    }

    func testParsesCallbackURLs() {
        XCTAssertEqual(ConnectCallback(url: callback("handoff=abc")), .handoff("abc"))
        XCTAssertEqual(ConnectCallback(url: callback("error=expired")), .failure(code: "expired"))
        XCTAssertNil(ConnectCallback(url: URL(string: "https://connect/done?handoff=abc")!))
        XCTAssertNil(ConnectCallback(url: callback("")))
    }
}
