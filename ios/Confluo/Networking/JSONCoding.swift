// The JSON decoder/encoder that match the API: snake_case keys and ISO 8601 dates with milliseconds.
import Foundation

enum JSONCoding {
    /// Decodes `snake_case` keys into `camelCase` properties and accepts
    /// `2026-12-03T10:15:02.120Z` as well as dates without fractional seconds.
    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text) {
                return date
            }
            if let date = try? Date.ISO8601FormatStyle().parse(text) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not an ISO 8601 date")
        }
        return decoder
    }

    /// Encodes request bodies with `snake_case` keys, e.g. `device_name`.
    static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return encoder
    }
}
