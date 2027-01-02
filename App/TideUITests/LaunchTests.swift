import XCTest





final class LaunchTests: XCTestCase {
    @MainActor
    func test_package_0_1_appLaunchesAndShowsItsFirstScreen() throws {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.buttons["Kalender"].waitForExistence(timeout: 20),
                      "the app started but drew no shell")


        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "calendar.month")
                        .firstMatch.waitForExistence(timeout: 20),
                      "the app does not start on the calendar screen")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "launch"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
