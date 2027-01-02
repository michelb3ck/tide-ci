import XCTest
@testable import TideCore






final class CalendarViewsTests: XCTestCase {




    private func areas() -> [Area] {
        var privat = Fx.area(51, name: "Privat")
        privat.sourceCalendarIds = ["cal-privat"]
        privat.color = "#AA3355"
        return [Fx.area(), privat]
    }


    private func kinds() -> [Kind] {
        var sport = Fx.kind(52, name: "Sport", area: 51)
        sport.needsTick = false
        sport.isRoutine = true
        return [Fx.kind(), sport]
    }

    private func tasks() -> [TideTask] {
        let study = Fx.task()                                   
        var run = Fx.task(53, title: "Laufen", kind: 52, area: 51)
        run.deadline = nil
        run.deadlineHard = false
        run.durationMin = 40
        var tax = Fx.task(54, title: "Steuer")
        tax.kindId = nil
        tax.areaId = nil
        tax.deadline = Fx.at("2027-03-31 12:00")
        tax.deadlineHard = false
        tax.durationIsEstimate = true
        tax.durationMin = 10
        return [study, run, tax]
    }

    private func uniEvent(_ n: Int, _ title: String, _ start: String, _ end: String) -> ExternalEvent {
        var e = Fx.event(n, title: title, start: start, end: end)
        e.calendarId = "cal-uni"
        return e
    }

    private func slot(_ n: Int, task: Int, _ start: String, _ end: String,
                      state: SlotState = .planned) -> Slot {
        Slot(meta: Fx.meta(n), taskId: Fx.id(task), start: Fx.at(start), end: Fx.at(end),
             ekEventId: nil, state: state, movedBy: nil)
    }



    private func world() -> Snapshot {
        var lecture = Fx.event(4, title: "Vorlesung", start: "2027-03-29 11:00", end: "2027-03-29 12:30")
        lecture.calendarId = "cal-uni"
        var train = Fx.event(5, title: "Fruehzug", start: "2027-03-30 05:30", end: "2027-03-30 06:30")
        train.calendarId = "cal-privat"
        var holiday = Fx.event(6, title: "Feiertag", start: "2027-03-31 00:00", end: "2027-04-01 00:00")
        holiday.calendarId = "cal-privat"
        holiday.isAllDay = true

        return Snapshot(
            timeZoneId: "Europe/Berlin",
            dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
            areas: areas(), kinds: kinds(), tasks: tasks(),
            slots: [slot(100, task: 3, "2027-03-29 09:00", "2027-03-29 10:30"),
                    slot(101, task: 53, "2027-03-29 18:00", "2027-03-29 18:40"),
                    slot(102, task: 3, "2027-03-30 09:00", "2027-03-30 10:00", state: .moved),
                    slot(103, task: 54, "2027-03-31 08:00", "2027-03-31 08:10")],
            events: [lecture, train, holiday],
            repeatRules: [], rules: [], autonomy: [])
    }

    private let monday = Fx.at("2027-03-29 00:00")
    private let tuesday = Fx.at("2027-03-30 00:00")
    private let wednesday = Fx.at("2027-03-31 00:00")


    private let smallScreen = 480.0

    private func titles(_ items: [CalendarItem]) -> [String] { items.map(\.title) }



    func test_A4_1_theMonthTheWeekAndTheDayAgreeForEveryDayOfAMonth() {
        let snapshot = world()
        let month = CalendarViews.month(snapshot, containing: monday, filter: nil)

        var seen = 0
        for week in month.weeks {
            XCTAssertEqual(week.count, 7, "a month grid row is a whole week")
            for cell in week {
                let alone = CalendarViews.day(snapshot, on: cell.dayStart, filter: nil)
                let inWeek = CalendarViews.week(snapshot, containing: cell.dayStart, filter: nil)
                    .days.first { $0.dayStart == cell.dayStart }

                XCTAssertEqual(cell, alone, "the month cell and the day screen disagree on \(cell.dayStart)")
                XCTAssertEqual(inWeek, alone, "the week and the day screen disagree on \(cell.dayStart)")
                seen += 1
            }
        }
        XCTAssertGreaterThanOrEqual(seen, 28, "a month grid covers at least four whole weeks")
    }

    func test_A4_1_theDayViewLayoutHoldsExactlyTheTimedItemsOfTheDayList() {
        let day = CalendarViews.day(world(), on: monday, filter: nil)
        let layout = CalendarViews.layout(day, height: smallScreen)

        XCTAssertEqual(layout.placed.map(\.item), day.timed,
                       "the day view draws the day list's timed items, in its order")
        XCTAssertFalse(day.timed.isEmpty, "the fixture Monday has items")
        XCTAssertTrue(day.allDay.isEmpty, "nothing is all-day on that Monday")
    }

