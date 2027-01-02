import Foundation
import XCTest
import TideCore
@testable import TideStore






final class ForeignServerAnswerTests: XCTestCase {
    let clock = TestClock()
    let server = FakeServer()

    func device(_ name: String) throws -> LocalStore {
        try LocalStore.inMemory(deviceId: name, now: clock.fn)
    }




    func test_A19_1_aChangeIdAnsweredInUpperCaseStillClearsTheQueue() async throws {
        let a = try device("iphone")
        _ = try a.put("task", idA, ["title": .string("Essay")])
        XCTAssertEqual(try a.pending().count, 1)
        var t = server.transport(a.deviceId)
        t.mapResponse = { r in
            var out = r
            out.results = r.results.map {
                SyncResult(changeId: $0.changeId?.uppercased(), status: $0.status, reason: $0.reason)
            }
            return out
        }
        let report = try await SyncEngine(store: a, transport: t).sync()
        XCTAssertEqual(report.sent, 1)
        XCTAssertEqual(try a.pending().count, 0)
    }




    func test_A19_1_aResultRepeatedForOneChangeIsCountedOnce() async throws {
        let a = try device("iphone")
        _ = try a.put("task", idA, ["title": .string("Essay")])
        XCTAssertEqual(try a.pending().count, 1)
        var t = server.transport(a.deviceId)
        t.mapResponse = { r in
            var out = r
            out.results = r.results.flatMap { [$0, $0] }
            return out
        }
        let report = try await SyncEngine(store: a, transport: t).sync()
        XCTAssertEqual(report.sent, 1)
        XCTAssertEqual(try a.pending().count, 0)
    }
}
