import Foundation
import XCTest
import GRDB
import TideCore
@testable import TideStore







final class TransactionTests: XCTestCase {

    private let clock = TestClock()


    private let areaId = UUID(uuidString: "7b3f90ae-1d42-4c88-9ef0-a51c6d2b33fe")!

    private func store() throws -> LocalStore {
        try LocalStore.inMemory(deviceId: "iphone", now: clock.fn)
    }







    private func breakTheChangeQueue(in s: LocalStore, only record: UUID? = nil) throws {
        let condition = record.map { "WHEN NEW.id = '\(wireId($0))' " } ?? ""
        try s.db.write { db in
            try db.execute(sql: """
            CREATE TRIGGER fail_queue BEFORE INSERT ON pendingChange \(condition)
            BEGIN SELECT RAISE(ABORT, 'disk full'); END;
            """)
        }
    }







    func test_aWriteThatThrowsIsRolledBackEvenIfTheBlockGoesOn() throws {
        let s = try store()
        try breakTheChangeQueue(in: s)

        var caught: Error?
        try s.write { tx in
            do { _ = try tx.put("area", areaId, ["name": .string("Uni")]) }
            catch { caught = error }                     
        }

        XCTAssertNotNil(caught, "the queueing of the change has to fail for this test to say anything")
        XCTAssertNil(try s.record("area", areaId),
                     "the record was committed without the sync change that belongs to it")
        XCTAssertEqual(try s.records("area", includeDeleted: true).count, 0)
        XCTAssertEqual(try s.pending().count, 0)
    }



    func test_anErrorThatLeavesTheBlockStillRollsTheWholeBlockBack() throws {
        let s = try store()
        let second = UUID(uuidString: "c0ffee11-2b3c-4d5e-8f09-a1b2c3d4e5f6")!
        try breakTheChangeQueue(in: s, only: second)     

        XCTAssertThrowsError(try s.write { tx in
            _ = try tx.put("area", areaId, ["name": .string("Uni")])
            _ = try tx.put("area", second, ["name": .string("Arbeit")])
        })

        XCTAssertEqual(try s.records("area", includeDeleted: true).count, 0,
                       "the first write survived an error that ended the block")
        XCTAssertEqual(try s.pending().count, 0)
    }





    func test_aTransactionIsDeadAfterItsBlock() throws {
        let s = try store()
        let escaped = try s.write { $0 }

        XCTAssertThrowsError(try escaped.put("area", areaId, ["name": .string("Uni")])) {
            XCTAssertEqual($0 as? StoreError, .transactionClosed)
        }
        XCTAssertThrowsError(try escaped.records("area")) {
            XCTAssertEqual($0 as? StoreError, .transactionClosed)
        }
        XCTAssertThrowsError(try escaped.delete("area", areaId)) {
            XCTAssertEqual($0 as? StoreError, .transactionClosed)
        }
        XCTAssertNil(try s.record("area", areaId), "and nothing of it reached the database")
    }


    func test_whatABlockWritesIsThereAndQueuedOnce() throws {
        let s = try store()
        try s.write { tx in
            _ = try tx.put("area", areaId, ["name": .string("Uni")])
            XCTAssertEqual(try tx.records("area").count, 1, "a write is visible inside its own block")
        }
        XCTAssertEqual(try s.record("area", areaId)?.fields["name"], .string("Uni"))
        XCTAssertEqual(try s.pending().count, 1)
    }
}
