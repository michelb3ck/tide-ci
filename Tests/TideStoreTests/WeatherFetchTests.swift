import XCTest
import TideCore
@testable import TideStore















final class WeatherFetchTests: XCTestCase {





    private final class StubTransport: WeatherTransport, @unchecked Sendable {
        struct WeatherOffline: Error {}

        private let lock = NSLock()
        private var asked: [WeatherPlace] = []

        var answers: [String: Data] = [:]

        var fails = false

        var calls: [WeatherPlace] { lock.lock(); defer { lock.unlock() }; return asked }
        var callCount: Int { calls.count }

        func answer(for place: WeatherPlace) async throws -> Data {
            let (data, dead) = take(place)
            if dead { throw WeatherOffline() }
            guard let data else { throw WeatherOffline() }
            return data
        }



        private func take(_ place: WeatherPlace) -> (Data?, Bool) {
            lock.lock(); defer { lock.unlock() }
            asked.append(place)
            return (answers[place.key], fails)
        }
    }


    private final class Box: WeatherCacheStorage, @unchecked Sendable {
        private let lock = NSLock()
        private var kept: Data?

        init(_ kept: Data? = nil) { self.kept = kept }

        func load() -> Data? { lock.lock(); defer { lock.unlock() }; return kept }
        func save(_ data: Data?) { lock.lock(); kept = data; lock.unlock() }
    }




    private let sevenDayJSON = """
    {"latitude":53.55673,"longitude":9.996149,"generationtime_ms":0.21457672119140625,"utc_offset_seconds":3600,"timezone":"Europe/Berlin","timezone_abbreviation":"GMT+1","elevation":27.0,"daily_units":{"time":"iso8601","weather_code":"wmo code","temperature_2m_max":"°C","temperature_2m_min":"°C","precipitation_probability_max":"%"},"daily":{"time":["2026-12-26","2026-12-27","2026-12-28","2026-12-29","2026-12-30","2026-12-31","2027-01-01"],"weather_code":[80,61,80,61,61,3,80],"temperature_2m_max":[10.6,8.6,8.2,7.9,8.8,5.2,5.1],"temperature_2m_min":[8.6,5.3,5.3,6.0,5.0,3.9,3.3],"precipitation_probability_max":[0,88,100,33,90,26,49]}}
    """



    private let twoDayJSON = """
    {"latitude":48.14,"longitude":11.58,"timezone":"Europe/Berlin","daily_units":{"time":"iso8601","weather_code":"wmo code","temperature_2m_max":"°C","temperature_2m_min":"°C","precipitation_probability_max":"%"},"daily":{"time":["2026-12-26","2026-12-27"],"weather_code":[0,3],"temperature_2m_max":[1.0,2.0],"temperature_2m_min":[-1.0,0.0],"precipitation_probability_max":[5,10]}}
    """

    private let hamburg = WeatherPlace(latitude: 53.55, longitude: 10.00, timeZoneId: "Europe/Berlin")
    private let munich = WeatherPlace(latitude: 48.14, longitude: 11.58, timeZoneId: "Europe/Berlin")

    private func stub(_ answer: String? = nil) -> StubTransport {
        let transport = StubTransport()
        if let answer { transport.answers[hamburg.key] = Data(answer.utf8) }
        return transport
    }

    private func kept(in box: Box) throws -> WeatherCacheEntry {
        try JSONDecoder().decode(WeatherCacheEntry.self, from: try XCTUnwrap(box.load()))
    }

    private func at(_ wall: String) -> Date {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        formatter.timeZone = TimeZone(identifier: "Europe/Berlin")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.date(from: wall)!
    }



    func test_aColdAskAsksTheServiceOnceAndReturnsItsAnswer() async throws {
        let transport = stub(sevenDayJSON)
        let provider = WeatherProvider(transport: transport, storage: Box())

        let answered = await provider.forecast(for: hamburg, now: at("2026-12-26 08:00"))

        let forecast = try XCTUnwrap(answered)

        XCTAssertEqual(transport.callCount, 1)
        XCTAssertEqual(transport.calls.first, hamburg, "asked for the place it was given")
        XCTAssertEqual(forecast.days.count, 7)
        XCTAssertEqual(forecast.days.first?.symbol, .showers, "slice a's decoder is the one that reads it")
        XCTAssertEqual(forecast.days.first?.highC, 10.6)
        XCTAssertEqual(forecast.timeZoneId, "Europe/Berlin", "the zone comes out of the answer")
    }




