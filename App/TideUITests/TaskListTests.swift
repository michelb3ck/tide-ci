import XCTest













final class TaskListTests: XCTestCase {




    private let uniArea = "Uni"
    private let uniAreaId = "11111111-0000-4000-8000-000000000001"
    private let privatArea = "Privat"
    private let privatAreaId = "11111111-0000-4000-8000-000000000003"

    private let uniTask = "Statistik wiederholen"
    private let privatTask = "Fahrrad reparieren"
    private let looseTask = "Gartenschlauch suchen"




    private func openTaskTab(_ app: XCUIApplication) {
        XCTAssertTrue(barEntry(app, "Kalender").waitForExistence(timeout: 20), "the app did not start")
        barEntry(app, "Aufgaben").tap()


        XCTAssertTrue(anyElement(app, "tasks.list").waitForExistence(timeout: 5),
                      "the Aufgaben tab shows no task list")
    }




    private func anyElement(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func anyElements(_ app: XCUIApplication, _ identifier: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: identifier)
    }

    private func sectionId(_ areaId: String) -> String { "tasks.area.\(areaId)" }










    private func drawsColumns(_ app: XCUIApplication) -> Bool { app.frame.width >= 700 }




    private func reached(_ app: XCUIApplication, _ query: XCUIElementQuery) -> XCUIElement {



        if drawsColumns(app) {
            _ = scrolledRight(app, query, over: anyElement(app, "tasks.columns"))
        }
        return scrolled(app, query)
    }





