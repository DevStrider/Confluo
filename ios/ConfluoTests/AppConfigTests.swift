import XCTest
@testable import Confluo

final class AppConfigTests: XCTestCase {
    func testApiBaseURLIsHttps() {
        XCTAssertEqual(AppConfig.apiBaseURL.scheme, "https")
    }

    func testParseAcceptsHttps() throws {
        let url = try AppConfig.parseBaseURL("https://example.invalid").get()
        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.host(), "example.invalid")
    }

    func testParseRejectsHttp() {
        XCTAssertEqual(
            AppConfig.parseBaseURL("http://example.invalid"),
            .failure(.notHTTPS("http://example.invalid"))
        )
    }

    func testParseRejectsMissing() {
        XCTAssertEqual(AppConfig.parseBaseURL(nil), .failure(.missing))
        XCTAssertEqual(AppConfig.parseBaseURL(""), .failure(.missing))
        XCTAssertEqual(AppConfig.parseBaseURL("   "), .failure(.missing))
        // An unexpanded build setting means Config.xcconfig was not applied.
        XCTAssertEqual(AppConfig.parseBaseURL("$(API_BASE_URL)"), .failure(.missing))
    }

    func testParseRejectsHttpsWithoutHost() {
        XCTAssertEqual(AppConfig.parseBaseURL("https://"), .failure(.invalid("https://")))
    }
}
