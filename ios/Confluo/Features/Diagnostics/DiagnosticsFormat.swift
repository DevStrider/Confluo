// Turns Diagnostics measurements into short display text; a missing value is "—", never 0.
import Foundation

enum DiagnosticsFormat {
    /// Shown for any value that was not measured (nil in the data).
    static let dash = "—"

    /// 512 → "512 B", 18234 → "17.8 KB", 3145728 → "3.0 MB" (1 KB = 1024 bytes).
    static func bytes(_ count: Int?) -> String {
        guard let count else { return dash }
        let kb = Double(count) / 1024
        if count < 1024 { return "\(count) B" }
        if kb < 1024 { return String(format: "%.1f KB", kb) }
        return String(format: "%.1f MB", kb / 1024)
    }

    /// 412 → "412 ms". Under 10 ms one decimal is kept, so a fast phase never reads as "0 ms".
    static func ms(_ value: Double?) -> String {
        guard let value else { return dash }
        if value < 10 { return String(format: "%.1f ms", value) }
        return "\(Int(value.rounded())) ms"
    }

    /// A DNS / connect / TLS phase: its time, "reused" (skipped on a kept-alive connection), or "—".
    static func timing(_ timing: Timing) -> String {
        switch timing {
        case .measured(let value): ms(value)
        case .reused: "reused"
        case .unavailable: dash
        }
    }

    /// An HTTP status code, or "—" when no response arrived.
    static func status(_ code: Int?) -> String {
        code.map(String.init) ?? dash
    }

    /// Any optional text (e.g. the protocol name), or "—".
    static func text(_ value: String?) -> String {
        value ?? dash
    }

    /// "2 minutes ago", measured against `now` (the server's clock, so a wrong phone clock doesn't matter).
    static func relative(_ date: Date?, now: Date) -> String {
        guard let date else { return dash }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: now)
    }

    /// What VoiceOver reads: the dash becomes "not measured".
    static func accessibilityValue(_ text: String) -> String {
        text == dash ? "not measured" : text
    }

    /// "2 attempts (1 retry)", or nil for a single attempt (nothing worth noting).
    static func attempts(_ count: Int) -> String? {
        guard count > 1 else { return nil }
        let retries = count - 1
        return "\(count) attempts (\(retries) \(retries == 1 ? "retry" : "retries"))"
    }

    /// A note when redirects or retries made several transactions, or nil for one.
    static func transactions(_ count: Int) -> String? {
        guard count > 1 else { return nil }
        return "\(count) transactions · timings from the last"
    }
}
