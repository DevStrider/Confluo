// Checks how typed pairing codes are cleaned up and shown as XXXX-XXXX.
import XCTest
@testable import Confluo

final class PairingCodeTests: XCTestCase {
    func testFormatsAsUppercaseGroupsOfFour() {
        XCTAssertEqual(PairingCode.format("7kq4"), "7KQ4")
        XCTAssertEqual(PairingCode.format("7kq4m"), "7KQ4-M")
        XCTAssertEqual(PairingCode.format("7kq4mz2d"), "7KQ4-MZ2D")
    }

    func testIgnoresSeparatorsAndExtraCharacters() {
        XCTAssertEqual(PairingCode.format(" 7KQ4 - mz2d "), "7KQ4-MZ2D")
        XCTAssertEqual(PairingCode.format("7KQ4-MZ2D99"), "7KQ4-MZ2D")
        XCTAssertEqual(PairingCode.format("7kq4-"), "7KQ4")
    }

    func testCompleteOnlyWithEightCharacters() {
        XCTAssertFalse(PairingCode.isComplete("7KQ4-MZ2"))
        XCTAssertTrue(PairingCode.isComplete("7KQ4-MZ2D"))
    }
}
