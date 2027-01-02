import XCTest



#if canImport(UIKit)
import UIKit
#endif




















final class CalendarTests: XCTestCase {



    private let deadlineTask = "Kalenderfrist"
    private let deadlineKind = "Arzt/Termin"
    private let deadlineArea = "Privat"






    private func key(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    private func dayNumber(_ date: Date) -> String {
        String(Calendar.current.component(.day, from: date))
    }



    private func otherDayOfThisMonth(_ today: Date) -> Date {
        let cal = Calendar.current
        let next = cal.date(byAdding: .day, value: 1, to: today) ?? today
        if cal.component(.month, from: next) == cal.component(.month, from: today) { return next }
        return cal.date(byAdding: .day, value: -1, to: today) ?? today
    }









    private func otherDayOfThisWeek(_ today: Date) -> Date {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .current
        let isLastDayOfWeek = cal.component(.weekday, from: today) == 1      
        let step = isLastDayOfWeek ? -1 : 1
        return cal.date(byAdding: .day, value: step, to: today) ?? today
    }



    private func monthName(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.timeZone = .current
        f.dateFormat = "LLLL yyyy"
        return f.string(from: date)
    }


    private func dayName(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.timeZone = .current
        f.dateFormat = "EEEE, d. MMMM yyyy"
        return f.string(from: date)
    }



    private func monthsOn(_ date: Date, _ months: Int) -> Date {
        var cal = Calendar.current
        cal.timeZone = .current
        return cal.date(byAdding: .month, value: months, to: date) ?? date
    }

    private func daysOn(_ date: Date, _ days: Int) -> Date {
        var cal = Calendar.current
        cal.timeZone = .current
        return cal.date(byAdding: .day, value: days, to: date) ?? date
    }




    private func startOfThisMonth(_ date: Date) -> Date {
        var cal = Calendar.current
        cal.timeZone = .current
        return cal.dateInterval(of: .month, for: date)?.start ?? date
    }

    private func endOfThisMonth(_ date: Date) -> Date {
        var cal = Calendar.current
        cal.timeZone = .current
        guard let interval = cal.dateInterval(of: .month, for: date) else { return date }
        return cal.date(byAdding: .day, value: -1, to: interval.end) ?? date
    }









    private func monthIsWholeWeeks(_ date: Date) -> Bool {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .current
        guard let interval = cal.dateInterval(of: .month, for: date) else { return false }
        let days = cal.dateComponents([.day], from: interval.start, to: interval.end).day ?? 0
        return cal.component(.weekday, from: interval.start) == 2 && days % 7 == 0
    }






    private func openCalendar(_ app: XCUIApplication) {




        if XCUIDevice.shared.orientation != .portrait {
            XCUIDevice.shared.orientation = .portrait
        }
        XCTAssertTrue(barEntry(app, "Kalender").waitForExistence(timeout: 20), "the app did not start")
        barEntry(app, "Kalender").tap()


        XCTAssertTrue(anyElement(app, "calendar.month").waitForExistence(timeout: 5),
                      "the Kalender tab shows no month grid")
    }

    private func anyElement(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func dayCell(_ app: XCUIApplication, _ date: Date) -> XCUIElement {
        hittable(app.buttons.matching(identifier: "calendar.day.\(key(date))"))
    }










    private func weekDay(_ app: XCUIApplication, _ date: Date) -> XCUIElement {
        let query = app.descendants(matching: .any).matching(identifier: "week.day.\(key(date))")
        if query.firstMatch.waitForExistence(timeout: 5) { return query.firstMatch }
        return scrolled(app, query)
    }




    private func dayListRowQuery(_ app: XCUIApplication, _ title: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title))
    }


