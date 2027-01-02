import XCTest
@testable import TideCore











final class WeatherTests: XCTestCase {


    private let sevenDayJSON = """
    {"latitude":53.55673,"longitude":9.996149,"generationtime_ms":0.21457672119140625,"utc_offset_seconds":3600,"timezone":"Europe/Berlin","timezone_abbreviation":"GMT+1","elevation":27.0,"daily_units":{"time":"iso8601","weather_code":"wmo code","temperature_2m_max":"°C","temperature_2m_min":"°C","precipitation_probability_max":"%"},"daily":{"time":["2026-12-26","2026-12-27","2026-12-28","2026-12-29","2026-12-30","2026-12-31","2027-01-01"],"weather_code":[80,61,80,61,61,3,80],"temperature_2m_max":[10.6,8.6,8.2,7.9,8.8,5.2,5.1],"temperature_2m_min":[8.6,5.3,5.3,6.0,5.0,3.9,3.3],"precipitation_probability_max":[0,88,100,33,90,26,49]}}
    """


    private let sixteenDayJSON = """
    {"latitude":53.55673,"longitude":9.996149,"generationtime_ms":0.5317926406860352,"utc_offset_seconds":3600,"timezone":"Europe/Berlin","timezone_abbreviation":"GMT+1","elevation":27.0,"daily_units":{"time":"iso8601","weather_code":"wmo code","temperature_2m_max":"°C","temperature_2m_min":"°C","precipitation_probability_max":"%"},"daily":{"time":["2026-12-26","2026-12-27","2026-12-28","2026-12-29","2026-12-30","2026-12-31","2027-01-01","2027-01-02","2027-01-03","2027-01-04","2027-01-05","2027-01-06","2027-01-07","2027-01-08","2027-01-09","2027-01-10"],"weather_code":[80,61,80,61,61,3,80,51,53,51,85,85,85,3,51,null],"temperature_2m_max":[10.6,8.6,8.2,7.9,8.8,5.2,5.1,4.7,6.7,5.7,4.2,2.4,2.6,3.1,10.7,null],"temperature_2m_min":[8.6,5.3,5.3,6.0,5.0,3.9,3.0,1.3,3.2,1.7,0.6,-0.1,-0.1,-0.9,-0.9,null],"precipitation_probability_max":[0,88,100,33,90,26,49,56,48,33,43,57,39,37,null,null]}}
    """

    private func forecast(_ json: String) throws -> WeatherForecast {
        try WeatherDecoder.forecast(from: Data(json.utf8))
    }



    func test_theSevenDayAnswerDecodesEveryColumnInOrder() throws {
        let f = try forecast(sevenDayJSON)

        XCTAssertEqual(f.timeZoneId, "Europe/Berlin", "the service answers in the zone it was asked for")
        XCTAssertEqual(f.days.map(\.date), ["2026-12-26", "2026-12-27", "2026-12-28", "2026-12-29",
                                            "2026-12-30", "2026-12-31", "2027-01-01"])
        let first = try XCTUnwrap(f.days.first)
        XCTAssertEqual(first.symbol, .showers, "code 80")
        XCTAssertEqual(first.highC, 10.6)
        XCTAssertEqual(first.lowC, 8.6)
        XCTAssertEqual(first.rainProbabilityPercent, 0, "zero is a probability, not a missing value")
        XCTAssertEqual(f.days.map(\.symbol), [.showers, .rain, .showers, .rain, .rain, .overcast, .showers])
        XCTAssertEqual(f.days.last?.lowC, 3.3, "the last column entry belongs to the last day")
    }




    func test_theFarEndOfALongForecastIsNullAndNotAnError() throws {
        let f = try forecast(sixteenDayJSON)

        XCTAssertEqual(f.days.count, 16, "a null at the end loses that day's values, never the answer")


        let fifteenth = try XCTUnwrap(f.days.dropFirst(14).first)
        XCTAssertEqual(fifteenth.date, "2027-01-09")
        XCTAssertEqual(fifteenth.symbol, .drizzle, "code 51 is still there")
        XCTAssertEqual(fifteenth.highC, 10.7)
        XCTAssertNil(fifteenth.rainProbabilityPercent, "the rain column stops one day earlier")

        let sixteenth = try XCTUnwrap(f.days.dropFirst(15).first)
        XCTAssertEqual(sixteenth.date, "2027-01-10")
        XCTAssertNil(sixteenth.symbol, "no code is no symbol, and no symbol is not 'clear'")
        XCTAssertNil(sixteenth.highC)
        XCTAssertNil(sixteenth.lowC)
        XCTAssertNil(sixteenth.rainProbabilityPercent)
    }





