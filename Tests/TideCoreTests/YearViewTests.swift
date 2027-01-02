import XCTest
@testable import TideCore










final class YearViewTests: XCTestCase {

    private let zone = "Europe/Berlin"


    private let firstColumn: [Int: [Int]] = [
        2027: [4, 0, 0, 3, 5, 1, 3, 6, 2, 4, 0, 2],
        2028: [5, 1, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
    ]

    private let monthLength: [Int: [Int]] = [
        2027: [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31],
        2028: [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    ]



    private let rowCount: [Int: [Int]] = [
        2027: [5, 4, 5, 5, 6, 5, 5, 6, 5, 5, 5, 5],
        2028: [6, 5, 5, 5, 5, 5, 6, 5, 5, 6, 5, 5]
    ]


    private func at(_ text: String, in zoneId: String) -> Date {
        let zone = TimeZone(identifier: zoneId)!
        let f = DateFormatter()
        f.calendar = TideCalendar.make(timeZone: zone)
        f.timeZone = zone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        guard let date = f.date(from: text) else { fatalError("bad fixture date \(text) in \(zoneId)") }
        return date
    }

    private func grid(_ year: Int, now: Date = Fx.at("2026-12-26 12:00")) -> YearGrid {
        YearViews.year(containing: Fx.at("\(year)-06-15 12:00"), timeZoneId: zone, now: now)
    }

    private func days(_ month: YearMonth) -> [YearDay] {
        month.weeks.flatMap { $0 }.compactMap { $0 }
    }



    func test_theYearHasTwelveMonthsAndTheyStartWithJanuary() {
        let made = grid(2027)

        XCTAssertEqual(made.months.count, 12)
        XCTAssertEqual(made.yearStart, Fx.at("2027-01-01 00:00"))
        XCTAssertEqual(made.months.map(\.monthStart).first, Fx.at("2027-01-01 00:00"))
        XCTAssertEqual(made.months.map(\.monthStart).last, Fx.at("2027-12-01 00:00"))
    }

    func test_theYearIsTheOneTheGivenDateLiesIn() {


        let fromNewYear = YearViews.year(containing: Fx.at("2027-01-01 00:00"), timeZoneId: zone,
                                         now: Fx.at("2026-12-26 12:00"))
        let fromSilvester = YearViews.year(containing: Fx.at("2027-12-31 23:59"), timeZoneId: zone,
                                           now: Fx.at("2026-12-26 12:00"))

        XCTAssertEqual(fromNewYear, fromSilvester)
        XCTAssertEqual(fromNewYear.yearStart, Fx.at("2027-01-01 00:00"))
    }

    func test_theYearIsReadInItsOwnZoneAndNotInUTC() {



        let moment = Fx.at("2027-01-01 00:30")

        let berlin = YearViews.year(containing: moment, timeZoneId: zone, now: moment)
        let utc = YearViews.year(containing: moment, timeZoneId: "UTC", now: moment)

        XCTAssertEqual(berlin.months.count, 12)
        XCTAssertEqual(utc.months.count, 12)
        XCTAssertEqual(berlin.yearStart, Fx.at("2027-01-01 00:00"))


        XCTAssertEqual(utc.yearStart, Date(timeIntervalSince1970: 1_767_225_600),
                       "the same instant is 2027 in Berlin and still 2026 in UTC")
    }



    func test_everyMonthBeginsInTheColumnOfItsWeekday() {



        for year in [2027, 2028] {
            let months = grid(year).months
            let columns = months.map { month in month.weeks.first?.firstIndex { $0 != nil } }
            let firstNumbers = months.map { month -> Int? in
                guard let row = month.weeks.first, let at = row.firstIndex(where: { $0 != nil })
                else { return nil }
                return row[at]?.dayOfMonth
            }

            XCTAssertEqual(columns, firstColumn[year]!.map { Optional($0) }, "\(year)")
            XCTAssertEqual(firstNumbers, Array(repeating: 1, count: 12).map { Optional($0) }, "\(year)")
        }
    }

    func test_everyMonthHasTheDaysItReallyHas() {
        for year in [2027, 2028] {
            let made = grid(year)
            XCTAssertEqual(made.months.map { days($0).count }, monthLength[year]!, "\(year)")
        }
    }

    func test_theLeapDayIsThereAndItIsATuesday() throws {
        let february = try XCTUnwrap(grid(2028).months.dropFirst().first)

        let leapDay = try XCTUnwrap(days(february).last)
        XCTAssertEqual(leapDay.dayOfMonth, 29)
        XCTAssertEqual(leapDay.dayStart, Fx.at("2028-02-29 00:00"))
        let row = try XCTUnwrap(february.weeks.last)
        XCTAssertEqual(row.firstIndex { $0?.dayOfMonth == 29 }, 1, "Tuesday is column 1")

        XCTAssertNil(days(grid(2027).months[1]).first { $0.dayOfMonth == 29 })
    }

    func test_aMonthFillsAsManyRowsAsItNeedsAndNoMore() {
        for year in [2027, 2028] {
            let made = grid(year)
            XCTAssertEqual(made.months.map(\.weeks.count), rowCount[year]!, "\(year)")
        }
    }



    func test_everyRowHasSevenCells() {
        for year in [2027, 2028] {
            let rows = grid(year).months.flatMap(\.weeks)

            XCTAssertEqual(rows.count, rowCount[year]!.reduce(0, +), "\(year): the rows themselves")
            XCTAssertEqual(rows.filter { $0.count != 7 }.count, 0, "\(year): rows of another length")
        }
    }

    func test_theCellsOutsideTheMonthAreEmptyAndThereIsNoHoleInside() {
        for year in [2027, 2028] {
            let months = grid(year).months
            let lead = months.map { $0.weeks.first?.prefix { $0 == nil }.count }
            let filledInTheLastRow = months.map { month -> Int? in
                guard let row = month.weeks.last else { return nil }
                return 7 - row.reversed().prefix { $0 == nil }.count
            }
            let expectedLastRow = (0..<12).map {
                (firstColumn[year]![$0] + monthLength[year]![$0]) - 7 * (rowCount[year]![$0] - 1)
            }


            let holes = months.filter { month in
                let flat = month.weeks.flatMap { $0 }
                guard let from = flat.firstIndex(where: { $0 != nil }),
                      let to = flat.lastIndex(where: { $0 != nil }) else { return true }
                return flat[from...to].contains { $0 == nil }
            }

            XCTAssertEqual(lead, firstColumn[year]!.map { Optional($0) }, "\(year): leading cells")
            XCTAssertEqual(filledInTheLastRow, expectedLastRow.map { Optional($0) },
                           "\(year): the filled cells of the last row")
            XCTAssertEqual(holes.count, 0, "\(year): months with a hole in them")
        }
    }

    func test_theDayNumbersRunFromOneToTheLastWithoutAGap() {
        for year in [2027, 2028] {
            let numbers = grid(year).months.map { days($0).map(\.dayOfMonth) }

            XCTAssertEqual(numbers, (0..<12).map { Array(1...monthLength[year]![$0]) }, "\(year)")
        }
    }

    func test_noRowHoldsADayOfTheNeighbouringMonth() {

        for year in [2027, 2028] {
            let made = grid(year)
            var checked = 0
            var strays: [String] = []
            for (index, month) in made.months.enumerated() {
                let next = index == 11 ? Fx.at("\(year + 1)-01-01 00:00")
                                       : made.months[index + 1].monthStart
                for day in days(month) {
                    checked += 1
                    if day.dayStart < month.monthStart || day.dayStart >= next {
                        strays.append("\(year)-\(index + 1) \(day.dayOfMonth)")
                    }
                }
            }

            XCTAssertEqual(checked, year == 2028 ? 366 : 365, "\(year): the days that were checked")
            XCTAssertEqual(strays.count, 0, "\(strays.prefix(3).joined(separator: ", "))")
        }
    }



    func test_everyDayOfTheYearStartsAtMidnightInItsOwnZone() {










        for year in [2027, 2028] {
            let got = grid(year).months.flatMap { days($0) }.map(\.dayStart)
            var expected: [Date] = []
            for month in 1...12 {
                for day in 1...monthLength[year]![month - 1] {
                    expected.append(Fx.at(String(format: "%04d-%02d-%02d 00:00", year, month, day)))
                }
            }

            XCTAssertEqual(got, expected, "\(year)")
        }
    }

    func test_theTwoClockChangeDaysAreTheOnlyShortAndLongOnesInTheYear() {



        let odd: [Int: (short: String, long: String)] = [
            2027: (short: "2027-03-28 00:00", long: "2027-10-31 00:00"),
            2028: (short: "2028-03-26 00:00", long: "2028-10-29 00:00")
        ]
        for year in [2027, 2028] {
            let starts = grid(year).months.flatMap { days($0) }.map(\.dayStart)
            let gaps = zip(starts, starts.dropFirst()).map { (from: $0.0, hours: $0.1.timeIntervalSince($0.0) / 3600) }

            XCTAssertEqual(gaps.filter { $0.hours == 24 }.count, starts.count - 3, "\(year): ordinary days")
            XCTAssertEqual(gaps.filter { $0.hours == 23 }.map(\.from), [Fx.at(odd[year]!.short)], "\(year): the short day")
            XCTAssertEqual(gaps.filter { $0.hours == 25 }.map(\.from), [Fx.at(odd[year]!.long)], "\(year): the long day")
        }
    }

    func test_aDateThatAZoneSkippedLeavesItsCellEmptyAndMovesNoOtherDay() throws {






        let made = YearViews.year(containing: at("2011-06-15 12:00", in: "Pacific/Apia"),
                                  timeZoneId: "Pacific/Apia",
                                  now: at("2026-12-26 12:00", in: "Pacific/Apia"))
        let december = try XCTUnwrap(made.months.last)

        XCTAssertEqual(december.monthStart, at("2011-12-01 00:00", in: "Pacific/Apia"))
        XCTAssertEqual(december.weeks.map { row in row.map { $0?.dayOfMonth } },
                       [[nil, nil, nil, 1, 2, 3, 4],
                        [5, 6, 7, 8, 9, 10, 11],
                        [12, 13, 14, 15, 16, 17, 18],
                        [19, 20, 21, 22, 23, 24, 25],
                        [26, 27, 28, 29, nil, 31, nil]])
        XCTAssertEqual(days(december).count, 30, "December 2011 has 30 days in Apia")
    }

    func test_theWholeYearHoldsEveryDayOfIt() {





        XCTAssertEqual(grid(2027).months.reduce(0) { $0 + days($1).count }, 365)
        XCTAssertEqual(grid(2028).months.reduce(0) { $0 + days($1).count }, 366)
    }



    func test_todayIsMarkedExactlyOnceWhenItLiesInTheYear() throws {
        let made = YearViews.year(containing: Fx.at("2027-06-15 12:00"), timeZoneId: zone,
                                  now: Fx.at("2027-03-28 14:30"))

        let marked = made.months.flatMap { days($0) }.filter(\.isToday)
        XCTAssertEqual(marked.count, 1)
        XCTAssertEqual(try XCTUnwrap(marked.first).dayStart, Fx.at("2027-03-28 00:00"))
    }

    func test_noDayIsMarkedWhenTodayLiesInAnotherYear() {
        let made = YearViews.year(containing: Fx.at("2027-06-15 12:00"), timeZoneId: zone,
                                  now: Fx.at("2026-12-26 12:00"))

        XCTAssertEqual(made.months.flatMap { days($0) }.count, 365, "the year is there at all")
        XCTAssertEqual(made.months.flatMap { days($0) }.filter(\.isToday).count, 0)
    }
}
