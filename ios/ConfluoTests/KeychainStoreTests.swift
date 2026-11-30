// Checks that the session token round-trips through the Keychain with device-only protection.
import Security
import XCTest
@testable import Confluo

final class KeychainStoreTests: XCTestCase {
    private let store = KeychainStore(service: "edu.guc.netw903.confluo.tests.\(UUID().uuidString)")

    override func tearDown() {
        store.delete()
        super.tearDown()
    }

    func testKeychainRoundTrip() throws {
        XCTAssertNil(store.load())
        try store.save("token-one")
        XCTAssertEqual(store.load(), "token-one")
        try store.save("token-two")
        XCTAssertEqual(store.load(), "token-two")
        store.delete()
        XCTAssertNil(store.load())
    }

    func testTokenIsThisDeviceOnly() throws {
        try store.save("token")
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: store.service,
            kSecAttrAccount as String: store.account,
            kSecReturnAttributes as String: true,
        ]
        var result: CFTypeRef?
        XCTAssertEqual(SecItemCopyMatching(query as CFDictionary, &result), errSecSuccess)
        let attributes = try XCTUnwrap(result as? [String: Any])
        XCTAssertEqual(attributes[kSecAttrAccessible as String] as? String,
                       kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    }
}