    func test_A4_1_aMonthGridCarriesWholeWeeksStartingOnMonday() {
        let month = CalendarViews.month(world(), containing: Fx.at("2027-03-15 12:00"), filter: nil)
        let calendar = TideCalendar.make(timeZone: Fx.berlin)

        XCTAssertEqual(month.monthStart, Fx.at("2027-03-01 00:00"))
        for week in month.weeks {
            XCTAssertEqual(week.first.map { calendar.component(.weekday, from: $0.dayStart) }, 2,
                           "a row starts on Monday")
        }
        let all = month.weeks.flatMap { $0 }
        XCTAssertEqual(all.first?.dayStart, Fx.at("2027-03-01 00:00"), "March 2027 starts on a Monday")
        XCTAssertTrue(all.contains { $0.dayStart == Fx.at("2027-03-31 00:00") }, "the last day of the month is in the grid")
        XCTAssertEqual(Set(all.map(\.dayStart)).count, all.count, "no day twice")
    }

    func test_itemsAreSortedByStartThenEndThenTitle() {
        let day = CalendarViews.day(world(), on: monday, filter: nil)
        XCTAssertEqual(titles(day.timed), ["Lernen Analysis", "Vorlesung", "Laufen"])

        let starts = day.timed.map(\.start)
        XCTAssertEqual(starts, starts.sorted(), "sorted by start")
    }

    func test_anAllDayEventIsInItsOwnLineAndNotInTheGrid() {
        let day = CalendarViews.day(world(), on: wednesday, filter: nil)

        XCTAssertEqual(titles(day.allDay), ["Feiertag"])
        XCTAssertEqual(titles(day.timed), ["Steuer"], "the all-day event is not drawn in the hours")
        XCTAssertFalse(CalendarViews.layout(day, height: smallScreen).placed.contains { $0.item.title == "Feiertag" })
    }



    func test_aTaskHasABoxAndARoutineHasNone() throws {
        let day = CalendarViews.day(world(), on: monday, filter: nil)
        let study = try XCTUnwrap(day.timed.first { $0.title == "Lernen Analysis" })
        let run = try XCTUnwrap(day.timed.first { $0.title == "Laufen" })
        let lecture = try XCTUnwrap(day.timed.first { $0.title == "Vorlesung" })

        XCTAssertEqual(study.look, .task)
        XCTAssertTrue(study.hasBox, "a task is ticked off")
        XCTAssertEqual(run.look, .routine)
        XCTAssertFalse(run.hasBox, "a routine is not ticked off")
        XCTAssertEqual(lecture.look, .event)
        XCTAssertFalse(lecture.hasBox, "an event of another calendar is not Tide's to tick")
    }

    func test_anItemCarriesTheAreaOfItsTaskAndAnEventTheAreaOfItsCalendar() throws {
        let day = CalendarViews.day(world(), on: monday, filter: nil)
        let study = try XCTUnwrap(day.timed.first { $0.title == "Lernen Analysis" })
        let lecture = try XCTUnwrap(day.timed.first { $0.title == "Vorlesung" })
        let run = try XCTUnwrap(day.timed.first { $0.title == "Laufen" })

        XCTAssertEqual(study.areaId, Fx.id(1))
        XCTAssertEqual(lecture.areaId, Fx.id(1), "cal-uni belongs to the area Uni")
        XCTAssertEqual(run.areaId, Fx.id(51))
    }

    func test_anEstimateIsMarkedAndAGivenDurationIsNot() throws {
        let study = try XCTUnwrap(CalendarViews.day(world(), on: monday, filter: nil)
            .timed.first { $0.title == "Lernen Analysis" })
        let tax = try XCTUnwrap(CalendarViews.day(world(), on: wednesday, filter: nil)
            .timed.first { $0.title == "Steuer" })

        XCTAssertFalse(study.isEstimate, "the fixture task carries a duration the user gave")
        XCTAssertTrue(tax.isEstimate, "this one is the app's guess")
    }

    func test_aMovedSlotIsNeitherDrawnNorCounted() {
        let day = CalendarViews.day(world(), on: tuesday, filter: nil)

        XCTAssertFalse(titles(day.timed).contains("Lernen Analysis"),
                       "a slot that was moved away is somewhere else now")
        XCTAssertEqual(titles(day.timed), ["Fruehzug"])
    }

    func test_aMissedOrDoneSlotStillCostsTheDayItsTime() {
        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-29 09:00", "2027-03-29 10:30", state: .missed),
                          slot(101, task: 53, "2027-03-29 18:00", "2027-03-29 18:40", state: .done)]
        let day = CalendarViews.day(snapshot, on: monday, filter: nil)

