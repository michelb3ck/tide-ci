import XCTest
@testable import TideCore









final class WidgetViewsTests: XCTestCase {




    private func areas() -> [Area] {
        var privat = Fx.area(51, name: "Privat")
        privat.sourceCalendarIds = ["cal-privat"]
        return [Fx.area(), privat]
    }

    private func slot(_ n: Int, task: Int, _ start: String, _ end: String,
                      state: SlotState = .planned) -> Slot {
        Slot(meta: Fx.meta(n), taskId: Fx.id(task), start: Fx.at(start), end: Fx.at(end),
             ekEventId: nil, state: state, movedBy: nil)
    }

    private func event(_ n: Int, _ title: String, _ start: String, _ end: String,
                       calendar: String = "cal-uni", allDay: Bool = false) -> ExternalEvent {
        var e = Fx.event(n, title: title, start: start, end: end)
        e.calendarId = calendar
        e.isAllDay = allDay
        return e
    }




    private func world() -> Snapshot {
        var run = Fx.task(53, title: "Laufen", kind: 2, area: 51)
        run.deadline = nil
        run.deadlineHard = false
        run.durationMin = 40

        return Snapshot(
            timeZoneId: "Europe/Berlin",
            dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
            areas: areas(), kinds: [Fx.kind()], tasks: [Fx.task(), run],
            slots: [slot(100, task: 3, "2027-03-29 09:00", "2027-03-29 10:30"),
                    slot(101, task: 53, "2027-03-29 18:00", "2027-03-29 18:40")],
            events: [event(4, "Vorlesung", "2027-03-29 11:00", "2027-03-29 12:30"),
                     event(5, "Fruehzug", "2027-03-30 05:30", "2027-03-30 06:30", calendar: "cal-privat"),
                     event(6, "Geburtstag", "2027-03-29 00:00", "2027-03-30 00:00",
                           calendar: "cal-privat", allDay: true)],
            repeatRules: [], rules: [], autonomy: [])
    }


    private func uniOnly() -> AreaFilter { AreaFilter(choices: [Fx.id(51): false]) }

    private func dayOf(_ snapshot: Snapshot, _ moment: Date, filter: AreaFilter? = nil) -> CalendarDay {
        CalendarViews.day(snapshot, on: moment, filter: filter)
    }



    func test_theNextItemIsTheFirstOfTodayThatIsNotOverYet() {
        let found = WidgetViews.next(world(), now: Fx.at("2027-03-29 10:45"), filter: nil, daysAhead: 0)
        XCTAssertEqual(found?.item.title, "Vorlesung",
                       "at 10:45 the slot is over and the lecture is the next item")
    }

    func test_anItemRunningRightNowIsTheNextItemAndSaysItHasStarted() {
        let found = WidgetViews.next(world(), now: Fx.at("2027-03-29 11:30"), filter: nil, daysAhead: 0)
        XCTAssertEqual(found?.item.title, "Vorlesung", "the lecture runs from 11:00 to 12:30")
        XCTAssertEqual(found?.hasStarted, true, "an item that is running says that it has started")
    }

    func test_anItemStillAheadSaysThatItHasNotStarted() {
        let found = WidgetViews.next(world(), now: Fx.at("2027-03-29 10:45"), filter: nil, daysAhead: 0)
        XCTAssertEqual(found?.hasStarted, false, "the lecture starts at 11:00 and 10:45 is before it")
    }

    func test_anItemThatEndsExactlyNowIsOver() {
        let found = WidgetViews.next(world(), now: Fx.at("2027-03-29 10:30"), filter: nil, daysAhead: 0)
        XCTAssertEqual(found?.item.title, "Vorlesung",
                       "the slot ends at 10:30, so at 10:30 it is behind him")
    }

    func test_anItemThatStartsExactlyNowCountsAsStarted() {
        let found = WidgetViews.next(world(), now: Fx.at("2027-03-29 11:00"), filter: nil, daysAhead: 0)
        XCTAssertEqual(found?.hasStarted, true, "at its own start an item has started")
    }

    func test_theNextItemCarriesTheDayItWasFoundOn() {
        let found = WidgetViews.next(world(), now: Fx.at("2027-03-29 10:45"), filter: nil, daysAhead: 0)
        XCTAssertEqual(found?.dayStart, Fx.at("2027-03-29 00:00"),
                       "the lecture was found on Monday, and the widget needs the day to name it")
    }

    func test_aDayWhoseItemsAreAllOverLooksAtTheFollowingDay() {
        let found = WidgetViews.next(world(), now: Fx.at("2027-03-29 19:00"), filter: nil, daysAhead: 1)
        XCTAssertEqual(found?.item.title, "Fruehzug",
                       "Monday is spent at 19:00, so the early train of Tuesday is next")
        XCTAssertEqual(found?.dayStart, Fx.at("2027-03-30 00:00"), "and it is found on Tuesday")
    }

    func test_nothingIsFoundBeyondTheDaysItMayLookAhead() {
        XCTAssertNil(WidgetViews.next(world(), now: Fx.at("2027-03-29 19:00"), filter: nil, daysAhead: 0),
                     "daysAhead 0 is today only, and Monday has nothing left after 18:40")
    }

