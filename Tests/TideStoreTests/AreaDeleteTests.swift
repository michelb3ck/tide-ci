import Foundation
import XCTest
import GRDB
import TideCore
@testable import TideStore












final class AreaDeleteTests: XCTestCase {

    private let clock = TestClock()

    private func seededStore() throws -> LocalStore {
        let s = try LocalStore.inMemory(deviceId: "iphone", now: clock.fn)
        XCTAssertTrue(try LibrarySeed.seedIfEmpty(s, at: clock.now))
        clock.advance(60)
        return s
    }

    private func kinds(_ s: LocalStore) throws -> [Kind] {
        try s.records("kind").map { try $0.decode(Kind.self) }
    }

    private func areaId(_ s: LocalStore, _ name: String) throws -> UUID {
        let areas = try s.records("area").map { try $0.decode(Area.self) }
        return try XCTUnwrap(areas.first { $0.name == name }?.meta.id, "no area \"\(name)\"")
    }



    func test_deletingAnAreaClearsItOffEveryKindThatDefaultedToIt() throws {
        let s = try seededStore()
        let privat = try areaId(s, "Privat")
        let before = try kinds(s).filter { $0.defaultAreaId == privat }
        XCTAssertGreaterThan(before.count, 1, "the start list has to have more than one kind in that area")

        try AreaDelete.delete(privat, in: s)

        XCTAssertEqual(try kinds(s).filter { $0.defaultAreaId == privat }.count, 0,
                       "a kind still points at the area that was deleted")
        XCTAssertEqual(try s.record("area", privat)?.meta.deleted, true,
                       "the area has to stay as a tombstone, so the delete reaches the other devices")
        XCTAssertEqual(try s.records("area").count, 3, "and it is out of the list the screens draw")
    }








    func test_theReportedIdsAreTheKindsThatLostTheirDefaultArea() throws {
        let s = try seededStore()
        let privat = try areaId(s, "Privat")
        let expected = Set(try kinds(s).filter { $0.defaultAreaId == privat }.map(\.meta.id))
        XCTAssertGreaterThan(expected.count, 1, "the start list has to have more than one such kind")

        let cleared = try AreaDelete.delete(privat, in: s)

        XCTAssertEqual(Set(cleared), expected, "not the ids of the kinds that lost their area")
        XCTAssertEqual(cleared.count, expected.count, "an id is reported twice")
        XCTAssertFalse(cleared.contains(privat), "the area's own id is not one of the kinds")
    }



    func test_theKindsOfTheOtherAreasAreLeftAlone() throws {
        let s = try seededStore()
        let privat = try areaId(s, "Privat")
        let uni = try areaId(s, "Uni")
        let uniKindsBefore = Set(try kinds(s).filter { $0.defaultAreaId == uni }.map(\.meta.id))
        XCTAssertFalse(uniKindsBefore.isEmpty)

        try AreaDelete.delete(privat, in: s)

        XCTAssertEqual(Set(try kinds(s).filter { $0.defaultAreaId == uni }.map(\.meta.id)), uniKindsBefore)
        XCTAssertEqual(try kinds(s).count, 10, "no kind was deleted or lost")
        XCTAssertEqual(try kinds(s).filter { $0.name == "Fahrt" }.first?.defaultAreaId, nil,
                       "the kind without a default area is unchanged")
    }




    func test_aDeletedKindOfThatAreaStaysDeleted() throws {
        let s = try seededStore()
        let privat = try areaId(s, "Privat")
        let victim = try XCTUnwrap(try kinds(s).first { $0.defaultAreaId == privat })
        try s.delete("kind", victim.meta.id)
        clock.advance(60)
        XCTAssertNil(try kinds(s).first { $0.meta.id == victim.meta.id }, "it is a tombstone now")

        let cleared = try AreaDelete.delete(privat, in: s)

        XCTAssertFalse(cleared.contains(victim.meta.id), "a deleted kind was \"repaired\"")
        let tombstone = try XCTUnwrap(try s.records("kind", includeDeleted: true)
                                        .first { $0.id == victim.meta.id })
        XCTAssertTrue(tombstone.meta.deleted, "the cascade brought a deleted kind back")
        XCTAssertNil(try kinds(s).first { $0.meta.id == victim.meta.id },
                     "the deleted kind is in the live list again")
    }



    func test_theSnapshotOfTheResultIsValid() throws {
        let s = try seededStore()
        try AreaDelete.delete(try areaId(s, "Privat"), in: s)


        let snapshot = Snapshot(timeZoneId: "Europe/Berlin",
                                dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                                areas: try s.records("area").map { try $0.decode(Area.self) },
                                kinds: try kinds(s), tasks: [], slots: [], events: [],
                                repeatRules: [], rules: [], autonomy: [])
        XCTAssertEqual(snapshot.validate(), [], "the planner's gate reports a problem after the delete")
    }




    func test_aCascadeThatFailsHalfwayChangesNothing() throws {
        let s = try seededStore()
        let privat = try areaId(s, "Privat")
        let before = Set(try kinds(s).filter { $0.defaultAreaId == privat }.map(\.meta.id))

        try s.db.write { db in
            try db.execute(sql: """
            CREATE TRIGGER fail_area_write BEFORE INSERT ON record WHEN NEW.type = 'area'
            BEGIN SELECT RAISE(ABORT, 'disk full'); END;
            """)
        }

        XCTAssertThrowsError(try AreaDelete.delete(privat, in: s)) { error in
            XCTAssertEqual((error as? DatabaseError)?.message, "disk full",
                           "the delete failed for another reason than the broken area write: \(error)")
        }

        XCTAssertEqual(Set(try kinds(s).filter { $0.defaultAreaId == privat }.map(\.meta.id)), before,
                       "the kinds lost their default area although the area is still there")
        XCTAssertEqual(try s.record("area", privat)?.meta.deleted, false,
                       "and the area itself is still there")
    }


    func test_anAreaWithoutKindsAndAnAreaThatIsNotThere() throws {
        let s = try seededStore()
        let familie = try areaId(s, "Familie")
        XCTAssertEqual(try kinds(s).filter { $0.defaultAreaId == familie }.count, 0,
                       "the start list has to have an area no kind defaults to")

        try AreaDelete.delete(familie, in: s)
        XCTAssertEqual(try s.record("area", familie)?.meta.deleted, true)
        XCTAssertEqual(try kinds(s).count, 10)

        XCTAssertThrowsError(try AreaDelete.delete(UUID(uuidString: "9a7e4c21-0b6d-4f3a-8e15-cd2b7f604a93")!, in: s)) {
            XCTAssertEqual($0 as? StoreError, .notFound)
        }
    }
}
