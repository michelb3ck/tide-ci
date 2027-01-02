import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum TransportError: Error, Equatable, Sendable {

    case http(status: Int, body: String)
    case notHTTP
}



public struct HTTPSyncTransport: SyncTransport {
    public let baseURL: URL
    public let token: String
    public let extraHeaders: [String: String]
    public let session: URLSession

    public init(baseURL: URL, token: String, extraHeaders: [String: String] = [:], session: URLSession = .shared) {
        self.baseURL = baseURL; self.token = token; self.extraHeaders = extraHeaders; self.session = session
    }

    public func send(_ request: SyncRequest) async throws -> SyncResponse {
        var req = URLRequest(url: baseURL.appendingPathComponent("sync"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        for (k, v) in extraHeaders { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = try JSONEncoder().encode(request)
        req.timeoutInterval = 60
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw TransportError.notHTTP }
        guard http.statusCode == 200 else {
            throw TransportError.http(status: http.statusCode, body: String(decoding: data.prefix(500), as: UTF8.self))
        }
        return try JSONDecoder().decode(SyncResponse.self, from: data)
    }
}