    func test_aColumnShorterThanTheDaysCostsThatColumnAndNothingElse() throws {
        let short = """
        {"timezone":"Europe/Berlin","daily_units":{"temperature_2m_max":"°C","temperature_2m_min":"°C",\
        "precipitation_probability_max":"%"},"daily":{"time":["2026-12-26","2026-12-27"],\
        "weather_code":[80],"temperature_2m_max":[10.6,8.6],"temperature_2m_min":[8.6,5.3],\
        "precipitation_probability_max":[0,88]}}
        """
        let f = try forecast(short)
        XCTAssertEqual(f.days.map(\.date), ["2026-12-26", "2026-12-27"])
        XCTAssertEqual(f.days.map(\.symbol), [nil, nil], "dropped whole, never zipped against the dates")
        XCTAssertEqual(f.days.map(\.highC), [10.6, 8.6], "and the columns that line up still read")
        XCTAssertEqual(f.days.map(\.lowC), [8.6, 5.3])
        XCTAssertEqual(f.days.map(\.rainProbabilityPercent), [0, 88])
    }


    func test_anEmptyDailyIsAnEmptyForecast() throws {
        let empty = """
        {"timezone":"Europe/Berlin","daily_units":{"temperature_2m_max":"°C","temperature_2m_min":"°C",\
        "precipitation_probability_max":"%"},"daily":{"time":[],"weather_code":[],\
        "temperature_2m_max":[],"temperature_2m_min":[],"precipitation_probability_max":[]}}
        """
        XCTAssertEqual(try forecast(empty).days, [])
    }




    func test_aUnitThisCodeDoesNotSpeakCostsThatColumnAndNothingElse() throws {
        let fahrenheit = sevenDayJSON.replacingOccurrences(of: "\"temperature_2m_max\":\"°C\"",
                                                           with: "\"temperature_2m_max\":\"°F\"")
        let f = try forecast(fahrenheit)

        XCTAssertEqual(f.days.count, 7)
        XCTAssertEqual(f.days.map(\.highC), [Double?](repeating: nil, count: 7),
                       "no temperature at all is better than a wrong one")
        XCTAssertEqual(f.days.first?.lowC, 8.6, "the other temperature is still measured in °C")
        XCTAssertEqual(f.days.first?.symbol, .showers, "and a unit says nothing about the code column")
        XCTAssertEqual(f.days.first?.rainProbabilityPercent, 0)
    }






    func test_aUnitThatWasSentAndCannotBeReadIsNotAnAbsentUnit() throws {
        let unreadableUnit = sevenDayJSON.replacingOccurrences(of: "\"temperature_2m_max\":\"°C\"",
                                                              with: "\"temperature_2m_max\":1")
        let f = try forecast(unreadableUnit)

        XCTAssertEqual(f.days.count, 7)
        XCTAssertEqual(f.days.map(\.highC), [Double?](repeating: nil, count: 7),
                       "a unit nobody can read is not a unit this code speaks")
        XCTAssertEqual(f.days.first?.lowC, 8.6, "the unit beside it was read and says °C")
        XCTAssertEqual(f.days.first?.symbol, .showers, "weather_code has no unit check at all")
        XCTAssertEqual(f.days.first?.rainProbabilityPercent, 0)
    }




    func test_aDailyUnitsNobodyCanReadCostsEveryUnitCheckedColumn() throws {
        let broken = """
        {"timezone":"Europe/Berlin","daily_units":"iso8601","daily":{"time":["2026-12-26","2026-12-27"],\
        "weather_code":[80,61],"temperature_2m_max":[10.6,8.6],"temperature_2m_min":[8.6,5.3],\
        "precipitation_probability_max":[0,88]}}
        """
        let f = try forecast(broken)

        XCTAssertEqual(f.days.map(\.date), ["2026-12-26", "2026-12-27"])
        XCTAssertEqual(f.days.map(\.symbol), [.showers, .rain], "the code column is unit-free")
        XCTAssertEqual(f.days.map(\.highC), [nil, nil])
        XCTAssertEqual(f.days.map(\.lowC), [nil, nil])
        XCTAssertEqual(f.days.map(\.rainProbabilityPercent), [nil, nil])
    }








