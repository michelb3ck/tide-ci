import XCTest
import GRDB
import TideCore
@testable import TideStore








final class SeedAtomicityTests: XCTestCase {

    private let clock = TestClock()

    private func store() throws -> LocalStore {
        try LocalStore.inMemory(deviceId: "test-device", now: clock.fn)
    }


    private func breakWrites(of type: String, in s: LocalStore) throws {
        try s.db.write { db in
            try db.execute(sql: """
            CREATE TRIGGER fail_\(type) BEFORE INSERT ON record WHEN NEW.type = '\(type)'
            BEGIN SELECT RAISE(ABORT, 'disk full'); END;
            """)
        }
    }

    private func healWrites(of type: String, in s: LocalStore) throws {
        try s.db.write { db in try db.execute(sql: "DROP TRIGGER fail_\(type)") }
    }


    func test_aSeedingThatFailsHalfwayLeavesNothingBehind() throws {
        let s = try store()
        try breakWrites(of: "kind", in: s)

        XCTAssertThrowsError(try LibrarySeed.seedIfEmpty(s, at: clock.now),
                             "the write of the first kind fails, so the call fails") { error in


            XCTAssertEqual((error as? DatabaseError)?.message, "disk full",
                           "the seeding failed for another reason than the broken kind write: \(error)")
        }

        XCTAssertEqual(try s.records("area", includeDeleted: true).count, 0,
                       "the four areas must be gone too: the list goes in whole or not at all")
        XCTAssertEqual(try s.records("kind", includeDeleted: true).count, 0)
        XCTAssertEqual(try pendingChanges(s), 0, "and nothing was queued for the sync")
    }




    func test_afterAFailedSeedingTheNextStartSeedsTheWholeList() throws {
        let s = try store()
        try breakWrites(of: "kind", in: s)
        XCTAssertThrowsError(try LibrarySeed.seedIfEmpty(s, at: clock.now))
        try healWrites(of: "kind", in: s)

        clock.advance(60)
        XCTAssertTrue(try LibrarySeed.seedIfEmpty(s, at: clock.now), "the store still counts as empty")
        XCTAssertEqual(try s.records("area").count, 4)
        XCTAssertEqual(try s.records("kind").count, 10)
        XCTAssertEqual(try pendingChanges(s), 14,
                       "the whole list is queued for the sync, once per record")
    }

    private func pendingChanges(_ s: LocalStore) throws -> Int {
        try s.db.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM pendingChange") ?? -1
        }
    }
}
