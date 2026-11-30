// The choices made in the Filters sheet and how they become a FeedQuery. The server does the filtering.
import Foundation

/// Which days of posts to show.
enum DatePreset: Hashable, Sendable {
    case all
    case today
    /// Today and the six days before it.
    case last7Days
    /// Both days included. The order they were picked in does not matter.
    case custom(from: Date, to: Date)
}

struct FiltersState: Equatable, Sendable {
    var preset: DatePreset = .all
    /// The platforms to show. Empty means "all platforms".
    var platforms: Set<Platform> = []
    /// `platform:author_id` values (`Author.id`). Empty means "all authors".
    var authors: Set<String> = []

    /// How many kinds of filter are on (date, platforms, authors), for the toolbar badge.
    var activeCount: Int {
        [preset != .all, !platforms.isEmpty, !authors.isEmpty].filter { $0 }.count
    }

    func includes(_ platform: Platform) -> Bool {
        platforms.isEmpty || platforms.contains(platform)
    }

    /// Turns one platform on or off. At least one platform always stays on.
    mutating func setPlatform(_ platform: Platform, included: Bool) {
        var shown = platforms.isEmpty ? Set(Platform.allCases) : platforms
        if included {
            shown.insert(platform)
        } else {
            shown.remove(platform)
        }
        guard !shown.isEmpty else { return }
        // Every platform switched on is the same as no platform filter.
        platforms = shown.count == Platform.allCases.count ? [] : shown
    }

    /// The GET /api/feed query. "Today" and "Last 7 days" are calendar days in `tz`
    /// (the device's zone in the app), so 00:30 in Cairo already counts as the new day.
    func toQuery(tz: TimeZone, now: Date) -> FeedQuery {
        var query = FeedQuery(platforms: platforms, authors: authors, timeZone: tz)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        switch preset {
        case .all:
            break
        case .today:
            query.from = now
            query.to = now
        case .last7Days:
            query.from = calendar.date(byAdding: .day, value: -6, to: now)
            query.to = now
        case .custom(let from, let to):
            query.from = min(from, to)
            query.to = max(from, to)
        }
        return query
    }
}
