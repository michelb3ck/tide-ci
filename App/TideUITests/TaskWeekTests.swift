import XCTest



















final class TaskWeekTests: XCTestCase {


    private let uniArea = "Uni"
    private let uniAreaId = "11111111-0000-4000-8000-000000000001"
    private let privatArea = "Privat"

    private let weekTask = "Woche: Statistik wiederholen"
    private let looseWeekTask = "Woche: Gartenschlauch suchen"




    private func openTaskTab(_ app: XCUIApplication) {
        XCTAssertTrue(barEntry(app, "Kalender").waitForExistence(timeout: 20), "the app did not start")
        barEntry(app, "Aufgaben").tap()






        if !anyElement(app, "tasks.list").waitForExistence(timeout: 5),
           anyElement(app, "tasks.week").exists {
            switchTo(app, "Liste")
        }
        XCTAssertTrue(anyElement(app, "tasks.list").waitForExistence(timeout: 5),
                      "the Aufgaben tab shows no task list")
    }



    private func anyElement(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func anyElements(_ app: XCUIApplication, _ identifier: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: identifier)
    }




    private func switchTo(_ app: XCUIApplication, _ word: String) {
        XCTAssertTrue(anyElement(app, "tasks.mode").exists,
                      "the Aufgaben tab has no Liste/Woche switch")
        let byWord = app.buttons.matching(NSPredicate(format: "label == %@", word))
        var segment = hittable(byWord)
        if !segment.waitForExistence(timeout: 2) {
            hittable(app.buttons.matching(identifier: "tasks.mode")).tap()
            segment = hittable(byWord)
            if !segment.waitForExistence(timeout: 2) {
                segment = hittable(app.descendants(matching: .any)
                    .matching(NSPredicate(format: "label == %@", word)))
            }
        }
        XCTAssertTrue(segment.waitForExistence(timeout: 5), "the switch has no \"\(word)\"")
        segment.tap()
    }


    private func openWeek(_ app: XCUIApplication) {
        switchTo(app, "Woche")
        XCTAssertTrue(anyElement(app, "tasks.week").waitForExistence(timeout: 5),
                      "the switch did not show the week")
    }


    private func key(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }






    private func dayKey(_ daysFromToday: Int) -> String {
        let calendar = weekCalendar()
        let today = calendar.startOfDay(for: Date())
        return key(calendar.date(byAdding: .day, value: daysFromToday, to: today) ?? today)
    }

    private func daySection(_ app: XCUIApplication, _ daysFromToday: Int) -> XCUIElement {
        anyElement(app, "tasks.week.day.\(dayKey(daysFromToday))")
    }


