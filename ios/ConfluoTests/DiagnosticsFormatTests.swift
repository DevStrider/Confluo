// Checks how Diagnostics turns measurements into text: honest dashes, "reused", sizes and retries.
import XCTest
@testable import Confluo

final class DiagnosticsFormatTests: XCTestCase {
    func testFormatsBytesAndMs() {
        XCTAssertEqual(DiagnosticsFormat.bytes(18234), "17.8 KB")
        XCTAssertEqual(DiagnosticsFormat.bytes(512), "512 B")
        XCTAssertEqual(DiagnosticsFormat.bytes(3_145_728), "3.0 MB")
        XCTAssertEqual(DiagnosticsFormat.ms(412), "412 ms")
        XCTAssertEqual(DiagnosticsFormat.ms(412.4), "412 ms")
        // Small values keep a decimal, so a fast DNS lookup never reads as "0 ms".
        XCTAssertEqual(DiagnosticsFormat.ms(0.375), "0.4 ms")
    }

    func testUnavailableShowsDashNotZero() {
        XCTAssertEqual(DiagnosticsFormat.bytes(nil), "—")
        XCTAssertEqual(DiagnosticsFormat.ms(nil), "—")
        XCTAssertEqual(DiagnosticsFormat.timing(.unavailable), "—")
        XCTAssertEqual(DiagnosticsFormat.status(nil), "—")
        XCTAssertEqual(DiagnosticsFormat.text(nil), "—")
        XCTAssertEqual(DiagnosticsFormat.relative(nil, now: .now), "—")
        // VoiceOver reads the dash as "not measured"; real values are read as they are.
        XCTAssertEqual(DiagnosticsFormat.accessibilityValue("—"), "not measured")
        XCTAssertEqual(DiagnosticsFormat.accessibilityValue("412 ms"), "412 ms")
        // A measured zero is still a value, not a dash.
        XCTAssertEqual(DiagnosticsFormat.bytes(0), "0 B")
    }

    func testReusedShowsReused() {
        XCTAssertEqual(DiagnosticsFormat.timing(.reused), "reused")
        XCTAssertEqual(DiagnosticsFormat.timing(.measured(31.5)), "32 ms")
    }

    func testRetriedRunShowsAttempts() throws {
        let diagnostics = try JSONCoding.decoder.decode(Diagnostics.self, from: Fixture.data("Diagnostics"))
        let runs = diagnostics.platforms[0].recentRuns

        XCTAssertNil(DiagnosticsFormat.attempts(runs[0].attempts), "One attempt needs no note")
        XCTAssertEqual(DiagnosticsFormat.attempts(runs[1].attempts), "2 attempts (1 retry)")
        XCTAssertEqual(DiagnosticsFormat.attempts(3), "3 attempts (2 retries)")
    }

    func testTransactionNoteOnlyForSeveral() {
        XCTAssertNil(DiagnosticsFormat.transactions(1))
        XCTAssertEqual(DiagnosticsFormat.transactions(2), "2 transactions · timings from the last")
    }

    func testRelativeUsesTheGivenNow() {
        let now = utcDate(2026, 12, 3, 10, 16)
        let text = DiagnosticsFormat.relative(utcDate(2026, 12, 3, 10, 15), now: now)
        XCTAssertNotEqual(text, "—")
        XCTAssertFalse(text.isEmpty)
    }
}
