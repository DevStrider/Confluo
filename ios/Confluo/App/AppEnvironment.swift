// Creates the app's shared objects once (Keychain store, metrics, API client, screen models) and wires them together.
import Foundation

@MainActor
struct AppEnvironment {
    let api: APIClient
    let metrics: NetworkMetricsStore
    let session: SessionModel
    let accounts: AccountsModel
    let feed: FeedModel
    let diagnostics: DiagnosticsModel

    /// The real app: talks to the backend from Config.xcconfig and keeps the token in the Keychain.
    static func live() -> AppEnvironment {
        let tokenStore = KeychainStore()
        let metrics = NetworkMetricsStore()
        let api = APIClient(baseURL: AppConfig.apiBaseURL, session: APIClient.makeLiveSession(),
                            tokenStore: tokenStore, metrics: metrics)
        let session = SessionModel(api: api, tokenStore: tokenStore)
        let accounts = AccountsModel(api: api, authenticator: WebAuthenticator(),
                                     onUnauthorized: { session.handle(.unauthorized) })
        let feed = FeedModel(api: api, onUnauthorized: { session.handle(.unauthorized) })
        let diagnostics = DiagnosticsModel(api: api, metrics: metrics,
                                           onUnauthorized: { session.handle(.unauthorized) })
        return AppEnvironment(api: api, metrics: metrics, session: session, accounts: accounts,
                              feed: feed, diagnostics: diagnostics)
    }
}
