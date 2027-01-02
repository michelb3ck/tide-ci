import XCTest
#if canImport(UIKit)
import UIKit
#endif







final class ShellTests: XCTestCase {






    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()
        return app
    }




    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter.wait(for: [gone], timeout: timeout) == .completed
    }








    private func tabEntry(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let matches = app.buttons.matching(NSPredicate(format: "label == %@", label))




        for i in 0..<matches.count where matches.element(boundBy: i).isHittable {
            return matches.element(boundBy: i)
        }
        return matches.firstMatch
    }


    private func tabOrder(_ app: XCUIApplication) -> [String] {
        Self.entries
            .map { (label: $0, x: tabEntry(app, $0).frame.minX) }
            .sorted { $0.x < $1.x }
            .map(\.label)
    }

    private static let entries = ["Kalender", "Aufgaben", "Neues anlegen", "Wissen", "Mehr"]








    private func meanLuminance(_ app: XCUIApplication) -> Double {
        #if canImport(UIKit)
        guard let cg = app.screenshot().image.cgImage else { return -1 }
        let side = 8
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let ok: Bool = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: side, height: side,
                                      bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard ok else { return -1 }
        var sum = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            sum += 0.2126 * Double(pixels[i]) + 0.7152 * Double(pixels[i + 1]) + 0.0722 * Double(pixels[i + 2])
        }
        return sum / Double(side * side) / 255.0
        #else
        return -1
        #endif
    }


    private func openAppearancePicker(_ app: XCUIApplication) {
        XCTAssertTrue(tabEntry(app, "Kalender").waitForExistence(timeout: 20))
        tabEntry(app, "Mehr").tap()
        XCTAssertTrue(app.descendants(matching: .any)["appearance.picker"].waitForExistence(timeout: 5),
                      "no appearance picker under \"Mehr\"")
        for word in ["System", "Hell", "Dunkel"] {
            XCTAssertTrue(app.buttons[word].waitForExistence(timeout: 5), "the picker has no \"\(word)\"")
        }
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }






    @MainActor
    func test_A17_2_theTabBarHasTheFiveEntriesOfTheSpec() throws {
        let app = launch()
        XCTAssertTrue(tabEntry(app, "Kalender").waitForExistence(timeout: 20), "no tab bar at all")

        for label in Self.entries {
            XCTAssertTrue(tabEntry(app, label).exists, "the tab bar has no entry \"\(label)\"")
        }
        XCTAssertEqual(tabOrder(app), Self.entries,
                       "the entries are in another order: \(tabOrder(app))")
        attach(app, "shell-tabbar")
    }










    @MainActor
    func test_A17_2_theEmptyScreensSayWhatWillBeThere() throws {
        let app = launch()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "calendar.month")
                        .firstMatch.waitForExistence(timeout: 20),
                      "the app does not start on the calendar screen")

        tabEntry(app, "Aufgaben").tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "tasks.list")
                        .firstMatch.waitForExistence(timeout: 5),
                      "the Aufgaben tab has neither its list nor anything else")

        tabEntry(app, "Wissen").tap()
        XCTAssertTrue(app.staticTexts["Hier erscheint dein Wissen."].waitForExistence(timeout: 5))
        attach(app, "shell-empty-knowledge")
    }





    @MainActor
    func test_A4_8_everyTabBarEntryIsReadAsAWord() throws {
        let app = launch()
        XCTAssertTrue(tabEntry(app, "Kalender").waitForExistence(timeout: 20))
        for label in Self.entries {
            XCTAssertTrue(tabEntry(app, label).exists,
                          "nothing in the app is read out as \"\(label)\"")
        }










        let readOut = Set(app.buttons.allElementsBoundByIndex.map(\.label))
        for sign in ["+", "plus", "plus.circle.fill", "calendar", "checklist", "book",
                     "ellipsis.circle"] {
            XCTAssertFalse(readOut.contains(sign),
                           "something is read out as \"\(sign)\", which is an icon, not a word")
        }
        XCTAssertTrue(tabEntry(app, "Neues anlegen").exists, "the + does not say what it does")
    }





    @MainActor
    func test_thePlusOpensASheetAndLeavesTheTabWhereItWas() throws {
        let app = launch()
        XCTAssertTrue(tabEntry(app, "Kalender").waitForExistence(timeout: 20))
        tabEntry(app, "Aufgaben").tap()




        let list = app.descendants(matching: .any).matching(identifier: "tasks.list").firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 5))

        tabEntry(app, "Neues anlegen").tap()



        let sheet = app.descendants(matching: .any).matching(identifier: "addSheet").firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "the + opened no sheet")
        attach(app, "shell-add-sheet")

        app.buttons["addSheet.cancel"].tap()
        XCTAssertTrue(waitUntilGone(sheet), "the sheet stayed open after Abbrechen")
        XCTAssertTrue(list.waitForExistence(timeout: 5),
                      "cancelling the + sheet moved the user to another screen")
    }










    @MainActor
    func test_A4_7_theChosenLookIsReallyDrawn() throws {
        let app = launch()
        openAppearancePicker(app)

        app.buttons["System"].tap()                  
        let systemLook = meanLuminance(app)
        XCTAssertGreaterThanOrEqual(systemLook, 0, "the screen could not be measured")

        app.buttons["Hell"].tap()
        let light = meanLuminance(app)
        attach(app, "shell-appearance-light")

        app.buttons["Dunkel"].tap()
        let dark = meanLuminance(app)
        attach(app, "shell-appearance-dark")
        XCTAssertLessThan(dark, light - 0.2,
                          "dark is not darker than light (light \(light), dark \(dark))")

        app.buttons["System"].tap()
        let systemAgain = meanLuminance(app)
        XCTAssertEqual(systemAgain, systemLook, accuracy: 0.1,
                       "\"System\" did not give the device's own look back "
                       + "(was \(systemLook), now \(systemAgain))")
    }







    @MainActor
    func test_A4_7_theLookIsKeptOnThisDeviceOverARestart() throws {
        var app = launch()
        openAppearancePicker(app)

        for word in ["Hell", "Dunkel"] {
            app.buttons[word].tap()
            XCTAssertTrue(app.buttons[word].isSelected, "\"\(word)\" was not taken")

            app.terminate()
            app = launch()
            openAppearancePicker(app)
            XCTAssertTrue(app.buttons[word].isSelected,
                          "\"\(word)\" did not survive the restart")
        }

        app.buttons["System"].tap()                  
        XCTAssertTrue(app.buttons["System"].isSelected)
    }
}