    func test_anAllDayItemIsNeverTheNextItem() {
        let found = WidgetViews.next(world(), now: Fx.at("2027-03-29 19:00"), filter: nil, daysAhead: 1)
        XCTAssertNotEqual(found?.item.title, "Geburtstag",
                          "an all-day item has no clock time, so nothing can be next about it")
    }

    func test_anItemOfAHiddenAreaIsNotTheNextItem() {
        let found = WidgetViews.next(world(), now: Fx.at("2027-03-29 19:00"),
                                     filter: uniOnly(), daysAhead: 1)
        XCTAssertNil(found,
                     "the early train is Privat, which this device hides, and Uni has nothing left")
    }

    func test_theNextItemIsTheDayViewsOwnFirstItemThatIsNotOver() {
        let snapshot = world()
        let now = Fx.at("2027-03-29 10:45")
        let expected = dayOf(snapshot, now).timed.first { $0.end > now }
        XCTAssertEqual(WidgetViews.next(snapshot, now: now, filter: nil, daysAhead: 0)?.item, expected,
                       "the widget may not order the day differently from the calendar")
    }



    func test_todayCarriesOnlyTheItemsThatAreNotOverYet() {
        let today = WidgetViews.today(world(), now: Fx.at("2027-03-29 10:45"), filter: nil)
        XCTAssertEqual(today.remaining.map(\.title), ["Vorlesung", "Laufen"],
                       "at 10:45 the 09:00 slot is behind him and the other two are not")
    }

    func test_todayIsEmptyOfItemsAfterTheLastOneEnds() {
        let today = WidgetViews.today(world(), now: Fx.at("2027-03-29 19:00"), filter: nil)
        XCTAssertEqual(today.remaining, [], "after 18:40 Monday has nothing left")
        XCTAssertNil(today.next, "and then the widget names nothing")
    }

    func test_todayCarriesTheDayViewsAllDayItemsDeadlinesLoadAndMarks() {
        let snapshot = world()
        let now = Fx.at("2027-03-29 10:45")
        let day = dayOf(snapshot, now)
        let today = WidgetViews.today(snapshot, now: now, filter: nil)
        XCTAssertEqual(today.allDay, day.allDay, "the all-day items are the day view's")
        XCTAssertEqual(today.deadlines, day.deadlines, "the deadlines are the day view's")
        XCTAssertEqual(today.load, day.load, "the load is the day view's")
        XCTAssertEqual(today.marks, day.marks, "the marks are the day view's")
        XCTAssertEqual(today.dayStart, day.dayStart, "the day is the day view's")
        XCTAssertEqual(today.timeZoneId, day.timeZoneId, "the zone is the day view's")
    }

    func test_todaysNextIsWhatALockScreenSeesThatLooksNoFurtherThanToday() {
        let snapshot = world()
        let now = Fx.at("2027-03-29 10:45")
        XCTAssertEqual(WidgetViews.today(snapshot, now: now, filter: nil).next,
                       WidgetViews.next(snapshot, now: now, filter: nil, daysAhead: 0),
                       "one rule says what is next, and both widgets read it")
    }

    func test_hidingAnAreaTakesItsItemOffTheWidgetButDoesNotMakeTheDayEmptier() {
        let snapshot = world()
        let now = Fx.at("2027-03-29 10:45")
        let all = WidgetViews.today(snapshot, now: now, filter: nil)
        let uni = WidgetViews.today(snapshot, now: now, filter: uniOnly())
        XCTAssertEqual(uni.remaining.map(\.title), ["Vorlesung"], "the run is Privat and is hidden")
        XCTAssertEqual(uni.load.plannedMinutes, all.load.plannedMinutes,
                       "hiding an area does not make the day emptier")
    }

    func test_theForecastOfTodayIsCarriedThrough() {
        let forecast = WeatherForecast(timeZoneId: "Europe/Berlin",
                                       days: [WeatherDay(date: "2027-03-29", symbol: nil, highC: 11,
                                                         lowC: 3, rainProbabilityPercent: 20)])
        let today = WidgetViews.today(world(), now: Fx.at("2027-03-29 10:45"), filter: nil,
                                      weather: forecast)
        XCTAssertEqual(today.weather?.highC, 11, "the widget shows the same forecast the day view shows")
    }

    func test_twoCallsWithTheSameInputGiveTheSameAnswer() {
        let snapshot = world()
        let now = Fx.at("2027-03-29 10:45")
        XCTAssertEqual(WidgetViews.today(snapshot, now: now, filter: nil),
                       WidgetViews.today(snapshot, now: now, filter: nil),
                       "the today widget must answer the same twice -- no UUID and no wall clock inside")
        XCTAssertEqual(WidgetViews.next(snapshot, now: now, filter: nil, daysAhead: 7),
                       WidgetViews.next(snapshot, now: now, filter: nil, daysAhead: 7),
                       "and so must the lock screen")
    }
}
