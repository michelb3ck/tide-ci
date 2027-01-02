import XCTest
@testable import TideCore







final class DeviceIdentityTests: XCTestCase {

    private final class FakeDefaults: ShellDefaults {
        var values: [String: String] = [:]
        func string(forKey key: String) -> String? { values[key] }
        func set(_ value: String?, forKey key: String) {
            if let value { values[key] = value } else { values.removeValue(forKey: key) }
        }
    }


    func test_theDeviceIdIsMadeOnceAndThenKept() {
        let d = FakeDefaults()
        var made = 0
        let first = DeviceIdentity.stored(in: d) { made += 1; return "device-\(made)" }

        XCTAssertEqual(first, "device-1")
        XCTAssertEqual(made, 1, "exactly one id was made")
        XCTAssertEqual(d.values[DeviceIdentity.key], "device-1", "written to the device's own store")

        let second = DeviceIdentity.stored(in: d) { made += 1; return "device-\(made)" }
        XCTAssertEqual(second, "device-1", "a later start must get the same id, or the store stops knowing its own writes")
        XCTAssertEqual(made, 1, "nothing was made the second time")
    }


    func test_anEmptyStoredIdIsReplaced() {
        for stored in ["", " ", "\n\t "] {
            let d = FakeDefaults()
            d.values[DeviceIdentity.key] = stored
            var made = 0
            let id = DeviceIdentity.stored(in: d) { made += 1; return "fresh" }

            XCTAssertEqual(id, "fresh", "stored: \"\(stored)\"")
            XCTAssertEqual(made, 1, "stored: \"\(stored)\"")
            XCTAssertEqual(d.values[DeviceIdentity.key], "fresh", "stored: \"\(stored)\"")
        }
    }


    func test_aStoredIdIsNeverChanged() {
        let d = FakeDefaults()
        d.values[DeviceIdentity.key] = "C3B2-iphone"
        XCTAssertEqual(DeviceIdentity.stored(in: d) { "other" }, "C3B2-iphone")
        XCTAssertEqual(d.values[DeviceIdentity.key], "C3B2-iphone", "and it is not written again")
    }


    func test_theDeviceIdDoesNotCollideWithTheOtherDeviceSettings() {
        XCTAssertEqual(DeviceIdentity.key, "device.id")
        XCTAssertNotEqual(DeviceIdentity.key, ShellState.appearanceKey)

        let d = FakeDefaults()
        var state = ShellState(defaults: d)
        state.setAppearance(.dark, in: d)
        _ = DeviceIdentity.stored(in: d) { "device-1" }

        XCTAssertEqual(d.values[ShellState.appearanceKey], "dark", "the look is untouched")
        XCTAssertEqual(Appearance.stored(in: d), .dark)
    }
}
