// A URLProtocol that answers requests from a test-supplied handler, so APIClient runs without a network.
import Foundation
import os

final class StubURLProtocol: URLProtocol {
    /// What the stub should do with a request: return a response and body, or throw (e.g. a URLError).
    typealias Handler = @Sendable (URLRequest) throws -> (HTTPURLResponse, Data)

    private static let state = OSAllocatedUnfairLock<(handler: Handler?, requests: [URLRequest])>(
        initialState: (nil, [])
    )

    /// Sets the handler for the next requests and forgets earlier requests.
    static func reset(_ handler: @escaping Handler) {
        state.withLock { $0 = (handler, []) }
    }

    /// Every request the stub has seen since the last reset.
    static var requests: [URLRequest] { state.withLock { $0.requests } }

    /// A URLSession that sends every request to this stub.
    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    /// Convenience: an HTTP response with a JSON body.
    static func json(_ status: Int, _ body: Data, for request: URLRequest) -> (HTTPURLResponse, Data) {
        let url = request.url ?? URL(fileURLWithPath: "/")
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])
        return (response ?? HTTPURLResponse(), body)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let request = self.request
        let handler = Self.state.withLock { state -> Handler? in
            state.requests.append(request)
            return state.handler
        }
        do {
            guard let handler else { throw URLError(.unknown) }
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
