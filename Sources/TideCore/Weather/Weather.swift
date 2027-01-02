import Foundation


public enum WeatherSymbol: String, Codable, CaseIterable, Hashable, Sendable {
    case clear, mostlyClear, partlyCloudy, overcast, fog, drizzle, rain, heavyRain,
         freezingRain, snow, heavySnow, showers, heavyShowers, snowShowers, thunderstorm


    public init?(wmoCode: Int) {
        switch wmoCode {
        case 0: self = .clear
        case 1: self = .mostlyClear
        case 2: self = .partlyCloudy
        case 3: self = .overcast
        case 45, 48: self = .fog
        case 51, 53, 55: self = .drizzle
        case 56, 57: self = .freezingRain
        case 61, 63: self = .rain
        case 65: self = .heavyRain
        case 66, 67: self = .freezingRain
        case 71, 73, 77: self = .snow
        case 75: self = .heavySnow
        case 80, 81: self = .showers
        case 82: self = .heavyShowers
        case 85, 86: self = .snowShowers
        case 95, 96, 99: self = .thunderstorm
        default: return nil
        }
    }
}


public struct WeatherDay: Hashable, Sendable {

    public var date: String

    public var symbol: WeatherSymbol?
    public var highC: Double?
    public var lowC: Double?
    public var rainProbabilityPercent: Int?

    public init(
        date: String,
        symbol: WeatherSymbol?,
        highC: Double?,
        lowC: Double?,
        rainProbabilityPercent: Int?
    ) {
        self.date = date
        self.symbol = symbol
        self.highC = highC
        self.lowC = lowC
        self.rainProbabilityPercent = rainProbabilityPercent
    }
}


public struct WeatherForecast: Hashable, Sendable {

    public var timeZoneId: String

    public var days: [WeatherDay]

    public init(timeZoneId: String, days: [WeatherDay]) {
        self.timeZoneId = timeZoneId
        self.days = days
    }



    public func day(for dayStart: Date, in timeZoneId: String) -> WeatherDay? {
        let timeZone = TimeZone(identifier: timeZoneId) ?? TimeZone(secondsFromGMT: 0)!
        let calendar = TideCalendar.make(timeZone: timeZone)
        let parts = calendar.dateComponents([.year, .month, .day], from: dayStart)
        guard let year = parts.year, let month = parts.month, let day = parts.day else {
            return nil
        }
        let key = String(format: "%04d-%02d-%02d", year, month, day)
        return days.first { $0.date == key }
    }
}











public enum WeatherDecoder {
    public static func forecast(from data: Data) throws -> WeatherForecast {
        let response = try JSONDecoder().decode(Response.self, from: data)
        let daily = response.daily
        let units = response.dailyUnits
        let count = daily.time.count

        let codes = readable(daily.weatherCode, count: count)
        let highs = readable(speaks(units.temperatureMax, "°C") ? daily.temperatureMax : nil, count: count)
        let lows = readable(speaks(units.temperatureMin, "°C") ? daily.temperatureMin : nil, count: count)
        let rain = readable(speaks(units.precipitationProbabilityMax, "%") ? daily.precipitationProbabilityMax : nil,
                            count: count)

        var days: [WeatherDay] = []
        days.reserveCapacity(count)
        for index in 0..<count {
            days.append(WeatherDay(
                date: daily.time[index],
                symbol: value(codes, index).flatMap(WeatherSymbol.init(wmoCode:)),
                highC: value(highs, index),
                lowC: value(lows, index),
                rainProbabilityPercent: value(rain, index)
            ))
        }
        return WeatherForecast(timeZoneId: response.timezone, days: days)
    }







    private static func value<T>(_ column: [T?]?, _ index: Int) -> T? {
        guard let column, column.indices.contains(index) else { return nil }
        return column[index]
    }



    private static func readable<T>(_ column: [T?]?, count: Int) -> [T?]? {
        guard let column, column.count == count else { return nil }
        return column
    }







    private static func speaks(_ unit: UnitReading, _ expected: String) -> Bool {
        switch unit {
        case .absent: return true
        case .named(let named): return named == expected
        case .unreadable: return false
        }
    }


    private enum UnitReading {



        case absent

        case named(String)

        case unreadable
    }

    private struct Response: Decodable {
        var timezone: String
        var dailyUnits: DailyUnits
        var daily: Daily

        enum CodingKeys: String, CodingKey {
            case timezone
            case dailyUnits = "daily_units"
            case daily
        }



        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            timezone = try container.decode(String.self, forKey: .timezone)
            daily = try container.decode(Daily.self, forKey: .daily)
            dailyUnits = Self.units(container)
        }






        private static func units(_ container: KeyedDecodingContainer<CodingKeys>) -> DailyUnits {
            guard container.contains(.dailyUnits) else { return .absent }
            if (try? container.decodeNil(forKey: .dailyUnits)) == true { return .absent }
            return (try? container.decode(DailyUnits.self, forKey: .dailyUnits)) ?? .unreadable
        }
    }

    private struct DailyUnits: Decodable {
        var temperatureMax: UnitReading
        var temperatureMin: UnitReading
        var precipitationProbabilityMax: UnitReading

        init(temperatureMax: UnitReading,
             temperatureMin: UnitReading,
             precipitationProbabilityMax: UnitReading) {
            self.temperatureMax = temperatureMax
            self.temperatureMin = temperatureMin
            self.precipitationProbabilityMax = precipitationProbabilityMax
        }


        static let absent = DailyUnits(temperatureMax: .absent,
                                       temperatureMin: .absent,
                                       precipitationProbabilityMax: .absent)

        static let unreadable = DailyUnits(temperatureMax: .unreadable,
                                           temperatureMin: .unreadable,
                                           precipitationProbabilityMax: .unreadable)

        enum CodingKeys: String, CodingKey {
            case temperatureMax = "temperature_2m_max"
            case temperatureMin = "temperature_2m_min"
            case precipitationProbabilityMax = "precipitation_probability_max"
        }



        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            temperatureMax = Self.reading(container, .temperatureMax)
            temperatureMin = Self.reading(container, .temperatureMin)
            precipitationProbabilityMax = Self.reading(container, .precipitationProbabilityMax)
        }




        private static func reading(_ container: KeyedDecodingContainer<CodingKeys>,
                                    _ key: CodingKeys) -> UnitReading {
            guard container.contains(key) else { return .absent }
            if (try? container.decodeNil(forKey: key)) == true { return .absent }
            guard let named = try? container.decode(String.self, forKey: key) else { return .unreadable }
            return .named(named)
        }
    }

    private struct Daily: Decodable {
        var time: [String]
        var weatherCode: [Int?]?
        var temperatureMax: [Double?]?
        var temperatureMin: [Double?]?
        var precipitationProbabilityMax: [Int?]?

        enum CodingKeys: String, CodingKey {
            case time
            case weatherCode = "weather_code"
            case temperatureMax = "temperature_2m_max"
            case temperatureMin = "temperature_2m_min"
            case precipitationProbabilityMax = "precipitation_probability_max"
        }



        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            time = try container.decode([String].self, forKey: .time)
            weatherCode = try? container.decodeIfPresent([Int?].self, forKey: .weatherCode)
            temperatureMax = try? container.decodeIfPresent([Double?].self, forKey: .temperatureMax)
            temperatureMin = try? container.decodeIfPresent([Double?].self, forKey: .temperatureMin)
            precipitationProbabilityMax = try? container.decodeIfPresent([Int?].self,
                                                                        forKey: .precipitationProbabilityMax)
        }
    }
}