    private func weekCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        calendar.firstWeekday = 2
        return calendar
    }









    private func weekDayKey(_ index: Int) -> String {
        let calendar = weekCalendar()
        let today = calendar.startOfDay(for: Date())
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let day = calendar.date(byAdding: .day, value: index, to: weekStart) ?? weekStart
        return key(day)
    }


    private func germanWords(_ date: Date, _ format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = format
        return formatter.string(from: date)
    }





    private func drawsColumns(_ app: XCUIApplication) -> Bool { app.frame.width >= 700 }




    private func reached(_ app: XCUIApplication, _ query: XCUIElementQuery) -> XCUIElement {




        if drawsColumns(app) {
            _ = scrolledRight(app, query, over: anyElement(app, "tasks.week.columns"))
        }
        return scrolled(app, query)
    }



    private func cardQuery(_ app: XCUIApplication, _ title: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@",
                        "tasks.card.", title))
    }



    private func makeTask(_ app: XCUIApplication, _ title: String, area: String?) {
        hittable(app.buttons.matching(identifier: "tasks.add")).tap()
        replaceText(app, "task.title", with: title)
        if let area {
            hittable(app.buttons.matching(identifier: "task.area")).tap()
            let choice = scrolled(app, app.buttons.matching(NSPredicate(format: "label == %@", area)))
            XCTAssertTrue(choice.waitForExistence(timeout: 5), "the area sheet has no \"\(area)\"")
            choice.tap()
            XCTAssertTrue(waitUntilLabelContains(app, "task.area", area),
                          "the area chooser's choice did not reach the row")
        }
        hittable(app.buttons.matching(identifier: "task.save")).tap()
        XCTAssertTrue(scrolled(app, cardQuery(app, title)).waitForExistence(timeout: 5),
                      "after saving there is no \"tasks.card.…\" whose label begins with \"\(title)\"")
    }




    private func removeLeftoverTask(_ app: XCUIApplication, named title: String,
                                    file: StaticString = #filePath, line: UInt = #line) {
        var removed = 0
        while true {
            backToTop(app)
            if drawsColumns(app) {

                _ = scrolledRight(app, cardQuery(app, title), over: anyElement(app, "tasks.columns"))
            }
            let row = scrolled(app, cardQuery(app, title), swipes: 12)
            guard row.exists else { break }
            guard removed < 5 else {
                XCTFail("a task named \"\(title)\" is still in the list after five deletions",
                        file: file, line: line)
                break
            }
            row.tap()
            let edit = scrolled(app, app.buttons.matching(identifier: "task.details.edit"))
            guard edit.waitForExistence(timeout: 5) else {
                XCTFail("a leftover task \"\(title)\" opened no details screen", file: file, line: line)
                break
            }
            edit.tap()
            let delete = scrolled(app, app.buttons.matching(identifier: "task.delete"))
            guard delete.waitForExistence(timeout: 5) else {
                XCTFail("the form of \"\(title)\" carries no \"task.delete\"", file: file, line: line)
                break
            }
            delete.tap()
            _ = waitUntilElementIsGone(row)
            removed += 1
        }
        backToTop(app)
    }


    private func showEveryArea(_ app: XCUIApplication) {
        openAreas(app)
        for name in [uniArea, privatArea] {
            ensureSwitch(app, app.switches.matching(
                NSPredicate(format: "label CONTAINS %@", "\(name) anzeigen")), isOn: true)
        }
    }









    @MainActor
    func test_theListeWocheSwitchShowsTheWeekAndItsArrowsMoveAWeek() throws {
        let app = launchApp()
        openTaskTab(app)

        openWeek(app)
        XCTAssertFalse(anyElement(app, "tasks.list").exists,
                       "the list and the week are on the screen at the same time")
        XCTAssertTrue(anyElement(app, "tasks.week.title").exists, "the week has no range")



        XCTAssertTrue(reached(app, anyElements(app, "tasks.week.day.\(dayKey(0))")).exists,
                      "the week of today has no section for today (\(dayKey(0)))")

        let thisWeek = anyElement(app, "tasks.week.title").label
        hittable(app.buttons.matching(identifier: "tasks.week.next")).tap()
        XCTAssertTrue(reached(app, anyElements(app, "tasks.week.day.\(dayKey(7))")).exists,
                      "one tap forward does not show the day seven days from today (\(dayKey(7)))")
        XCTAssertNotEqual(anyElement(app, "tasks.week.title").label, thisWeek,
                          "one tap forward did not change the week's range")
        XCTAssertTrue(waitUntilElementIsGone(daySection(app, 0)),
                      "one tap forward left today in the week")

        let nextWeek = anyElement(app, "tasks.week.title").label
        hittable(app.buttons.matching(identifier: "tasks.week.next")).tap()
        XCTAssertTrue(reached(app, anyElements(app, "tasks.week.day.\(dayKey(14))")).exists,
                      "two taps forward do not show the day fourteen days from today (\(dayKey(14)))")
        XCTAssertNotEqual(anyElement(app, "tasks.week.title").label, nextWeek,
                          "the second tap forward did not change the week's range")

        hittable(app.buttons.matching(identifier: "tasks.week.prev")).tap()
        XCTAssertEqual(anyElement(app, "tasks.week.title").label, nextWeek,
                       "one tap back does not give the week the second tap forward left")
        hittable(app.buttons.matching(identifier: "tasks.week.prev")).tap()
        XCTAssertTrue(reached(app, anyElements(app, "tasks.week.day.\(dayKey(0))")).exists,
                      "two taps back do not come back to the week that holds today")
        XCTAssertEqual(anyElement(app, "tasks.week.title").label, thisWeek,
                       "two taps back do not give the same range the week started with")
        attachShot(app, "tasks-week")

        switchTo(app, "Liste")
        XCTAssertTrue(anyElement(app, "tasks.list").waitForExistence(timeout: 5),
                      "the switch did not come back to the list")
    }






    @MainActor
    func test_theModeIsKeptAcrossALaunchAndTheWeekStartsAtToday() throws {
        var app = launchApp()
        openTaskTab(app)
        openWeek(app)
        hittable(app.buttons.matching(identifier: "tasks.week.next")).tap()
        XCTAssertTrue(reached(app, anyElements(app, "tasks.week.day.\(dayKey(7))")).exists,
                      "the week did not move forward before the relaunch")

        app.terminate()
        app = launchApp()
        barEntry(app, "Aufgaben").tap()
        XCTAssertTrue(anyElement(app, "tasks.week").waitForExistence(timeout: 20),
                      "the tab came back as the list, so \"Woche\" was not remembered")
        XCTAssertTrue(reached(app, anyElements(app, "tasks.week.day.\(dayKey(0))")).exists,
                      "the week after a launch is not the week that holds today (\(dayKey(0)))")


        switchTo(app, "Liste")
        XCTAssertTrue(anyElement(app, "tasks.list").waitForExistence(timeout: 5),
                      "the switch did not come back to the list")
    }









    @MainActor
    func test_everyOpenTaskIsInIrgendwannAndADayWithNothingSaysSo() throws {
        let app = launchApp()
        showEveryArea(app)
        openTaskTab(app)
        removeLeftoverTask(app, named: looseWeekTask)
        makeTask(app, looseWeekTask, area: nil)

        openWeek(app)
        let bucket = reached(app, anyElements(app, "tasks.week.someday"))
        XCTAssertTrue(bucket.exists, "the week has no \"Irgendwann\"")
        XCTAssertTrue(reached(app, cardQuery(app, looseWeekTask)).exists,
                      "a task with no slot is in neither a day nor \"Irgendwann\"")





        backToTop(app)
        XCTAssertTrue(reached(app, anyElements(app, "tasks.week.day.\(dayKey(0)).empty")).exists,
                      "today has no task and no event, and the week does not say so")
        attachShot(app, "tasks-week-someday")

        switchTo(app, "Liste")
        removeLeftoverTask(app, named: looseWeekTask)
    }

















    @MainActor
    func test_theIrgendwannTrayStaysReachableWhileTheWeekIsScrolledSideways() throws {
        let app = launchApp()
        showEveryArea(app)
        openTaskTab(app)
        removeLeftoverTask(app, named: looseWeekTask)
        makeTask(app, looseWeekTask, area: nil)

        openWeek(app)
        XCTAssertTrue(reached(app, anyElements(app, "tasks.week.day.\(weekDayKey(6))")).exists,
                      "the week has no section for its Sunday (\(weekDayKey(6)))")
        XCTAssertTrue(reached(app, anyElements(app, "tasks.week.someday")).isHittable,
                      "\"Irgendwann\" cannot be touched once the week is scrolled to its last day")
        attachShot(app, "tasks-week-tray-after-sideways")

        switchTo(app, "Liste")
        removeLeftoverTask(app, named: looseWeekTask)
    }












    @MainActor
    func test_A4_5_hidingAnAreaTakesItsTaskOffTheWeek() throws {
        let app = launchApp()
        showEveryArea(app)
        openTaskTab(app)
        removeLeftoverTask(app, named: weekTask)
        removeLeftoverTask(app, named: looseWeekTask)
        makeTask(app, weekTask, area: uniArea)
        makeTask(app, looseWeekTask, area: nil)

        openWeek(app)
        XCTAssertTrue(reached(app, cardQuery(app, weekTask)).exists,
                      "the task of \"\(uniArea)\" is not in the week before the filter")

        hittable(app.buttons.matching(identifier: "tasks.filter")).tap()
        let tick = app.switches.matching(identifier: "tasks.filter.\(uniAreaId)")
        XCTAssertTrue(hittable(tick).waitForExistence(timeout: 5),
                      "the filter sheet has no tick for \"\(uniArea)\"")
        ensureSwitch(app, tick, isOn: false)
        hittable(app.buttons.matching(identifier: "tasks.filter.done")).tap()

        XCTAssertTrue(anyElement(app, "tasks.week").waitForExistence(timeout: 5),
                      "the filter sheet left the week")
        XCTAssertTrue(reached(app, anyElements(app, "tasks.week.someday")).exists,
                      "the week has no \"Irgendwann\" after the filter")


        XCTAssertTrue(reached(app, cardQuery(app, looseWeekTask)).exists,
                      "the task with no area is gone from the week as well, so the filter hid "
                      + "more than the area that was ticked off")
        XCTAssertEqual(cardQuery(app, weekTask).count, 0,
                       "the task of a hidden area still stands in the week beside the task with "
                       + "no area")

        switchTo(app, "Liste")
        showEveryArea(app)
        openTaskTab(app)
        removeLeftoverTask(app, named: weekTask)
        removeLeftoverTask(app, named: looseWeekTask)
    }






    @MainActor
    func test_A4_8_theWeeksHeadersSayWordsAndNoSymbol() throws {
        let app = launchApp()
        showEveryArea(app)
        openTaskTab(app)
        removeLeftoverTask(app, named: looseWeekTask)
        makeTask(app, looseWeekTask, area: nil)

        openWeek(app)


        let today = reached(app, anyElements(app, "tasks.week.day.\(dayKey(0))"))
        XCTAssertTrue(today.exists, "the week has no section for today")
        let todayLabel = today.label



        let weekdayWord = germanWords(Date(), "EEEE")
        let monthWord = germanWords(Date(), "MMMM")
        XCTAssertTrue(todayLabel.contains(weekdayWord),
                      "today's header does not say \"\(weekdayWord)\": \"\(todayLabel)\"")
        XCTAssertTrue(todayLabel.contains(monthWord),
                      "today's header does not say \"\(monthWord)\": \"\(todayLabel)\"")
        XCTAssertFalse(todayLabel.contains("/"), "a day header reads out a slash: \"\(todayLabel)\"")
        XCTAssertFalse(todayLabel.contains("≈"),
                       "a day header reads out the estimate sign: \"\(todayLabel)\"")

        let bucket = reached(app, anyElements(app, "tasks.week.someday"))
        XCTAssertTrue(bucket.exists, "the week has no \"Irgendwann\"")
        let bucketLabel = bucket.label
        XCTAssertTrue(bucketLabel.contains("Irgendwann"),
                      "the bucket is called \"\(bucketLabel)\"")




        XCTAssertTrue(bucketLabel.contains("Aufgabe"),
                      "the bucket does not say what it holds: \"\(bucketLabel)\"")




        let spokenCount = Int(bucketLabel.components(separatedBy: " ").dropLast().last ?? "")
        XCTAssertNotNil(spokenCount,
                        "\"Irgendwann\" does not say how many tasks it holds: \"\(bucketLabel)\"")
        XCTAssertGreaterThanOrEqual(spokenCount ?? 0, 1,
                                    "this test made a task with no day, so the bucket holds at "
                                    + "least one: \"\(bucketLabel)\"")
        XCTAssertFalse(bucketLabel.contains("/"),
                       "\"Irgendwann\" reads out a slash: \"\(bucketLabel)\"")

        let card = reached(app, cardQuery(app, looseWeekTask))
        XCTAssertTrue(card.exists, "the task is not in the week")
        XCTAssertFalse(card.label.contains("≈"),
                       "a card of the week reads out the estimate sign: \"\(card.label)\"")

        switchTo(app, "Liste")
        removeLeftoverTask(app, named: looseWeekTask)
    }



    @MainActor
    func test_A4_8_theWeeksControlsAreReachableAtTheLargestTextSize() throws {
        let app = launchApp(["-UIPreferredContentSizeCategoryName",
                             "UICTContentSizeCategoryAccessibilityXXXL"])
        openTaskTab(app)

        removeLeftoverTask(app, named: looseWeekTask)
        makeTask(app, looseWeekTask, area: nil)

        openWeek(app)
        XCTAssertTrue(hittable(app.buttons.matching(identifier: "tasks.week.prev")).isHittable,
                      "the arrow back cannot be touched at the largest text size")
        XCTAssertTrue(hittable(app.buttons.matching(identifier: "tasks.week.next")).isHittable,
                      "the arrow forward cannot be touched at the largest text size")
        XCTAssertTrue(anyElement(app, "tasks.week.title").exists,
                      "the week's range is gone at the largest text size")
        XCTAssertTrue(reached(app, anyElements(app, "tasks.week.day.\(dayKey(0))")).isHittable,
                      "today cannot be reached in the week at the largest text size")
        XCTAssertTrue(reached(app, anyElements(app, "tasks.week.someday")).isHittable,
                      "\"Irgendwann\" cannot be reached at the largest text size")
        attachShot(app, "tasks-week-largest-text")

        switchTo(app, "Liste")
        removeLeftoverTask(app, named: looseWeekTask)
    }











    @MainActor
    func test_A17_2_theWeeksDaysStandSideBySideWhereThereIsRoomAndUnderEachOtherWhereThereIsNot() throws {
        let app = launchApp()
        openTaskTab(app)
        openWeek(app)



        let first = anyElement(app, "tasks.week.day.\(weekDayKey(0))")
        XCTAssertTrue(first.waitForExistence(timeout: 5),
                      "the week has no section for its Monday (\(weekDayKey(0)))")
        let second = anyElement(app, "tasks.week.day.\(weekDayKey(1))")
        XCTAssertTrue(second.waitForExistence(timeout: 5),
                      "the week has no section for its Tuesday (\(weekDayKey(1)))")
        let firstFrame = first.frame
        let secondFrame = second.frame

        if drawsColumns(app) {
            XCTAssertEqual(firstFrame.minY, secondFrame.minY, accuracy: 20,
                           "two days of the week do not stand at the same height, so they are no columns")
            XCTAssertGreaterThan(secondFrame.minX, firstFrame.minX,
                                 "tomorrow does not stand to the right of today")
        } else {
            XCTAssertEqual(firstFrame.minX, secondFrame.minX, accuracy: 20,
                           "two days of the week do not share a left edge, so they are no sections")
            XCTAssertGreaterThan(secondFrame.minY, firstFrame.minY,
                                 "tomorrow does not stand under today")
        }
        attachShot(app, "tasks-week-shape")

        switchTo(app, "Liste")
        XCTAssertTrue(anyElement(app, "tasks.list").waitForExistence(timeout: 5),
                      "the switch did not come back to the list")
    }
}
