import XCTest
@testable import TideCore













final class CalendarNavigationTests: XCTestCase {

    private let berlin = "Europe/Berlin"
    private let adelaide = "Australia/Adelaide"          


    private func at(_ text: String, in zoneId: String = "Europe/Berlin") -> Date {
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: zoneId) ?? TimeZone(secondsFromGMT: 0)!
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd HH:mm"
        guard let d = f.date(from: text) else { fatalError("bad date \(text)") }
        return d
    }

    private func hours(_ from: Date, _ to: Date) -> Double { to.timeIntervalSince(from) / 3600 }



    func test_theStartOfAMonthIsTheFirstAtMidnightInTheGivenZone() {
        XCTAssertEqual(CalendarNavigation.start(of: .month, containing: at("2026-12-26 15:30"),
                                                timeZoneId: berlin),
                       at("2026-12-01 00:00"))

        XCTAssertEqual(CalendarNavigation.start(of: .month, containing: at("2026-12-01 00:00"),
                                                timeZoneId: berlin),
                       at("2026-12-01 00:00"))
    }

    func test_theStartOfAWeekIsTheMondayBeforeIt() {

        XCTAssertEqual(CalendarNavigation.start(of: .week, containing: at("2026-12-27 23:59"),
                                                timeZoneId: berlin),
                       at("2026-12-21 00:00"))
        XCTAssertEqual(CalendarNavigation.start(of: .week, containing: at("2026-12-21 00:00"),
                                                timeZoneId: berlin),
                       at("2026-12-21 00:00"))
    }

    func test_theStartOfADayIsItsOwnMidnight() {
        XCTAssertEqual(CalendarNavigation.start(of: .day, containing: at("2026-12-26 15:30"),
                                                timeZoneId: berlin),
                       at("2026-12-26 00:00"))
    }

    func test_aPeriodStartIsReadInTheGivenZoneAndNotInUTC() {



        let moment = at("2027-03-01 00:30")
        XCTAssertEqual(CalendarNavigation.start(of: .month, containing: moment, timeZoneId: berlin),
                       at("2027-03-01 00:00"))
        XCTAssertEqual(CalendarNavigation.start(of: .day, containing: moment, timeZoneId: berlin),
                       at("2027-03-01 00:00"))
    }

    func test_anUnknownTimeZoneIdFallsBackToUTC() {

        let moment = at("2027-03-01 00:30", in: berlin)         
        XCTAssertEqual(CalendarNavigation.start(of: .day, containing: moment, timeZoneId: "Mars/Olympus"),
                       at("2027-02-28 00:00", in: "UTC"))
        XCTAssertEqual(CalendarNavigation.start(of: .month, containing: moment, timeZoneId: "Mars/Olympus"),
                       at("2027-02-01 00:00", in: "UTC"))
    }

    func test_aPeriodStartHoldsInAZoneWhoseOffsetIsNotAWholeHour() {
        XCTAssertEqual(CalendarNavigation.start(of: .month, containing: at("2027-06-15 08:00", in: adelaide),
                                                timeZoneId: adelaide),
                       at("2027-06-01 00:00", in: adelaide))
        XCTAssertEqual(CalendarNavigation.start(of: .day, containing: at("2027-06-15 08:00", in: adelaide),
                                                timeZoneId: adelaide),
                       at("2027-06-15 00:00", in: adelaide))
    }



    func test_aMonthStepLandsOnTheFirstOfTheNextMonthWhateverTheDayWas() {


        let february = CalendarNavigation.step(1, of: .month, from: at("2026-01-31 23:59"), timeZoneId: berlin)
        XCTAssertEqual(february, at("2026-02-01 00:00"))
        XCTAssertEqual(CalendarNavigation.step(-1, of: .month, from: february, timeZoneId: berlin),
                       at("2026-01-01 00:00"))
    }

    func test_stepZeroIsThePeriodStartAndNothingElse() {
        XCTAssertEqual(CalendarNavigation.step(0, of: .month, from: at("2026-01-31 23:59"), timeZoneId: berlin),
                       at("2026-01-01 00:00"))
        XCTAssertEqual(CalendarNavigation.step(0, of: .week, from: at("2026-12-27 23:59"), timeZoneId: berlin),
                       at("2026-12-21 00:00"))
    }

    func test_twelveMonthStepsAreOneYearInEitherDirection() {
        var forward = at("2026-01-15 12:00")
        for _ in 0..<12 { forward = CalendarNavigation.step(1, of: .month, from: forward, timeZoneId: berlin) }
        XCTAssertEqual(forward, at("2027-01-01 00:00"))
        var back = at("2026-01-15 12:00")
        for _ in 0..<12 { back = CalendarNavigation.step(-1, of: .month, from: back, timeZoneId: berlin) }
        XCTAssertEqual(back, at("2025-01-01 00:00"))
    }

    func test_aMonthStepCrossesTheYearChangeInBothDirections() {
        XCTAssertEqual(CalendarNavigation.step(1, of: .month, from: at("2026-12-26 15:30"), timeZoneId: berlin),
                       at("2027-01-01 00:00"))
        XCTAssertEqual(CalendarNavigation.step(-1, of: .month, from: at("2027-01-04 09:00"), timeZoneId: berlin),
                       at("2026-12-01 00:00"))
    }

    func test_aMonthStepReachesFebruaryOfALeapYear() {
        XCTAssertEqual(CalendarNavigation.step(1, of: .month, from: at("2028-01-31 10:00"), timeZoneId: berlin),
                       at("2028-02-01 00:00"))
        XCTAssertEqual(CalendarNavigation.start(of: .month, containing: at("2028-02-29 12:00"), timeZoneId: berlin),
                       at("2028-02-01 00:00"))
        XCTAssertEqual(CalendarNavigation.step(1, of: .day, from: at("2028-02-28 06:00"), timeZoneId: berlin),
                       at("2028-02-29 00:00"))
    }

    func test_aWeekStepIsSevenLocalDaysAndNot168HoursOnAClockChangeWeek() {

        let spring = CalendarNavigation.step(1, of: .week, from: at("2027-03-22 00:00"), timeZoneId: berlin)
        XCTAssertEqual(spring, at("2027-03-29 00:00"))
        XCTAssertEqual(hours(at("2027-03-22 00:00"), spring), 167, accuracy: 0.001)
        let autumn = CalendarNavigation.step(1, of: .week, from: at("2027-10-25 00:00"), timeZoneId: berlin)
        XCTAssertEqual(autumn, at("2027-11-01 00:00"))
        XCTAssertEqual(hours(at("2027-10-25 00:00"), autumn), 169, accuracy: 0.001)
    }

    func test_aDayStepIsOneLocalDayOnBothClockChangeDays() {
        let intoSpring = CalendarNavigation.step(1, of: .day, from: at("2027-03-28 09:00"), timeZoneId: berlin)
        XCTAssertEqual(intoSpring, at("2027-03-29 00:00"))
        XCTAssertEqual(hours(at("2027-03-28 00:00"), intoSpring), 23, accuracy: 0.001)
        let intoAutumn = CalendarNavigation.step(1, of: .day, from: at("2027-10-31 09:00"), timeZoneId: berlin)
        XCTAssertEqual(intoAutumn, at("2027-11-01 00:00"))
        XCTAssertEqual(hours(at("2027-10-31 00:00"), intoAutumn), 25, accuracy: 0.001)
    }








    func test_aDayStepLandsOnADayStartEvenWhenTheDayItLeavesHasNoMidnight() {
        let havana = "America/Havana"

        XCTAssertEqual(CalendarNavigation.start(of: .day, containing: at("2026-03-08 12:00", in: havana),
                                                timeZoneId: havana),
                       at("2026-03-08 01:00", in: havana))

        XCTAssertEqual(CalendarNavigation.step(1, of: .day, from: at("2026-03-08 12:00", in: havana),
                                               timeZoneId: havana),
                       at("2026-03-09 00:00", in: havana))

        XCTAssertEqual(CalendarNavigation.step(-1, of: .day, from: at("2026-03-08 12:00", in: havana),
                                               timeZoneId: havana),
                       at("2026-03-07 00:00", in: havana))

        XCTAssertEqual(CalendarNavigation.step(1, of: .day, from: at("2026-03-07 12:00", in: havana),
                                               timeZoneId: havana),
                       at("2026-03-08 01:00", in: havana))

        XCTAssertEqual(CalendarNavigation.step(1, of: .day, from: at("2026-09-06 12:00", in: "America/Santiago"),
                                               timeZoneId: "America/Santiago"),
                       at("2026-09-07 00:00", in: "America/Santiago"))
        XCTAssertEqual(CalendarNavigation.step(1, of: .day, from: at("2026-03-29 12:00", in: "Asia/Beirut"),
                                               timeZoneId: "Asia/Beirut"),
                       at("2026-03-30 00:00", in: "Asia/Beirut"))
    }

    func test_aWeekStepIsReversibleAcrossTheYearChange() {
        let next = CalendarNavigation.step(1, of: .week, from: at("2026-12-28 15:00"), timeZoneId: berlin)
        XCTAssertEqual(next, at("2027-01-04 00:00"))
        XCTAssertEqual(CalendarNavigation.step(-1, of: .week, from: next, timeZoneId: berlin),
                       at("2026-12-28 00:00"))
    }

    func test_fiveHundredStepsForwardAndBackComeHomeAgain() throws {











        let home = at("2026-12-26 15:30")
        let expectedFarEnd: [CalendarPeriod: Date] = [
            .month: at("2068-08-01 00:00"),     
            .week: at("2036-07-21 00:00"),      
            .day: at("2028-05-09 00:00"),       
        ]
        for period in CalendarPeriod.allCases {
            var date = home
            for _ in 0..<500 { date = CalendarNavigation.step(1, of: period, from: date, timeZoneId: berlin) }
            XCTAssertEqual(date, try XCTUnwrap(expectedFarEnd[period]),
                           "\(period): 500 steps did not land 500 periods away")
            for _ in 0..<500 { date = CalendarNavigation.step(-1, of: period, from: date, timeZoneId: berlin) }
            XCTAssertEqual(date, CalendarNavigation.start(of: period, containing: home, timeZoneId: berlin),
                           "\(period) drifted over 1000 steps")
        }
    }



    func test_thePeriodAroundADayContainsThatDayForEveryDayOfMoreThanAYear() {






        var day = at("2026-11-01 00:00")
        for index in 0..<400 {
            for period in CalendarPeriod.allCases {
                let anchor = CalendarNavigation.start(of: period, containing: day, timeZoneId: berlin)
                XCTAssertTrue(CalendarNavigation.contains(day, in: period, around: anchor, timeZoneId: berlin),
                              "day \(index) is outside its own \(period)")
                let neighbour = CalendarNavigation.step(1, of: period, from: anchor, timeZoneId: berlin)
                XCTAssertFalse(CalendarNavigation.contains(day, in: period, around: neighbour, timeZoneId: berlin),
                               "day \(index) is also inside the next \(period)")
            }
            let next = CalendarNavigation.step(1, of: .day, from: day, timeZoneId: berlin)
            XCTAssertGreaterThan(next, day, "day \(index): the walk stood still")
            day = next
        }
        XCTAssertEqual(day, at("2027-12-06 00:00"), "400 days from the 1st of November 2026")
    }

    func test_aMonthContainsItsFirstAndItsLastDayAndNoNeighbour() {
        let anchor = at("2026-12-10 12:00")
        XCTAssertTrue(CalendarNavigation.contains(at("2026-12-01 00:00"), in: .month, around: anchor, timeZoneId: berlin))
        XCTAssertTrue(CalendarNavigation.contains(at("2026-12-31 23:59"), in: .month, around: anchor, timeZoneId: berlin))
        XCTAssertFalse(CalendarNavigation.contains(at("2026-11-30 23:59"), in: .month, around: anchor, timeZoneId: berlin))
        XCTAssertFalse(CalendarNavigation.contains(at("2027-01-01 00:00"), in: .month, around: anchor, timeZoneId: berlin))
    }

    func test_aMonthDoesNotContainTheSameMonthOfAnotherYear() {
        XCTAssertFalse(CalendarNavigation.contains(at("2027-12-10 12:00"), in: .month,
                                                   around: at("2026-12-10 12:00"), timeZoneId: berlin))
    }

    func test_aWeekContainsMondayToSundayAndNotTheNextMonday() {
        let anchor = at("2026-12-23 09:00")                     
        XCTAssertTrue(CalendarNavigation.contains(at("2026-12-21 00:00"), in: .week, around: anchor, timeZoneId: berlin))
        XCTAssertTrue(CalendarNavigation.contains(at("2026-12-27 23:59"), in: .week, around: anchor, timeZoneId: berlin))
        XCTAssertFalse(CalendarNavigation.contains(at("2026-12-20 23:59"), in: .week, around: anchor, timeZoneId: berlin))
        XCTAssertFalse(CalendarNavigation.contains(at("2026-12-28 00:00"), in: .week, around: anchor, timeZoneId: berlin))
    }

    func test_aDayPeriodContainsOnlyItsOwnDay() {
        let anchor = at("2026-12-26 15:30")
        XCTAssertTrue(CalendarNavigation.contains(at("2026-12-26 00:00"), in: .day, around: anchor, timeZoneId: berlin))
        XCTAssertTrue(CalendarNavigation.contains(at("2026-12-26 23:59"), in: .day, around: anchor, timeZoneId: berlin))
        XCTAssertFalse(CalendarNavigation.contains(at("2026-12-27 00:00"), in: .day, around: anchor, timeZoneId: berlin))
    }

    func test_containsReadsTheLocalDayAndNotTheUTCDate() {

        let moment = at("2027-03-01 00:30")
        XCTAssertTrue(CalendarNavigation.contains(moment, in: .month, around: at("2027-03-15 12:00"), timeZoneId: berlin))
        XCTAssertFalse(CalendarNavigation.contains(moment, in: .month, around: at("2027-02-15 12:00"), timeZoneId: berlin))
    }

    func test_aChosenDayStaysInsideThePeriodAfterAModeChange() {


        let chosen = at("2027-01-02 00:00")                     
        let weekAnchor = CalendarNavigation.start(of: .week, containing: chosen, timeZoneId: berlin)
        XCTAssertTrue(CalendarNavigation.contains(chosen, in: .week, around: weekAnchor, timeZoneId: berlin))
        let monthAnchor = CalendarNavigation.start(of: .month, containing: chosen, timeZoneId: berlin)
        XCTAssertTrue(CalendarNavigation.contains(chosen, in: .month, around: monthAnchor, timeZoneId: berlin))
        XCTAssertEqual(monthAnchor, at("2027-01-01 00:00"))
    }







    func test_aCarriedDayKeepsItsDayOfTheMonthOverAMonthStep() {
        let day = at("2026-12-27 00:00")
        XCTAssertEqual(CalendarNavigation.carry(day, by: 1, of: .month, timeZoneId: berlin),
                       at("2027-01-27 00:00"))
        XCTAssertEqual(CalendarNavigation.carry(day, by: -1, of: .month, timeZoneId: berlin),
                       at("2026-11-27 00:00"))
        XCTAssertEqual(CalendarNavigation.carry(day, by: 12, of: .month, timeZoneId: berlin),
                       at("2027-12-27 00:00"))
    }




    func test_aCarriedDayIsClampedToTheLastDayOfAShorterMonth() {
        XCTAssertEqual(
            CalendarNavigation.carry(at("2027-01-31 00:00"), by: 1, of: .month, timeZoneId: berlin),
            at("2027-02-28 00:00"))
        XCTAssertEqual(
            CalendarNavigation.carry(at("2027-05-31 00:00"), by: 1, of: .month, timeZoneId: berlin),
            at("2027-06-30 00:00"))
        XCTAssertEqual(
            CalendarNavigation.carry(at("2028-02-29 00:00"), by: 12, of: .month, timeZoneId: berlin),
            at("2029-02-28 00:00"))
    }



    func test_aCarriedDayKeepsItsWeekdayAndIsSevenLocalDaysOverAClockChange() {
        XCTAssertEqual(
            CalendarNavigation.carry(at("2027-03-24 00:00"), by: 1, of: .week, timeZoneId: berlin),
            at("2027-03-31 00:00"))
        XCTAssertEqual(
            CalendarNavigation.carry(at("2027-03-31 00:00"), by: -1, of: .week, timeZoneId: berlin),
            at("2027-03-24 00:00"))

        XCTAssertEqual(hours(at("2027-03-24 00:00"),
                             CalendarNavigation.carry(at("2027-03-24 00:00"), by: 1, of: .week,
                                                      timeZoneId: berlin)),
                       167, accuracy: 0.001)
    }


    func test_aCarriedDayOverADayStepIsThatManyLocalDays() {
        XCTAssertEqual(
            CalendarNavigation.carry(at("2027-10-30 00:00"), by: 1, of: .day, timeZoneId: berlin),
            at("2027-10-31 00:00"))
        XCTAssertEqual(
            CalendarNavigation.carry(at("2027-10-31 00:00"), by: -1, of: .day, timeZoneId: berlin),
            at("2027-10-30 00:00"))
    }

























    func test_aCarriedDayAcrossAClockChangeIsStillTheNeighbouringDay() {
        XCTAssertEqual(
            CalendarNavigation.carry(at("2027-10-31 00:00"), by: 1, of: .day, timeZoneId: berlin),
            at("2027-11-01 00:00"),
            "the 25-hour day plus one day is not 1 November")
        XCTAssertEqual(
            CalendarNavigation.carry(at("2027-03-29 00:00"), by: -1, of: .day, timeZoneId: berlin),
            at("2027-03-28 00:00"),
            "the day after the 23-hour day minus one day is not 28 March")

        XCTAssertEqual(
            CalendarNavigation.carry(at("2027-11-01 00:00"), by: -1, of: .day, timeZoneId: berlin),
            at("2027-10-31 00:00"))
    }




    func test_carryingByZeroIsTheDaysOwnStart() {
        for period in CalendarPeriod.allCases {
            XCTAssertEqual(
                CalendarNavigation.carry(at("2026-12-27 13:45"), by: 0, of: period,
                                         timeZoneId: berlin),
                at("2026-12-27 00:00"),
                "carrying by zero over a \(period.rawValue) did not answer the day's own start")
        }
    }



    func test_aCarriedDayIsAlwaysADayStartInTheGivenZone() {
        for period in CalendarPeriod.allCases {
            for steps in [-13, -1, 1, 5] {
                let answer = CalendarNavigation.carry(at("2027-05-31 23:17", in: adelaide),
                                                     by: steps, of: period, timeZoneId: adelaide)
                XCTAssertEqual(answer,
                               CalendarNavigation.start(of: .day, containing: answer,
                                                        timeZoneId: adelaide),
                               "a \(period.rawValue) step of \(steps) did not answer a day start")
            }
        }
    }




    func test_aCarriedDayIsInsideThePeriodTheAnchorMovedTo() {
        for period in CalendarPeriod.allCases {
            for start in ["2027-01-31 00:00", "2027-03-28 00:00", "2027-10-31 00:00",
                          "2028-02-29 00:00", "2026-12-27 00:00"] {
                for steps in [-25, -7, -1, 1, 3, 14] {
                    let day = at(start)
                    let anchor = CalendarNavigation.step(steps, of: period, from: day,
                                                         timeZoneId: berlin)
                    let carried = CalendarNavigation.carry(day, by: steps, of: period,
                                                           timeZoneId: berlin)
                    XCTAssertTrue(
                        CalendarNavigation.contains(carried, in: period, around: anchor,
                                                    timeZoneId: berlin),
                        "a \(period.rawValue) step of \(steps) from \(start) carried the day out "
                        + "of the period the anchor reached")
                }
            }
        }
    }


    func test_carryFallsBackToUTCForAnUnknownZoneId() {
        XCTAssertEqual(
            CalendarNavigation.carry(at("2026-12-27 12:00", in: "UTC"), by: 1, of: .month,
                                     timeZoneId: "Nowhere/Nothing"),
            at("2027-01-27 00:00", in: "UTC"))
    }
}
