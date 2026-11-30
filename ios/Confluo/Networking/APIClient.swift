// The only way the app talks to the backend: builds requests, adds the Bearer token, maps errors, records metrics.
import Foundation
import os

actor APIClient {
    private let baseURL: URL
    private let session: URLSession
    private let tokenStore: KeychainStore
    private let metrics: NetworkMetricsStore
    private let logger = Logger(subsystem: "edu.guc.netw903.confluo", category: "api")

    init(baseURL: URL, session: URLSession, tokenStore: KeychainStore, metrics: NetworkMetricsStore) {
        self.baseURL = baseURL
        self.session = session
        self.tokenStore = tokenStore
        self.metrics = metrics
    }

    /// The URLSession used in the app: 15 s default timeout, no cache, no cookies.
    static func makeLiveSession() -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 90
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        return URLSession(configuration: configuration)
    }

    /// POST /api/refresh may take up to the server's 45 s budget, so it gets 60 s; everything else 15 s.
    static func timeout(for endpoint: Endpoint) -> TimeInterval {
        endpoint == .refresh ? 60 : 15
    }

    // MARK: - Endpoints

    func pair(code: String, deviceName: String) async throws -> PairResponse {
        try await send(.pair, body: encode(PairRequest(code: code, deviceName: deviceName)))
    }

    func logout() async throws {
        _ = try await perform(.logout)
    }

    func accounts() async throws -> [Account] {
        let response: AccountsResponse = try await send(.accounts)
        return response.accounts
    }

    /// Returns the platform's login page URL, to open in ASWebAuthenticationSession.
    func startConnect(_ platform: Platform) async throws -> URL {
        let response: ConnectStartResponse = try await send(.connectStart(platform))
        return response.authorizeUrl
    }

    func completeConnect(handoff: String) async throws -> ConnectResult {
        try await send(.connectComplete, body: encode(ConnectCompleteRequest(handoff: handoff)))
    }

    func disconnect(_ platform: Platform) async throws {
        _ = try await perform(.disconnect(platform))
    }

    func refresh() async throws -> RefreshResult {
        try await send(.refresh)
    }

    func feed(_ query: FeedQuery, cursor: String?) async throws -> FeedPage {
        var items = query.queryItems()
        if let cursor { items.append(URLQueryItem(name: "cursor", value: cursor)) }
        return try await send(.feed, query: items)
    }

    func authors() async throws -> [Author] {
        let response: AuthorsResponse = try await send(.authors)
        return response.authors
    }

    func diagnostics() async throws -> Diagnostics {
        try await send(.diagnostics)
    }

    // MARK: - Plumbing

    /// Performs the request and decodes a JSON response body.
    private func send<Response: Decodable>(_ endpoint: Endpoint, query: [URLQueryItem] = [],
                                           body: Data? = nil) async throws -> Response {
        let data = try await perform(endpoint, query: query, body: body)
        do {
            return try JSONCoding.decoder.decode(Response.self, from: data)
        } catch {
            logger.error("Decoding \(endpoint.path, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            throw APIError.decoding
        }
    }

    /// Sends one request, records its metric, and returns the body of a 2xx response.
    private func perform(_ endpoint: Endpoint, query: [URLQueryItem] = [], body: Data? = nil) async throws -> Data {
        let request = try makeRequest(endpoint, query: query, body: body)
        let collector = MetricsCollector()
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request, delegate: collector)
        } catch let error as URLError {
            await record(endpoint, status: nil, error: error.localizedDescription, collector)
            if error.code == .cancelled { throw CancellationError() }
            throw APIError.from(error)
        }

        let status = (response as? HTTPURLResponse)?.statusCode
        await record(endpoint, status: status, error: nil, collector)
        guard let status else { throw APIError.unreachable }
        guard (200..<300).contains(status) else {
            let error = APIError.from(status: status, body: data)
            // Only a real 401 ends the session; network failures never do.
            if error == .unauthorized { tokenStore.delete() }
            throw error
        }
        return data
    }

    private func makeRequest(_ endpoint: Endpoint, query: [URLQueryItem], body: Data?) throws -> URLRequest {
        // Cannot fail for a valid https base URL and our fixed paths.
        guard var components = URLComponents(url: baseURL.appending(path: endpoint.path),
                                             resolvingAgainstBaseURL: false) else { throw APIError.unreachable }
        if !query.isEmpty {
            components.queryItems = query
            // URLComponents leaves "+" alone, but servers read it as a space (e.g. tz "Etc/GMT+2").
            let encoded = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
            components.percentEncodedQuery = encoded
        }
        guard let url = components.url else { throw APIError.unreachable }

        var request = URLRequest(url: url, timeoutInterval: Self.timeout(for: endpoint))
        request.httpMethod = endpoint.method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if endpoint.requiresAuth {
            // No stored session means we are not paired: same as a 401, without a pointless request.
            guard let token = tokenStore.load() else { throw APIError.unauthorized }
            // The token only ever travels in this header, never in the URL.
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func encode(_ value: some Encodable) throws -> Data {
        try JSONCoding.encoder.encode(value)
    }

    private func record(_ endpoint: Endpoint, status: Int?, error: String?, _ collector: MetricsCollector) async {
        let metric = RequestMetric.make(method: endpoint.method, path: endpoint.path,
                                        status: status, error: error, metrics: collector.metrics)
        await metrics.record(metric)
    }
}
