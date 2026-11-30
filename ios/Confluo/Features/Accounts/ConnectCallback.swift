// Reads the confluo://connect/done?handoff=… or ?error=… URL that ends a platform login.
import Foundation

enum ConnectCallback: Equatable {
    /// A one-time code to redeem with POST /api/connect/complete.
    case handoff(String)
    /// `cancelled`, `expired` or `failed` (no details; those stay in the server log).
    case failure(code: String)

    /// nil if the URL is not a Confluo callback or carries neither value.
    init?(url: URL) {
        guard url.scheme == AccountsModel.callbackScheme,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        let value = { (name: String) in items.first { $0.name == name }?.value.flatMap { $0.isEmpty ? nil : $0 } }
        if let handoff = value("handoff") {
            self = .handoff(handoff)
        } else if let code = value("error") {
            self = .failure(code: code)
        } else {
            return nil
        }
    }
}
