import XCTest


#if canImport(UIKit)
import UIKit
#endif












extension XCTestCase {


    func launchApp(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += arguments
        app.launch()
        return app
    }








    func barEntry(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let matches = app.buttons.matching(NSPredicate(format: "label == %@", label))
        for i in 0..<matches.count where matches.element(boundBy: i).isHittable {
            return matches.element(boundBy: i)
        }
        return matches.firstMatch
    }



    func waitUntilElementIsGone(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter.wait(for: [gone], timeout: timeout) == .completed
    }















    func waitUntilLabelContains(_ app: XCUIApplication, _ identifier: String, _ text: String,
                                timeout: TimeInterval = 5) -> Bool {
        let query = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                                     identifier, text))
        return query.firstMatch.waitForExistence(timeout: timeout)
    }












    func waitUntilHittable(_ query: XCUIElementQuery, timeout: TimeInterval = 5) -> XCUIElement {
        let anyHittable = expectation(for: NSPredicate { q, _ in
            guard let q = q as? XCUIElementQuery else { return false }
            return (0..<q.count).contains { q.element(boundBy: $0).isHittable }
        }, evaluatedWith: query)
        _ = XCTWaiter.wait(for: [anyHittable], timeout: timeout)
        return hittable(query)
    }


    func hittable(_ query: XCUIElementQuery) -> XCUIElement {
        for i in 0..<query.count where query.element(boundBy: i).isHittable {
            return query.element(boundBy: i)
        }
        return query.firstMatch
    }










    var tabBarStrip: CGFloat { 130 }













    func scrolled(_ app: XCUIApplication, _ query: XCUIElementQuery, swipes: Int = 6) -> XCUIElement {


        dismissKeyboard(app)
        let floor = app.frame.maxY - tabBarStrip
        var previous = CGRect.null
        for _ in 0..<swipes {
            if let found = firstHittable(query) {
                let frame = found.frame
                if frame.maxY <= floor { return found }
                if frame == previous { return found }   
                previous = frame
            }
            dragUp(app)
        }
        return hittable(query)
    }
























    func scrolledRight(_ app: XCUIApplication, _ query: XCUIElementQuery,
                       over anchor: XCUIElement? = nil, swipes: Int = 6) -> XCUIElement {
        dismissKeyboard(app)
        let dy = sidewaysHeight(app, anchor)
        var previous = CGRect.null
        for _ in 0..<swipes {
            if let found = firstHittable(query) { return found }






            guard query.count > 0 else { break }
            let frame = query.firstMatch.frame
            if frame == previous { break }   
            previous = frame
            dragLeft(app, dy: dy)
        }
        return hittable(query)
    }










    private func sidewaysHeight(_ app: XCUIApplication, _ anchor: XCUIElement?) -> CGFloat {
        let screen = app.frame
        guard let anchor, screen.height > 0, anchor.exists else { return 0.2 }
        let frame = anchor.frame
        guard frame.height > 0 else { return 0.2 }
        let dy = (frame.midY - screen.minY) / screen.height
        guard dy.isFinite else { return 0.2 }
        return min(max(dy, 0.1), (screen.height - tabBarStrip) / screen.height)
    }





    func atTop(_ app: XCUIApplication, _ query: XCUIElementQuery) -> XCUIElement {
        backToTop(app)
        return hittable(query)
    }















    func backToTop(_ app: XCUIApplication, swipes: Int = 12) {
        for _ in 0..<swipes { dragDown(app) }
    }

    private func firstHittable(_ query: XCUIElementQuery) -> XCUIElement? {
        for i in 0..<query.count where query.element(boundBy: i).isHittable {
            return query.element(boundBy: i)
        }
        return nil
    }






    func waitUntilAnyLabelContains(_ app: XCUIApplication, _ identifier: String, _ text: String,
                                   timeout: TimeInterval = 5) -> Bool {
        let query = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                  identifier, text))
        return query.firstMatch.waitForExistence(timeout: timeout)
    }















    func dragInside(_ element: XCUIElement, from: Double, to: Double) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: from))
            .press(forDuration: 0.05,
                   thenDragTo: element.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: to)))
    }


    func dragContentDown(_ window: XCUIElement, times: Int = 1) {
        for _ in 0..<times { dragInside(window, from: 0.2, to: 0.85) }
    }


    func dragContentUp(_ window: XCUIElement, times: Int = 1) {
        for _ in 0..<times { dragInside(window, from: 0.85, to: 0.2) }
    }






    func swipeAcross(_ element: XCUIElement, toLeading: Bool) {
        let start = toLeading ? 0.85 : 0.15
        let end = toLeading ? 0.15 : 0.85
        element.coordinate(withNormalizedOffset: CGVector(dx: start, dy: 0.5))
            .press(forDuration: 0.05,
                   thenDragTo: element.coordinate(withNormalizedOffset: CGVector(dx: end, dy: 0.5)))
    }







    func dragUp(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.75))
            .press(forDuration: 0.05,
                   thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.35)))
    }



    func dragLeft(_ app: XCUIApplication, dy: CGFloat = 0.2) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: dy))
            .press(forDuration: 0.05,
                   thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: dy)))
    }

    func dragDown(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.35))
            .press(forDuration: 0.05,
                   thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.75)))
    }











    @discardableResult
    func flip(_ app: XCUIApplication, _ query: XCUIElementQuery, tries: Int = 3) -> Bool {
        let before = scrolled(app, query).value as? String
        for _ in 0..<tries {
            let element = scrolled(app, query)
            element.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
                .withOffset(CGVector(dx: -30, dy: 0))
                .tap()
            let moved = expectation(for: NSPredicate(format: "value != %@", before ?? ""),
                                    evaluatedWith: element)
            if XCTWaiter.wait(for: [moved], timeout: 2) == .completed { return true }
        }
        return false
    }






















    func removeLeftovers(_ app: XCUIApplication, named name: String, deleteIdentifier: String,
                         file: StaticString = #filePath, line: UInt = #line) {
        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name))
        var removed = 0
        while true {
            backToTop(app)


            let row = scrolled(app, rows, swipes: 12)
            guard row.exists else { break }
            guard removed < 5 else {
                XCTFail("a record named \"\(name)\" is still in the list after five deletions",
                        file: file, line: line)
                break
            }
            row.tap()
            let delete = scrolled(app, app.buttons.matching(identifier: deleteIdentifier))
            XCTAssertTrue(delete.waitForExistence(timeout: 5),
                          "a leftover \"\(name)\" was opened and carries no \"\(deleteIdentifier)\"",
                          file: file, line: line)
            guard delete.exists else { break }
            delete.tap()



            _ = waitUntilElementIsGone(row)
            removed += 1
        }
        backToTop(app)
    }


    func ensureSwitch(_ app: XCUIApplication, _ query: XCUIElementQuery, isOn wanted: Bool) {
        let element = scrolled(app, query)
        guard element.exists else { return }
        if ((element.value as? String) == "1") != wanted {
            _ = flip(app, query)
        }
    }

    func attachShot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }









    func screenLuminance(_ app: XCUIApplication) -> Double {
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




    func openAreas(_ app: XCUIApplication) {
        XCTAssertTrue(barEntry(app, "Kalender").waitForExistence(timeout: 20), "the app did not start")





        barEntry(app, "Mehr").tap()
        barEntry(app, "Mehr").tap()
        let entry = app.buttons["more.areas"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "\"Mehr\" has no entry to the areas")
        hittable(app.buttons.matching(identifier: "more.areas")).tap()
        XCTAssertTrue(app.navigationBars["Bereiche"].waitForExistence(timeout: 5)
                      || app.staticTexts["Bereiche"].waitForExistence(timeout: 5),
                      "the areas screen did not open")
    }


    func openKinds(_ app: XCUIApplication) {
        XCTAssertTrue(barEntry(app, "Kalender").waitForExistence(timeout: 20), "the app did not start")





        barEntry(app, "Mehr").tap()
        barEntry(app, "Mehr").tap()
        let entry = app.buttons["more.kinds"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "\"Mehr\" has no entry to the kinds")
        hittable(app.buttons.matching(identifier: "more.kinds")).tap()
        XCTAssertTrue(app.navigationBars["Arten"].waitForExistence(timeout: 5)
                      || app.staticTexts["Arten"].waitForExistence(timeout: 5),
                      "the kinds screen did not open")
    }


    func replaceText(_ app: XCUIApplication, _ identifier: String, with text: String) {
        let field = hittable(app.textFields.matching(identifier: identifier))
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no text field \"\(identifier)\"")
        field.tap()
        if let current = field.value as? String, !current.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        field.typeText(text)
        dismissKeyboard(app)
    }











    func dismissKeyboard(_ app: XCUIApplication) {
        guard app.keyboards.element.exists else { return }
        app.typeText("\n")
        if waitUntilElementIsGone(app.keyboards.element, timeout: 2) { return }
        app.navigationBars.element(boundBy: 0).tap()
        _ = waitUntilElementIsGone(app.keyboards.element, timeout: 2)
    }
}
