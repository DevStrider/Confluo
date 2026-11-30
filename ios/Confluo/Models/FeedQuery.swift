// Feed filters and how they become GET /api/feed query parameters. The server does the filtering.
import Foundation

struct FeedQuery: Equatable, Sendable {
    /// First and last day included, interpreted in `timeZone`.
    var from: Date?
    var to: Date?
    /// Empty means "all platforms".
    var platforms: Set<Platform> = []
    /// `platform:author_id` values. Empty means "all authors".
    var authors: Set<String> = []
    var timeZone: TimeZone = .current

    /// `from`/`to` as `yyyy-MM-dd` in the query's zone, `tz` as its identifier,
    /// sets as sorted CSV, and empty filters left out.
    func queryItems() -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        if let from { items.append(URLQueryItem(name: "from", value: dayString(from))) }
        if let to { items.append(URLQueryItem(name: "to", value: dayString(to))) }
        items.append(URLQueryItem(name: "tz", value: timeZone.identifier))
        if !platforms.isEmpty {
            let csv = platforms.map(\.rawValue).sorted().joined(separator: ",")
            items.append(URLQueryItem(name: "platforms", value: csv))
        }
        if !authors.isEmpty {
            items.append(URLQueryItem(name: "authors", value: authors.sorted().joined(separator: ",")))
        }
        return items
    }

    /// The calendar day of `date` in this query's time zone, e.g. "2026-12-03".
    private func dayString(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
    }
}
