import Foundation

/// Build-time configuration read from Info.plist, which gets its values from
/// `Config.xcconfig` (git-ignored; copy `Config.example.xcconfig` to create it).
enum AppConfig {
    enum ConfigError: Error, Equatable, CustomStringConvertible {
        case missing
        case invalid(String)
        case notHTTPS(String)

        var description: String {
            switch self {
            case .missing:
                "API_BASE_URL is missing. Copy ios/Confluo/Config.example.xcconfig to "
                    + "ios/Confluo/Config.xcconfig, set API_BASE_URL, and run xcodegen again."
            case .invalid(let raw):
                "API_BASE_URL '\(raw)' is not a valid URL with a host."
            case .notHTTPS(let raw):
                "API_BASE_URL '\(raw)' must use https (App Transport Security has no exceptions)."
            }
        }
    }

    static let infoKey = "API_BASE_URL"

    /// The backend base URL. Crashes with a clear message if the build is misconfigured.
    static var apiBaseURL: URL {
        let raw = Bundle.main.object(forInfoDictionaryKey: infoKey) as? String
        switch parseBaseURL(raw) {
        case .success(let url):
            return url
        case .failure(let error):
            fatalError(error.description)
        }
    }

    static func parseBaseURL(_ raw: String?) -> Result<URL, ConfigError> {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // "$(API_BASE_URL)" survives unexpanded when no xcconfig defines the setting.
        guard !trimmed.isEmpty, !trimmed.hasPrefix("$(") else {
            return .failure(.missing)
        }
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else {
            return .failure(.invalid(trimmed))
        }
        guard scheme == "https" else {
            return .failure(.notHTTPS(trimmed))
        }
        guard let host = url.host(), !host.isEmpty else {
            return .failure(.invalid(trimmed))
        }
        return .success(url)
    }
}
