import XCTest
import TideCore
@testable import TideStore





final class SeedTests: XCTestCase {

    private let clock = TestClock()

    private func store() throws -> LocalStore {
        try LocalStore.inMemory(deviceId: "test-device", now: clock.fn)
    }


    func test_anEmptyStoreGetsTheWholeStartList() throws {
        let s = try store()
        XCTAssertTrue(try LibrarySeed.seedIfEmpty(s, at: clock.now), "it wrote something")

        let areas = try s.records("area").map { try $0.decode(Area.self) }
        let kinds = try s.records("kind").map { try $0.decode(Kind.self) }
        XCTAssertEqual(Set(areas.map(\.name)), ["Uni", "Arbeit", "Privat", "Familie"])
        XCTAssertEqual(kinds.count, 10)
        XCTAssertEqual(Set(areas.map(\.meta.id)),
                       Set(StartData.areas(at: clock.now, by: .device("test-device")).map(\.meta.id)),
                       "the same written-out ids every device seeds")
        XCTAssertEqual(try s.records("task").count, 0, "it seeds no work, only the lists")
    }


    func test_theSeededRecordsAreQueuedForTheSync() throws {
        let s = try store()
        try LibrarySeed.seedIfEmpty(s, at: clock.now)

        let pending = try s.pending()
        XCTAssertEqual(pending.count, 14, "four areas and ten kinds")
        XCTAssertEqual(Set(pending.map(\.type)), ["area", "kind"])
        XCTAssertTrue(pending.allSatisfy { $0.delete != true }, "a seed is no delete")
    }


    func test_aSecondRunWritesNothing() throws {
        let s = try store()
        try LibrarySeed.seedIfEmpty(s, at: clock.now)
        let before = try contents(s)

        clock.advance(3600)
        XCTAssertFalse(try LibrarySeed.seedIfEmpty(s, at: clock.now), "nothing to do")
        XCTAssertEqual(try contents(s), before, "not one field was touched")
        XCTAssertEqual(try s.pending().count, 14, "and no second change was queued")
    }


    func test_aStoreThatAlreadyHoldsOneAreaIsLeftAlone() throws {
        let s = try store()
        let own = Area(meta: RecordMeta(id: UUID(), createdAt: clock.now, updatedAt: clock.now,
                                       updatedBy: .device("test-device"), version: 0, deleted: false),
                       name: "Nur dieser", color: "#123456", sourceCalendarIds: [], visibleByDefault: true,
                       allowPlacement: true, allowMove: true, notifyEvents: true, notifyTasks: true,
                       notifyLeadMin: 10, startBufferMin: 0, members: [])
        try s.save(own, as: "area")

        XCTAssertFalse(try LibrarySeed.seedIfEmpty(s, at: clock.now), "nothing to do")
        XCTAssertEqual(try s.records("area").map { try $0.decode(Area.self) }.map(\.name), ["Nur dieser"])
        XCTAssertEqual(try s.records("kind").count, 0, "not even the kinds, which really are missing")
    }


    func test_aStoreWhoseRecordsWereAllDeletedIsNotSeededAgain() throws {
        let s = try store()
        try LibrarySeed.seedIfEmpty(s, at: clock.now)
        for type in ["area", "kind"] {
            for record in try s.records(type) {
                try s.delete(type, record.id)
            }
        }
        XCTAssertEqual(try s.records("area").count, 0, "nothing is visible any more")
        XCTAssertEqual(try s.records("kind").count, 0)
        XCTAssertEqual(try s.records("area", includeDeleted: true).count, 4, "but the tombstones are there")

        clock.advance(86_400)
        XCTAssertFalse(try LibrarySeed.seedIfEmpty(s, at: clock.now),
                       "a user who deleted every area must not get the list back on the next start")
        XCTAssertEqual(try s.records("area").count, 0, "and he did not")
    }


    func test_oneKindIsEnoughToCountAsSeeded() throws {
        let s = try store()
        let kind = StartData.kinds(at: clock.now, by: .device("test-device"))[0]
        try s.save(kind, as: "kind")

        XCTAssertFalse(try LibrarySeed.seedIfEmpty(s, at: clock.now), "nothing to do")
        XCTAssertEqual(try s.records("area").count, 0, "the areas are not seeded on their own")
    }






    func test_aStoreWithOnlyADeletedAreaIsNotSeeded() throws {
        let s = try store()
        let own = Area(meta: RecordMeta(id: UUID(uuidString: "A1B2C3D4-0000-4000-8000-00000000000F")!,
                                       createdAt: clock.now, updatedAt: clock.now,
                                       updatedBy: .device("test-device"), version: 0, deleted: false),
                       name: "Gelöscht", color: "#123456", sourceCalendarIds: [], visibleByDefault: true,
                       allowPlacement: true, allowMove: true, notifyEvents: true, notifyTasks: true,
                       notifyLeadMin: 10, startBufferMin: 0, members: [])
        try s.save(own, as: "area")
        try s.delete("area", own.meta.id)
        XCTAssertEqual(try s.records("area").count, 0, "nothing visible")
        XCTAssertEqual(try s.records("kind", includeDeleted: true).count, 0, "and no kind ever existed")

        XCTAssertFalse(try LibrarySeed.seedIfEmpty(s, at: clock.now),
                       "a deleted area is a store that has held one: no seeding")
        XCTAssertEqual(try s.records("area", includeDeleted: true).count, 1, "still only his own record")
        XCTAssertEqual(try s.records("kind", includeDeleted: true).count, 0, "and no kind was written")
    }


    func test_aStoreWithOnlyADeletedKindIsNotSeeded() throws {
        let s = try store()
        let kind = StartData.kinds(at: clock.now, by: .device("test-device"))[0]
        try s.save(kind, as: "kind")
        try s.delete("kind", kind.meta.id)
        XCTAssertEqual(try s.records("kind").count, 0, "nothing visible")
        XCTAssertEqual(try s.records("area", includeDeleted: true).count, 0, "and no area ever existed")

        XCTAssertFalse(try LibrarySeed.seedIfEmpty(s, at: clock.now),
                       "a deleted kind is a store that has held one: no seeding")
        XCTAssertEqual(try s.records("kind", includeDeleted: true).count, 1, "still only the one record")
        XCTAssertEqual(try s.records("area", includeDeleted: true).count, 0, "and no area was written")
    }
}
