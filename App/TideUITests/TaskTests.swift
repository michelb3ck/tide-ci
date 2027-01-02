import XCTest













final class TaskTests: XCTestCase {



    private let mark = "≈"
    private let spokenMark = "ungefähr"

    private let estimateKind = "Schätzart"
    private let firstTask = "Erste Besorgung"
    private let secondTask = "Zweite Besorgung"




    private let sameKind = "Gleichart"
    private let sameTask = "Erste Gleichbesorgung"
    private let sameSecondTask = "Zweite Gleichbesorgung"
    private let spokenTask = "Gesprochene Aufgabe"
    private let filterArea = "Familie"
    private let filterTask = "Familienbesuch"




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



    private func taskRow(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        scrolled(app, taskRowQuery(app, title))
    }


    private func taskRowGone(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        atTop(app, taskRowQuery(app, title))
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
                          "a leftover task \"\(title)\" opened no details screen",
                          file: file, line: line)
            guard edit.exists else { break }
            edit.tap()
            let delete = scrolled(app, app.buttons.matching(identifier: "task.delete"))
            XCTAssertTrue(delete.waitForExistence(timeout: 5),
                          "the form of the leftover task \"\(title)\" carries no \"task.delete\"",
                          file: file, line: line)
            guard delete.exists else { break }
            delete.tap()


