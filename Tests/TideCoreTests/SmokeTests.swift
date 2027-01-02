import XCTest
@testable import TideCore

final class SmokeTests: XCTestCase {
    func test_package_0_1_builds() {
        XCTAssertFalse(TideCore.version.isEmpty)
    }
}