    func test_theAnswerIsKeptAsItCameWithTheTimeItWasFetched() async throws {
        let box = Box()
        let provider = WeatherProvider(transport: stub(sevenDayJSON), storage: box)

        _ = await provider.forecast(for: hamburg, now: at("2026-12-26 08:00"))

        let entry = try kept(in: box)
        XCTAssertEqual(entry.placeKey, hamburg.key)
        XCTAssertEqual(entry.fetchedAt, at("2026-12-26 08:00"))
        XCTAssertEqual(entry.answer, Data(sevenDayJSON.utf8), "the bytes, not a second encoding of them")
    }

    func test_aSecondAskInsideTheHourDoesNotAskTheServiceAgain() async throws {
        let transport = stub(sevenDayJSON)
        let provider = WeatherProvider(transport: transport, storage: Box())
        let start = at("2026-12-26 08:00")

        _ = await provider.forecast(for: hamburg, now: start)
        transport.answers[hamburg.key] = Data(twoDayJSON.utf8)      
        let answered = await provider.forecast(for: hamburg, now: start.addingTimeInterval(1800))
        let again = try XCTUnwrap(answered)

        XCTAssertEqual(transport.callCount, 1)
        XCTAssertEqual(again.days.count, 7, "the kept answer, not a fresh one")
    }


    func test_anHourAfterTheFetchTheServiceIsAskedAgain() async throws {
        let transport = stub(sevenDayJSON)
        let box = Box()
        let provider = WeatherProvider(transport: transport, storage: box)
        let start = at("2026-12-26 08:00")

        _ = await provider.forecast(for: hamburg, now: start)
        transport.answers[hamburg.key] = Data(twoDayJSON.utf8)

        _ = await provider.forecast(for: hamburg, now: start.addingTimeInterval(3599))
        XCTAssertEqual(transport.callCount, 1, "3599 seconds is not yet an hour")

        let answered = await provider.forecast(for: hamburg, now: start.addingTimeInterval(3600))

        let fresh = try XCTUnwrap(answered)
        XCTAssertEqual(transport.callCount, 2)
        XCTAssertEqual(fresh.days.count, 2, "the fresh answer comes back")
        XCTAssertEqual(try kept(in: box).fetchedAt, start.addingTimeInterval(3600),
                       "and it replaces the kept one, with its own time")
    }





    func test_aCacheStampedInTheFutureIsNotFresh() async throws {
        let transport = stub(sevenDayJSON)
        let box = Box()
        let provider = WeatherProvider(transport: transport, storage: box)
        let stamped = at("2027-01-26 08:00")

        _ = await provider.forecast(for: hamburg, now: stamped)
        XCTAssertEqual(transport.callCount, 1)
        transport.answers[hamburg.key] = Data(twoDayJSON.utf8)

        let answered = await provider.forecast(for: hamburg, now: at("2026-12-26 08:00"))
        let corrected = try XCTUnwrap(answered)

        XCTAssertEqual(transport.callCount, 2, "a stamp in the future is as stale as one an hour old")
        XCTAssertEqual(corrected.days.count, 2, "and the fresh answer is the one that comes back")
    }





    func test_comingBackToAPlaceThatWasLeftAsksAgain() async throws {
        let transport = stub(sevenDayJSON)
        transport.answers[munich.key] = Data(twoDayJSON.utf8)
        let provider = WeatherProvider(transport: transport, storage: Box())
        let start = at("2026-12-26 08:00")

        _ = await provider.forecast(for: hamburg, now: start)
        _ = await provider.forecast(for: munich, now: start.addingTimeInterval(600))
        _ = await provider.forecast(for: hamburg, now: start.addingTimeInterval(1200))

        XCTAssertEqual(transport.calls.filter { $0 == hamburg }.count, 2,
                       "one entry means the place that was left has to be fetched again")
        XCTAssertEqual(transport.callCount, 3)
    }


    func test_theKeptAnswerSurvivesANewProvider() async throws {
        let transport = stub(sevenDayJSON)
        let box = Box()
        let start = at("2026-12-26 08:00")
        _ = await WeatherProvider(transport: transport, storage: box).forecast(for: hamburg, now: start)

        let afterRestart = WeatherProvider(transport: transport, storage: box)
        let answered = await afterRestart.forecast(for: hamburg, now: start.addingTimeInterval(600))
        let forecast = try XCTUnwrap(answered)

        XCTAssertEqual(transport.callCount, 1)
        XCTAssertEqual(forecast.days.count, 7)
    }





