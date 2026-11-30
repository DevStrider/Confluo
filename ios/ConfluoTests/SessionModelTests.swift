// Checks pairing and the session state: only a real 401 sends the user back to Pairing.
import XCTest
@testable import Confluo

/// A fake backend for SessionModel.
private actor FakeSessionAPI: SessionAPI {
    private let pairResult: Result<PairResponse, APIError>
    private let logoutError: APIError?
    private(set) var pairCalls: [(code: String, deviceName: String)] = []
    private(set) var logoutCalls = 0

    init(pairResult: Result<PairResponse, APIError> = .failure(.unreachable), logoutError: APIError? = nil) {
        self.pairResult = pairResult
        self.logoutError = logoutError
    }

    func pair(code: String, deviceName: String) async throws -> PairResponse {
        pairCalls.append((code, deviceName))
        return try pairResult.get()
    }

    func logout() async throws {
        logoutCalls += 1
        if let logoutError { throw logoutError }
    }
}

@MainActor
final class SessionModelTests: XCTestCase {
    private let store = KeychainStore(service: "edu.guc.netw903.confluo.tests.\(UUID().uuidString)")

    override func tearDown() async throws {
        store.delete()
        try await super.tearDown()
    }

    private let session = PairResponse(sessionToken: "new-session-token", expiresAt: utcDate(2026, 12, 31))

    func testStartsUnpairedWithoutTokenAndPairedWithOne() throws {
        XCTAssertEqual(SessionModel(api: FakeSessionAPI(), tokenStore: store).state, .unpaired)
        try store.save("existing")
        XCTAssertEqual(SessionModel(api: FakeSessionAPI(), tokenStore: store).state, .paired)
    }

    func testPairSuccessStoresTokenAndBecomesPaired() async throws {
        let api = FakeSessionAPI(pairResult: .success(session))
        let model = SessionModel(api: api, tokenStore: store)

        await model.pair(code: "7KQ4-MZ2D", deviceName: "Test iPhone")

        XCTAssertEqual(model.state, .paired)
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(store.load(), "new-session-token")
        let calls = await api.pairCalls
        XCTAssertEqual(calls.map(\.code), ["7KQ4-MZ2D"])
        XCTAssertEqual(calls.map(\.deviceName), ["Test iPhone"])
    }

    func testInvalidCodeShowsMessage() async {
        let api = FakeSessionAPI(pairResult: .failure(.server(code: "invalid_code", message: "That code is wrong or expired.")))
        let model = SessionModel(api: api, tokenStore: store)

        await model.pair(code: "AAAA-BBBB", deviceName: "Test iPhone")

        XCTAssertEqual(model.state, .unpaired)
        XCTAssertEqual(model.errorMessage, "That code is wrong or expired.")
        XCTAssertNil(store.load())
    }

    func testUnauthorizedReturnsToPairing() throws {
        try store.save("old-token")
        let model = SessionModel(api: FakeSessionAPI(), tokenStore: store)

        model.handle(.unauthorized)

        XCTAssertEqual(model.state, .unpaired)
        XCTAssertNil(store.load())
    }

    func testUnreachableStaysPaired() throws {
        try store.save("old-token")
        let model = SessionModel(api: FakeSessionAPI(), tokenStore: store)

        for error in [APIError.unreachable, .offline, .timeout, .decoding, .server(code: "internal", message: "x")] {
            model.handle(error)
            XCTAssertEqual(model.state, .paired, "\(error) must not end the session")
        }
        XCTAssertEqual(store.load(), "old-token")
    }

    func testSignOutEndsSessionEvenIfBackendUnreachable() async throws {
        try store.save("old-token")
        let api = FakeSessionAPI(logoutError: .unreachable)
        let model = SessionModel(api: api, tokenStore: store)

        await model.signOut()

        XCTAssertEqual(model.state, .unpaired)
        XCTAssertNil(store.load())
        let logoutCalls = await api.logoutCalls
        XCTAssertEqual(logoutCalls, 1)
    }
}
