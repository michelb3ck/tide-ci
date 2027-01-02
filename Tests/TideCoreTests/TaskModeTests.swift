import XCTest
@testable import TideCore








final class TaskModeTests: XCTestCase {


    private final class FakeDefaults: ShellDefaults {
        var values: [String: String] = [:]
        func string(forKey key: String) -> String? { values[key] }
        func set(_ value: String?, forKey key: String) {
            if let value { values[key] = value } else { values.removeValue(forKey: key) }
        }
    }




    func test_theSwitchHasTwoSidesAndStartsOnTheList() {
        XCTAssertEqual(TaskMode.allCases, [.list, .week], "the order the switch draws")
        XCTAssertEqual(TaskMode.default, .list, "a device that was never asked shows the list")
        XCTAssertEqual(TaskMode.list.title, "Liste")
        XCTAssertEqual(TaskMode.week.title, "Woche")
    }


    func test_theChosenSideSurvivesARestart() {
        let d = FakeDefaults()
        XCTAssertEqual(TaskMode.stored(in: d), .list, "a store that was never written says list")

        TaskMode.week.store(in: d)
        XCTAssertEqual(d.values[TaskMode.key], "week", "the raw value is what is stored")
        XCTAssertEqual(TaskMode.stored(in: d), .week, "the week was not read back")

        TaskMode.list.store(in: d)
        XCTAssertEqual(TaskMode.stored(in: d), .list, "the switch cannot be moved back")
    }





    func test_aStoredValueTheAppDoesNotKnowFallsBackToTheList() {
        let d = FakeDefaults()
        d.values[TaskMode.key] = "kalender"
        XCTAssertEqual(TaskMode.stored(in: d), .list, "an unknown value is not the list")

        d.values[TaskMode.key] = ""
        XCTAssertEqual(TaskMode.stored(in: d), .list, "an empty value is not the list")

        d.values[TaskMode.key] = "Woche"
        XCTAssertEqual(TaskMode.stored(in: d), .list,
                       "the stored value is the raw value, not the word on the switch")
    }



    func test_theKeyIsItsOwn() {
        XCTAssertEqual(TaskMode.key, "tasks.mode")
        XCTAssertNotEqual(TaskMode.key, ShellState.appearanceKey)
    }
}