    func test_aDeadNetworkShowsTheKeptAnswerAndNotAnEmptyDay() async throws {
        let transport = stub(sevenDayJSON)
        let box = Box()
        let provider = WeatherProvider(transport: transport, storage: box)
        let start = at("2026-12-26 08:00")

        _ = await provider.forecast(for: hamburg, now: start)
        transport.fails = true

        let answered = await provider.forecast(for: hamburg, now: start.addingTimeInterval(5 * 3600))

        let later = try XCTUnwrap(answered)

        XCTAssertEqual(transport.callCount, 2, "it does try again once the hour is up")
        XCTAssertEqual(later.days.count, 7, "and falls back to what it has, however old that is")
        XCTAssertNotNil(box.load(), "a failed fetch does not throw the kept answer away")
    }



    func test_aDeadNetworkWithNothingKeptIsNoForecastAtAll() async {
        let transport = stub()
        transport.fails = true
        let box = Box()
        let provider = WeatherProvider(transport: transport, storage: box)

        let forecast = await provider.forecast(for: hamburg, now: at("2026-12-26 08:00"))

        XCTAssertNil(forecast)
        XCTAssertEqual(transport.callCount, 1, "it did ask: nothing kept is not a reason not to try")
        XCTAssertNil(box.load(), "nothing to keep")
    }





    func test_anAnswerForAnotherPlaceIsNotThisPlacesWeather() async throws {
        let transport = stub(sevenDayJSON)
        transport.answers[munich.key] = Data(twoDayJSON.utf8)
        let provider = WeatherProvider(transport: transport, storage: Box())
        let start = at("2026-12-26 08:00")

        _ = await provider.forecast(for: hamburg, now: start)
        let answered = await provider.forecast(for: munich, now: start.addingTimeInterval(600))
        let elsewhere = try XCTUnwrap(answered)

        XCTAssertEqual(transport.callCount, 2, "another place is asked at once, inside the hour")
        XCTAssertEqual(elsewhere.days.count, 2)

        transport.fails = true
        let home = await provider.forecast(for: hamburg, now: start.addingTimeInterval(1200))
        XCTAssertNil(home, "Munich's answer is not Hamburg's weather")
        XCTAssertEqual(transport.callCount, 3, "it tried, and it had nothing of its own to fall back on")
    }




    func test_aPlaceThatDiffersPastTheSecondDecimalIsTheSamePlace() async throws {
        let nearby = WeatherPlace(latitude: 53.5512, longitude: 9.9963, timeZoneId: "Europe/Berlin")

        XCTAssertEqual(nearby.latitude, 53.55, accuracy: 0.000_1, "rounded on the way in, not only in the key")
        XCTAssertEqual(nearby.longitude, 10.00, accuracy: 0.000_1)
        XCTAssertEqual(nearby.key, hamburg.key)

        let transport = stub(sevenDayJSON)
        let provider = WeatherProvider(transport: transport, storage: Box())
        let start = at("2026-12-26 08:00")

        _ = await provider.forecast(for: hamburg, now: start)
        _ = await provider.forecast(for: nearby, now: start.addingTimeInterval(600))

        XCTAssertEqual(transport.callCount, 1, "the same place, so the kept answer is this answer")
    }







    func test_aPlaceThatRoundsToZeroCarriesNoNegativeZero() async throws {
        let west = WeatherPlace(latitude: -0.004, longitude: -0.001, timeZoneId: "Europe/London")
        let east = WeatherPlace(latitude: 0.004, longitude: 0.001, timeZoneId: "Europe/London")

        XCTAssertEqual(west, east, "the premise: both round to the same place")
        XCTAssertEqual(west.key, "0.00,0.00,Europe/London")
        XCTAssertEqual(west.key, east.key, "equality and the cache key say the same thing")
        XCTAssertEqual(WeatherQuery.url(for: west).absoluteString,
                       WeatherQuery.url(for: east).absoluteString)
        XCTAssertEqual(WeatherPlace(latitude: -0.01, longitude: -0.01, timeZoneId: "Europe/London").key,
                       "-0.01,-0.01,Europe/London", "a real minus stays: this is about zero only")

        let transport = StubTransport()
        transport.answers[west.key] = Data(sevenDayJSON.utf8)
        let provider = WeatherProvider(transport: transport, storage: Box())
        let start = at("2026-12-26 08:00")

        _ = await provider.forecast(for: west, now: start)
        _ = await provider.forecast(for: east, now: start.addingTimeInterval(600))

        XCTAssertEqual(transport.callCount, 1, "one place, so the kept answer is this answer")
    }



