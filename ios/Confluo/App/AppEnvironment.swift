// Creates the app's shared objects once (Keychain store, metrics, API client, session) and wires them together.
import Foundation

@MainActor
struct AppEnvironment {
    let api: APIClient
    let metrics: NetworkMetricsStore
    let session: SessionModel

    /// The real app: talks to the backend from Config.xcconfig and keeps the token in the Keychain.
    static func live() -> AppEnvironment {
        let tokenStore = KeychainStore()
        let metrics = NetworkMetricsStore()
        let api = APIClient(baseURL: AppConfig.apiBaseURL, session: APIClient.makeLiveSession(),
                            tokenStore: tokenStore, metrics: metrics)
        return AppEnvironment(api: api, metrics: metrics, session: SessionModel(api: api, tokenStore: tokenStore))
    }
}