            _ = waitUntilElementIsGone(row)
            removed += 1
        }
        backToTop(app)
    }



    private func chooseKind(_ app: XCUIApplication, _ name: String) {
        hittable(app.buttons.matching(identifier: "task.kind")).tap()
        let choice = scrolled(app, app.buttons.matching(NSPredicate(format: "label == %@", name)))
        XCTAssertTrue(choice.waitForExistence(timeout: 5), "the kind sheet has no \"\(name)\"")
        choice.tap()
    }



    private func chooseArea(_ app: XCUIApplication, _ name: String) {
        hittable(app.buttons.matching(identifier: "task.area")).tap()
        let choice = scrolled(app, app.buttons.matching(NSPredicate(format: "label == %@", name)))
        XCTAssertTrue(choice.waitForExistence(timeout: 5), "the area sheet has no \"\(name)\"")
        choice.tap()
    }


    private func showSwitchQuery(_ app: XCUIApplication, _ name: String) -> XCUIElementQuery {
        app.switches.matching(NSPredicate(format: "label CONTAINS %@", "\(name) anzeigen"))
    }

    private func durationText(_ app: XCUIApplication) -> String {
        hittable(app.staticTexts.matching(identifier: "task.duration.value")).label
    }

    private func durationStepper(_ app: XCUIApplication) -> XCUIElement {
        hittable(app.steppers.matching(identifier: "task.duration"))
    }


    private func minutes(_ text: String) -> Int? {
        let digits = text.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits)
    }










    @MainActor
    func test_A2_3_anEstimateIsMarkedCorrectedOnceAndThenTaughtToTheKind() throws {
        var app = launchApp()

        openKinds(app)
        removeLeftovers(app, named: estimateKind, deleteIdentifier: "kind.delete")
        hittable(app.buttons.matching(identifier: "kinds.add")).tap()
        replaceText(app, "kind.name", with: estimateKind)
        hittable(app.buttons.matching(identifier: "kind.save")).tap()
        XCTAssertTrue(scrolled(app, app.buttons.matching(NSPredicate(format: "label CONTAINS %@", estimateKind)))
                        .waitForExistence(timeout: 5),
                      "the kind this test needs was not made")

        openTasks(app)
        removeTaskLeftovers(app, named: firstTask)
        removeTaskLeftovers(app, named: secondTask)


        hittable(app.buttons.matching(identifier: "tasks.add")).tap()
        replaceText(app, "task.title", with: firstTask)
        chooseKind(app, estimateKind)
        XCTAssertTrue(hittable(app.buttons.matching(identifier: "task.kind")).label.contains(estimateKind),
                      "the form does not show the kind that was chosen")

        let estimated = durationText(app)
        XCTAssertTrue(estimated.contains(mark),
                      "a duration nobody gave is not marked as an estimate: \"\(estimated)\"")
        XCTAssertEqual(minutes(estimated), 30, "a new kind's own 30 minutes, not something else")



        XCTAssertEqual(durationStepper(app).value as? String, "\(spokenMark) 30 Minuten",
                       "the stepper does not say the estimate as a word")


        durationStepper(app).buttons.element(boundBy: 1).tap()
        let corrected = durationText(app)
        XCTAssertFalse(corrected.contains(mark),
                       "the duration the user set is still marked as an estimate: \"\(corrected)\"")
        let correctedMinutes = try XCTUnwrap(minutes(corrected), "no number on the screen: \"\(corrected)\"")
        XCTAssertGreaterThan(correctedMinutes, 30, "the step up changed nothing")
        XCTAssertEqual(durationStepper(app).value as? String, "\(correctedMinutes) Minuten",
                       "the stepper still says the duration is an estimate")
        attachShot(app, "task-form-corrected")
        hittable(app.buttons.matching(identifier: "task.save")).tap()
        XCTAssertTrue(taskRow(app, firstTask).waitForExistence(timeout: 5),
                      "the new task is not in the list")


        app.terminate()
        app = launchApp()
        openTasks(app)
        taskRow(app, firstTask).tap()
        let details = hittable(app.staticTexts.matching(identifier: "task.details.duration"))
        XCTAssertTrue(details.waitForExistence(timeout: 5), "the details screen shows no duration")
        XCTAssertEqual(minutes(details.label), correctedMinutes,
                       "the duration did not survive the launch: \"\(details.label)\"")
        XCTAssertFalse(details.label.contains(spokenMark),
                       "a duration the user gave is read out as an estimate: \"\(details.label)\"")
        attachShot(app, "task-details-given")




        app.terminate()
        app = launchApp()
        openTasks(app)
        hittable(app.buttons.matching(identifier: "tasks.add")).tap()
        replaceText(app, "task.title", with: secondTask)
        chooseKind(app, estimateKind)
        let taught = durationText(app)
        XCTAssertEqual(minutes(taught), correctedMinutes,
                       "the correction did not change what the next task of that kind starts with: \"\(taught)\"")
        XCTAssertTrue(taught.contains(mark),
                      "the taught value is still a guess and has to be marked as one: \"\(taught)\"")
        hittable(app.buttons.matching(identifier: "task.save")).tap()
        XCTAssertTrue(taskRow(app, secondTask).waitForExistence(timeout: 5))


        removeTaskLeftovers(app, named: firstTask)
        removeTaskLeftovers(app, named: secondTask)
        XCTAssertTrue(waitUntilElementIsGone(taskRowGone(app, secondTask)),
                      "a task this test made is still in the list")
        openKinds(app)
        removeLeftovers(app, named: estimateKind, deleteIdentifier: "kind.delete")
    }



    @MainActor
    func test_theDetailsScreenShowsTheTaskAndTicksItOff() throws {
        var app = launchApp()
        openTasks(app)
        removeTaskLeftovers(app, named: "Mull rausbringen")

        hittable(app.buttons.matching(identifier: "tasks.add")).tap()
        replaceText(app, "task.title", with: "Mull rausbringen")
        chooseKind(app, "Haushalt")
        hittable(app.buttons.matching(identifier: "task.save")).tap()
        XCTAssertTrue(taskRow(app, "Mull rausbringen").waitForExistence(timeout: 5))

        taskRow(app, "Mull rausbringen").tap()
        let duration = hittable(app.staticTexts.matching(identifier: "task.details.duration"))
        XCTAssertTrue(duration.waitForExistence(timeout: 5), "the details screen shows no duration")


        XCTAssertTrue(duration.label.contains(spokenMark),
                      "an estimate is not read out as one: \"\(duration.label)\"")

        scrolled(app, app.buttons.matching(identifier: "task.details.done")).tap()
        XCTAssertTrue(waitUntilElementIsGone(taskRowGone(app, "Mull rausbringen"), timeout: 10),
                      "a task that was ticked off is still in the list of open tasks")

        app.terminate()
        app = launchApp()
        openTasks(app)
        XCTAssertFalse(taskRowGone(app, "Mull rausbringen").exists,
                       "the tick did not reach the database: the task is open again after a launch")
    }



    @MainActor
    func test_theFieldsOfATaskAreKept() throws {
        var app = launchApp()
        openTasks(app)
        removeTaskLeftovers(app, named: "Arzt anrufen")

        hittable(app.buttons.matching(identifier: "tasks.add")).tap()
        replaceText(app, "task.title", with: "Arzt anrufen")



        chooseKind(app, "Arzt/Termin")
        XCTAssertTrue(hittable(app.buttons.matching(identifier: "task.area")).label.contains("Privat"),
                      "a new task did not land in its kind's area: "
                      + hittable(app.buttons.matching(identifier: "task.area")).label)


        XCTAssertFalse(app.datePickers.matching(identifier: "task.deadline").firstMatch.exists,
                       "a task has a deadline picker before anybody asked for a deadline")
        XCTAssertTrue(flip(app, app.switches.matching(identifier: "task.deadline.on")),
                      "the switch that gives a task a deadline did not move")
        XCTAssertTrue(scrolled(app, app.datePickers.matching(identifier: "task.deadline"))
                        .waitForExistence(timeout: 5),
                      "the deadline switch is on and there is nothing to set")
        XCTAssertTrue(flip(app, app.switches.matching(identifier: "task.deadlineHard")),
                      "the switch for a hard deadline did not move")
        XCTAssertTrue(flip(app, app.switches.matching(identifier: "task.important")),
                      "the switch for an important task did not move")
        replaceText(app, "task.note", with: "Wegen der Überweisung")
        hittable(app.buttons.matching(identifier: "task.save")).tap()
        XCTAssertTrue(taskRow(app, "Arzt anrufen").waitForExistence(timeout: 5))

        app.terminate()
        app = launchApp()
        openTasks(app)
        taskRow(app, "Arzt anrufen").tap()
        let edit = scrolled(app, app.buttons.matching(identifier: "task.details.edit"))
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "there is no way from the details into the form")
        edit.tap()

        XCTAssertEqual(hittable(app.textFields.matching(identifier: "task.title")).value as? String,
                       "Arzt anrufen", "the title did not survive the launch")
        XCTAssertTrue(hittable(app.buttons.matching(identifier: "task.kind")).label.contains("Arzt/Termin"),
                      "the kind did not survive the launch")
        XCTAssertEqual(scrolled(app, app.switches.matching(identifier: "task.deadline.on")).value as? String,
                       "1", "the deadline did not survive the launch")
        XCTAssertEqual(scrolled(app, app.switches.matching(identifier: "task.deadlineHard")).value as? String,
                       "1", "the hard deadline did not survive the launch")
        XCTAssertEqual(scrolled(app, app.switches.matching(identifier: "task.important")).value as? String,
                       "1", "\"wichtig\" did not survive the launch")
        XCTAssertEqual(scrolled(app, app.textFields.matching(identifier: "task.note")).value as? String,
                       "Wegen der Überweisung", "the note did not survive the launch")
        attachShot(app, "task-form-kept")

        scrolled(app, app.buttons.matching(identifier: "task.delete")).tap()
        XCTAssertTrue(waitUntilElementIsGone(taskRowGone(app, "Arzt anrufen")),
                      "the deleted task is still in the list")

        app.terminate()
        app = launchApp()
        openTasks(app)
        XCTAssertFalse(taskRowGone(app, "Arzt anrufen").exists, "the deleted task came back after a launch")
    }


    @MainActor
    func test_thePlusSheetHoldsTheTaskForm() throws {
        let app = launchApp()
        openTasks(app)

        barEntry(app, "Neues anlegen").tap()



        let sheet = app.descendants(matching: .any).matching(identifier: "addSheet").firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "the + opened no sheet")
        XCTAssertTrue(hittable(app.textFields.matching(identifier: "task.title")).waitForExistence(timeout: 5),
                      "the + sheet does not hold the task form")
        attachShot(app, "task-add-sheet")

        app.buttons["addSheet.cancel"].tap()
        XCTAssertTrue(waitUntilElementIsGone(sheet), "the sheet stayed open after Abbrechen")
    }





    @MainActor
    func test_A4_8_theTaskScreensAreReadableAndReachableAtTheLargestTextSize() throws {
        let app = launchApp(["-UIPreferredContentSizeCategoryName",
                             "UICTContentSizeCategoryAccessibilityXXXL"])
        openTasks(app)
        XCTAssertTrue(hittable(app.buttons.matching(identifier: "tasks.add")).isHittable,
                      "the button that adds a task cannot be touched at the largest text size")
        hittable(app.buttons.matching(identifier: "tasks.add")).tap()








        XCTAssertTrue(hittable(app.textFields.matching(identifier: "task.title")).waitForExistence(timeout: 20),
                      "the + sheet did not come up at the largest text size")

        var readOut = Set(app.buttons.allElementsBoundByIndex.map(\.label))
        readOut.formUnion(app.switches.allElementsBoundByIndex.map(\.label))
        readOut.formUnion(app.staticTexts.allElementsBoundByIndex.map(\.label))
        for sign in ["plus", "plus.circle.fill", "trash", "chevron.right", "pencil", "clock",
                     "calendar.badge.exclamationmark", "exclamationmark", "checkmark",
                     "checkmark.circle", "text.alignleft"] {
            XCTAssertFalse(readOut.contains(sign),
                           "something is read out as \"\(sign)\", which is an icon, not a word")
        }
        for identifier in ["task.kind", "task.area", "task.save"] {
            XCTAssertTrue(scrolled(app, app.buttons.matching(identifier: identifier)).isHittable,
                          "\"\(identifier)\" cannot be touched at the largest text size")
        }
        XCTAssertTrue(scrolled(app, app.textFields.matching(identifier: "task.title")).isHittable,
                      "the title field cannot be touched at the largest text size")
        XCTAssertTrue(scrolled(app, app.steppers.matching(identifier: "task.duration")).isHittable,
                      "the duration cannot be changed at the largest text size")
        attachShot(app, "task-form-largest-text")
    }












    @MainActor
    func test_A4_8_aPickerInAFormCanBeDrivenAndWritesWhatItShows() throws {
        let choices = ["gar nicht", "freihändig", "am Telefon", "lesend"]
        var app = launchApp()
        openKinds(app)
        scrolled(app, app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Lesen"))).tap()

        let row = pickerRow(app)
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the kind has no picker for the way")



        let before = Self.shownWord(row, among: choices)
        let target = try XCTUnwrap(choices.first { $0 != before }, "no other word to choose")

        Self.choose(target, in: row, app: app)
        XCTAssertEqual(Self.shownWord(pickerRow(app), among: choices), target,
                       "the picker does not show the word that was chosen")
        hittable(app.buttons.matching(identifier: "kind.save")).tap()


        app.terminate()
        app = launchApp()
        openKinds(app)
        scrolled(app, app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Lesen"))).tap()
        let again = pickerRow(app)
        XCTAssertTrue(again.waitForExistence(timeout: 5))
        XCTAssertEqual(Self.shownWord(again, among: choices), target,
                       "what the picker showed did not reach the database")
        attachShot(app, "kind-picker")


        if let before {
            Self.choose(before, in: again, app: app)
            hittable(app.buttons.matching(identifier: "kind.save")).tap()
        }
    }


    private func pickerRow(_ app: XCUIApplication) -> XCUIElement {
        let asButton = scrolled(app, app.buttons.matching(identifier: "kind.onTheWayNeed"))
        if asButton.exists { return asButton }
        return scrolled(app, app.otherElements.matching(identifier: "kind.onTheWayNeed"))
    }



    private static func shownWord(_ element: XCUIElement, among choices: [String]) -> String? {
        let text = element.label + " " + ((element.value as? String) ?? "")
        return choices.first { text.contains($0) }
    }



    private static func choose(_ word: String, in row: XCUIElement, app: XCUIApplication) {
        row.tap()
        let item = app.menuItems.matching(NSPredicate(format: "label == %@", word)).firstMatch
        if item.waitForExistence(timeout: 2) {
            item.tap()
            return
        }
        let button = app.buttons.matching(NSPredicate(format: "label == %@", word)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5),
                      "the picker offers nothing called \"\(word)\"")
        button.tap()
    }










    @MainActor
    func test_A2_3_choosingTheSameKindAgainKeepsTheCorrection() throws {
        let app = launchApp()
        openKinds(app)
        removeLeftovers(app, named: sameKind, deleteIdentifier: "kind.delete")
        hittable(app.buttons.matching(identifier: "kinds.add")).tap()
        replaceText(app, "kind.name", with: sameKind)
        hittable(app.buttons.matching(identifier: "kind.save")).tap()
        XCTAssertTrue(scrolled(app, app.buttons.matching(NSPredicate(format: "label CONTAINS %@", sameKind)))
                        .waitForExistence(timeout: 5),
                      "the kind this test needs was not made")

        openTasks(app)
        removeTaskLeftovers(app, named: sameTask)
        removeTaskLeftovers(app, named: sameSecondTask)

        hittable(app.buttons.matching(identifier: "tasks.add")).tap()
        replaceText(app, "task.title", with: sameTask)
        chooseKind(app, sameKind)
        durationStepper(app).buttons.element(boundBy: 1).tap()
        let corrected = durationText(app)
        XCTAssertFalse(corrected.contains(mark),
                       "the correction did not take the mark away: \"\(corrected)\"")
        let correctedMinutes = try XCTUnwrap(minutes(corrected), "no number on the screen: \"\(corrected)\"")


        chooseKind(app, sameKind)
        let afterward = durationText(app)
        XCTAssertEqual(minutes(afterward), correctedMinutes,
                       "picking the same kind again threw the correction away: \"\(afterward)\"")
        XCTAssertFalse(afterward.contains(mark),
                       "picking the same kind again made the user's own value an estimate again")
        hittable(app.buttons.matching(identifier: "task.save")).tap()
        XCTAssertTrue(taskRow(app, sameTask).waitForExistence(timeout: 5),
                      "the corrected task is not in the list")


        hittable(app.buttons.matching(identifier: "tasks.add")).tap()
        replaceText(app, "task.title", with: sameSecondTask)
        chooseKind(app, sameKind)
        let taught = durationText(app)
        XCTAssertEqual(minutes(taught), correctedMinutes,
                       "the kind was not taught what the user corrected: \"\(taught)\"")
        hittable(app.buttons.matching(identifier: "task.save")).tap()
        XCTAssertTrue(taskRow(app, sameSecondTask).waitForExistence(timeout: 5))


        removeTaskLeftovers(app, named: sameTask)
        removeTaskLeftovers(app, named: sameSecondTask)
        openKinds(app)
        removeLeftovers(app, named: sameKind, deleteIdentifier: "kind.delete")
    }









    @MainActor
    func test_A4_8_aTaskRowSaysItsEstimateAsAWord() throws {
        let app = launchApp()
        openTasks(app)
        removeTaskLeftovers(app, named: spokenTask)

        hittable(app.buttons.matching(identifier: "tasks.add")).tap()
        replaceText(app, "task.title", with: spokenTask)

        hittable(app.buttons.matching(identifier: "task.save")).tap()
        let row = taskRow(app, spokenTask)
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the task this test needs was not made")
        XCTAssertTrue(row.label.contains(spokenMark),
                      "the row does not say the estimate as a word: \"\(row.label)\"")
        XCTAssertFalse(row.label.contains(mark),
                       "a screen reader is left with the sign \"\(mark)\": \"\(row.label)\"")
        attachShot(app, "task-row-spoken")

        removeTaskLeftovers(app, named: spokenTask)
    }








    @MainActor
    func test_A4_5_hidingAnAreaTakesItsTasksOffTheTaskList() throws {
        var app = launchApp()

        openAreas(app)
        ensureSwitch(app, showSwitchQuery(app, filterArea), isOn: true)

        openTasks(app)
        removeTaskLeftovers(app, named: filterTask)
        hittable(app.buttons.matching(identifier: "tasks.add")).tap()
        replaceText(app, "task.title", with: filterTask)
        chooseArea(app, filterArea)
        XCTAssertTrue(waitUntilLabelContains(app, "task.area", filterArea),
                      "the area chooser's choice did not reach the row")
        hittable(app.buttons.matching(identifier: "task.save")).tap()
        XCTAssertTrue(taskRow(app, filterTask).waitForExistence(timeout: 5),
                      "the task this test needs was not made")

        openAreas(app)
        XCTAssertTrue(flip(app, showSwitchQuery(app, filterArea)),
                      "the tick that hides \"\(filterArea)\" did not move")
        openTasks(app)
        XCTAssertTrue(waitUntilElementIsGone(taskRowGone(app, filterTask), timeout: 10),
                      "the task of a hidden area is still in the list after coming back from the filter")

        app.terminate()
        app = launchApp()
        openTasks(app)
        XCTAssertFalse(taskRowGone(app, filterTask).exists,
                       "the task of a hidden area is in the list again after a launch")
        attachShot(app, "task-area-filter")


        openAreas(app)
        XCTAssertTrue(flip(app, showSwitchQuery(app, filterArea)),
                      "the tick that shows \"\(filterArea)\" again did not move")
        openTasks(app)
        XCTAssertTrue(taskRow(app, filterTask).waitForExistence(timeout: 5),
                      "the task did not come back when its area was shown again")

        removeTaskLeftovers(app, named: filterTask)
    }
}
