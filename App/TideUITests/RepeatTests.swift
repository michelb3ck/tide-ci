import XCTest
















final class RepeatTests: XCTestCase {



    private let intervalTask = "Zahnarzt anrufen"
    private let countTask = "Klavier ueben"
    private let plainTask = "Einmalige Besorgung"
    private let fixedTask = "Muellt rausbringen"



    private func openTasks(_ app: XCUIApplication) {
        XCTAssertTrue(barEntry(app, "Kalender").waitForExistence(timeout: 20), "the app did not start")
        barEntry(app, "Aufgaben").tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "tasks.list")
                        .firstMatch.waitForExistence(timeout: 5),
                      "the Aufgaben tab shows no task list")
    }

    private func taskRowQuery(_ app: XCUIApplication, _ title: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title))
    }





    private func removeTaskLeftovers(_ app: XCUIApplication, named title: String,
                                     file: StaticString = #filePath, line: UInt = #line) {
        var removed = 0
        while true {
            backToTop(app)
            let row = scrolled(app, taskRowQuery(app, title), swipes: 12)
            guard row.exists else { break }
            guard removed < 5 else {
                XCTFail("a task named \"\(title)\" is still in the list after five deletions",
                        file: file, line: line)
                break
            }
            row.tap()
            let edit = scrolled(app, app.buttons.matching(identifier: "task.details.edit"))
            XCTAssertTrue(edit.waitForExistence(timeout: 5),
                          "a leftover task \"\(title)\" opened no details screen", file: file, line: line)
            guard edit.exists else { break }
            edit.tap()
            let delete = scrolled(app, app.buttons.matching(identifier: "task.delete"))
            XCTAssertTrue(delete.waitForExistence(timeout: 5),
                          "the form of the leftover \"\(title)\" carries no \"task.delete\"",
                          file: file, line: line)
            guard delete.exists else { break }
            delete.tap()
            _ = waitUntilElementIsGone(row)
            removed += 1
        }
        backToTop(app)
    }







    private func chooseRepeat(_ app: XCUIApplication, _ raw: String, expecting sentence: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        scrolled(app, app.buttons.matching(identifier: "task.repeat")).tap()
        let choice = scrolled(app, app.buttons.matching(identifier: "task.repeat.choice.\(raw)"))
        XCTAssertTrue(choice.waitForExistence(timeout: 5),
                      "the repeat sheet has no \"\(raw)\"", file: file, line: line)
        choice.tap()
        XCTAssertTrue(waitUntilRepeatRowSays(app, sentence),
                      "the repeat row does not carry \"\(sentence)\" after the choice",
                      file: file, line: line)
    }

    private func repeatRow(_ app: XCUIApplication) -> XCUIElement {
        scrolled(app, app.buttons.matching(identifier: "task.repeat"))
    }









    private func waitUntilRepeatRowSays(_ app: XCUIApplication, _ text: String,
                                        timeout: TimeInterval = 5) -> Bool {
        let query = app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND value CONTAINS %@", "task.repeat", text))
        return query.firstMatch.waitForExistence(timeout: timeout)
    }

    private func stepper(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        scrolled(app, app.steppers.matching(identifier: identifier))
    }


    private func valueText(_ app: XCUIApplication, _ identifier: String) -> String {
        hittable(app.staticTexts.matching(identifier: identifier)).label
    }

    private func detailsText(_ app: XCUIApplication, _ identifier: String) -> String {
        let element = scrolled(app, app.staticTexts.matching(identifier: identifier))
        XCTAssertTrue(element.waitForExistence(timeout: 5), "the details screen has no \"\(identifier)\"")
        return element.label
    }


    private func addTask(_ app: XCUIApplication, titled title: String) {
        hittable(app.buttons.matching(identifier: "tasks.add")).tap()
        replaceText(app, "task.title", with: title)
    }

    private func save(_ app: XCUIApplication) {
        hittable(app.buttons.matching(identifier: "task.save")).tap()
    }


    private func openDetails(_ app: XCUIApplication, _ title: String) {
        let row = scrolled(app, taskRowQuery(app, title))
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the list has no task \"\(title)\"")
        row.tap()
        XCTAssertTrue(scrolled(app, app.buttons.matching(identifier: "task.details.edit"))
                        .waitForExistence(timeout: 5),
                      "the task \"\(title)\" opened no details screen")
    }







    @MainActor
    func test_A2_12_aRepeatIsSetOnATaskAndItsParameterReachesTheDatabase() throws {
        let app = launchApp()
        openTasks(app)
        removeTaskLeftovers(app, named: intervalTask)

        addTask(app, titled: intervalTask)
        XCTAssertTrue((repeatRow(app).value as? String ?? "").contains("Keine"),
                      "a new task does not start without a repeat: "
                      + "\"\(repeatRow(app).value as? String ?? "")\"")

        chooseRepeat(app, "sinceDone", expecting: "Alle 14 Tage nach Erledigung")
        XCTAssertEqual(valueText(app, "task.repeat.interval.value"), "14 Tage",
                       "the chosen rule's own start value is not on the screen")



        for _ in 0..<13 { stepper(app, "task.repeat.interval").buttons.element(boundBy: 0).tap() }
        XCTAssertEqual(valueText(app, "task.repeat.interval.value"), "1 Tag",
                       "the field says \"1 Tage\", which is not German")
        XCTAssertTrue(waitUntilRepeatRowSays(app, "Jeden Tag nach Erledigung"),
                      "the row does not follow the stepper to the bottom of its range")
        for _ in 0..<13 { stepper(app, "task.repeat.interval").buttons.element(boundBy: 1).tap() }
        XCTAssertEqual(valueText(app, "task.repeat.interval.value"), "14 Tage",
                       "the interval did not come back up")


        stepper(app, "task.repeat.interval").buttons.element(boundBy: 1).tap()
        XCTAssertTrue(waitUntilRepeatRowSays(app, "Alle 15 Tage nach Erledigung"),
                      "the row does not follow the stepper")


        stepper(app, "task.repeat.lead").buttons.element(boundBy: 1).tap()
        XCTAssertEqual(valueText(app, "task.repeat.lead.value"), "1",
                       "the lead time did not move")




        attachShot(app, "repeat-editor-interval")

        save(app)
        openDetails(app, intervalTask)
        XCTAssertTrue(detailsText(app, "task.details.repeat").contains("Alle 15 Tage nach Erledigung"),
                      "the saved task did not keep its repeat")
        XCTAssertEqual(detailsText(app, "task.details.repeat.lead"), "Erscheint 1 Tag vorher",
                       "the saved task did not keep its lead time")
        attachShot(app, "repeat-details-line")
    }











    @MainActor
    func test_A2_12_theFixedKindKeepsItsWeekday() throws {
        let app = launchApp()
        openTasks(app)
        removeTaskLeftovers(app, named: fixedTask)

        addTask(app, titled: fixedTask)
        chooseRepeat(app, "fixed", expecting: "Jeden Montag um 9 Uhr")
        XCTAssertEqual(valueText(app, "task.repeat.weekday.value"), "Montag",
                       "the chosen rule's own start weekday is not on the screen")
        XCTAssertTrue(scrolled(app, app.descendants(matching: .any)
                                .matching(identifier: "task.repeat.time")).exists,
                      "the fixed kind shows no time at all")

        stepper(app, "task.repeat.weekday").buttons.element(boundBy: 1).tap()
        XCTAssertEqual(valueText(app, "task.repeat.weekday.value"), "Dienstag",
                       "the weekday stepper moved nothing")
        XCTAssertTrue(waitUntilRepeatRowSays(app, "Jeden Dienstag um 9 Uhr"),
                      "the row does not follow the weekday stepper")
        attachShot(app, "repeat-editor-fixed")

        save(app)
        openDetails(app, fixedTask)
        XCTAssertTrue(detailsText(app, "task.details.repeat").contains("Jeden Dienstag um 9 Uhr"),
                      "the saved task did not keep its weekday: "
                      + detailsText(app, "task.details.repeat"))
    }


    @MainActor
    func test_A2_12_aRepeatCanBeTakenOffAgain() throws {
        let app = launchApp()
        openTasks(app)
        removeTaskLeftovers(app, named: countTask)

        addTask(app, titled: countTask)
        chooseRepeat(app, "countPerPeriod", expecting: "4 mal in 7 Tagen")
        save(app)

        openDetails(app, countTask)



        XCTAssertTrue(detailsText(app, "task.details.repeat").contains("4 mal in 7 Tagen"),
                      "the saved task has no repeat to take off: "
                      + detailsText(app, "task.details.repeat"))
        hittable(app.buttons.matching(identifier: "task.details.edit")).tap()












        XCTAssertTrue(repeatRow(app).waitForExistence(timeout: 5),
                      "the edit form has no repeat row")
        XCTAssertTrue(waitUntilRepeatRowSays(app, "4 mal in 7 Tagen"),
                      "the form did not open on the repeat the task has: "
                      + "\"\(repeatRow(app).value as? String ?? "")\"")
        XCTAssertTrue(scrolled(app, app.steppers.matching(identifier: "task.repeat.count")).exists,
                      "the form shows no parameters for the repeat it opened on")
        chooseRepeat(app, "none", expecting: "Keine")
        XCTAssertFalse(scrolled(app, app.steppers.matching(identifier: "task.repeat.count")).exists,
                       "the parameters of a repeat that is off are still on the screen")
        save(app)







        XCTAssertTrue(scrolled(app, app.buttons.matching(identifier: "task.details.edit"))
                        .waitForExistence(timeout: 5),
                      "\"Sichern\" did not come back to the details screen")
        XCTAssertTrue(detailsText(app, "task.details.repeat").contains("Keine"),
                      "the task still repeats after the repeat was taken off")
    }









    @MainActor
    func test_A2_12_theSpokenRepeatCarriesNoSymbol() throws {
        let app = launchApp()
        openTasks(app)
        removeTaskLeftovers(app, named: countTask)

        addTask(app, titled: countTask)




        chooseRepeat(app, "fixed", expecting: "Jeden Montag um 9 Uhr")
        XCTAssertEqual(repeatRow(app).value as? String, "Jeden Montag um 9 Uhr",
                       "the clock of a fixed repeat is not said in words")
        XCTAssertFalse((repeatRow(app).value as? String ?? "").contains(":"),
                       "a screen reader is handed the clock as a colon")
        XCTAssertFalse(repeatRow(app).label.contains(":"),
                       "the row's own label hands the colon to a screen reader: "
                       + "\"\(repeatRow(app).label)\"")

        chooseRepeat(app, "countPerPeriod", expecting: "4 mal in 7 Tagen")
        XCTAssertEqual(repeatRow(app).value as? String, "4 mal in 7 Tagen",
                       "the repeat row does not say its sentence as words")
        XCTAssertFalse((repeatRow(app).value as? String ?? "").contains("×"),
                       "a screen reader is handed the symbol")
        XCTAssertFalse(repeatRow(app).label.contains("×"),
                       "the row's own label hands the symbol to a screen reader: "
                       + "\"\(repeatRow(app).label)\"")
        XCTAssertFalse(repeatRow(app).label.contains(":"),
                       "the row's label reads a clock out as a colon")

        save(app)
        openDetails(app, countTask)


        XCTAssertFalse(detailsText(app, "task.details.repeat").contains("×"),
                       "the details line is read out with the symbol in it")
        XCTAssertTrue(detailsText(app, "task.details.repeat").contains("4 mal in 7 Tagen"),
                      "the details line does not say the repeat as words")
    }







    @MainActor
    func test_A2_11_aTaskThatIsNoBlockShowsNoBlockLine() throws {
        let app = launchApp()
        openTasks(app)
        removeTaskLeftovers(app, named: plainTask)

        addTask(app, titled: plainTask)
        save(app)
        openDetails(app, plainTask)
        XCTAssertFalse(scrolled(app, app.staticTexts.matching(identifier: "task.details.group")).exists,
                       "a task that was never split is shown as a block of a group")
    }
}
