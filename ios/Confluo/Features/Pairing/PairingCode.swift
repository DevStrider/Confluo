// Cleans up a typed pairing code and shows it as XXXX-XXXX (the server ignores case and dashes).
import Foundation

enum PairingCode {
    static let length = 8

    /// Uppercases, keeps only letters and digits, caps at 8 characters and inserts the dash.
    static func format(_ input: String) -> String {
        let characters = input.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        let code = String(characters.prefix(length))
        guard code.count > 4 else { return code }
        return "\(code.prefix(4))-\(code.dropFirst(4))"
    }

    /// True when all 8 characters have been entered.
    static func isComplete(_ input: String) -> Bool {
        format(input).filter { $0 != "-" }.count == length
    }
}
