import Foundation
import TideCore


public struct WeatherPlace: Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double
    public let timeZoneId: String

    public init(latitude: Double, longitude: Double, timeZoneId: String) {
        self.latitude = Self.roundCoordinate(latitude)
        self.longitude = Self.roundCoordinate(longitude)
        self.timeZoneId = timeZoneId
    }


    public var key: String {
        "\(formattedLatitude),\(formattedLongitude),\(timeZoneId)"
    }

    var formattedLatitude: String { Self.formatCoordinate(latitude) }
    var formattedLongitude: String { Self.formatCoordinate(longitude) }

    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    private static func roundCoordinate(_ value: Double) -> Double {
        let rounded = (value * 100).rounded() / 100
        return rounded == 0 ? 0 : rounded
    }

    private static func formatCoordinate(_ value: Double) -> String {
        String(format: "%.2f", locale: posixLocale, value)
    }
}


public enum WeatherQuery {
    public static func url(for place: WeatherPlace) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.open-meteo.com"
        components.path = "/v1/forecast"
        let fields = [
            ("latitude", place.formattedLatitude),
            ("longitude", place.formattedLongitude),
            ("daily", "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            ("timezone", place.timeZoneId),
            ("forecast_days", "10"),
        ]
        components.percentEncodedQueryItems = fields.map {
            URLQueryItem(name: $0.0, value: $0.1.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0.1)
        }
        return components.url!
    }






    private static let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "+&=?"))
}


public protocol WeatherTransport: Sendable {
    func answer(for place: WeatherPlace) async throws -> Data
}


public struct WeatherCacheEntry: Codable, Hashable, Sendable {
    public var placeKey: String
    public var fetchedAt: Date
    public var answer: Data

    public init(placeKey: String, fetchedAt: Date, answer: Data) {
        self.placeKey = placeKey
        self.fetchedAt = fetchedAt
        self.answer = answer
    }
}


public protocol WeatherCacheStorage: Sendable {
    func load() -> Data?
    func save(_ data: Data?)
}









public actor WeatherProvider {
    public static let minimumInterval: TimeInterval = 3600

    private let transport: any WeatherTransport
    private let storage: any WeatherCacheStorage

    public init(transport: any WeatherTransport, storage: any WeatherCacheStorage) {
        self.transport = transport
        self.storage = storage
    }


    public func forecast(for place: WeatherPlace, now: Date) async -> WeatherForecast? {
        let cached = loadCached(for: place)




        if let cached, (0..<Self.minimumInterval).contains(now.timeIntervalSince(cached.entry.fetchedAt)) {
            return cached.forecast
        }

        guard let data = try? await transport.answer(for: place),
              let fresh = try? WeatherDecoder.forecast(from: data)
        else {
            return cached?.forecast
        }

        let entry = WeatherCacheEntry(placeKey: place.key, fetchedAt: now, answer: data)
        if let encoded = try? JSONEncoder().encode(entry) {
            storage.save(encoded)
        }
        return fresh
    }

    private func loadCached(for place: WeatherPlace) -> (entry: WeatherCacheEntry, forecast: WeatherForecast)? {
        guard let raw = storage.load(),
              let entry = try? JSONDecoder().decode(WeatherCacheEntry.self, from: raw),
              entry.placeKey == place.key,
              let forecast = try? WeatherDecoder.forecast(from: entry.answer)
        else {
            return nil
        }
        return (entry, forecast)
    }
}