    private func cardQuery(_ app: XCUIApplication, _ title: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@",
                        "tasks.card.", title))
    }

    private func card(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        scrolled(app, cardQuery(app, title))
    }


    private func cardGone(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        atTop(app, cardQuery(app, title))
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
        XCTAssertTrue(card(app, title).waitForExistence(timeout: 5),
                      "after saving there is no \"tasks.card.…\" whose label begins with "
                      + "\"\(title)\"")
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

    private func filterSwitch(_ app: XCUIApplication, _ areaId: String) -> XCUIElementQuery {
        app.switches.matching(identifier: "tasks.filter.\(areaId)")
    }









    @MainActor
    func test_A4_5_theTaskListStandsInSectionsPerArea() throws {
        let app = launchApp()
        showEveryArea(app)
        openTaskTab(app)
        removeLeftoverTask(app, named: uniTask)
        removeLeftoverTask(app, named: privatTask)

        makeTask(app, uniTask, area: uniArea)
        makeTask(app, privatTask, area: privatArea)

        XCTAssertTrue(scrolled(app, anyElements(app, sectionId(uniAreaId))).exists,
                      "the list has no section for \"\(uniArea)\"")
        XCTAssertTrue(scrolled(app, anyElements(app, sectionId(privatAreaId))).exists,
                      "the list has no section for \"\(privatArea)\"")







        backToTop(app)
        let uniHeader = anyElements(app, sectionId(uniAreaId)).firstMatch.frame
        let privatHeader = anyElements(app, sectionId(privatAreaId)).firstMatch.frame
        let uniCard = cardQuery(app, uniTask).firstMatch.frame
        let privatCard = cardQuery(app, privatTask).firstMatch.frame
        if drawsColumns(app) {
            XCTAssertEqual(uniCard.minX, uniHeader.minX, accuracy: 20,
                           "the card of \"\(uniTask)\" does not stand in its own area's column")
            XCTAssertEqual(privatCard.minX, privatHeader.minX, accuracy: 20,
                           "the card of \"\(privatTask)\" does not stand in its own area's column")
            XCTAssertNotEqual(uniCard.minX, privatCard.minX, accuracy: 1,
                              "both cards stand in one column, so the areas are not columns")
            XCTAssertGreaterThan(uniCard.minY, uniHeader.minY,
                                 "the card of \"\(uniTask)\" does not stand under its header")
        } else {
            XCTAssertLessThan(privatHeader.minY, privatCard.minY,
                              "the card of \"\(privatTask)\" does not stand under its own header")
            XCTAssertLessThan(privatCard.minY, uniHeader.minY,
                              "the card of \"\(privatTask)\" stands below the header of "
                              + "\"\(uniArea)\", so it is in the wrong section")
            XCTAssertLessThan(uniHeader.minY, uniCard.minY,
                              "the card of \"\(uniTask)\" does not stand under its own header")
        }
        attachShot(app, "tasks-by-area")

        removeLeftoverTask(app, named: uniTask)
        removeLeftoverTask(app, named: privatTask)
    }



    @MainActor
    func test_A4_5_aTaskWithNoAreaStandsInTheLastSection() throws {
        let app = launchApp()
        showEveryArea(app)
        openTaskTab(app)
        removeLeftoverTask(app, named: looseTask)
        removeLeftoverTask(app, named: uniTask)

        makeTask(app, uniTask, area: uniArea)
        makeTask(app, looseTask, area: nil)

        let none = reached(app, anyElements(app, "tasks.area.none"))
        XCTAssertTrue(none.exists, "a task with no area has no section of its own")
        XCTAssertTrue(none.label.contains("Keiner"),
                      "the no-area section is called \"\(none.label)\" and not \"Keiner\"")
        XCTAssertFalse(none.label.contains("Unbekannt"),
                       "the no-area section uses the word for a missing area")





        let lastArea = anyElements(app, sectionId(uniAreaId)).firstMatch.frame
        if drawsColumns(app) {
            XCTAssertGreaterThan(none.frame.minX, lastArea.minX,
                                 "the no-area column does not stand last")
            XCTAssertEqual(none.frame.minY, lastArea.minY, accuracy: 2,
                           "the no-area column does not stand beside the other areas")
        } else {
            XCTAssertGreaterThan(none.frame.minY, lastArea.minY,
                                 "the no-area section does not stand last")
        }

        removeLeftoverTask(app, named: looseTask)
        removeLeftoverTask(app, named: uniTask)
    }







    @MainActor
    func test_A4_5_theFilterSheetHidesAnAreaWithoutLeavingTheTab() throws {
        let app = launchApp()
        showEveryArea(app)
        openTaskTab(app)
        removeLeftoverTask(app, named: uniTask)
        removeLeftoverTask(app, named: privatTask)

        makeTask(app, uniTask, area: uniArea)
        makeTask(app, privatTask, area: privatArea)

        hittable(app.buttons.matching(identifier: "tasks.filter")).tap()
        XCTAssertTrue(anyElement(app, "tasks.filter.sheet").waitForExistence(timeout: 5),
                      "the filter button opens no sheet")
        XCTAssertTrue(flip(app, filterSwitch(app, uniAreaId)),
                      "the tick that hides \"\(uniArea)\" did not move")
        attachShot(app, "tasks-filter-sheet")
        hittable(app.buttons.matching(identifier: "tasks.filter.done")).tap()

        XCTAssertTrue(waitUntilElementIsGone(cardGone(app, uniTask), timeout: 10),
                      "the task of a hidden area is still in the list without leaving the tab")
        XCTAssertFalse(atTop(app, anyElements(app, sectionId(uniAreaId))).exists,
                       "the section of a hidden area is still in the list")
        XCTAssertTrue(card(app, privatTask).exists,
                      "hiding one area took the task of another with it")


        hittable(app.buttons.matching(identifier: "tasks.filter")).tap()
        XCTAssertTrue(flip(app, filterSwitch(app, uniAreaId)),
                      "the tick that shows \"\(uniArea)\" again did not move")
        hittable(app.buttons.matching(identifier: "tasks.filter.done")).tap()
        XCTAssertTrue(card(app, uniTask).waitForExistence(timeout: 5),
                      "the task did not come back when its area was shown again")

        removeLeftoverTask(app, named: uniTask)
        removeLeftoverTask(app, named: privatTask)
    }



    @MainActor
    func test_A4_8_theSectionHeaderAndTheFilterButtonSayWordsAndNoSymbol() throws {
        let app = launchApp()
        showEveryArea(app)
        openTaskTab(app)
        removeLeftoverTask(app, named: uniTask)
        makeTask(app, uniTask, area: uniArea)






        let header = reached(app, anyElements(app, sectionId(uniAreaId)))
        XCTAssertTrue(header.label.contains(uniArea),
                      "the section header \"\(header.label)\" does not name its area")
        XCTAssertTrue(header.label.contains("1 Aufgabe"),
                      "the section header \"\(header.label)\" does not say its count as a word")
        XCTAssertFalse(header.label.contains("(") || header.label.contains(")"),
                       "the section header \"\(header.label)\" reads its bracket out loud")
        XCTAssertFalse(header.label.contains("/"),
                       "the section header \"\(header.label)\" has a \"/\" in it, which VoiceOver "
                       + "reads out as a symbol (finding 388)")

        let filter = hittable(app.buttons.matching(identifier: "tasks.filter"))
        XCTAssertFalse(filter.label.isEmpty, "the filter button says nothing at all")
        XCTAssertTrue(filter.label.contains("Bereiche") && filter.label.contains("von"),
                      "the filter button says \"\(filter.label)\" and not how many of how many "
                      + "areas are shown")
        XCTAssertFalse(filter.label.contains("/"),
                       "the filter button says \"\(filter.label)\", with a \"/\" in it")

        var readOut = Set(app.buttons.allElementsBoundByIndex.map(\.label))
        readOut.formUnion(app.staticTexts.allElementsBoundByIndex.map(\.label))
        for sign in ["plus", "plus.circle.fill", "line.3.horizontal.decrease.circle",
                     "line.3.horizontal.decrease.circle.fill", "chevron.right", "exclamationmark",
                     "clock", "calendar.badge.exclamationmark"] {
            XCTAssertFalse(readOut.contains(sign),
                           "something is read out as \"\(sign)\", which is an icon, not a word")
        }

        removeLeftoverTask(app, named: uniTask)
    }







    @MainActor
    func test_A4_8_theTaskListIsReadableAtTheLargestTextSize() throws {
        let app = launchApp(["-UIPreferredContentSizeCategoryName",
                             "UICTContentSizeCategoryAccessibilityXXXL"])
        openTaskTab(app)


        removeLeftoverTask(app, named: looseTask)
        makeTask(app, looseTask, area: nil)

        XCTAssertTrue(hittable(app.buttons.matching(identifier: "tasks.add")).isHittable,
                      "the button that adds a task cannot be touched at the largest text size")
        XCTAssertTrue(hittable(app.buttons.matching(identifier: "tasks.filter")).isHittable,
                      "the filter button cannot be touched at the largest text size")
        XCTAssertTrue(reached(app, cardQuery(app, looseTask)).isHittable,
                      "a card cannot be reached at the largest text size")
        attachShot(app, "tasks-list-largest-text")

        removeLeftoverTask(app, named: looseTask)
    }









    @MainActor
    func test_A17_2_theAreasStandSideBySideWhereThereIsRoomAndUnderEachOtherWhereThereIsNot() throws {
        let app = launchApp()
        showEveryArea(app)
        openTaskTab(app)
        removeLeftoverTask(app, named: uniTask)
        removeLeftoverTask(app, named: privatTask)

        makeTask(app, uniTask, area: uniArea)
        makeTask(app, privatTask, area: privatArea)

        let columns = anyElement(app, "tasks.columns")
        backToTop(app)
        let uniHeader = anyElements(app, sectionId(uniAreaId)).firstMatch
        let privatHeader = anyElements(app, sectionId(privatAreaId)).firstMatch
        XCTAssertTrue(uniHeader.exists && privatHeader.exists,
                      "one of the two area headers is not on the screen at all")
        let a = uniHeader.frame
        let b = privatHeader.frame




        if drawsColumns(app) {
            XCTAssertTrue(columns.exists,
                          "the window is \(Int(app.frame.width)) points wide and the screen drew "
                          + "no \"tasks.columns\"")
        } else {
            XCTAssertFalse(columns.exists,
                           "the window is \(Int(app.frame.width)) points wide and the screen drew "
                           + "\"tasks.columns\" all the same")
        }

        if drawsColumns(app) {
            XCTAssertEqual(a.minY, b.minY, accuracy: 2,
                           "\"tasks.columns\" is on the screen, but the two area headers do not "
                           + "stand at the same height")
            XCTAssertNotEqual(a.minX, b.minX, accuracy: 1,
                              "\"tasks.columns\" is on the screen, but the two area headers stand "
                              + "at the same left edge, so they are not columns")
        } else {
            XCTAssertEqual(a.minX, b.minX, accuracy: 2,
                           "without \"tasks.columns\" the two area headers must stand at the same "
                           + "left edge, one under the other")
            XCTAssertNotEqual(a.minY, b.minY, accuracy: 1,
                              "the two area headers stand at the same height without "
                              + "\"tasks.columns\"")
        }
        attachShot(app, "tasks-layout")

        removeLeftoverTask(app, named: uniTask)
        removeLeftoverTask(app, named: privatTask)
    }
}
