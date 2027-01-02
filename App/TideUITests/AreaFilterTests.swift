import XCTest










final class AreaFilterTests: XCTestCase {

    private static let seeded = ["Uni", "Arbeit", "Privat", "Familie"]

    private func areaRowQuery(_ app: XCUIApplication, _ name: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name))
    }



    private func areaRow(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        scrolled(app, areaRowQuery(app, name))
    }


    private func areaRowGone(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        atTop(app, areaRowQuery(app, name))
    }


    private func showSwitchQuery(_ app: XCUIApplication, _ name: String) -> XCUIElementQuery {
        app.switches.matching(NSPredicate(format: "label CONTAINS %@", "\(name) anzeigen"))
    }

    private func showSwitch(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        scrolled(app, showSwitchQuery(app, name))
    }

    private func isOn(_ element: XCUIElement) -> Bool {
        (element.value as? String) == "1"
    }




    @MainActor
    func test_theMoreScreenLeadsToTheAreasAndTheKinds() throws {
        let app = launchApp()
        openAreas(app)
        for name in Self.seeded {
            XCTAssertTrue(areaRow(app, name).waitForExistence(timeout: 5),
                          "the area list has no \"\(name)\"")
        }
        attachShot(app, "areas-list")

        app.terminate()
        let again = launchApp()
        openKinds(again)
        for name in ["Sport", "Vorlesung", "Lernblock"] {
            XCTAssertTrue(hittable(again.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)))
                            .waitForExistence(timeout: 5),
                          "the kind list has no \"\(name)\"")
        }
        attachShot(again, "kinds-list")
    }








    @MainActor
    func test_A4_5_anAreaTickedOffIsStillOffAfterALaunch() throws {
        var app = launchApp()
        openAreas(app)

        for name in ["Arbeit", "Familie"] {
            let tick = showSwitch(app, name)
            XCTAssertTrue(tick.waitForExistence(timeout: 5), "no tick for \"\(name)\"")



            ensureSwitch(app, showSwitchQuery(app, name), isOn: true)
            XCTAssertTrue(isOn(showSwitch(app, name)), "\"\(name)\" could not be set to shown")

            XCTAssertTrue(flip(app, showSwitchQuery(app, name)), "the tick for \"\(name)\" did not move")
            XCTAssertFalse(isOn(showSwitch(app, name)), "the tick for \"\(name)\" was not taken")

            barEntry(app, "Kalender").tap()             
            app.terminate()
            app = launchApp()
            openAreas(app)
            XCTAssertFalse(isOn(showSwitch(app, name)),
                           "\"\(name)\" was shown again after the app was launched again")

            XCTAssertTrue(flip(app, showSwitchQuery(app, name)))   
            XCTAssertTrue(isOn(showSwitch(app, name)))
        }
        attachShot(app, "areas-filter")
    }





    @MainActor
    func test_anAreaIsCreatedRenamedRecolouredAndDeleted() throws {
        var app = launchApp()
        openAreas(app)
        removeLeftovers(app, named: "Testbereich", deleteIdentifier: "area.delete")
        removeLeftovers(app, named: "Umbenannt", deleteIdentifier: "area.delete")

        hittable(app.buttons.matching(identifier: "areas.add")).tap()
        replaceText(app, "area.name", with: "Testbereich")
        hittable(app.buttons.matching(identifier: "area.color.Grün")).tap()
        hittable(app.buttons.matching(identifier: "area.save")).tap()
        XCTAssertTrue(areaRow(app, "Testbereich").waitForExistence(timeout: 5),
                      "the new area is not in the list")

        app.terminate()
        app = launchApp()
        openAreas(app)
        XCTAssertTrue(areaRow(app, "Testbereich").waitForExistence(timeout: 5),
                      "the new area did not survive a launch, so it is not in the database")

        areaRow(app, "Testbereich").tap()



        let green = scrolled(app, app.buttons.matching(identifier: "area.color.Grün"))
        XCTAssertTrue(green.waitForExistence(timeout: 5), "the editor has no colour palette")
        XCTAssertTrue(green.label.contains("gewählt"),
                      "the chosen colour did not survive the launch: \(green.label)")
        let blue = scrolled(app, app.buttons.matching(identifier: "area.color.Blau"))
        XCTAssertFalse(blue.label.contains("gewählt"),
                       "a colour the user did not choose reads as chosen: \(blue.label)")

        replaceText(app, "area.name", with: "Umbenannt")
        hittable(app.buttons.matching(identifier: "area.save")).tap()
        XCTAssertTrue(areaRow(app, "Umbenannt").waitForExistence(timeout: 5), "the rename is not in the list")
        XCTAssertFalse(areaRowGone(app, "Testbereich").exists, "the old name is still there")

        areaRow(app, "Umbenannt").tap()
        scrolled(app, app.buttons.matching(identifier: "area.delete")).tap()
        let gone = areaRowGone(app, "Umbenannt")
        XCTAssertTrue(waitUntilElementIsGone(gone), "the deleted area is still in the list")

        app.terminate()
        app = launchApp()
        openAreas(app)
        XCTAssertTrue(areaRow(app, "Uni").waitForExistence(timeout: 5), "the list is not there at all")
        XCTAssertFalse(areaRowGone(app, "Umbenannt").exists,
                       "the deleted area came back after a launch")
        for name in Self.seeded {
            XCTAssertTrue(areaRow(app, name).exists, "\"\(name)\" was lost on the way")
        }
    }



    @MainActor
    func test_theSwitchesOfAnAreaAreKept() throws {
        var app = launchApp()
        openAreas(app)

        areaRow(app, "Privat").tap()
        let plan = hittable(app.switches.matching(identifier: "area.allowPlacement"))
        XCTAssertTrue(plan.waitForExistence(timeout: 5), "the area has no \"plan here\" switch")
        let before = isOn(plan)
        XCTAssertTrue(flip(app, app.switches.matching(identifier: "area.allowPlacement")),
                      "the switch did not move")
        XCTAssertNotEqual(isOn(hittable(app.switches.matching(identifier: "area.allowPlacement"))), before,
                          "the switch did not move at all, so the launch below proves nothing")
        hittable(app.buttons.matching(identifier: "area.save")).tap()

        app.terminate()
        app = launchApp()
        openAreas(app)
        areaRow(app, "Privat").tap()
        let after = hittable(app.switches.matching(identifier: "area.allowPlacement"))
        XCTAssertTrue(after.waitForExistence(timeout: 5))
        XCTAssertNotEqual(isOn(after), before, "the switch did not survive the launch")

        flip(app, app.switches.matching(identifier: "area.allowPlacement"))   
        hittable(app.buttons.matching(identifier: "area.save")).tap()
    }





    @MainActor
    func test_A4_8_theListsAreReadableAndReachableAtTheLargestTextSize() throws {
        let app = launchApp(["-UIPreferredContentSizeCategoryName",
                             "UICTContentSizeCategoryAccessibilityXXXL"])
        openAreas(app)

        let icons = ["plus", "plus.circle.fill", "trash", "paintpalette", "chevron.right",
                     "pencil", "ellipsis"]
        var readOut = Set(app.buttons.allElementsBoundByIndex.map(\.label))
        readOut.formUnion(app.switches.allElementsBoundByIndex.map(\.label))
        for sign in icons {
            XCTAssertFalse(readOut.contains(sign),
                           "something is read out as \"\(sign)\", which is an icon, not a word")
        }
        for name in Self.seeded {
            XCTAssertTrue(areaRow(app, name).isHittable,
                          "\"\(name)\" cannot be touched at the largest text size")
        }
        XCTAssertTrue(hittable(app.buttons.matching(identifier: "areas.add")).isHittable,
                      "the button that adds an area cannot be touched at the largest text size")
        attachShot(app, "areas-largest-text")

        app.terminate()
        let kinds = launchApp(["-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXXXL"])
        openKinds(kinds)
        XCTAssertTrue(hittable(kinds.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Sport")))
                        .isHittable,
                      "a kind cannot be touched at the largest text size")
        XCTAssertTrue(hittable(kinds.buttons.matching(identifier: "kinds.add")).isHittable,
                      "the button that adds a kind cannot be touched at the largest text size")
        attachShot(kinds, "kinds-largest-text")
    }
}
