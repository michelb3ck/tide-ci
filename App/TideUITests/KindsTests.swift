import XCTest









final class KindsTests: XCTestCase {

    private func kindRowQuery(_ app: XCUIApplication, _ name: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name))
    }



    private func kindRow(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        scrolled(app, kindRowQuery(app, name))
    }


    private func kindRowGone(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        atTop(app, kindRowQuery(app, name))
    }

    private func routineSwitch(_ app: XCUIApplication) -> XCUIElementQuery {
        app.switches.matching(identifier: "kind.isRoutine")
    }

    private func tickSwitch(_ app: XCUIApplication) -> XCUIElementQuery {
        app.switches.matching(identifier: "kind.needsTick")
    }

    private func silentSwitch(_ app: XCUIApplication) -> XCUIElementQuery {
        app.switches.matching(identifier: "kind.notifySilent")
    }

    private func isOn(_ element: XCUIElement) -> Bool {
        (element.value as? String) == "1"
    }


    @MainActor
    func test_aKindIsCreatedRenamedAndDeleted() throws {
        var app = launchApp()
        openKinds(app)
        removeLeftovers(app, named: "Testart", deleteIdentifier: "kind.delete")
        removeLeftovers(app, named: "Andere Art", deleteIdentifier: "kind.delete")

        hittable(app.buttons.matching(identifier: "kinds.add")).tap()
        replaceText(app, "kind.name", with: "Testart")
        hittable(app.buttons.matching(identifier: "kind.save")).tap()
        XCTAssertTrue(kindRow(app, "Testart").waitForExistence(timeout: 5), "the new kind is not in the list")

        app.terminate()
        app = launchApp()
        openKinds(app)
        XCTAssertTrue(kindRow(app, "Testart").waitForExistence(timeout: 5),
                      "the new kind did not survive a launch, so it is not in the database")

        kindRow(app, "Testart").tap()
        replaceText(app, "kind.name", with: "Andere Art")
        hittable(app.buttons.matching(identifier: "kind.save")).tap()
        XCTAssertTrue(kindRow(app, "Andere Art").waitForExistence(timeout: 5))

        kindRow(app, "Andere Art").tap()
        scrolled(app, app.buttons.matching(identifier: "kind.delete")).tap()
        XCTAssertTrue(waitUntilElementIsGone(kindRowGone(app, "Andere Art")),
                      "the deleted kind is still in the list")

        app.terminate()
        app = launchApp()
        openKinds(app)
        XCTAssertTrue(kindRow(app, "Sport").waitForExistence(timeout: 5), "the list is not there at all")
        XCTAssertFalse(kindRowGone(app, "Andere Art").exists, "the deleted kind came back after a launch")
    }



    @MainActor
    func test_theFieldsOfAKindAreKept() throws {
        var app = launchApp()
        openKinds(app)

        kindRow(app, "Lernblock").tap()
        let duration = hittable(app.steppers.matching(identifier: "kind.duration"))
        XCTAssertTrue(duration.waitForExistence(timeout: 5), "the kind has no duration")


        let before = hittable(app.staticTexts.matching(identifier: "kind.duration.value")).label
        duration.buttons.element(boundBy: 1).tap()      
        let shown = hittable(app.staticTexts.matching(identifier: "kind.duration.value")).label
        XCTAssertNotEqual(shown, before, "the step up did not change the duration (\(before))")


        XCTAssertEqual(hittable(app.steppers.matching(identifier: "kind.duration")).value as? String, shown,
                       "the stepper does not say which number it is on")
        hittable(app.buttons.matching(identifier: "kind.save")).tap()

        app.terminate()
        app = launchApp()
        openKinds(app)
        kindRow(app, "Lernblock").tap()
        XCTAssertTrue(hittable(app.staticTexts.matching(identifier: "kind.duration.value"))
                        .waitForExistence(timeout: 5))
        XCTAssertEqual(hittable(app.staticTexts.matching(identifier: "kind.duration.value")).label, shown,
                       "the duration did not survive the launch")

        hittable(app.steppers.matching(identifier: "kind.duration")).buttons.element(boundBy: 0).tap()
        hittable(app.buttons.matching(identifier: "kind.save")).tap()   
    }



    @MainActor
    func test_A2_13_aRoutineNeedsNoTick() throws {
        let app = launchApp()
        openKinds(app)

        kindRow(app, "Sport").tap()                     
        let routine = hittable(app.switches.matching(identifier: "kind.isRoutine"))
        let tick = hittable(app.switches.matching(identifier: "kind.needsTick"))
        XCTAssertTrue(routine.waitForExistence(timeout: 5), "the kind has no routine switch")
        XCTAssertTrue(tick.exists, "the kind has no tick switch")



        ensureSwitch(app, routineSwitch(app), isOn: true)
        XCTAssertTrue(isOn(hittable(app.switches.matching(identifier: "kind.isRoutine"))),
                      "could not start from a routine")
        XCTAssertFalse(isOn(hittable(app.switches.matching(identifier: "kind.needsTick"))),
                       "a routine needs no tick, but the tick is on")

        XCTAssertTrue(flip(app, routineSwitch(app)), "the Routine switch did not move")
        XCTAssertFalse(isOn(hittable(app.switches.matching(identifier: "kind.isRoutine"))))
        XCTAssertTrue(flip(app, tickSwitch(app)), "the tick switch did not move")
        XCTAssertTrue(isOn(hittable(app.switches.matching(identifier: "kind.needsTick"))),
                      "the tick cannot be set on a kind that is no routine")




        XCTAssertTrue(flip(app, routineSwitch(app)))
        XCTAssertTrue(isOn(hittable(app.switches.matching(identifier: "kind.isRoutine"))))
        XCTAssertFalse(isOn(hittable(app.switches.matching(identifier: "kind.needsTick"))),
                       "switching Routine on left the tick the user had set")


        XCTAssertTrue(flip(app, routineSwitch(app)))
        XCTAssertTrue(isOn(hittable(app.switches.matching(identifier: "kind.needsTick"))),
                      "the tick was taken away for good by a switch the user set back")
        XCTAssertTrue(flip(app, tickSwitch(app)))   


        XCTAssertTrue(flip(app, routineSwitch(app)))
        XCTAssertTrue(isOn(hittable(app.switches.matching(identifier: "kind.isRoutine"))))
        XCTAssertFalse(isOn(hittable(app.switches.matching(identifier: "kind.needsTick"))),
                       "a kind that became a routine still asks to be ticked off")
        attachShot(app, "kind-routine")

        hittable(app.buttons.matching(identifier: "kind.save")).tap()   



        app.terminate()
        let again = launchApp()
        openKinds(again)
        kindRow(again, "Sport").tap()
        let savedRoutine = hittable(again.switches.matching(identifier: "kind.isRoutine"))
        XCTAssertTrue(savedRoutine.waitForExistence(timeout: 5))
        XCTAssertTrue(isOn(savedRoutine), "\"Sport\" did not survive the launch as a routine")
        XCTAssertFalse(isOn(hittable(again.switches.matching(identifier: "kind.needsTick"))),
                       "a routine came back from the database with a tick")
    }
















    @MainActor
    func test_A5_4_aKindCanBeSetSilentAndTheSettingIsKept() throws {
        var app = launchApp()
        openKinds(app)




        kindRow(app, "Vorlesung").tap()
        XCTAssertTrue(hittable(silentSwitch(app)).waitForExistence(timeout: 5),
                      "the kind editor has no silent switch")






        ensureSwitch(app, silentSwitch(app), isOn: false)
        XCTAssertFalse(isOn(hittable(silentSwitch(app))),
                       "could not start from a kind that still notifies")

        XCTAssertTrue(flip(app, silentSwitch(app)), "the silent switch did not move")
        XCTAssertTrue(isOn(hittable(silentSwitch(app))), "the silent switch did not come on")
        attachShot(app, "kind-silent")
        hittable(app.buttons.matching(identifier: "kind.save")).tap()

        app.terminate()
        app = launchApp()
        openKinds(app)
        kindRow(app, "Vorlesung").tap()
        XCTAssertTrue(hittable(silentSwitch(app)).waitForExistence(timeout: 5))
        XCTAssertTrue(isOn(hittable(silentSwitch(app))),
                      "\"Vorlesung\" did not come back from the database as silent")




        XCTAssertTrue(flip(app, silentSwitch(app)), "the silent switch did not move back")
        XCTAssertFalse(isOn(hittable(silentSwitch(app))), "the silent switch did not go off")
        hittable(app.buttons.matching(identifier: "kind.save")).tap()

        app.terminate()
        app = launchApp()
        openKinds(app)
        kindRow(app, "Vorlesung").tap()
        XCTAssertTrue(hittable(silentSwitch(app)).waitForExistence(timeout: 5))
        XCTAssertFalse(isOn(hittable(silentSwitch(app))),
                       "a kind the user set back to notifying came back silent")
    }





    @MainActor
    func test_deletingAnAreaTakesItOffTheKindsThatDefaultedToIt() throws {
        var app = launchApp()
        openKinds(app)
        removeLeftovers(app, named: "Wegwerfart", deleteIdentifier: "kind.delete")
        barEntry(app, "Mehr").tap()
        openAreas(app)
        removeLeftovers(app, named: "Wegwerf", deleteIdentifier: "area.delete")


        hittable(app.buttons.matching(identifier: "areas.add")).tap()
        replaceText(app, "area.name", with: "Wegwerf")
        hittable(app.buttons.matching(identifier: "area.save")).tap()
        XCTAssertTrue(scrolled(app, app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Wegwerf")))
                        .waitForExistence(timeout: 5))

        barEntry(app, "Mehr").tap()
        openKinds(app)
        hittable(app.buttons.matching(identifier: "kinds.add")).tap()
        replaceText(app, "kind.name", with: "Wegwerfart")
        hittable(app.buttons.matching(identifier: "kind.area")).tap()
        hittable(app.buttons.matching(NSPredicate(format: "label == %@", "Wegwerf"))).tap()



        XCTAssertTrue(waitUntilLabelContains(app, "kind.area", "Wegwerf"),
                      "the chooser closed but the row still does not show the chosen area")
        hittable(app.buttons.matching(identifier: "kind.save")).tap()
        XCTAssertTrue(kindRow(app, "Wegwerfart").waitForExistence(timeout: 5))



        kindRow(app, "Wegwerfart").tap()
        let areaBefore = hittable(app.buttons.matching(identifier: "kind.area"))
        XCTAssertTrue(areaBefore.waitForExistence(timeout: 5))
        XCTAssertTrue(areaBefore.label.contains("Wegwerf"),
                      "the saved kind does not show its area at all: \(areaBefore.label)")
        hittable(app.buttons.matching(identifier: "kind.save")).tap()   


        barEntry(app, "Mehr").tap()
        openAreas(app)
        scrolled(app, app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Wegwerf"))).tap()
        scrolled(app, app.buttons.matching(identifier: "area.delete")).tap()

        app.terminate()
        app = launchApp()
        openKinds(app)
        kindRow(app, "Wegwerfart").tap()
        let areaButton = hittable(app.buttons.matching(identifier: "kind.area"))
        XCTAssertTrue(areaButton.waitForExistence(timeout: 5))
        XCTAssertFalse(areaButton.label.contains("Wegwerf"),
                       "the kind still points at the area that was deleted: \(areaButton.label)")



        XCTAssertTrue(areaButton.label.contains("Keiner"),
                      "the reference was not cleared, only hidden: \(areaButton.label)")

        scrolled(app, app.buttons.matching(identifier: "kind.delete")).tap()  
        XCTAssertTrue(waitUntilElementIsGone(kindRowGone(app, "Wegwerfart")))
    }
}
