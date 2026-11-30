// Loads the API.md example JSON files bundled with the test target.
import Foundation
import XCTest

enum Fixture {
    private final class BundleToken {}

    /// Raw bytes of `Fixtures/<name>.json`.
    static func data(_ name: String, file: StaticString = #filePath, line: UInt = #line) throws -> Data {
        let bundle = Bundle(for: BundleToken.self)
        let url = try XCTUnwrap(
            bundle.url(forResource: name, withExtension: "json"),
            "Fixture \(name).json is missing from the test bundle", file: file, line: line
        )
        return try Data(contentsOf: url)
    }
}

/// Builds a UTC date from components, for exact comparisons in tests.
func utcDate(_ year: Int, _ month: Int, _ day: Int,
             _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0, ms: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
    let components = DateComponents(year: year, month: month, day: day,
                                    hour: hour, minute: minute, second: second)
    let base = calendar.date(from: components) ?? .distantPast
    return base.addingTimeInterval(Double(ms) / 1000)
}