        XCTAssertEqual(titles(day.timed), ["Lernen Analysis", "Vorlesung", "Laufen"],
                       "the time was blocked, whether the work happened or not")
    }



    func test_A4_4_theLoadIsPlannedOverAvailableAndFreeIsTheRest() {
        let day = CalendarViews.day(world(), on: monday, filter: nil)
        let load = day.load


        XCTAssertEqual(load.plannedMinutes, 90 + 90 + 40)
        XCTAssertEqual(load.availableMinutes, load.plannedMinutes + load.freeMinutes,
                       "available is the day's workable time: what is planned plus what is free")
        XCTAssertEqual(load.freeMinutes, max(0, load.availableMinutes - load.plannedMinutes),
                       "free is the rest, and never below zero")
        XCTAssertEqual(load.fraction,
                       Double(load.plannedMinutes) / Double(load.availableMinutes), accuracy: 0.0001)


        XCTAssertEqual(load.availableMinutes, 16 * 60)
    }

    func test_A4_4_anEmptyDayHasLoadZeroAndNoDivisionByZero() {
        var snapshot = world()
        snapshot.slots = []
        snapshot.events = []
        let load = CalendarViews.day(snapshot, on: monday, filter: nil).load

        XCTAssertEqual(load.plannedMinutes, 0)
        XCTAssertEqual(load.fraction, 0, accuracy: 0.0001)
        XCTAssertEqual(load.availableMinutes, 16 * 60, "awake from 07:00 to 23:00")
        XCTAssertEqual(load.freeMinutes, load.availableMinutes)

        var asleep = snapshot
        asleep.dayLimits = DayLimits(wakeMinute: 8 * 60, sleepMinute: 8 * 60)
        let none = CalendarViews.day(asleep, on: monday, filter: nil).load
        XCTAssertEqual(none.availableMinutes, 0)
        XCTAssertEqual(none.fraction, 0, accuracy: 0.0001, "a day with no workable minute is not a crash")
    }

    func test_A4_4_twoItemsThatOverlapAreCountedOnce() {
        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-29 09:00", "2027-03-29 10:30")]
        snapshot.events = [uniEvent(4, "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:00")]
        let load = CalendarViews.day(snapshot, on: monday, filter: nil).load

        XCTAssertEqual(load.plannedMinutes, 120, "09:00-11:00 is two hours, not two and a half")
    }

    func test_A4_4_aFullDayDrawsAFullBarAndNotABrokenOne() {
        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-29 06:00", "2027-03-30 00:00")]
        snapshot.events = []
        let load = CalendarViews.day(snapshot, on: monday, filter: nil).load

        XCTAssertEqual(load.plannedMinutes, 18 * 60, "06:00 to midnight, clipped to the day")
        XCTAssertEqual(load.fraction, 1.0, accuracy: 0.0001, "the bar is full, not broken")
        XCTAssertLessThanOrEqual(load.fraction, 1.0, "and never above full")
        XCTAssertEqual(load.freeMinutes, 0)
    }







    func test_A4_3_theOpeningWindowFillsTheSmallestIPhoneWithoutScrolling() {
        let day = CalendarViews.day(world(), on: monday, filter: nil)
        let layout = CalendarViews.layout(day, height: smallScreen)

        XCTAssertEqual(layout.firstHour, 0, "the canvas begins at midnight")
        XCTAssertEqual(layout.lastHour, 24)
        XCTAssertEqual(layout.openFirstHour, 7, "and it opens at 7")
        XCTAssertGreaterThan(layout.hourHeight, 0)
        XCTAssertEqual(layout.hourHeight, smallScreen / 17.0, accuracy: 0.001,
                       "an hour is the screen divided by the 17 hours of the opening window")
        XCTAssertEqual(layout.openOffset, 7 * layout.hourHeight, accuracy: 0.001,
                       "the view opens scrolled to the 7 o'clock line")
        XCTAssertEqual(layout.totalHeight, 24 * layout.hourHeight, accuracy: 0.001,
                       "the canvas is a whole day")
        XCTAssertEqual(layout.totalHeight - layout.openOffset, smallScreen, accuracy: 0.001,
                       "7 to 24 o'clock is exactly one screen: A4.3's promise, unchanged")
        XCTAssertEqual(layout.placed.count, day.timed.count, "every item of the day is drawn")
        for placed in layout.placed {
            XCTAssertGreaterThanOrEqual(placed.top, 0)
            XCTAssertLessThanOrEqual(placed.top, layout.totalHeight)
        }
    }

    func test_A4_3_aShortItemIsDrawnAtLeastAsHighAsTheMinimum() throws {
        let day = CalendarViews.day(world(), on: wednesday, filter: nil)
        let layout = CalendarViews.layout(day, height: smallScreen, minItemHeight: 22)
        let tax = try XCTUnwrap(layout.placed.first { $0.item.title == "Steuer" })

        XCTAssertEqual(tax.item.end.timeIntervalSince(tax.item.start), 600, "ten minutes")
        XCTAssertLessThan(layout.hourHeight / 6, 22, "ten minutes are naturally smaller than the minimum")
        XCTAssertEqual(tax.height, 22, accuracy: 0.001, "and are still drawn readably")
        XCTAssertEqual(tax.top, layout.hourHeight * 8, accuracy: 0.001,
                       "08:00 is eight hours below midnight: a minimum height moves nothing")
    }


















    func test_aLateItemIsDrawnAtItsOwnHourAndTheClampHoldsItInsideTheCanvas() throws {
        let layout = CalendarViews.layout(CalendarViews.day(world(), on: monday, filter: nil),
                                          height: smallScreen)
        let run = try XCTUnwrap(layout.placed.first { $0.item.title == "Laufen" })
        XCTAssertEqual(run.top, layout.hourHeight * 18, accuracy: 0.001,
                       "18:00 is eighteen hours below midnight")
        XCTAssertGreaterThan(run.top, smallScreen - run.height,
                             "and it stands below the screen's own bottom, which is the whole "
                             + "point of a canvas: a clamp against the screen would have pulled "
                             + "it up to \(smallScreen - run.height)")



        var late = world()
        late.slots.append(slot(104, task: 53, "2027-03-29 23:50", "2027-03-29 23:59"))
        let withLate = CalendarViews.layout(CalendarViews.day(late, on: monday, filter: nil),
                                            height: smallScreen)
        let last = try XCTUnwrap(withLate.placed.max { $0.top < $1.top })
        XCTAssertGreaterThan(last.top, smallScreen,
                             "the last item of the day is not even on the first screen")
        XCTAssertEqual(last.top + last.height, withLate.totalHeight, accuracy: 0.001,
                       "the clamp holds the last item inside the canvas, and the canvas is the "
                       + "whole day -- not the screen")
    }

    func test_A4_3_aLongItemKeepsItsRealHeight() throws {
        let day = CalendarViews.day(world(), on: monday, filter: nil)
        let layout = CalendarViews.layout(day, height: smallScreen)
        let study = try XCTUnwrap(layout.placed.first { $0.item.title == "Lernen Analysis" })

        XCTAssertEqual(study.height, layout.hourHeight * 1.5, accuracy: 0.001, "90 minutes")
        XCTAssertEqual(study.top, layout.hourHeight * 9, accuracy: 0.001, "09:00 against midnight")
    }







    func test_anItemBeforeSevenKeepsTheHourScaleAndSitsAboveTheOpeningWindow() throws {
        let plain = CalendarViews.layout(CalendarViews.day(world(), on: monday, filter: nil),
                                         height: smallScreen)
        let day = CalendarViews.day(world(), on: tuesday, filter: nil)
        let layout = CalendarViews.layout(day, height: smallScreen)

        XCTAssertEqual(layout.firstHour, 0, "the 05:30 train pulls nothing: the canvas is the whole day")
        XCTAssertEqual(layout.lastHour, 24)
        XCTAssertEqual(layout.hourHeight, plain.hourHeight, accuracy: 0.001,
                       "the hour scale is the same as on a day without an early item")
        XCTAssertEqual(layout.hourHeight, smallScreen / 17.0, accuracy: 0.001)
        XCTAssertGreaterThan(layout.totalHeight, smallScreen,
                             "the canvas is taller than the screen, which is what scrolling is for")
        let train = try XCTUnwrap(layout.placed.first { $0.item.title == "Fruehzug" })
        XCTAssertEqual(train.top, layout.hourHeight * 5.5, accuracy: 0.001, "05:30 measured from midnight")
        XCTAssertLessThan(train.top, layout.openOffset,
                          "and it lies above the opening window, so it is reached by scrolling up")
    }

    func test_theCanvasIsAWholeDayWhateverTheDayHolds() {

        let plain = CalendarViews.layout(CalendarViews.day(world(), on: monday, filter: nil),
                                         height: smallScreen)
        for date in [monday, tuesday, wednesday] {
            let layout = CalendarViews.layout(CalendarViews.day(world(), on: date, filter: nil),
                                              height: smallScreen)
            XCTAssertEqual(layout.firstHour, 0, "\(date)")
            XCTAssertEqual(layout.lastHour, 24, "\(date)")
            XCTAssertEqual(layout.openFirstHour, 7, "\(date)")
            XCTAssertEqual(layout.hourHeight, plain.hourHeight, accuracy: 0.001, "\(date)")
            XCTAssertEqual(layout.totalHeight, 24 * plain.hourHeight, accuracy: 0.001, "\(date)")
            XCTAssertEqual(layout.openOffset, 7 * plain.hourHeight, accuracy: 0.001, "\(date)")
        }
    }

    func test_anItemAtThreeInTheMorningIsPlacedOnTheCanvasAndNotClampedToItsTop() throws {


        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-29 03:00", "2027-03-29 04:00")]
        snapshot.events = []
        let layout = CalendarViews.layout(CalendarViews.day(snapshot, on: monday, filter: nil),
                                          height: smallScreen)
        let early = try XCTUnwrap(layout.placed.first)

        XCTAssertEqual(early.top, layout.hourHeight * 3, accuracy: 0.001, "03:00 measured from midnight")
        XCTAssertGreaterThan(early.top, 0, "and not clamped to the top of the grid")
        XCTAssertEqual(early.height, layout.hourHeight, accuracy: 0.001, "one hour")
        XCTAssertLessThan(early.top + early.height, layout.openOffset,
                          "the whole item lies above the opening window")
    }

    func test_overlappingItemsShareTheWidthInColumns() {
        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-29 09:00", "2027-03-29 10:30")]
        snapshot.events = [uniEvent(4, "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:00")]
        let day = CalendarViews.day(snapshot, on: monday, filter: nil)
        let layout = CalendarViews.layout(day, height: smallScreen)

        XCTAssertEqual(layout.placed.count, 2)
        XCTAssertEqual(layout.placed.map(\.columns), [2, 2], "two items that overlap share the width")
        XCTAssertEqual(layout.placed.map(\.column), [0, 1], "in start order")
    }

    func test_twoItemsThatOnlyTouchDoNotShareTheWidth() {
        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-29 09:00", "2027-03-29 10:00")]
        snapshot.events = [uniEvent(4, "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:00")]
        let layout = CalendarViews.layout(CalendarViews.day(snapshot, on: monday, filter: nil),
                                          height: smallScreen)

        XCTAssertEqual(layout.placed.map(\.columns), [1, 1], "one ends where the next begins")
    }



    func test_theMarksCountTheDeadlinesAndSeeAHardOne() {
        let snapshot = world()
        let lastOfMarch = CalendarViews.day(snapshot, on: wednesday, filter: nil)

        XCTAssertEqual(lastOfMarch.marks.deadlineCount, 2, "the study task (hard) and the tax (soft)")
        XCTAssertTrue(lastOfMarch.marks.hasHardDeadline)
        XCTAssertFalse(lastOfMarch.marks.hasBirthday, "contacts are package 5.3")

        let quietDay = CalendarViews.day(snapshot, on: monday, filter: nil)
        XCTAssertEqual(quietDay.marks.deadlineCount, 0)
        XCTAssertFalse(quietDay.marks.hasHardDeadline)
    }

    func test_aDoneTaskIsNoLongerADeadlineOfItsDay() {
        var snapshot = world()
        snapshot.tasks = snapshot.tasks.map { task in
            var t = task
            if t.meta.id == Fx.id(3) { t.status = .done }
            return t
        }
        let day = CalendarViews.day(snapshot, on: wednesday, filter: nil)

        XCTAssertEqual(day.marks.deadlineCount, 1, "a task that is done owes nothing any more")
        XCTAssertFalse(day.marks.hasHardDeadline)
    }



    func test_A4_5_aHiddenAreaIsGoneFromEveryViewButTheDayKeepsItsLoad() throws {
        let snapshot = world()
        let hidePrivat = AreaFilter(choices: [Fx.id(51): false])

        let day = CalendarViews.day(snapshot, on: monday, filter: hidePrivat)
        XCTAssertEqual(titles(day.timed), ["Lernen Analysis", "Vorlesung"], "the routine of Privat is gone")

        let inMonth = try XCTUnwrap(CalendarViews.month(snapshot, containing: monday, filter: hidePrivat)
            .weeks.flatMap { $0 }.first { $0.dayStart == monday })
        let inWeek = try XCTUnwrap(CalendarViews.week(snapshot, containing: monday, filter: hidePrivat)
            .days.first { $0.dayStart == monday })
        XCTAssertEqual(inMonth, day, "the month cell hides the same items")
        XCTAssertEqual(inWeek, day, "and so does the week")

        let unfiltered = CalendarViews.day(snapshot, on: monday, filter: nil)
        XCTAssertEqual(day.load, unfiltered.load,
                       "looking away does not make the day emptier: the load is the whole day's")
    }

    func test_A4_5_aHiddenAreaTakesItsEventsAndItsDeadlinesToo() {
        let snapshot = world()
        let hideUni = AreaFilter(choices: [Fx.id(1): false])

        let monday = CalendarViews.day(snapshot, on: self.monday, filter: hideUni)
        XCTAssertEqual(titles(monday.timed), ["Laufen"], "the Uni slot and the Uni calendar's lecture are gone")

        let wednesday = CalendarViews.day(snapshot, on: self.wednesday, filter: hideUni)
        XCTAssertEqual(wednesday.marks.deadlineCount, 1, "the hidden area's deadline is hidden as well")
        XCTAssertFalse(wednesday.marks.hasHardDeadline)
    }



    func test_theDayBoundaryIsTheSnapshotsTimeZoneAndSurvivesTheClockChange() {
        var snapshot = world()

        snapshot.slots = [slot(100, task: 3, "2027-03-28 09:00", "2027-03-28 10:30")]
        snapshot.events = []
        let day = CalendarViews.day(snapshot, on: Fx.at("2027-03-28 12:00"), filter: nil)

        XCTAssertEqual(day.dayStart, Fx.at("2027-03-28 00:00"))
        XCTAssertEqual(titles(day.timed), ["Lernen Analysis"])
        XCTAssertEqual(day.load.availableMinutes, day.load.plannedMinutes + day.load.freeMinutes,
                       "the three numbers agree on a 23-hour day too")
    }

    func test_anItemThatRunsOverMidnightShowsOnBothDays() {
        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-29 23:00", "2027-03-30 01:00")]
        snapshot.events = []

        let first = CalendarViews.day(snapshot, on: monday, filter: nil)
        let second = CalendarViews.day(snapshot, on: tuesday, filter: nil)

        XCTAssertEqual(titles(first.timed), ["Lernen Analysis"])
        XCTAssertEqual(titles(second.timed), ["Lernen Analysis"],
                       "a night shift belongs to both days it touches")
        XCTAssertEqual(first.timed.first?.start, Fx.at("2027-03-29 23:00"),
                       "the item keeps its real times; clipping is the layout's job")
    }



    func test_r1_aMonthThatEndsOnASundayHasNoEmptyExtraWeek() {
        let month = CalendarViews.month(world(), containing: Fx.at("2027-02-15 12:00"), filter: nil)

        XCTAssertEqual(month.weeks.count, 4, "February 2027 is four whole weeks and no more")
        XCTAssertEqual(month.weeks.first?.first?.dayStart, Fx.at("2027-02-01 00:00"))
        XCTAssertEqual(month.weeks.last?.last?.dayStart, Fx.at("2027-02-28 00:00"))
    }

    func test_r1_aDeletedSlotIsNeitherDrawnNorCounted() {
        var snapshot = world()
        var dead = slot(100, task: 3, "2027-03-29 09:00", "2027-03-29 10:30")
        dead.meta.deleted = true
        snapshot.slots = [dead]
        snapshot.events = []
        let day = CalendarViews.day(snapshot, on: monday, filter: nil)

        XCTAssertTrue(day.timed.isEmpty, "a tombstone is not an appointment")
        XCTAssertEqual(day.load.plannedMinutes, 0)
        XCTAssertEqual(day.load.availableMinutes, 16 * 60,
                       "the free-window rule already skips it, so counting it here made the day longer")
        XCTAssertEqual(day.load.fraction, 0, accuracy: 0.0001)
    }

    func test_r1_aDeletedTaskIsNoDeadlineAndItsSlotIsNotDrawn() {
        var snapshot = world()
        snapshot.tasks = snapshot.tasks.map { task in
            var task = task
            if task.meta.id == Fx.id(3) { task.meta.deleted = true }
            return task
        }

        let mon = CalendarViews.day(snapshot, on: monday, filter: nil)
        XCTAssertFalse(titles(mon.timed).contains("Lernen Analysis"), "a deleted task has no appointments")

        let wed = CalendarViews.day(snapshot, on: wednesday, filter: nil)
        XCTAssertEqual(wed.marks.deadlineCount, 1, "only Steuer is left")
        XCTAssertFalse(wed.marks.hasHardDeadline, "the hard deadline belonged to the deleted task")
    }

    func test_r1_anEmptyOrInvertedIntervalIsNotAnItem() {
        var snapshot = world()
        snapshot.slots = []
        snapshot.events = [uniEvent(7, "Nichts", "2027-03-29 12:00", "2027-03-29 12:00"),
                           uniEvent(8, "Rueckwaerts", "2027-03-29 13:00", "2027-03-29 12:00")]
        let day = CalendarViews.day(snapshot, on: monday, filter: nil)

        XCTAssertTrue(day.timed.isEmpty, "an interval that holds no minute overlaps no day")
    }

    func test_r1_aSlotThatIsAlsoAnEventInTheTideCalendarIsOneItem() throws {
        var snapshot = world()
        var planned = slot(100, task: 3, "2027-03-29 09:00", "2027-03-29 10:30")
        planned.ekEventId = "tide-100"
        var copy = uniEvent(9, "Lernen Analysis", "2027-03-29 09:00", "2027-03-29 10:30")
        copy.ekEventId = "tide-100"
        snapshot.slots = [planned]
        snapshot.events = [copy]
        let day = CalendarViews.day(snapshot, on: monday, filter: nil)

        XCTAssertEqual(titles(day.timed), ["Lernen Analysis"], "the app writes its own slots into a calendar")
        let source = try XCTUnwrap(day.timed.first?.source)
        if case .event = source { XCTFail("the slot is the item, its calendar copy is not a second one") }
    }

    func test_r1_theDayCarriesItsDeadlinesByNameAndNotOnlyACount() {
        let wed = CalendarViews.day(world(), on: wednesday, filter: nil)

        XCTAssertEqual(wed.deadlines.map(\.title), ["Steuer", "Lernen Analysis"], "by time: 12:00 before 18:00")
        XCTAssertEqual(wed.deadlines.map(\.isHard), [false, true])
        XCTAssertEqual(wed.deadlines.count, wed.marks.deadlineCount, "the count is the list's length")
    }

    func test_r1_aHiddenAreaTakesItsDeadlineEntryToo() {
        let hideUni = AreaFilter(choices: [Fx.id(1): false])
        let wed = CalendarViews.day(world(), on: wednesday, filter: hideUni)

        XCTAssertEqual(wed.deadlines.map(\.title), ["Steuer"], "the Uni deadline is hidden with its area")
    }

    func test_r1_theLayoutFollowsTheWallClockOnAClockChangeDay() throws {
        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-28 09:00", "2027-03-28 10:30")]
        snapshot.events = []
        let day = CalendarViews.day(snapshot, on: Fx.at("2027-03-28 00:00"), filter: nil)
        let layout = CalendarViews.layout(day, height: smallScreen)

        XCTAssertEqual(layout.firstHour, 0, "the canvas is the whole day, whatever the day is long")
        let study = try XCTUnwrap(layout.placed.first)



        XCTAssertEqual(study.top, layout.hourHeight * 9, accuracy: 0.001, "09:00 against midnight")
        XCTAssertEqual(study.height, layout.hourHeight * 1.5, accuracy: 0.001, "and 90 minutes high")
    }

    func test_r1_twoShortItemsBackToBackDoNotCoverEachOther() throws {
        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-29 08:00", "2027-03-29 08:10"),
                          slot(101, task: 53, "2027-03-29 08:10", "2027-03-29 08:20")]
        snapshot.events = []
        let layout = CalendarViews.layout(CalendarViews.day(snapshot, on: monday, filter: nil),
                                          height: smallScreen, minItemHeight: 22)

        XCTAssertEqual(layout.placed.count, 2)
        let first = try XCTUnwrap(layout.placed.first), second = try XCTUnwrap(layout.placed.last)
        XCTAssertLessThan(second.top, first.top + first.height,
                          "ten minutes are smaller than the minimum height, so the two rectangles meet")
        XCTAssertNotEqual(first.column, second.column, "and then they have to stand side by side")
        XCTAssertEqual(layout.placed.map(\.columns), [2, 2])
    }

    func test_r1_aShortItemAtTheEndOfTheDayStaysInsideTheGrid() throws {
        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-29 23:50", "2027-03-30 00:00")]
        snapshot.events = []
        let layout = CalendarViews.layout(CalendarViews.day(snapshot, on: monday, filter: nil),
                                          height: smallScreen, minItemHeight: 22)
        let placed = try XCTUnwrap(layout.placed.first)

        XCTAssertLessThanOrEqual(placed.top + placed.height, layout.totalHeight + 0.001,
                                 "the last ten minutes of the day are drawn inside the grid, not below it")
    }

    func test_r1_itemsThatOnlyChainThroughALongBlockShareTwoColumns() {
        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-29 09:30", "2027-03-29 10:00"),
                          slot(101, task: 53, "2027-03-29 10:30", "2027-03-29 11:00")]
        snapshot.events = [uniEvent(4, "Arbeit", "2027-03-29 09:00", "2027-03-29 12:00")]
        let layout = CalendarViews.layout(CalendarViews.day(snapshot, on: monday, filter: nil),
                                          height: smallScreen)

        XCTAssertEqual(Set(layout.placed.map(\.columns)), [2],
                       "two tasks inside one block are two columns, not three: they do not overlap each other")
    }

    func test_r1_aDoneOrMissedSlotDoesNotMakeTheDayLongerThanItIs() {
        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-29 09:00", "2027-03-29 10:30", state: .missed),
                          slot(101, task: 53, "2027-03-29 18:00", "2027-03-29 18:40", state: .done)]
        snapshot.events = []
        let load = CalendarViews.day(snapshot, on: monday, filter: nil).load

        XCTAssertEqual(load.plannedMinutes, 130, "the time was blocked, whether the work happened or not")
        XCTAssertEqual(load.availableMinutes, 16 * 60,
                       "a day whose work is over is not longer than a day whose work is still to come")
        XCTAssertEqual(load.freeMinutes, 16 * 60 - 130, "and the free time is the rest of it")
    }









    private func forecast() -> WeatherForecast {
        WeatherForecast(timeZoneId: "Europe/Berlin", days: [
            WeatherDay(date: "2027-03-28", symbol: .fog, highC: 7.0, lowC: 1.0, rainProbabilityPercent: 10),
            WeatherDay(date: "2027-03-29", symbol: .rain, highC: 11.5, lowC: 4.0, rainProbabilityPercent: 80),
            WeatherDay(date: "2027-03-30", symbol: .clear, highC: 14.0, lowC: 5.5, rainProbabilityPercent: 0)
        ])
    }

    func test_aForecastHandedInFillsEveryDayItCoversAndNoOther() {
        let snapshot = world()
        let f = forecast()

        let monday = CalendarViews.day(snapshot, on: self.monday, filter: nil, weather: f)
        XCTAssertEqual(monday.weather?.symbol, .rain)
        XCTAssertEqual(monday.weather?.highC, 11.5)
        XCTAssertEqual(monday.weather?.lowC, 4.0)
        XCTAssertEqual(CalendarViews.day(snapshot, on: tuesday, filter: nil, weather: f).weather?.symbol, .clear)
        XCTAssertNil(CalendarViews.day(snapshot, on: wednesday, filter: nil, weather: f).weather,
                     "a day the forecast does not reach is nothing, never an empty WeatherDay")
    }

    func test_withoutAForecastNoDayHasWeather() {
        let snapshot = world()

        XCTAssertNil(CalendarViews.day(snapshot, on: monday, filter: nil).weather,
                     "the argument has a default, so every caller that knows nothing of weather keeps working")
        XCTAssertTrue(CalendarViews.week(snapshot, containing: monday, filter: nil).days.allSatisfy { $0.weather == nil })
        XCTAssertTrue(CalendarViews.month(snapshot, containing: monday, filter: nil)
            .weeks.flatMap { $0 }.allSatisfy { $0.weather == nil })
    }



    func test_theMonthTheWeekAndTheDayCarryTheSameWeatherForTheSameDay() {
        let snapshot = world()
        let f = forecast()

        let day = CalendarViews.day(snapshot, on: monday, filter: nil, weather: f)
        let week = CalendarViews.week(snapshot, containing: monday, filter: nil, weather: f)
        let month = CalendarViews.month(snapshot, containing: monday, filter: nil, weather: f)
        let inWeek = week.days.first { $0.dayStart == day.dayStart }
        let inMonth = month.weeks.flatMap { $0 }.first { $0.dayStart == day.dayStart }

        XCTAssertEqual(inWeek?.weather, day.weather)
        XCTAssertEqual(inMonth?.weather, day.weather)
        XCTAssertNotNil(day.weather, "and it is not nil three times over")
        XCTAssertEqual(week.days.filter { $0.weather != nil }.count, 2,
                       "the week holds Monday and Tuesday of the forecast and no third day")
    }




    func test_theWeatherDayIsTheLocalDayEvenWhenItsUTCDateIsTheDayBefore() {
        let snapshot = world()

        let day = CalendarViews.day(snapshot, on: Fx.at("2027-03-28 00:30"), filter: nil, weather: forecast())

        XCTAssertEqual(day.dayStart, Fx.at("2027-03-28 00:00"))
        XCTAssertEqual(day.weather?.symbol, .fog, "the 28th's weather, not the 27th's")
        XCTAssertEqual(day.weather?.highC, 7.0)
    }



    func test_theWeatherChangesNothingElseAboutTheDay() {
        let snapshot = world()
        let bare = CalendarViews.day(snapshot, on: monday, filter: nil)
        let withWeather = CalendarViews.day(snapshot, on: monday, filter: nil, weather: forecast())

        XCTAssertEqual(withWeather.load, bare.load)
        XCTAssertEqual(withWeather.marks, bare.marks)
        XCTAssertEqual(withWeather.deadlines, bare.deadlines)
        XCTAssertEqual(withWeather.timed, bare.timed)
        XCTAssertEqual(withWeather.allDay, bare.allDay)
    }





    func test_aDroppedTasksSlotIsOnNoDayAndInNoLoad() {
        var snapshot = world()
        var dropped = Fx.task(55, title: "Verworfen", kind: 2, area: 1)
        dropped.status = .dropped
        snapshot.tasks.append(dropped)
        snapshot.slots.append(slot(104, task: 55, "2027-03-29 14:00", "2027-03-29 15:00"))

        let day = CalendarViews.day(snapshot, on: monday, filter: nil)

        XCTAssertFalse(titles(day.timed).contains("Verworfen"), "a dropped task stands on no day")
        XCTAssertEqual(day.load.plannedMinutes,
                       CalendarViews.day(world(), on: monday, filter: nil).load.plannedMinutes,
                       "and its hour makes no part of the day planned")



        XCTAssertEqual(day.load.freeMinutes, day.load.availableMinutes - day.load.plannedMinutes)
    }




    func test_aDeletedAreaGivesAnEventNoColour() throws {
        var snapshot = world()
        var dead = Fx.area(52, name: "Alt")
        dead.sourceCalendarIds = ["cal-alt"]
        dead.meta.deleted = true
        snapshot.areas.append(dead)
        var orphan = Fx.event(7, title: "Altlast", start: "2027-03-29 16:00", end: "2027-03-29 17:00")
        orphan.calendarId = "cal-alt"
        snapshot.events.append(orphan)

        let day = CalendarViews.day(snapshot, on: monday, filter: nil)

        let item = try XCTUnwrap(day.timed.first { $0.title == "Altlast" },
                                 "the event itself is still drawn")
        XCTAssertNil(item.areaId)
    }




    func test_twoItemsThatAgreeOnEverythingAreOrderedByTheirSource() {
        var first = Fx.event(8, title: "Gleich", start: "2027-03-29 16:00", end: "2027-03-29 17:00")
        first.calendarId = "cal-uni"
        var second = Fx.event(9, title: "Gleich", start: "2027-03-29 16:00", end: "2027-03-29 17:00")
        second.calendarId = "cal-uni"

        for events in [[first, second], [second, first]] {
            var snapshot = world()
            snapshot.events.append(contentsOf: events)

            let day = CalendarViews.day(snapshot, on: monday, filter: nil)

            XCTAssertEqual(day.timed.filter { $0.title == "Gleich" }.map(\.source),
                           [.event("ek-8"), .event("ek-9")],
                           "the smaller source key first, whichever record came first")
        }
    }
}
