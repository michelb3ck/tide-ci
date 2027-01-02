import XCTest






import CoreGraphics
























final class AddSheetTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }


    private func openTasks(_ app: XCUIApplication) {
        XCTAssertTrue(barEntry(app, "Kalender").waitForExistence(timeout: 20), "the app did not start")
        barEntry(app, "Aufgaben").tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "tasks.list")
                        .firstMatch.waitForExistence(timeout: 5),
                      "the Aufgaben tab shows no task list")
    }


    private func openAddSheet(_ app: XCUIApplication) -> XCUIElement {
        barEntry(app, "Neues anlegen").tap()
        let sheet = app.descendants(matching: .any).matching(identifier: "addSheet").firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "the + opened no sheet")
        return sheet
    }



    private func type(_ app: XCUIApplication, _ text: String) {
        let field = hittable(app.textFields.matching(identifier: "add.field"))
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the + sheet has no sentence field")
        field.tap()
        field.typeText(text)
        let save = hittable(app.buttons.matching(identifier: "add.save"))
        XCTAssertTrue(save.waitForExistence(timeout: 5), "the + sheet has no save")
        save.tap()
    }










    private func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        backToTop(app)
        return scrolled(app, rowQuery(app, title), swipes: 12)
    }







    private func rowIsGone(_ app: XCUIApplication, _ title: String) -> Bool {
        backToTop(app)
        return !scrolled(app, rowQuery(app, title), swipes: 12).exists
    }



    private let longSentenceStart = "noch eine Kleinigkeit und dann "

    private func rowQuery(_ app: XCUIApplication, _ title: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title))
    }








    private func removeTask(_ app: XCUIApplication, _ title: String,
                            file: StaticString = #filePath, line: UInt = #line) {
        var removed = 0
        while true {
            backToTop(app)

            let leftover = scrolled(app, rowQuery(app, title), swipes: 12)
            guard leftover.exists else { break }
            guard removed < 5 else {
                XCTFail("a task named \"\(title)\" is still in the list after five deletions",
                        file: file, line: line)
                break
            }
            leftover.tap()
            let edit = scrolled(app, app.buttons.matching(identifier: "task.details.edit"))
            XCTAssertTrue(edit.waitForExistence(timeout: 5),
                          "a leftover task \"\(title)\" opened no details screen",
                          file: file, line: line)
            guard edit.exists else { break }
            edit.tap()




            let delete = scrolled(app, app.buttons.matching(identifier: "task.delete"), swipes: 12)
            XCTAssertTrue(delete.waitForExistence(timeout: 5),
                          "the form of the leftover task \"\(title)\" carries no \"task.delete\"",
                          file: file, line: line)
            guard delete.exists else { break }
            delete.tap()


            _ = waitUntilElementIsGone(leftover)
            removed += 1
        }
        backToTop(app)
    }





    @MainActor
    func test_A3_1_aTypedSentenceBecomesATaskWithTheTimeOutOfItsTitle() throws {
        let app = launchApp()
        openTasks(app)
        removeTask(app, "Oma anrufen")

        let sheet = openAddSheet(app)
        type(app, "morgen Oma anrufen")
        XCTAssertTrue(waitUntilElementIsGone(sheet),
                      "the sheet stayed open after the sentence was saved, so the + is not fast")

        XCTAssertTrue(row(app, "Oma anrufen").waitForExistence(timeout: 5),
                      "the task list has no row for the sentence that was saved")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "morgen Oma"))
                        .firstMatch.exists,
                       "the row shows the whole sentence: the time word was not taken out of the title")
        attachShot(app, "add-sentence-saved")
        removeTask(app, "Oma anrufen")
    }



    @MainActor
    func test_A3_1_theBannerStandsAfterTheSheetIsGoneAndOffersBothWaysOut() throws {
        let app = launchApp()
        openTasks(app)
        removeTask(app, "Milch kaufen")

        let sheet = openAddSheet(app)
        type(app, "Milch kaufen")
        XCTAssertTrue(waitUntilElementIsGone(sheet), "the sheet stayed open after the save")

        let banner = app.descendants(matching: .any).matching(identifier: "add.banner").firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 5),
                      "no banner after a sentence was saved, so A3.1 has nothing to tap")



        XCTAssertTrue(banner.label.hasPrefix("Verstanden als"),
                      "the banner does not say that it understood anything: \(banner.label)")
        XCTAssertTrue(banner.label.contains("Milch kaufen"),
                      "the banner says nothing about what it understood: \(banner.label)")
        let undo = waitUntilHittable(app.buttons.matching(identifier: "add.banner.undo"))
        let change = waitUntilHittable(app.buttons.matching(identifier: "add.banner.change"))
        XCTAssertTrue(undo.isHittable, "the banner has no Rückgängig")
        XCTAssertTrue(change.isHittable, "the banner has no Ändern")

        XCTAssertEqual(undo.label, "Rückgängig", "the undo is not read out as the word it is")
        XCTAssertEqual(change.label, "Ändern", "the change is not read out as the word it is")
        attachShot(app, "add-banner")
        removeTask(app, "Milch kaufen")
    }



    @MainActor
    func test_A3_1_aendernOpensTheFormOnTheRecordThatIsAlreadySaved() throws {
        let app = launchApp()
        openTasks(app)
        removeTask(app, "Wäsche waschen")

        removeTask(app, "Wäsche falten")

        let sheet = openAddSheet(app)
        type(app, "am Freitag um 14 Uhr Wäsche waschen")
        XCTAssertTrue(waitUntilElementIsGone(sheet), "the sheet stayed open after the save")

        let change = waitUntilHittable(app.buttons.matching(identifier: "add.banner.change"))
        XCTAssertTrue(change.exists, "no Ändern to tap")
        change.tap()

        let title = waitUntilHittable(app.textFields.matching(identifier: "task.title"))
        XCTAssertTrue(title.exists, "Ändern opened no task form")
        XCTAssertEqual(title.value as? String, "Wäsche waschen",
                       "the form opened empty, so it is a second record and not the one that was saved")


        XCTAssertFalse(app.textFields.matching(identifier: "add.field").firstMatch.exists,
                       "the Ändern sheet still carries the sentence field")
        attachShot(app, "add-aendern-form")




        replaceText(app, "task.title", with: "Wäsche falten")
        waitUntilHittable(app.buttons.matching(identifier: "task.save")).tap()
        XCTAssertTrue(waitUntilElementIsGone(sheet), "the sheet stayed open after Sichern")

        XCTAssertTrue(row(app, "Wäsche falten").waitForExistence(timeout: 5),
                      "the corrected task is not in the list")
        XCTAssertEqual(rowQuery(app, "Wäsche falten").count, 1,
                       "the correction wrote a second record: the list holds the title twice")
        XCTAssertTrue(rowIsGone(app, "Wäsche waschen"),
                      "the record before the correction is still in the list, so Ändern wrote a twin")


        let again = openAddSheet(app)
        XCTAssertTrue(app.textFields.matching(identifier: "add.field").firstMatch
                        .waitForExistence(timeout: 5),
                      "the + opened without its sentence field")
        let newTitle = waitUntilHittable(app.textFields.matching(identifier: "task.title"))
        XCTAssertFalse((newTitle.value as? String ?? "").contains("Wäsche"),
                       "the + opened on the record Ändern edited: \(newTitle.value ?? "")")
        app.buttons["addSheet.cancel"].tap()
        XCTAssertTrue(waitUntilElementIsGone(again), "the + sheet did not close again")






        let third = openAddSheet(app)
        type(app, "Brot kaufen")
        XCTAssertTrue(waitUntilElementIsGone(third), "the sheet stayed open after the save")
        let banner = app.descendants(matching: .any).matching(identifier: "add.banner").firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "no banner for the third sentence")
        waitUntilHittable(app.buttons.matching(identifier: "add.banner.change")).tap()
        let form = waitUntilHittable(app.textFields.matching(identifier: "task.title"))
        XCTAssertTrue(form.exists, "Ändern opened no form the second time")
        app.buttons["addSheet.cancel"].tap()
        XCTAssertTrue(waitUntilElementIsGone(
            app.descendants(matching: .any).matching(identifier: "addSheet").firstMatch),
                      "the Ändern sheet did not close")






        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "tasks.list")
                        .firstMatch.waitForExistence(timeout: 5),
                      "the screen behind the Ändern sheet never came back")
        XCTAssertFalse(banner.waitForExistence(timeout: 2),
                       "the banner stands after Ändern, although the form has had its turn")

        removeTask(app, "Brot kaufen")
        removeTask(app, "Wäsche falten")
    }










    @MainActor
    func test_A3_2_theRecordIsInTheStoreAndSurvivesARelaunch() throws {
        let app = launchApp()
        openTasks(app)
        removeTask(app, "Müll rausbringen")

        let sheet = openAddSheet(app)
        type(app, "Müll rausbringen")
        XCTAssertTrue(waitUntilElementIsGone(sheet), "the sheet stayed open after the save")
        XCTAssertTrue(row(app, "Müll rausbringen").waitForExistence(timeout: 5),
                      "the sentence was not saved at all")
        app.terminate()

        let again = launchApp()
        openTasks(again)
        XCTAssertTrue(row(again, "Müll rausbringen").waitForExistence(timeout: 10),
                      "the task was gone after a relaunch, so it lived in a view and not in the store")
        removeTask(again, "Müll rausbringen")
    }













    @MainActor
    func test_A3_2_undoRemovesExactlyWhatWasWrittenAndNothingElse() throws {
        let app = launchApp()
        openTasks(app)
        removeTask(app, "Brötchen holen")
        removeTask(app, "Steuer abgeben")


        var sheet = openAddSheet(app)
        type(app, "Steuer abgeben")
        XCTAssertTrue(waitUntilElementIsGone(sheet), "the sheet stayed open after the save")
        XCTAssertTrue(row(app, "Steuer abgeben").waitForExistence(timeout: 5),
                      "the bystander task was not written")

        sheet = openAddSheet(app)
        type(app, "Brötchen holen")
        XCTAssertTrue(waitUntilElementIsGone(sheet), "the sheet stayed open after the save")
        XCTAssertTrue(row(app, "Brötchen holen").waitForExistence(timeout: 5),
                      "the sentence was not saved, so there is nothing to undo")






        let stood = row(app, "Brötchen holen")
        let undo = waitUntilHittable(app.buttons.matching(identifier: "add.banner.undo"))
        XCTAssertTrue(undo.exists, "no Rückgängig to tap")
        XCTAssertTrue(stood.exists,
                      "the row was gone before Rückgängig was tapped, so its going proves nothing")
        undo.tap()
        XCTAssertTrue(waitUntilElementIsGone(stood),
                      "the row is still where it stood after Rückgängig")
        XCTAssertTrue(rowIsGone(app, "Brötchen holen"),
                      "the row is still in the list after Rückgängig, below the fold")
        XCTAssertTrue(waitUntilElementIsGone(
            app.descendants(matching: .any).matching(identifier: "add.banner").firstMatch),
                      "the banner stands although the record it named is gone")
        XCTAssertTrue(row(app, "Steuer abgeben").exists,
                      "Rückgängig took the other task with it, so it restores more than it wrote")

        app.terminate()
        let again = launchApp()
        openTasks(again)
        XCTAssertTrue(rowIsGone(again, "Brötchen holen"),
                      "the undone task came back with the relaunch")
        XCTAssertTrue(row(again, "Steuer abgeben").waitForExistence(timeout: 5),
                      "the task that was not undone is gone after the relaunch")
        removeTask(again, "Steuer abgeben")
    }














    @MainActor
    func test_A3_1_aSentenceWithoutAHomeLandsInTheInboxAndNotInTheList() throws {
        let app = launchApp()
        openTasks(app)
        removeTask(app, "Kino mit Lisa")

        let sheet = openAddSheet(app)
        type(app, "Kino mit Lisa")
        XCTAssertTrue(waitUntilElementIsGone(sheet), "the sheet stayed open after the save")

        let banner = app.descendants(matching: .any).matching(identifier: "add.banner").firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "the sentence was not saved at all")
        XCTAssertTrue(banner.label.hasPrefix("Verstanden als"),
                      "the banner drops the spec's own phrase for an inbox item: \(banner.label)")
        XCTAssertTrue(banner.label.contains("Kino mit Lisa"),
                      "the banner does not say what it put in the inbox: \(banner.label)")
        XCTAssertTrue(rowIsGone(app, "Kino mit Lisa"),
                      "the event is a row in the task list, so it was not written into the inbox")
        attachShot(app, "add-inbox-item")



        waitUntilHittable(app.buttons.matching(identifier: "add.banner.undo")).tap()
        XCTAssertTrue(waitUntilElementIsGone(banner), "the banner stands after Rückgängig")
    }








    @MainActor
    func test_A3_2_theBannerGoesWhenTheUserChangesTheRecordItself() throws {
        let app = launchApp()
        openTasks(app)
        removeTask(app, "Milch kaufen")
        removeTask(app, "Hafermilch kaufen")

        let sheet = openAddSheet(app)
        type(app, "Milch kaufen")
        XCTAssertTrue(waitUntilElementIsGone(sheet), "the sheet stayed open after the save")
        let banner = app.descendants(matching: .any).matching(identifier: "add.banner").firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "no banner after a sentence was saved")

        row(app, "Milch kaufen").tap()
        let edit = scrolled(app, app.buttons.matching(identifier: "task.details.edit"))
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "the row opened no details screen")
        edit.tap()
        replaceText(app, "task.title", with: "Hafermilch kaufen")
        waitUntilHittable(app.buttons.matching(identifier: "task.save")).tap()

        XCTAssertTrue(waitUntilElementIsGone(banner),
                      "the banner stands over a record the user has changed, so Rückgängig would "
                        + "delete the change instead of restoring the state before the sentence")
        attachShot(app, "add-banner-after-change")

        app.terminate()
        let again = launchApp()
        openTasks(again)
        XCTAssertTrue(row(again, "Hafermilch kaufen").waitForExistence(timeout: 10),
                      "the change the user made is gone")
        removeTask(again, "Hafermilch kaufen")
    }







    @MainActor
    func test_A4_8_theBannerKeepsBothWaysOutAtTheLargestTextSize() throws {
        let app = launchApp(["-UIPreferredContentSizeCategoryName",
                             "UICTContentSizeCategoryAccessibilityXXXL"])
        openTasks(app)
        removeTask(app, "Brot kaufen")



        removeTask(app, longSentenceStart)

        let sheet = openAddSheet(app)
        type(app, "Brot kaufen")
        XCTAssertTrue(waitUntilElementIsGone(sheet), "the sheet stayed open after the save")

        let banner = app.descendants(matching: .any).matching(identifier: "add.banner").firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "no banner at the largest text size")
        let undo = waitUntilHittable(app.buttons.matching(identifier: "add.banner.undo"))
        let change = waitUntilHittable(app.buttons.matching(identifier: "add.banner.change"))
        for (element, word) in [(undo, "Rückgängig"), (change, "Ändern")] {
            XCTAssertTrue(element.isHittable,
                          "\"\(word)\" cannot be touched at the largest text size")
            XCTAssertEqual(element.label, word,
                           "\"\(word)\" is not read out as the word it is: \(element.label)")
            XCTAssertTrue(app.frame.contains(element.frame),
                          "\"\(word)\" lies outside the screen at the largest text size: "
                            + "\(element.frame) of \(app.frame)")
        }
        XCTAssertFalse(undo.frame.intersects(change.frame),
                       "the two ways out lie over each other: \(undo.frame) and \(change.frame)")
        XCTAssertTrue(app.frame.contains(banner.frame),
                      "the banner's line runs off the screen: \(banner.frame) of \(app.frame)")




        XCTAssertLessThanOrEqual(undo.frame.maxY, change.frame.minY + 1,
                                 "the two ways out share a line at the largest text size: "
                                   + "\(undo.frame) and \(change.frame)")
        attachShot(app, "add-banner-largest-text")
        let shortHeight = banner.frame.height




        let long = String(repeating: longSentenceStart, count: 10) + "Brot kaufen"
        let sheet2 = openAddSheet(app)
        type(app, long)
        XCTAssertTrue(waitUntilElementIsGone(sheet2), "the sheet stayed open after the long sentence")
        let longBanner = app.descendants(matching: .any).matching(identifier: "add.banner").firstMatch
        XCTAssertTrue(longBanner.waitForExistence(timeout: 5), "no banner for the long sentence")
        let undo2 = waitUntilHittable(app.buttons.matching(identifier: "add.banner.undo"))
        let change2 = waitUntilHittable(app.buttons.matching(identifier: "add.banner.change"))
        for (element, word) in [(undo2, "Rückgängig"), (change2, "Ändern")] {
            XCTAssertTrue(element.isHittable,
                          "\"\(word)\" cannot be touched under a long sentence")
            XCTAssertTrue(app.frame.contains(element.frame),
                          "a long sentence pushed \"\(word)\" off the screen: "
                            + "\(element.frame) of \(app.frame)")
        }














        if app.frame.width <= 440 {
            XCTAssertGreaterThan(longBanner.frame.height, shortHeight + 1,
                                 "the long sentence's banner is no taller than the short one's, so "
                                   + "the line is capped where this screen has room: "
                                   + "\(longBanner.frame) against a height of \(shortHeight)")
        }
        attachShot(app, "add-banner-long-sentence")

        undo2.tap()
        XCTAssertTrue(waitUntilElementIsGone(longBanner), "the banner stands after Rückgängig")

        removeTask(app, "Brot kaufen")
    }






























    @MainActor
    func test_theBannerDoesNotLieOverTheNavigationBarOfTheScreenUnderIt() throws {
        continueAfterFailure = true
        let app = launchApp()
        openTasks(app)
        removeTask(app, "Oma anrufen")

        let sheet = openAddSheet(app)
        type(app, "Oma anrufen")
        XCTAssertTrue(waitUntilElementIsGone(sheet), "the sheet stayed open after the save")

        let banner = app.descendants(matching: .any).matching(identifier: "add.banner").firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "no banner after a sentence was saved")
        let undo = try XCTUnwrap(app.buttons.matching(identifier: "add.banner.undo")
                                    .allElementsBoundByIndex.first,
                                 "the banner has no Rückgängig to measure")
        let change = try XCTUnwrap(app.buttons.matching(identifier: "add.banner.change")
                                      .allElementsBoundByIndex.first,
                                   "the banner has no Ändern to measure")



        let taskRow = row(app, "Oma anrufen")
        XCTAssertTrue(taskRow.exists, "the task list has no row for the sentence that was saved")
        taskRow.tap()
        let edit = app.buttons.matching(identifier: "task.details.edit").firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "the details screen has no \"Ändern\"")
        XCTAssertTrue(banner.exists,
                      "the banner is gone on the details screen, so this run measures nothing")

        let report = """
            window        \(app.frame)
            banner        \(banner.frame)
            banner.undo   \(undo.frame)
            banner.change \(change.frame)
            details.edit  \(edit.frame)
            """
        let note = XCTAttachment(string: report)
        note.name = "banner-against-navigation-bar"
        note.lifetime = .keepAlways
        add(note)
        attachShot(app, "banner-over-details")

        XCTAssertFalse(edit.frame.intersects(undo.frame),
                       "the banner's Rückgängig lies over the details screen's Ändern: "
                       + "\(undo.frame) against \(edit.frame)")
        XCTAssertFalse(edit.frame.intersects(change.frame),
                       "the banner's Ändern lies over the details screen's Ändern: "
                       + "\(change.frame) against \(edit.frame)")
        XCTAssertGreaterThanOrEqual(
            edit.frame.minY, banner.frame.maxY,
            "the navigation bar's own button begins "
            + "\(Int(banner.frame.maxY - edit.frame.minY)) pt above the bottom of the banner, so "
            + "the inset did not push the bar down: \(edit.frame) against \(banner.frame)")



        undo.tap()
        XCTAssertTrue(waitUntilElementIsGone(banner), "the banner stands after Rückgängig")
    }






























    @MainActor
    func test_theTabBarsOwnEntriesDoNotLieOverTheBanner() throws {
        continueAfterFailure = true
        let app = launchApp()
        openTasks(app)
        removeTask(app, "Oma anrufen")

        let sheet = openAddSheet(app)
        type(app, "Oma anrufen")
        XCTAssertTrue(waitUntilElementIsGone(sheet), "the sheet stayed open after the save")

        let banner = app.descendants(matching: .any).matching(identifier: "add.banner").firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "no banner after a sentence was saved")
        let undo = try XCTUnwrap(app.buttons.matching(identifier: "add.banner.undo")
                                    .allElementsBoundByIndex.first,
                                 "the banner has no Rückgängig to measure")
        let change = try XCTUnwrap(app.buttons.matching(identifier: "add.banner.change")
                                      .allElementsBoundByIndex.first,
                                   "the banner has no Ändern to measure")





        let barWords = ["Kalender", "Aufgaben", "Neues anlegen", "Wissen", "Mehr"]
        var entries: [CGRect] = []



        for barWord in barWords {
            let entry = barEntry(app, barWord)
            XCTAssertTrue(entry.exists, "the tab bar has no \"\(barWord)\" entry to measure against")
            if entry.exists { entries.append(entry.frame) }
        }
        XCTAssertEqual(entries.count, barWords.count,
                       "only \(entries.count) of the five tab entries could be measured, so the "
                       + "union is not the bar")


        let pill = entries.reduce(CGRect.null) { $0.union($1) }

        let report = """
            window        \(app.frame)
            pill (union)  \(pill)
            entries       \(entries.map { "\($0)" }.joined(separator: " "))
            banner        \(banner.frame)
            banner.undo   \(undo.frame)
            banner.change \(change.frame)
            """
        let note = XCTAttachment(string: report)
        note.name = "banner-against-tab-bar-union"
        note.lifetime = .keepAlways
        add(note)
        attachShot(app, "banner-over-tab-bar")

        XCTAssertFalse(pill.intersects(banner.frame),
                       "the tab bar lies over the banner's line: \(pill) against \(banner.frame)")
        XCTAssertFalse(pill.intersects(undo.frame),
                       "the tab bar lies over the banner's Rückgängig, the one way back out of a "
                       + "wrong reading: \(pill) against \(undo.frame)")
        XCTAssertFalse(pill.intersects(change.frame),
                       "the tab bar lies over the banner's Ändern: \(pill) against \(change.frame)")


        undo.tap()
        XCTAssertTrue(waitUntilElementIsGone(banner), "the banner stands after Rückgängig")
    }
}