    func test_aNullUnitIsAnAbsentUnitAndTheColumnIsKept() throws {
        let nullUnit = sevenDayJSON.replacingOccurrences(of: "\"temperature_2m_max\":\"°C\"",
                                                         with: "\"temperature_2m_max\":null")
        let f = try forecast(nullUnit)

        XCTAssertEqual(f.days.first?.highC, 10.6, "a unit nobody stated is no wrong unit")
        XCTAssertEqual(f.days.last?.highC, 5.1)
        XCTAssertEqual(f.days.first?.lowC, 8.6)
        XCTAssertEqual(f.days.first?.rainProbabilityPercent, 0)
    }




    func test_aColumnWhoseValuesAreNotOfItsTypeCostsThatColumnAndNothingElse() throws {
        let fractions = sevenDayJSON.replacingOccurrences(
            of: "\"precipitation_probability_max\":[0,88,100,33,90,26,49]",
            with: "\"precipitation_probability_max\":[0.0,0.88,1.0,0.33,0.9,0.26,0.49]")
        let f = try forecast(fractions)

        XCTAssertEqual(f.days.count, 7)
        XCTAssertEqual(f.days.map(\.rainProbabilityPercent), [Int?](repeating: nil, count: 7))
        XCTAssertEqual(f.days.first?.symbol, .showers, "the three columns beside it are untouched")
        XCTAssertEqual(f.days.first?.highC, 10.6)
        XCTAssertEqual(f.days.first?.lowC, 8.6)
    }



    func test_anAnswerWhoseColumnsAreAllUnreadableIsStillAListOfDays() throws {
        let broken = """
        {"timezone":"Europe/Berlin","daily_units":{"temperature_2m_max":"°F","temperature_2m_min":"°F",\
        "precipitation_probability_max":"fraction"},"daily":{"time":["2026-12-26","2026-12-27"],\
        "weather_code":["sunny","rain"],"temperature_2m_max":[10.6,8.6],"temperature_2m_min":[8.6,5.3],\
        "precipitation_probability_max":[0,88]}}
        """
        let f = try forecast(broken)

        XCTAssertEqual(f.days.map(\.date), ["2026-12-26", "2026-12-27"])
        XCTAssertEqual(f.days.map(\.symbol), [nil, nil])
        XCTAssertEqual(f.days.map(\.highC), [nil, nil])
        XCTAssertEqual(f.days.map(\.lowC), [nil, nil])
        XCTAssertEqual(f.days.map(\.rainProbabilityPercent), [nil, nil])
    }



    func test_anAnswerWithoutTheDaysOrTheZoneIsStillAnError() {
        XCTAssertThrowsError(try forecast("""
        {"timezone":"Europe/Berlin","daily":{"weather_code":[80]}}
        """), "no time column")
        XCTAssertThrowsError(try forecast("""
        {"timezone":"Europe/Berlin"}
        """), "no daily at all")
        XCTAssertThrowsError(try forecast("""
        {"daily":{"time":["2026-12-26"]}}
        """), "no zone to read the days in")
    }



    func test_aColumnThatIsAbsentReadsAsNothingForEveryDay() throws {
        let noCode = """
        {"timezone":"Europe/Berlin","daily_units":{"temperature_2m_max":"°C","temperature_2m_min":"°C"},\
        "daily":{"time":["2026-12-26","2026-12-27"],"temperature_2m_max":[10.6,8.6],\
        "temperature_2m_min":[8.6,5.3]}}
        """
        let f = try forecast(noCode)
        XCTAssertEqual(f.days.map(\.date), ["2026-12-26", "2026-12-27"])
        XCTAssertEqual(f.days.map(\.symbol), [nil, nil], "no code column is no symbol, and no error")
        XCTAssertEqual(f.days.map(\.rainProbabilityPercent), [nil, nil])
        XCTAssertEqual(f.days.map(\.highC), [10.6, 8.6], "the columns that are there still read")
    }