    private func firstNumber(_ text: String) -> Int? {
        let digits = text.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits)
    }





    private func markCount(_ app: XCUIApplication, _ date: Date) -> Int {
        let marks = app.descendants(matching: .any)
            .matching(identifier: "calendar.day.\(key(date)).marks").firstMatch
        guard marks.exists else { return 0 }
        return firstNumber(marks.label) ?? 0
    }















    private func switchTo(_ app: XCUIApplication, _ word: String) {
        XCTAssertTrue(anyElement(app, "calendar.mode").exists,
                      "the Kalender tab has no Monat/Woche switch")
        let byWord = app.buttons.matching(NSPredicate(format: "label == %@", word))
        var segment = hittable(byWord)
        if !segment.waitForExistence(timeout: 2) {
            hittable(app.buttons.matching(identifier: "calendar.mode")).tap()
            segment = hittable(byWord)
            if !segment.waitForExistence(timeout: 2) {

                segment = hittable(app.descendants(matching: .any)
                    .matching(NSPredicate(format: "label == %@", word)))
            }
        }
        XCTAssertTrue(segment.waitForExistence(timeout: 5), "the switch has no \"\(word)\"")
        segment.tap()
    }


    private func setAppearance(_ app: XCUIApplication, _ word: String) {
        barEntry(app, "Mehr").tap()
        XCTAssertTrue(anyElement(app, "appearance.picker").waitForExistence(timeout: 5),
                      "no appearance picker under \"Mehr\"")
        XCTAssertTrue(app.buttons[word].waitForExistence(timeout: 5), "the picker has no \"\(word)\"")
        app.buttons[word].tap()
        openCalendar(app)
    }
















    private func makeTaskWithADeadline(_ app: XCUIApplication) -> Date {
        openTasks(app)
        removeTaskLeftovers(app, named: deadlineTask)
        hittable(app.buttons.matching(identifier: "tasks.add")).tap()
        replaceText(app, "task.title", with: deadlineTask)
        chooseKind(app, deadlineKind)


        XCTAssertTrue(hittable(app.buttons.matching(identifier: "task.area")).label.contains(deadlineArea),
                      "the task did not land in \"\(deadlineArea)\": "
                      + hittable(app.buttons.matching(identifier: "task.area")).label)
        XCTAssertTrue(flip(app, app.switches.matching(identifier: "task.deadline.on")),
                      "the switch that gives a task a deadline did not move")

        XCTAssertTrue(scrolled(app, app.datePickers.matching(identifier: "task.deadline"))
                        .waitForExistence(timeout: 5),
                      "the deadline switch is on and there is nothing to set")
        hittable(app.buttons.matching(identifier: "task.save")).tap()
        XCTAssertTrue(scrolled(app, taskQuery(app, deadlineTask)).waitForExistence(timeout: 5),
                      "the task with the deadline was not saved")
        return Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    }



    private func openTasks(_ app: XCUIApplication) {
        XCTAssertTrue(barEntry(app, "Kalender").waitForExistence(timeout: 20), "the app did not start")
        barEntry(app, "Aufgaben").tap()
        XCTAssertTrue(anyElement(app, "tasks.list").waitForExistence(timeout: 5),
                      "the Aufgaben tab shows no task list")
    }

    private func taskQuery(_ app: XCUIApplication, _ title: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title))
    }



    private func removeTaskLeftovers(_ app: XCUIApplication, named title: String) {
        for _ in 0..<3 {
            let row = atTop(app, taskQuery(app, title))
            guard row.exists else { return }
            row.tap()
            let edit = scrolled(app, app.buttons.matching(identifier: "task.details.edit"))
            guard edit.waitForExistence(timeout: 5) else { return }
            edit.tap()
            let delete = scrolled(app, app.buttons.matching(identifier: "task.delete"))
            guard delete.waitForExistence(timeout: 5) else { return }
            delete.tap()
            _ = waitUntilElementIsGone(row)
        }
    }


    private func chooseKind(_ app: XCUIApplication, _ name: String) {
        hittable(app.buttons.matching(identifier: "task.kind")).tap()
        let choice = scrolled(app, app.buttons.matching(NSPredicate(format: "label == %@", name)))
        XCTAssertTrue(choice.waitForExistence(timeout: 5), "the kind sheet has no \"\(name)\"")
        choice.tap()
        XCTAssertTrue(waitUntilLabelContains(app, "task.kind", name),
                      "the kind sheet closed but the row still does not show \"\(name)\"")
    }









    @MainActor
    func test_theKalenderTabIsTheMonthAndTheChosenDaysList() throws {
        let app = launchApp()
        openCalendar(app)
        let today = Date()

        let title = anyElement(app, "calendar.title")
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the month has no name")
        XCTAssertTrue(title.label.contains(String(Calendar.current.component(.year, from: today))),
                      "the month's name does not carry its year: \(title.label)")

        XCTAssertTrue(dayCell(app, today).waitForExistence(timeout: 5),
                      "the month grid has no cell for today (\(key(today)))")
        XCTAssertTrue(dayCell(app, today).label.contains(dayNumber(today)),
                      "today's cell does not carry its day number: \(dayCell(app, today).label)")

        XCTAssertTrue(anyElement(app, "calendar.daylist").waitForExistence(timeout: 5),
                      "there is no list under the month")
        XCTAssertTrue(anyElement(app, "calendar.daylist.title").exists, "the day list has no date")
        XCTAssertTrue(anyElement(app, "calendar.daylist.free").exists,
                      "the day list does not say how much of the day is free")
        XCTAssertTrue(anyElement(app, "calendar.daylist.free").label.contains("frei"),
                      "the free line does not read as free time: "
                      + anyElement(app, "calendar.daylist.free").label)



        XCTAssertTrue(anyElement(app, "calendar.daylist.empty").waitForExistence(timeout: 5),
                      "an empty day does not say that it is empty")
        XCTAssertTrue(anyElement(app, "calendar.daylist").exists,
                      "the empty day replaced the list instead of filling one row of it")
        attachShot(app, "calendar-month")
    }








    @MainActor
    func test_A4_2_theSecondTapOpensTheDayViewAndBackKeepsTheChosenDay() throws {
        let app = launchApp()
        openCalendar(app)
        let other = otherDayOfThisMonth(Date())

        let before = anyElement(app, "calendar.daylist.title").label
        dayCell(app, other).tap()
        let chosen = anyElement(app, "calendar.daylist.title")
        XCTAssertTrue(chosen.label.contains(dayNumber(other)),
                      "the first tap did not choose \(key(other)): \(chosen.label)")
        XCTAssertNotEqual(chosen.label, before, "the day list did not change at all")
        XCTAssertFalse(anyElement(app, "day.grid").exists,
                       "the first tap already opened the day view")

        dayCell(app, other).tap()
        XCTAssertTrue(anyElement(app, "day.grid").waitForExistence(timeout: 5),
                      "the second tap on the chosen day did not open the day view")

        let back = hittable(app.buttons.matching(identifier: "day.back"))
        XCTAssertTrue(back.waitForExistence(timeout: 5), "the day view has no way back")
        back.tap()
        XCTAssertTrue(anyElement(app, "calendar.month").waitForExistence(timeout: 5),
                      "\"back\" did not come home to the month")



        XCTAssertTrue(anyElement(app, "calendar.daylist.title").label.contains("\(dayNumber(other)). "),
                      "the month forgot the chosen day: "
                      + anyElement(app, "calendar.daylist.title").label)


        let open = hittable(app.buttons.matching(identifier: "calendar.daylist.open"))
        XCTAssertTrue(open.waitForExistence(timeout: 5), "the day list has no \"Tagesansicht\"")
        open.tap()
        XCTAssertTrue(anyElement(app, "day.grid").waitForExistence(timeout: 5),
                      "\"Tagesansicht\" did not open the day view")
        attachShot(app, "calendar-day-view")
    }


























    @MainActor
    func test_A4_3_theDayViewOpensOnSevenToTwentyThree() throws {
        let app = launchApp()
        openCalendar(app)
        let today = Date()










        let cell = dayCell(app, today)
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "the month has no cell for today")
        XCTAssertTrue(cell.isSelected,
                      "the month does not show today as the chosen day before anything is tapped")
        cell.tap()
        XCTAssertTrue(anyElement(app, "day.grid").waitForExistence(timeout: 5), "no day view")

        let items = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "day.item."))
        XCTAssertEqual(items.count, 0,
                       "this day holds \(items.count) item(s); decision 3 may have widened the grid, "
                       + "so the two assertions below would no longer be about the 7-24 h layout")

        let hour = { (n: Int) in
            app.descendants(matching: .any).matching(identifier: "day.hour.\(n)").firstMatch
        }









        for n in [7, 23] {
            XCTAssertTrue(hour(n).exists, "the \(n) o'clock line is not on the screen")
        }
        XCTAssertTrue(hour(23).isHittable,
                      "the 23 o'clock line is drawn but not on the screen (it needs a scroll)")




        XCTAssertTrue(hour(6).exists,
                      "the canvas does not reach 6 o'clock, so it is not a 0-24 h canvas")
        XCTAssertFalse(hour(6).isHittable,
                       "the 6 o'clock line is on the screen when the view opens, so the view does "
                       + "not open on 7")









        let window = anyElement(app, "day.scroll")
        XCTAssertTrue(window.exists, "the day view has no scrolled window around its canvas")
        XCTAssertTrue(hour(8).exists, "the canvas has no 8 o'clock line")
        let hourHeight = hour(8).frame.minY - hour(7).frame.minY
        XCTAssertGreaterThan(hourHeight, 0,
                             "the 8 o'clock line is not below the 7 o'clock line: the canvas is "
                             + "not drawn in order")
        XCTAssertEqual(hour(7).frame.minY, window.frame.minY, accuracy: hourHeight / 2,
                       "the view does not open on 7: the 7 o'clock line stands "
                       + "\(Int(hour(7).frame.minY - window.frame.minY)) pt from the top of a "
                       + "window whose hour is \(Int(hourHeight)) pt")
        XCTAssertTrue(hour(24).exists, "the canvas has no 24 o'clock line")
        XCTAssertLessThanOrEqual(
            hour(24).frame.minY, window.frame.maxY + hourHeight / 2,
            "the 24 o'clock line is \(Int(hour(24).frame.minY - window.frame.maxY)) pt below the "
            + "window when the view opens, so 7 to 24 h does not fit it")








        XCTAssertTrue(anyElement(app, "day.free").exists, "the day view does not say how much is free")
        XCTAssertTrue(anyElement(app, "day.allday").exists, "the day view has no all-day line")
        attachShot(app, "calendar-day-7-to-23")




        let other = otherDayOfThisWeek(today)
        let strip = hittable(app.buttons.matching(identifier: "day.strip.\(key(other))"))
        XCTAssertTrue(strip.waitForExistence(timeout: 5),
                      "the day view has no strip entry for \(key(other))")




        let todaysEntry = hittable(app.buttons.matching(identifier: "day.strip.\(key(today))"))
        XCTAssertFalse(strip.isSelected, "the strip entry for \(key(other)) is chosen before the tap")
        XCTAssertTrue(todaysEntry.isSelected, "the day view did not open on \(key(today))")
        strip.tap()
        XCTAssertTrue(anyElement(app, "day.grid").waitForExistence(timeout: 5),
                      "the day view vanished when the strip was tapped")
        XCTAssertTrue(hittable(app.buttons.matching(identifier: "day.strip.\(key(other))")).isSelected,
                      "the strip did not move the day to \(key(other))")
        XCTAssertFalse(hittable(app.buttons.matching(identifier: "day.strip.\(key(today))")).isSelected,
                       "the day view still draws \(key(today)) after the strip was tapped")
    }














    @MainActor
    func test_A4_9_theMonthMovesByOneWithTheArrowsAndWithASwipe() throws {
        let app = launchApp()
        openCalendar(app)
        let today = Date()

        let title = anyElement(app, "calendar.title")
        XCTAssertTrue(title.waitForExistence(timeout: 20), "the month has no name over its grid")

        XCTAssertEqual(title.label, monthName(today),
                       "the Kalender tab does not open on this month")

        let next = hittable(app.buttons.matching(identifier: "calendar.next"))
        let prev = hittable(app.buttons.matching(identifier: "calendar.prev"))
        XCTAssertTrue(next.waitForExistence(timeout: 5), "the month has no arrow forward")
        XCTAssertTrue(prev.exists, "the month has no arrow back")

        next.tap()
        XCTAssertTrue(waitUntilAnyLabelContains(app, "calendar.title", monthName(monthsOn(today, 1))),
                      "one tap on calendar.next did not move the month to "
                      + "\(monthName(monthsOn(today, 1))); it says \(title.label)")
        prev.tap()
        XCTAssertTrue(waitUntilAnyLabelContains(app, "calendar.title", monthName(today)),
                      "calendar.prev did not come back to \(monthName(today)); "
                      + "it says \(title.label)")
        prev.tap()
        XCTAssertTrue(waitUntilAnyLabelContains(app, "calendar.title", monthName(monthsOn(today, -1))),
                      "calendar.prev did not move the month back to "
                      + "\(monthName(monthsOn(today, -1))); it says \(title.label)")
        next.tap()
        XCTAssertEqual(title.label, monthName(today), "the month did not come back")


















        for step in 1...12 {
            next.tap()
            XCTAssertTrue(
                waitUntilAnyLabelContains(app, "calendar.title", monthName(monthsOn(today, step))),
                "tap \(step) forward landed on \(title.label), not on "
                + "\(monthName(monthsOn(today, step)))")
        }
        for step in stride(from: 11, through: 0, by: -1) {
            prev.tap()
            XCTAssertTrue(
                waitUntilAnyLabelContains(app, "calendar.title", monthName(monthsOn(today, step))),
                "the tap back to month \(step) landed on \(title.label), not on "
                + "\(monthName(monthsOn(today, step)))")
        }
        XCTAssertEqual(title.label, monthName(today),
                       "twelve taps forward and twelve back did not come home")


        let grid = anyElement(app, "calendar.month")
        XCTAssertTrue(grid.exists, "the month grid is not there to swipe on")
        swipeAcross(grid, toLeading: true)
        XCTAssertTrue(waitUntilAnyLabelContains(app, "calendar.title", monthName(monthsOn(today, 1))),
                      "a swipe to the left did not move the month forward; it says \(title.label)")
        swipeAcross(grid, toLeading: false)
        XCTAssertTrue(waitUntilAnyLabelContains(app, "calendar.title", monthName(today)),
                      "a swipe to the right did not move the month back; it says \(title.label)")
        attachShot(app, "calendar-month-after-a-swipe")
    }







    @MainActor
    func test_A4_9_theWeekAndTheDayMoveByOneAndHeuteComesBack() throws {
        let app = launchApp()
        openCalendar(app)
        let today = Date()


        switchTo(app, "Woche")
        let weekTitle = anyElement(app, "week.title")
        XCTAssertTrue(weekTitle.waitForExistence(timeout: 10), "the week list has no range")
        let rangeBefore = weekTitle.label
        XCTAssertTrue(weekDay(app, today).exists,
                      "the week list does not open on the week that holds today")

        hittable(app.buttons.matching(identifier: "week.next")).tap()
        XCTAssertTrue(weekDay(app, daysOn(today, 7)).exists,
                      "week.next did not move to the week that holds \(key(daysOn(today, 7)))")
        XCTAssertFalse(anyElement(app, "week.day.\(key(today))").exists,
                       "week.next moved the week but today is still in it")
        XCTAssertNotEqual(weekTitle.label, rangeBefore,
                          "the week's days moved and its range did not")
        hittable(app.buttons.matching(identifier: "week.prev")).tap()
        XCTAssertTrue(weekDay(app, today).exists,
                      "week.prev did not come back to the week that holds today")



        let list = anyElement(app, "week.list")
        XCTAssertTrue(list.exists, "the week list is not there to swipe on")
        swipeAcross(list, toLeading: true)
        XCTAssertTrue(weekDay(app, daysOn(today, 7)).exists,
                      "a swipe to the left did not move the week to the week that holds "
                      + "\(key(daysOn(today, 7)))")
        XCTAssertFalse(anyElement(app, "week.day.\(key(today))").exists,
                       "a swipe moved the week's range but today is still in it")
        XCTAssertNotEqual(weekTitle.label, rangeBefore,
                          "the week's days moved on the swipe and its range did not")
        swipeAcross(list, toLeading: false)
        XCTAssertTrue(weekDay(app, today).exists,
                      "a swipe to the right did not come back to the week that holds today")
        XCTAssertEqual(weekTitle.label, rangeBefore,
                       "a swipe there and back did not come home to \(rangeBefore)")


        switchTo(app, "Monat")
        let cell = dayCell(app, today)
        XCTAssertTrue(cell.waitForExistence(timeout: 10), "the month has no cell for today")
        XCTAssertTrue(cell.isSelected, "the month does not show today as the chosen day")
        cell.tap()
        let dayTitle = anyElement(app, "day.title")
        XCTAssertTrue(dayTitle.waitForExistence(timeout: 5), "no day view")
        XCTAssertEqual(dayTitle.label, dayName(today), "the day view did not open on today")

        let dayNext = hittable(app.buttons.matching(identifier: "day.next"))
        let dayPrev = hittable(app.buttons.matching(identifier: "day.prev"))
        XCTAssertTrue(dayNext.waitForExistence(timeout: 5), "the day view has no arrow forward")
        XCTAssertTrue(dayPrev.exists, "the day view has no arrow back")
        dayNext.tap()
        XCTAssertTrue(waitUntilAnyLabelContains(app, "day.title", dayName(daysOn(today, 1))),
                      "day.next did not move to \(dayName(daysOn(today, 1))); "
                      + "it says \(dayTitle.label)")
        dayPrev.tap()
        XCTAssertTrue(waitUntilAnyLabelContains(app, "day.title", dayName(today)),
                      "day.prev did not come back to today; it says \(dayTitle.label)")


        let window = anyElement(app, "day.scroll")
        XCTAssertTrue(window.exists, "the day view has no scrolled window to swipe on")
        swipeAcross(window, toLeading: true)
        XCTAssertTrue(waitUntilAnyLabelContains(app, "day.title", dayName(daysOn(today, 1))),
                      "a swipe to the left did not move the day forward; it says \(dayTitle.label)")
        swipeAcross(window, toLeading: false)
        XCTAssertTrue(waitUntilAnyLabelContains(app, "day.title", dayName(today)),
                      "a swipe to the right did not move the day back; it says \(dayTitle.label)")


        hittable(app.buttons.matching(identifier: "day.back")).tap()
        XCTAssertTrue(anyElement(app, "calendar.month").waitForExistence(timeout: 5),
                      "the day view did not come back to the month")
        let next = hittable(app.buttons.matching(identifier: "calendar.next"))
        for _ in 0..<12 { next.tap() }
        XCTAssertTrue(waitUntilAnyLabelContains(app, "calendar.title", monthName(monthsOn(today, 12))),
                      "twelve taps forward did not reach \(monthName(monthsOn(today, 12)))")
        hittable(app.buttons.matching(identifier: "calendar.today")).tap()
        XCTAssertTrue(waitUntilAnyLabelContains(app, "calendar.title", monthName(today)),
                      "\"Heute\" did not come back from twelve months away")
        XCTAssertTrue(dayCell(app, today).isSelected,
                      "\"Heute\" came back to this month but did not choose today")







        switchTo(app, "Woche")
        XCTAssertTrue(anyElement(app, "week.list").waitForExistence(timeout: 10),
                      "the switch did not reach the week list")
        let weekNext = hittable(app.buttons.matching(identifier: "week.next"))
        for _ in 0..<12 { weekNext.tap() }
        XCTAssertFalse(anyElement(app, "week.day.\(key(today))").exists,
                       "twelve taps forward left today in the week on the screen")
        hittable(app.buttons.matching(identifier: "calendar.today")).tap()
        XCTAssertTrue(weekDay(app, today).exists,
                      "\"Heute\" did not come back to the week that holds today")
        XCTAssertTrue(anyElement(app, "week.list").exists,
                      "\"Heute\" left the week list: it forced the month view on the user")
        XCTAssertFalse(anyElement(app, "calendar.month").exists,
                       "\"Heute\" put the month grid on the screen instead of keeping the week")
    }
















    @MainActor
    func test_A4_10_theChosenDaySurvivesBothSwitchesAndThePeriodShownHoldsIt() throws {
        let app = launchApp()
        openCalendar(app)
        let today = Date()


        let other = otherDayOfThisMonth(today)
        let otherCell = dayCell(app, other)
        XCTAssertTrue(otherCell.waitForExistence(timeout: 20),
                      "the month has no cell for \(key(other))")
        otherCell.tap()
        XCTAssertTrue(dayCell(app, other).isSelected,
                      "one tap on \(key(other)) did not choose it")

        switchTo(app, "Woche")
        XCTAssertTrue(weekDay(app, other).exists,
                      "the week shown does not hold the chosen day \(key(other))")
        switchTo(app, "Monat")
        XCTAssertTrue(dayCell(app, other).waitForExistence(timeout: 10),
                      "the month came back without a cell for \(key(other))")
        XCTAssertTrue(dayCell(app, other).isSelected,
                      "the switch to the week and back lost the chosen day \(key(other))")
        XCTAssertEqual(anyElement(app, "calendar.title").label, monthName(other),
                       "the month shown is not the month of the chosen day")


        var neighbour: Date?
        for candidate in [daysOn(endOfThisMonth(today), 1), daysOn(startOfThisMonth(today), -1)]
        where neighbour == nil {
            if app.buttons.matching(identifier: "calendar.day.\(key(candidate))").count > 0 {
                neighbour = candidate
            }
        }
        let whichHalf = neighbour == nil ? "none: this month is whole weeks"
                                        : key(neighbour ?? today)
        let note = XCTAttachment(string: """
            today      \(key(today))
            neighbour  \(whichHalf)
            """)
        note.name = "a4-10-which-half-ran"
        note.lifetime = .keepAlways
        add(note)

        guard let neighbour else { return }
        let neighbourCell = dayCell(app, neighbour)
        XCTAssertTrue(neighbourCell.exists, "the grid lost the cell for \(key(neighbour))")
        neighbourCell.tap()
        XCTAssertTrue(dayCell(app, neighbour).isSelected,
                      "one tap on the neighbouring month's \(key(neighbour)) did not choose it")

        switchTo(app, "Woche")
        XCTAssertTrue(weekDay(app, neighbour).exists,
                      "the week shown does not hold the chosen day \(key(neighbour))")
        switchTo(app, "Monat")
        XCTAssertTrue(anyElement(app, "calendar.month").waitForExistence(timeout: 10),
                      "the month grid did not come back")
        XCTAssertEqual(anyElement(app, "calendar.title").label, monthName(neighbour),
                       "the month shown is \(anyElement(app, "calendar.title").label) while the "
                       + "chosen day is \(key(neighbour)): the period shown does not hold it")
        XCTAssertTrue(dayCell(app, neighbour).exists,
                      "the month shown has no cell for the chosen day \(key(neighbour))")
        XCTAssertTrue(dayCell(app, neighbour).isSelected,
                      "the month came back to \(key(neighbour))'s month without it chosen")
        attachShot(app, "calendar-month-after-both-switches")
    }













    @MainActor
    func test_A4_10_aPeriodReachedWithAnArrowStillHoldsItsChosenDayAfterASwitch() throws {
        let app = launchApp()
        openCalendar(app)
        let today = Date()

        let title = anyElement(app, "calendar.title")
        XCTAssertTrue(title.waitForExistence(timeout: 20), "the month has no name over its grid")
        XCTAssertEqual(title.label, monthName(today),
                       "the Kalender tab does not open on this month")

        hittable(app.buttons.matching(identifier: "calendar.next")).tap()
        let moved = monthsOn(today, 1)
        XCTAssertTrue(waitUntilAnyLabelContains(app, "calendar.title", monthName(moved)),
                      "calendar.next did not move the month to \(monthName(moved))")



        XCTAssertTrue(dayCell(app, moved).waitForExistence(timeout: 5),
                      "the month reached has no cell for \(key(moved))")
        XCTAssertTrue(dayCell(app, moved).isSelected,
                      "the arrow moved the month and did not carry the chosen day into it")

        switchTo(app, "Woche")
        XCTAssertTrue(weekDay(app, moved).exists,
                      "the week shown does not hold \(key(moved)), the day the arrow kept")
        switchTo(app, "Monat")
        XCTAssertTrue(anyElement(app, "calendar.month").waitForExistence(timeout: 10),
                      "the month grid did not come back")
        XCTAssertEqual(anyElement(app, "calendar.title").label, monthName(moved),
                       "the switch to the week and back came home to "
                       + "\(anyElement(app, "calendar.title").label) instead of "
                       + "\(monthName(moved))")
        XCTAssertTrue(dayCell(app, moved).isSelected,
                      "the switch to the week and back lost the day the arrow kept, \(key(moved))")
        attachShot(app, "calendar-month-after-an-arrow-and-both-switches")
    }






















    @MainActor
    func test_A4_10_theSwitchBeforeTheFirstTapKeepsTodayAndItsMonth() throws {
        let app = launchApp()
        openCalendar(app)
        let today = Date()

        let note = XCTAttachment(string: "today " + key(today) + ", weekday "
                                 + String(Calendar(identifier: .iso8601).component(.weekday, from: today)))
        note.name = "a4-10-the-date-this-run-had"
        note.lifetime = .keepAlways
        add(note)



        XCTAssertTrue(dayCell(app, today).waitForExistence(timeout: 20),
                      "the month has no cell for today, \(key(today))")
        XCTAssertTrue(dayCell(app, today).isSelected,
                      "the Kalender tab does not open with today chosen")
        XCTAssertEqual(anyElement(app, "calendar.title").label, monthName(today),
                       "the Kalender tab does not open on this month")
        XCTAssertEqual(anyElement(app, "calendar.daylist.title").label, dayName(today),
                       "the day list under the month does not open on today")

        switchTo(app, "Woche")
        XCTAssertTrue(weekDay(app, today).exists,
                      "the week shown does not hold today, \(key(today))")
        switchTo(app, "Monat")
        XCTAssertTrue(anyElement(app, "calendar.month").waitForExistence(timeout: 10),
                      "the month grid did not come back")
        XCTAssertEqual(anyElement(app, "calendar.title").label, monthName(today),
                       "the switch to the week and back came home to "
                       + "\(anyElement(app, "calendar.title").label) instead of \(monthName(today))")
        XCTAssertEqual(anyElement(app, "calendar.daylist.title").label, dayName(today),
                       "the switch to the week and back moved the day list to "
                       + "\(anyElement(app, "calendar.daylist.title").label) instead of today")
        XCTAssertTrue(dayCell(app, today).waitForExistence(timeout: 5),
                      "the month came back without a cell for today, \(key(today))")
        XCTAssertTrue(dayCell(app, today).isSelected,
                      "the switch to the week and back lost today as the chosen day")
        attachShot(app, "calendar-month-after-both-switches-without-a-tap")
    }


















    @MainActor
    func test_A4_10_anArrowAfterANeighbouringMonthsCellKeepsTheChosenDayInTheMonthShown() throws {
        let app = launchApp()
        openCalendar(app)
        let today = Date()

        var neighbour: Date?
        for candidate in [daysOn(endOfThisMonth(today), 1), daysOn(startOfThisMonth(today), -1)]
        where neighbour == nil {
            if app.buttons.matching(identifier: "calendar.day.\(key(candidate))").count > 0 {
                neighbour = candidate
            }
        }
        let note = XCTAttachment(string: "today " + key(today) + ", neighbour "
                                 + (neighbour.map { key($0) } ?? "none: this month is whole weeks"))
        note.name = "a4-10-arrow-after-a-neighbour-which-half-ran"
        note.lifetime = .keepAlways
        add(note)
        guard let neighbour else {
            XCTAssertTrue(monthIsWholeWeeks(today),
                          "the grid drew no day of a neighbouring month, and \(monthName(today)) "
                          + "does not fill its weeks exactly: this run measured the rule not at all")
            return
        }

        XCTAssertTrue(dayCell(app, neighbour).waitForExistence(timeout: 20),
                      "the grid lost the cell for \(key(neighbour))")
        dayCell(app, neighbour).tap()
        XCTAssertTrue(dayCell(app, neighbour).isSelected,
                      "one tap on the neighbouring month's \(key(neighbour)) did not choose it")
        XCTAssertEqual(anyElement(app, "calendar.title").label, monthName(today),
                       "a tap on a neighbouring month's cell moved the month; it may not")

        hittable(app.buttons.matching(identifier: "calendar.next")).tap()
        let shown = monthsOn(today, 1)
        XCTAssertTrue(waitUntilAnyLabelContains(app, "calendar.title", monthName(shown)),
                      "calendar.next did not move the month to \(monthName(shown)); it says "
                      + "\(anyElement(app, "calendar.title").label)")
        XCTAssertEqual(anyElement(app, "calendar.daylist.title").label, dayName(shown),
                       "the month moved to \(monthName(shown)) and the day list says "
                       + "\(anyElement(app, "calendar.daylist.title").label), which is not in it")
        XCTAssertTrue(dayCell(app, shown).waitForExistence(timeout: 5),
                      "the month shown has no cell for \(key(shown))")
        XCTAssertTrue(dayCell(app, shown).isSelected,
                      "the arrow left the chosen day outside the month it moved to")
        attachShot(app, "calendar-month-after-an-arrow-from-a-neighbour")
    }





















    @MainActor
    func test_A4_9_theLandscapeWeekMovesWithASwipeAndTheRotationKeepsItsDaysMonth() throws {
        let app = launchApp()
        openCalendar(app)
        let today = Date()
        defer { XCUIDevice.shared.orientation = .portrait }



        var neighbour: Date?
        for candidate in [daysOn(endOfThisMonth(today), 1), daysOn(startOfThisMonth(today), -1)]
        where neighbour == nil {
            if app.buttons.matching(identifier: "calendar.day.\(key(candidate))").count > 0 {
                neighbour = candidate
            }
        }
        if let neighbour {
            XCTAssertTrue(dayCell(app, neighbour).waitForExistence(timeout: 20),
                          "the grid lost the cell for \(key(neighbour))")
            dayCell(app, neighbour).tap()
            XCTAssertTrue(dayCell(app, neighbour).isSelected,
                          "one tap on the neighbouring month's \(key(neighbour)) did not choose it")
        } else {
            XCTAssertTrue(monthIsWholeWeeks(today),
                          "the grid drew no day of a neighbouring month, and \(monthName(today)) "
                          + "does not fill its weeks exactly: the rotation half of this run crosses "
                          + "no month boundary and measures the rule not at all")
        }
        let chosen = neighbour ?? today

        XCUIDevice.shared.orientation = .landscapeLeft
        let columns = anyElement(app, "week.columns")
        let appeared = columns.waitForExistence(timeout: 15)
        let note = XCTAttachment(string: "today " + key(today) + ", chosen " + key(chosen)
                                 + ", neighbour " + (neighbour.map { key($0) } ?? "none")
                                 + ", week.columns after the rotation " + (appeared ? "yes" : "no"))
        note.name = "a4-9-landscape-which-device-ran"
        note.lifetime = .keepAlways
        add(note)








        #if canImport(UIKit)
        if UIDevice.current.userInterfaceIdiom == .pad {
            throw XCTSkip("the iPad keeps a regular height in landscape and draws no landscape week")
        }
        #endif
        XCTAssertTrue(appeared, "the phone was turned and no landscape week came up")
        guard appeared else { return }


        XCTAssertTrue(anyElement(app, "week.day.\(key(chosen))").waitForExistence(timeout: 10),
                      "the landscape week does not hold the chosen day \(key(chosen))")

        let aWeekOn = daysOn(chosen, 7)
        swipeAcross(columns, toLeading: true)
        XCTAssertTrue(anyElement(app, "week.day.\(key(aWeekOn))").waitForExistence(timeout: 10),
                      "a swipe to the left did not move the landscape week on to \(key(aWeekOn))")


        XCTAssertFalse(anyElement(app, "week.day.\(key(chosen))").exists,
                       "the landscape week still holds \(key(chosen)) after the swipe forward")
        swipeAcross(columns, toLeading: false)
        XCTAssertTrue(anyElement(app, "week.day.\(key(chosen))").waitForExistence(timeout: 10),
                      "a swipe to the right did not bring the landscape week back to \(key(chosen))")

        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(anyElement(app, "calendar.month").waitForExistence(timeout: 15),
                      "the month grid did not come back after the rotation")
        XCTAssertEqual(anyElement(app, "calendar.title").label, monthName(chosen),
                       "the rotation came back to \(anyElement(app, "calendar.title").label) while "
                       + "the chosen day is \(key(chosen)): the period shown does not hold it")
        XCTAssertEqual(anyElement(app, "calendar.daylist.title").label, dayName(chosen),
                       "the rotation lost the chosen day: the day list says "
                       + "\(anyElement(app, "calendar.daylist.title").label)")
        XCTAssertTrue(dayCell(app, chosen).waitForExistence(timeout: 5),
                      "the month that came back has no cell for \(key(chosen))")
        XCTAssertTrue(dayCell(app, chosen).isSelected,
                      "the month that came back does not hold \(key(chosen)) as the chosen day")
        attachShot(app, "calendar-month-after-a-rotation")
    }
















    @MainActor
    func test_A4_11_theDayViewScrollsOverTheWholeDay() throws {
        let app = launchApp()
        openCalendar(app)
        let today = Date()

        let cell = dayCell(app, today)
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "the month has no cell for today")
        XCTAssertTrue(cell.isSelected,
                      "the month does not show today as the chosen day before anything is tapped")
        cell.tap()

        let window = anyElement(app, "day.scroll")
        XCTAssertTrue(window.waitForExistence(timeout: 5), "the day view has no scrolled window")
        let canvas = anyElement(app, "day.grid")
        XCTAssertTrue(canvas.exists, "the day view has no canvas in its window")





        XCTAssertGreaterThan(canvas.frame.height, window.frame.height,
                             "the canvas is \(Int(canvas.frame.height)) pt in a window of "
                             + "\(Int(window.frame.height)) pt: there is nothing to scroll over")

        let hour = { (n: Int) in
            app.descendants(matching: .any).matching(identifier: "day.hour.\(n)").firstMatch
        }











        XCTAssertTrue(hour(7).exists, "the day view has no 7 o'clock line")
        XCTAssertTrue(hour(8).exists, "the canvas has no 8 o'clock line")
        let hourHeight = hour(8).frame.minY - hour(7).frame.minY
        XCTAssertGreaterThan(hourHeight, 0,
                             "the 8 o'clock line is not below the 7 o'clock line: the canvas is "
                             + "not drawn in order")
        XCTAssertEqual(hour(7).frame.minY, window.frame.minY, accuracy: hourHeight / 2,
                       "the day view does not open on the 7 o'clock line: it stands "
                       + "\(Int(hour(7).frame.minY - window.frame.minY)) pt from the top of a "
                       + "window whose hour is \(Int(hourHeight)) pt")
        XCTAssertTrue(hour(6).exists,
                      "the canvas does not reach 6 o'clock, so it is not a 0-24 h canvas")
        XCTAssertFalse(hour(6).isHittable,
                       "the 6 o'clock line is on the screen when the view opens, so it does not "
                       + "open at 7")

        XCTAssertTrue(hour(23).isHittable,
                      "the 23 o'clock line is not on the screen when the view opens")

        XCTAssertTrue(hour(3).exists, "the canvas has no 3 o'clock line")
        XCTAssertFalse(hour(3).isHittable,
                       "the 3 o'clock line is on the screen before anybody scrolled to it")
        attachShot(app, "day-view-as-it-opens")


        dragContentDown(window, times: 3)
        XCTAssertTrue(hour(3).isHittable,
                      "scrolling up did not bring the 3 o'clock line onto the screen")
        dragContentDown(window, times: 3)
        XCTAssertTrue(hour(0).exists, "the canvas has no 0 o'clock line")
        XCTAssertTrue(hour(0).isHittable,
                      "scrolling up to the top of the canvas did not reach 0 o'clock")
        attachShot(app, "day-view-scrolled-to-midnight")
    }






































    @MainActor
    func test_A4_3_theDayGridKeepsItsLastHourAndStaysClearOfTheTabBar() throws {
        let app = launchApp()
        openCalendar(app)
        let today = Date()

        let cell = dayCell(app, today)
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "the month has no cell for today")
        XCTAssertTrue(cell.isSelected,
                      "the month does not show today as the chosen day before anything is tapped")
        cell.tap()
        let grid = anyElement(app, "day.grid")
        XCTAssertTrue(grid.waitForExistence(timeout: 5), "no day view")
        let window = anyElement(app, "day.scroll")
        XCTAssertTrue(window.exists, "the day view has no scrolled window around its canvas")




        let items = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "day.item."))
        XCTAssertEqual(items.count, 0,
                       "this day holds \(items.count) item(s), so 24 need not be the last hour")










        XCTAssertGreaterThan(grid.frame.height, 300,
                             "the day view drew no hour rows: day.grid spans only "
                             + "\(Int(grid.frame.height)) pt")











        let bar = barEntry(app, "Kalender")
        XCTAssertTrue(bar.exists, "the tab bar has no \"Kalender\" entry to measure against")




        let last = app.descendants(matching: .any).matching(identifier: "day.hour.24").firstMatch
        XCTAssertTrue(last.exists, "the canvas has no 24 o'clock line")
        dragContentUp(window, times: 4)
        XCTAssertTrue(last.isHittable,
                      "scrolling down did not bring the 24 o'clock line onto the screen")










        let report = """
            app        \(app.frame)
            bar        \(bar.frame)
            day.scroll \(window.frame)
            day.grid   \(grid.frame)
            hour.24    \(last.frame)
            """
        let note = XCTAttachment(string: report)
        note.name = "day-grid-against-tab-bar"
        note.lifetime = .keepAlways
        add(note)

        let barIsBelowTheContent = bar.frame.midY > app.frame.midY
        if barIsBelowTheContent {
            XCTAssertLessThanOrEqual(
                last.frame.maxY, bar.frame.minY,
                "the tab bar covers the last \(Int(last.frame.maxY - bar.frame.minY)) pt of the "
                + "24 o'clock row")

















            XCTAssertEqual(window.frame.maxY, app.frame.maxY, accuracy: 1,
                           "the day view's window ends \(Int(app.frame.maxY - window.frame.maxY)) "
                           + "pt above the bottom edge of the screen, so the hours were given less "
                           + "room than the screen has")
        } else {
            XCTAssertGreaterThanOrEqual(
                last.frame.minY, bar.frame.maxY,
                "the tab bar at the top covers the first \(Int(bar.frame.maxY - last.frame.minY)) pt "
                + "of the 24 o'clock row")




            XCTAssertEqual(window.frame.maxY, app.frame.maxY, accuracy: 1,
                           "the day view's window ends \(Int(app.frame.maxY - window.frame.maxY)) "
                           + "pt above the bottom edge of the screen, so the hours were given less "
                           + "room than the screen has")
        }
        attachShot(app, "calendar-day-grid-bottom")
    }











    @MainActor
    func test_A4_8_theWeekListIsReachableAtTheLargestTextSize() throws {
        let app = launchApp(["-UIPreferredContentSizeCategoryName",
                             "UICTContentSizeCategoryAccessibilityXXXL"])
        openCalendar(app)
        XCTAssertTrue(anyElement(app, "calendar.month").waitForExistence(timeout: 20),
                      "the Kalender tab does not start on the month")

        switchTo(app, "Woche")
        XCTAssertTrue(anyElement(app, "week.list").waitForExistence(timeout: 5),
                      "the week list cannot be reached at the largest text size")
        XCTAssertFalse(anyElement(app, "calendar.month").exists,
                       "the month grid is still on the screen next to the week list")
        XCTAssertTrue(anyElement(app, "week.title").exists,
                      "the week list has no range at the largest text size")
        attachShot(app, "calendar-week-largest-text")


        switchTo(app, "Monat")
        XCTAssertTrue(anyElement(app, "calendar.month").waitForExistence(timeout: 5),
                      "the switch does not come back to the month at the largest text size")
    }








    @MainActor
    func test_theSwitchShowsTheWeekListAndItsArrowsMoveAWeek() throws {
        let app = launchApp()
        openCalendar(app)
        let today = Date()

        switchTo(app, "Woche")
        XCTAssertTrue(anyElement(app, "week.list").waitForExistence(timeout: 5),
                      "the switch did not show the week list")
        XCTAssertFalse(anyElement(app, "calendar.month").exists,
                       "the week list and the month grid are on the screen at the same time")
        XCTAssertTrue(anyElement(app, "week.title").exists, "the week has no range")
        XCTAssertTrue(anyElement(app, "week.free").exists, "the week does not say how much is free")

        let todaysSection = anyElement(app, "week.day.\(key(today))")
        XCTAssertTrue(todaysSection.waitForExistence(timeout: 5),
                      "the week of today has no section for today (\(key(today)))")
        XCTAssertTrue(anyElement(app, "week.day.\(key(today)).free").exists,
                      "a day of the week list does not say how much of it is free")

        let range = anyElement(app, "week.title").label
        hittable(app.buttons.matching(identifier: "week.next")).tap()
        XCTAssertTrue(waitUntilElementIsGone(anyElement(app, "week.day.\(key(today))")),
                      "\"next\" did not leave the week that holds today")
        XCTAssertNotEqual(anyElement(app, "week.title").label, range,
                          "\"next\" did not change the week's range")

        hittable(app.buttons.matching(identifier: "week.prev")).tap()
        XCTAssertTrue(anyElement(app, "week.day.\(key(today))").waitForExistence(timeout: 5),
                      "\"prev\" did not come back to the week that holds today")
        XCTAssertEqual(anyElement(app, "week.title").label, range,
                       "\"prev\" did not give the same week back")
        attachShot(app, "calendar-week-list")

        switchTo(app, "Monat")
        XCTAssertTrue(anyElement(app, "calendar.month").waitForExistence(timeout: 5),
                      "the switch did not come back to the month")
    }














    @MainActor
    func test_A4_5_aHiddenAreaIsGoneFromTheMonthTheDayListAndTheWeek() throws {
        var app = launchApp()
        let deadlineDay = makeTaskWithADeadline(app)

        openCalendar(app)
        dayCell(app, deadlineDay).tap()
        let withTask = markCount(app, deadlineDay)
        XCTAssertGreaterThanOrEqual(withTask, 1,
                                    "the month draws no deadline mark on the day of the task's deadline")
        XCTAssertTrue(scrolled(app, dayListRowQuery(app, deadlineTask)).waitForExistence(timeout: 5),
                      "the deadline is not a line of its day's list")
        let freeBefore = anyElement(app, "calendar.daylist.free").label






        switchTo(app, "Woche")
        XCTAssertTrue(anyElement(app, "week.list").waitForExistence(timeout: 5))
        XCTAssertTrue(scrolled(app, dayListRowQuery(app, deadlineTask)).waitForExistence(timeout: 5),
                      "the deadline is not in the week list before its area is hidden, so the "
                      + "assertion that hiding takes it away could not fail")
        switchTo(app, "Monat")


        hittable(app.buttons.matching(identifier: "calendar.filter")).tap()
        XCTAssertTrue(anyElement(app, "calendar.filter.sheet").waitForExistence(timeout: 5),
                      "the filter button opened no sheet")
        let tick = scrolled(app, app.switches.matching(
            NSPredicate(format: "label CONTAINS %@", "\(deadlineArea) anzeigen")))
        XCTAssertTrue(tick.waitForExistence(timeout: 5), "the sheet has no tick for \"\(deadlineArea)\"")
        ensureSwitch(app, app.switches.matching(
            NSPredicate(format: "label CONTAINS %@", "\(deadlineArea) anzeigen")), isOn: true)
        XCTAssertTrue(flip(app, app.switches.matching(
            NSPredicate(format: "label CONTAINS %@", "\(deadlineArea) anzeigen"))),
                      "the tick for \"\(deadlineArea)\" did not move")
        hittable(app.buttons.matching(identifier: "calendar.filter.done")).tap()
        XCTAssertTrue(waitUntilElementIsGone(anyElement(app, "calendar.filter.sheet")),
                      "the filter sheet stayed open after \"Fertig\"")

        XCTAssertEqual(markCount(app, deadlineDay), withTask - 1,
                       "the month still marks the deadline of a hidden area")
        XCTAssertTrue(waitUntilElementIsGone(atTop(app, dayListRowQuery(app, deadlineTask))),
                      "the day list still holds the task of a hidden area")
        XCTAssertEqual(anyElement(app, "calendar.daylist.free").label, freeBefore,
                       "hiding an area changed the free time (decision 4b: the load is the whole "
                       + "snapshot's, the items are the filtered one's)")

        switchTo(app, "Woche")
        XCTAssertTrue(anyElement(app, "week.list").waitForExistence(timeout: 5))






        let weekSection = scrolled(app, app.descendants(matching: .any)
            .matching(identifier: "week.day.\(key(deadlineDay))"))
        XCTAssertTrue(weekSection.waitForExistence(timeout: 5),
                      "the week list drew no section for the day of the deadline, so the assertion "
                      + "below could not fail")
        XCTAssertFalse(hittable(dayListRowQuery(app, deadlineTask)).exists,
                       "the week list still holds the task of a hidden area (it was there before, asserted above)")
        switchTo(app, "Monat")



        app.terminate()
        app = launchApp()
        openAreas(app)
        let onTheScreen = scrolled(app, app.switches.matching(
            NSPredicate(format: "label CONTAINS %@", "\(deadlineArea) anzeigen")))
        XCTAssertEqual(onTheScreen.value as? String, "0",
                       "the Bereiche screen and the calendar's filter sheet are two filters, not one")


        XCTAssertTrue(flip(app, app.switches.matching(
            NSPredicate(format: "label CONTAINS %@", "\(deadlineArea) anzeigen"))))
        openCalendar(app)
        dayCell(app, deadlineDay).tap()
        XCTAssertEqual(markCount(app, deadlineDay), withTask,
                       "the calendar did not take the tick back from the Bereiche screen")
        attachShot(app, "calendar-filter")


        openTasks(app)
        removeTaskLeftovers(app, named: deadlineTask)
        XCTAssertFalse(atTop(app, taskQuery(app, deadlineTask)).exists,
                       "the test's own task is still in the list")
    }








    @MainActor
    func test_A4_7_theCalendarIsLegibleInAllThreeAppearances() throws {
        let app = launchApp()
        openCalendar(app)

        setAppearance(app, "System")
        let systemLook = screenLuminance(app)
        XCTAssertGreaterThanOrEqual(systemLook, 0, "the screen could not be measured")

        setAppearance(app, "Hell")
        let light = screenLuminance(app)
        attachShot(app, "calendar-light")

        setAppearance(app, "Dunkel")
        let dark = screenLuminance(app)
        attachShot(app, "calendar-dark")
        XCTAssertLessThan(dark, light - 0.2,
                          "the calendar in dark is not darker than in light (light \(light), dark \(dark))")


        XCTAssertTrue(dayCell(app, Date()).label.contains(dayNumber(Date())),
                      "today's cell lost its day number in the dark appearance")

        setAppearance(app, "System")       
        XCTAssertEqual(screenLuminance(app), systemLook, accuracy: 0.1,
                       "\"System\" did not give the device's own look back")
    }










    @MainActor
    func test_A4_8_theCalendarIsReadableAndReachableAtTheLargestTextSize() throws {
        let app = launchApp(["-UIPreferredContentSizeCategoryName",
                             "UICTContentSizeCategoryAccessibilityXXXL"])
        openCalendar(app)
        let today = Date()

        let icons = ["chevron.left", "chevron.right", "calendar", "clock", "line.3.horizontal.decrease",
                     "line.3.horizontal.decrease.circle", "slider.horizontal.3", "arrow.left",
                     "arrow.right", "chevron.backward", "chevron.forward"]
        var readOut = Set(app.buttons.allElementsBoundByIndex.map(\.label))
        readOut.formUnion(app.switches.allElementsBoundByIndex.map(\.label))
        for sign in icons {
            XCTAssertFalse(readOut.contains(sign),
                           "something is read out as \"\(sign)\", which is an icon, not a word")
        }

        let bar = app.descendants(matching: .any)
            .matching(identifier: "calendar.day.\(key(today)).load").firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "today's cell has no load bar")
        for word in ["verplant", "frei"] {
            XCTAssertTrue(bar.label.contains(word),
                          "the load bar is not read out as a sentence: \(bar.label)")
        }
        XCTAssertNotEqual(bar.label.trimmingCharacters(in: .whitespaces), "0",
                          "the load bar is read out as a bare number")

        XCTAssertTrue(dayCell(app, today).isHittable,
                      "today's cell cannot be touched at the largest text size")
        for identifier in ["calendar.today", "calendar.mode", "calendar.daylist.open"] {
            XCTAssertTrue(hittable(app.buttons.matching(identifier: identifier)).isHittable,
                          "\"\(identifier)\" cannot be touched at the largest text size")
        }









        var filter = hittable(app.buttons.matching(identifier: "calendar.filter"))
        if !(filter.exists && filter.isHittable) {
            let overflow = app.buttons["TopOverflowBarButtonItem"]
            XCTAssertTrue(overflow.waitForExistence(timeout: 5),
                          "the filter is not in the bar and the bar has no overflow to hold it")
            XCTAssertTrue(overflow.isHittable, "the bar's overflow cannot be touched")
            overflow.tap()




            filter = waitUntilHittable(app.descendants(matching: .any)
                .matching(identifier: "calendar.filter"))
            if !filter.isHittable {



                filter = waitUntilHittable(app.descendants(matching: .any)
                    .matching(NSPredicate(format: "label BEGINSWITH %@", "Bereiche")))
            }
        }
        XCTAssertTrue(filter.isHittable,
                      "\"calendar.filter\" cannot be touched at the largest text size")






        let filterLabel = filter.label
        XCTAssertFalse(filterLabel.contains("/"),
                       "the filter button hands the slash to VoiceOver: \"\(filterLabel)\"")
        XCTAssertTrue(filterLabel.contains("Bereiche") && filterLabel.contains("von"),
                      "the filter button says neither what it is nor how many: \"\(filterLabel)\"")
        attachShot(app, "calendar-largest-text")




        filter.tap()
        XCTAssertTrue(anyElement(app, "calendar.filter.sheet").waitForExistence(timeout: 5),
                      "the filter does not open the filter sheet at the largest text size")



        let done = waitUntilHittable(app.buttons.matching(identifier: "calendar.filter.done"))
        XCTAssertTrue(done.isHittable, "the filter sheet's \"Fertig\" cannot be touched")
        done.tap()
        XCTAssertTrue(waitUntilElementIsGone(anyElement(app, "calendar.filter.sheet")),
                      "the filter sheet does not close at the largest text size")










        let todayInTitle = "\(dayNumber(today)). "
        switchTo(app, "Woche")
        hittable(app.buttons.matching(identifier: "week.next")).tap()
        switchTo(app, "Monat")
        XCTAssertFalse(anyElement(app, "calendar.daylist.title").label.contains(todayInTitle),
                       "a week forward and the day list still says today, so this proves nothing: "
                       + anyElement(app, "calendar.daylist.title").label)
        hittable(app.buttons.matching(identifier: "calendar.today")).tap()
        XCTAssertTrue(anyElement(app, "calendar.daylist.title").label.contains(todayInTitle),
                      "\"Heute\" did not come back to today: "
                      + anyElement(app, "calendar.daylist.title").label)
        XCTAssertTrue(dayCell(app, today).isSelected,
                      "\"Heute\" came back to today's month but did not choose today")
    }












    @MainActor
    func test_A4_1_theDayViewShowsTheDeadlineOfItsDay() throws {
        let app = launchApp()

        let deadlineDay = makeTaskWithADeadline(app)

        openCalendar(app)
        dayCell(app, deadlineDay).tap()
        let open = hittable(app.buttons.matching(identifier: "calendar.daylist.open"))
        XCTAssertTrue(open.waitForExistence(timeout: 5), "the day list has no way into the day view")
        open.tap()
        XCTAssertTrue(anyElement(app, "day.grid").waitForExistence(timeout: 5),
                      "the day view did not open")

        XCTAssertTrue(anyElement(app, "day.deadlines").exists,
                      "the day view has no deadline line, although its day carries a deadline")
        XCTAssertTrue(scrolled(app, app.descendants(matching: .any)
                        .matching(NSPredicate(format: "label CONTAINS %@", deadlineTask)))
                        .waitForExistence(timeout: 5),
                      "the day view does not name the task whose deadline falls on this day")
        attachShot(app, "calendar-day-deadline")
    }









    @MainActor
    func test_A4_2_oneTapOnTheDayTheMonthShowsAsChosenOpensIt() throws {
        let app = launchApp()
        openCalendar(app)

        let cell = dayCell(app, Date())
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "the month has no cell for today")
        XCTAssertTrue(cell.isSelected,
                      "the month does not show today as the chosen day before anything is tapped")

        cell.tap()
        XCTAssertTrue(anyElement(app, "day.grid").waitForExistence(timeout: 5),
                      "one tap on the day the month already shows as chosen did not open the day view")
        attachShot(app, "calendar-one-tap-opens")
    }










    @MainActor
    func test_A4_5_hidingAnAreaOnTheBereicheScreenReachesTheCalendarTab() throws {
        let app = launchApp()

        let deadlineDay = makeTaskWithADeadline(app)

        openCalendar(app)
        dayCell(app, deadlineDay).tap()
        XCTAssertTrue(scrolled(app, dayListRowQuery(app, deadlineTask)).waitForExistence(timeout: 5),
                      "the deadline is not a line of its day's list before the area is hidden, so "
                      + "the assertion that hiding takes it away could not fail")

        let tick = app.switches.matching(
            NSPredicate(format: "label CONTAINS %@", "\(deadlineArea) anzeigen"))
        openAreas(app)
        ensureSwitch(app, tick, isOn: true)
        XCTAssertTrue(flip(app, tick), "the tick for \"\(deadlineArea)\" did not move")



        barEntry(app, "Kalender").tap()
        XCTAssertTrue(anyElement(app, "calendar.month").waitForExistence(timeout: 5),
                      "the Kalender tab did not come back")
        XCTAssertTrue(waitUntilElementIsGone(atTop(app, dayListRowQuery(app, deadlineTask))),
                      "the calendar tab still holds the task of an area that was hidden under "
                      + "\"Mehr\", without a tap to force a redraw")
        attachShot(app, "calendar-filter-without-a-tap")


        openAreas(app)
        ensureSwitch(app, tick, isOn: true)
    }



















    @MainActor
    func test_theMonthsNameStandsOnlyOnce() throws {
        let app = launchApp()
        openCalendar(app)

        let title = anyElement(app, "calendar.title")
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the month has no name")
        let name = title.label
        XCTAssertFalse(name.isEmpty, "the month's name is empty, so the count below proves nothing")

        let sameWords = app.staticTexts.matching(NSPredicate(format: "label == %@", name))
        XCTAssertEqual(sameWords.count, 1,
                       "\"\(name)\" stands \(sameWords.count) times on the Kalender tab")
    }












    @MainActor
    func test_theMonatWocheSwitchIsNotSqueezedToItsFirstLetters() throws {
        let app = launchApp()
        openCalendar(app)

        let mode = anyElement(app, "calendar.mode")
        XCTAssertTrue(mode.waitForExistence(timeout: 5), "the Kalender tab has no Monat/Woche switch")
        XCTAssertGreaterThan(mode.frame.width, 100,
                             "the switch is \(Int(mode.frame.width)) pt wide, which is not enough "
                             + "for \"Monat\" and \"Woche\"")
    }







    @MainActor
    func test_theWeeksRangeStandsOnOneLine() throws {
        let app = launchApp()
        openCalendar(app)
        switchTo(app, "Woche")

        let range = anyElement(app, "week.title")
        XCTAssertTrue(range.waitForExistence(timeout: 5), "the week has no range")
        XCTAssertLessThan(range.frame.height, 32,
                          "the week's range \"\(range.label)\" is \(Int(range.frame.height)) pt "
                          + "tall, so it is wrapped onto more than one line")
    }









    @MainActor
    func test_theDayViewNamesItsDayInFull() throws {
        let app = launchApp()
        openCalendar(app)
        let today = Date()


        let cell = dayCell(app, today)
        XCTAssertTrue(cell.waitForExistence(timeout: 20), "the month has no cell for today")
        cell.tap()
        XCTAssertTrue(anyElement(app, "day.grid").waitForExistence(timeout: 5), "no day view")

        let title = anyElement(app, "day.title")
        XCTAssertTrue(title.waitForExistence(timeout: 5),
                      "the day view does not name its day in the view itself")


        let year = String(Calendar.current.component(.year, from: today))
        XCTAssertTrue(title.label.contains("\(dayNumber(today)). "),
                      "the day's name does not carry its day number: \(title.label)")
        XCTAssertTrue(title.label.contains(year),
                      "the day's name does not carry its year: \(title.label)")
        attachShot(app, "calendar-day-title")
    }
}