    func test_anotherTimeZoneIsAnotherPlace() async throws {
        let sameSpotOtherZone = WeatherPlace(latitude: 53.55, longitude: 10.00, timeZoneId: "UTC")
        XCTAssertNotEqual(sameSpotOtherZone.key, hamburg.key)

        let transport = stub(sevenDayJSON)
        transport.answers[sameSpotOtherZone.key] = Data(twoDayJSON.utf8)
        let provider = WeatherProvider(transport: transport, storage: Box())
        let start = at("2026-12-26 08:00")

        _ = await provider.forecast(for: hamburg, now: start)
        let answered = await provider.forecast(for: sameSpotOtherZone, now: start.addingTimeInterval(600))
        let other = try XCTUnwrap(answered)

        XCTAssertEqual(transport.callCount, 2)
        XCTAssertEqual(other.days.count, 2)
    }





    func test_theRequestIsTheOneThatWasMeasured() throws {
        let url = WeatherQuery.url(for: WeatherPlace(latitude: 53.5512, longitude: 9.9963,
                                                     timeZoneId: "Europe/Berlin"))
        let parts = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))

        XCTAssertEqual(parts.scheme, "https")
        XCTAssertEqual(parts.host, "api.open-meteo.com")
        XCTAssertEqual(parts.path, "/v1/forecast")

        var query: [String: String] = [:]
        for item in parts.queryItems ?? [] { query[item.name] = item.value }
        XCTAssertEqual(query["latitude"], "53.55", "rounded before it leaves the device")
        XCTAssertEqual(query["longitude"], "10.00")
        XCTAssertEqual(query["daily"],
                       "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max")
        XCTAssertEqual(query["timezone"], "Europe/Berlin")
        XCTAssertEqual(query["forecast_days"], "10")
        XCTAssertEqual(Set(query.keys),
                       ["latitude", "longitude", "daily", "timezone", "forecast_days"],
                       "no key and no account: the call is free and carries nothing else")
    }






    func test_aPlusInTheZoneIdentifierLeavesTheDeviceEncoded() throws {
        let place = WeatherPlace(latitude: 53.55, longitude: 10.00, timeZoneId: "Etc/GMT+1")
        let url = WeatherQuery.url(for: place)
        let parts = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let raw = try XCTUnwrap(parts.percentEncodedQuery)

        XCTAssertTrue(raw.contains("timezone=Etc%2FGMT%2B1") || raw.contains("timezone=Etc/GMT%2B1"),
                      "the plus is encoded: \(raw)")
        XCTAssertFalse(raw.contains("GMT+1"), "a literal plus in the query is read as a space")
        XCTAssertEqual(parts.queryItems?.first { $0.name == "timezone" }?.value, "Etc/GMT+1",
                       "and it decodes back to the zone it was asked for")
    }





    func test_anAnswerTheDecoderCannotReadIsNotKept() async throws {
        let transport = stub("<html>maintenance</html>")
        let box = Box()
        let provider = WeatherProvider(transport: transport, storage: box)
        let start = at("2026-12-26 08:00")

        let nothing = await provider.forecast(for: hamburg, now: start)
        XCTAssertNil(nothing)
        XCTAssertNil(box.load(), "an answer nobody can read is not kept")

        transport.answers[hamburg.key] = Data(sevenDayJSON.utf8)
        let answered = await provider.forecast(for: hamburg, now: start.addingTimeInterval(60))
        let second = try XCTUnwrap(answered)
        XCTAssertEqual(transport.callCount, 2, "nothing was kept, so one minute later it asks again")
        XCTAssertEqual(second.days.count, 7)
    }


    func test_aKeptBlobThatIsNoEntryIsNoCache() async throws {
        let transport = stub(sevenDayJSON)
        let box = Box(Data("written by an older build".utf8))
        let provider = WeatherProvider(transport: transport, storage: box)

        let answered = await provider.forecast(for: hamburg, now: at("2026-12-26 08:00"))

        let forecast = try XCTUnwrap(answered)

        XCTAssertEqual(transport.callCount, 1, "unreadable is the same as empty")
        XCTAssertEqual(forecast.days.count, 7)
        XCTAssertEqual(try kept(in: box).placeKey, hamburg.key, "and it is overwritten with a readable one")
    }
}
