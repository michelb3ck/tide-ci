import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif


public struct HTTPWeatherTransport: WeatherTransport {
    public let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func answer(for place: WeatherPlace) async throws -> Data {
        var req = URLRequest(url: WeatherQuery.url(for: place))
        req.httpMethod = "GET"
        req.timeoutInterval = 10
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw TransportError.notHTTP }
        guard http.statusCode == 200 else {
            throw TransportError.http(status: http.statusCode, body: String(decoding: data.prefix(500), as: UTF8.self))
        }
        return data
    }
}