    func test_aColumnLongerThanTheDaysCostsThatColumnToo() throws {
        let long = """
        {"timezone":"Europe/Berlin","daily_units":{"temperature_2m_max":"°C","temperature_2m_min":"°C",\
        "precipitation_probability_max":"%"},"daily":{"time":["2026-12-26"],\
        "weather_code":[80],"temperature_2m_max":[10.6],"temperature_2m_min":[8.6],\
        "precipitation_probability_max":[0,88]}}
        """
        let f = try forecast(long)

        XCTAssertEqual(f.days.count, 1, "one day in, one day out")
        XCTAssertNil(f.days.first?.rainProbabilityPercent, "two values for one day line up with nothing")
        XCTAssertEqual(f.days.first?.symbol, .showers)
        XCTAssertEqual(f.days.first?.highC, 10.6)
    }






    func test_theWmoTableIsTheOneTheOtherAppMeasured() {
        let expected: [Int: WeatherSymbol] = [
            0: .clear, 1: .mostlyClear, 2: .partlyCloudy, 3: .overcast,
            45: .fog, 48: .fog,
            51: .drizzle, 53: .drizzle, 55: .drizzle,
            56: .freezingRain, 57: .freezingRain,
            61: .rain, 63: .rain, 65: .heavyRain, 66: .freezingRain, 67: .freezingRain,
            71: .snow, 73: .snow, 75: .heavySnow, 77: .snow,
            80: .showers, 81: .showers, 82: .heavyShowers, 85: .snowShowers, 86: .snowShowers,
            95: .thunderstorm, 96: .thunderstorm, 99: .thunderstorm,
        ]
        for (code, symbol) in expected {
            XCTAssertEqual(WeatherSymbol(wmoCode: code), symbol, "code \(code)")
        }
    }



    func test_aCodeTheTableDoesNotKnowHasNoSymbol() {
        for unknown in [4, 7, 23, 68, 79, 83, 87, 97, 100, -1] {
            XCTAssertNil(WeatherSymbol(wmoCode: unknown), "code \(unknown)")
        }
    }






    func test_aDayIsFoundByItsLocalCalendarDayAndNotByUTC() throws {
        let f = try forecast(sevenDayJSON)
        let berlin = "Europe/Berlin"

        XCTAssertEqual(f.day(for: at("2026-12-26 00:00", berlin), in: berlin)?.date, "2026-12-26")
        XCTAssertEqual(f.day(for: at("2026-12-26 23:30", berlin), in: berlin)?.date, "2026-12-26")



        XCTAssertEqual(f.day(for: at("2026-12-27 00:30", berlin), in: berlin)?.date, "2026-12-27",
                       "00:30 in Berlin is 23:30 UTC the day before")
        XCTAssertNil(f.day(for: at("2026-12-25 12:00", berlin), in: berlin), "before the forecast")
        XCTAssertNil(f.day(for: at("2027-01-02 12:00", berlin), in: berlin), "past the forecast")
    }






    func test_aDayIsStillOneDayWhenTheClockChanges() throws {
        let spring = try forecast(sevenDayJSON
            .replacingOccurrences(of: "2026-12-26", with: "2027-03-28")
            .replacingOccurrences(of: "2026-12-27", with: "2027-03-29"))
        let autumn = try forecast(sevenDayJSON
            .replacingOccurrences(of: "2026-12-26", with: "2027-10-31")
            .replacingOccurrences(of: "2026-12-27", with: "2027-11-01"))
        let berlin = "Europe/Berlin"

        XCTAssertEqual(spring.day(for: at("2027-03-28 00:30", berlin), in: berlin)?.date, "2027-03-28",
                       "the day of 23 hours, asked before the hour that does not exist")
        XCTAssertEqual(spring.day(for: at("2027-03-28 23:00", berlin), in: berlin)?.date, "2027-03-28",
                       "and after it")
        XCTAssertEqual(autumn.day(for: at("2027-10-31 00:30", berlin), in: berlin)?.date, "2027-10-31",
                       "the day of 25 hours, asked while the offset is still +2")
        XCTAssertEqual(autumn.day(for: at("2027-10-31 23:30", berlin), in: berlin)?.date, "2027-10-31",
                       "and once the clock has gone back")
    }

    private func at(_ wall: String, _ zone: String) -> Date {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        f.timeZone = TimeZone(identifier: zone)
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.date(from: wall)!
    }
}
