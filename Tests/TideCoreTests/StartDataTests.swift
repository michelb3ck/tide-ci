import XCTest
@testable import TideCore







final class StartDataTests: XCTestCase {

    private let now = Fx.at("2027-01-01 08:00")
    private let writer = Writer.device("test-device")




    func test_theStartAreasAreTheFourOfTheSpec() {
        let areas = StartData.areas(at: now, by: writer)
        XCTAssertEqual(areas.map(\.name), ["Uni", "Arbeit", "Privat", "Familie"],
                       "the order the settings show them in")
        XCTAssertEqual(areas.map { $0.meta.id.uuidString.lowercased() }, [
            "11111111-0000-4000-8000-000000000001",
            "11111111-0000-4000-8000-000000000002",
            "11111111-0000-4000-8000-000000000003",
            "11111111-0000-4000-8000-000000000004",
        ], "written-out ids: the same list on every device")

        for a in areas {
            XCTAssertTrue(a.visibleByDefault, "\(a.name): a start area is shown until the user hides it")
            XCTAssertTrue(a.allowPlacement, "\(a.name): the app may plan here")
            XCTAssertTrue(a.allowMove, "\(a.name): the app may move its entries")
            XCTAssertTrue(a.sourceCalendarIds.isEmpty, "\(a.name): source calendars need EventKit (package 1.1)")
            XCTAssertTrue(a.members.isEmpty, "\(a.name): sharing is in no package yet")
            XCTAssertEqual(a.startBufferMin, 0, "\(a.name): nothing is learned yet, and 0 is the honest value")
            XCTAssertEqual(a.notifyLeadMin, 10, "\(a.name)")
            XCTAssertTrue(a.notifyEvents && a.notifyTasks, "\(a.name): silent areas are the user's choice, not the start")
            XCTAssertEqual(a.color.count, 7, "\(a.name): a colour is #RRGGBB")
            XCTAssertEqual(a.color.first, "#", "\(a.name): a colour is #RRGGBB")
            XCTAssertTrue(a.color.dropFirst().allSatisfy(\.isHexDigit), "\(a.name): \(a.color) is no hex colour")
        }
        XCTAssertEqual(Set(areas.map(\.color)).count, areas.count, "two areas with the same colour cannot be told apart")
    }




    func test_theStartKindsAreTheTenOfTheSpec() {
        let areas = StartData.areas(at: now, by: writer)
        let kinds = StartData.kinds(at: now, by: writer)
        let areaIdOf = Dictionary(uniqueKeysWithValues: areas.map { ($0.name, $0.meta.id) })



        let expected: [(String, String?, Bool, Bool, Int, OnTheWayNeed)] = [
            ("Sport",           "Privat", false, true,  90,  .none),
            ("Vorlesung",       "Uni",    false, false, 90,  .none),
            ("Lernblock",       "Uni",    true,  false, 90,  .none),
            ("Musik üben",      "Privat", true,  false, 45,  .none),
            ("Lesen",           "Privat", true,  false, 45,  .reading),
            ("Treffen/Feier",   "Privat", false, false, 180, .none),
            ("Arzt/Termin",     "Privat", false, false, 60,  .none),
            ("Besorgung",       "Privat", true,  false, 30,  .none),
            ("Haushalt",        "Privat", true,  false, 30,  .none),
            ("Fahrt",           nil,      false, false, 30,  .none),
        ]
        XCTAssertEqual(kinds.map(\.name), expected.map(\.0), "the order the settings show them in")
        XCTAssertEqual(kinds.map { $0.meta.id.uuidString.lowercased() },
                       (1...10).map { String(format: "22222222-0000-4000-8000-%012d", $0) },
                       "written-out ids: the same list on every device")

        for (kind, want) in zip(kinds, expected) {
            XCTAssertEqual(kind.defaultAreaId, want.1.flatMap { areaIdOf[$0] }, "\(kind.name): wrong default area")
            XCTAssertEqual(kind.needsTick, want.2, "\(kind.name): needsTick")
            XCTAssertEqual(kind.isRoutine, want.3, "\(kind.name): isRoutine")
            XCTAssertEqual(kind.defaultDurationMin, want.4, "\(kind.name): default duration")
            XCTAssertEqual(kind.onTheWayNeed, want.5, "\(kind.name): what it needs to be done on the way")
            XCTAssertNil(kind.checklistTemplateId, "\(kind.name): checklists are package 2.7")



            XCTAssertEqual(kind.learned.durationMean, want.4, "\(kind.name): learned mean")
            XCTAssertEqual(kind.learned.durationSpread, 0, "\(kind.name): nothing learned yet")
            XCTAssertEqual(kind.learned.bufferBeforeMin, 0, "\(kind.name): nothing learned yet")
            XCTAssertEqual(kind.learned.bufferAfterMin, 0, "\(kind.name): nothing learned yet")
            XCTAssertEqual(kind.learned.prepMin, 0, "\(kind.name): nothing learned yet")
            XCTAssertEqual(kind.learned.maxBlockMin, want.4, "\(kind.name): one block is the default duration")
        }




        XCTAssertEqual(kinds.filter { $0.onTheWayNeed != OnTheWayNeed.none }.count, 1,
                       "only reading can be done on the way; the other nine cannot")




        for kind in kinds {
            XCTAssertFalse(kind.isRoutine && kind.needsTick,
                           "\(kind.name): a routine needs no tick, so these two cannot both be true")
        }
    }




    func test_theStartListIsConsistentInItself() {
        let areas = StartData.areas(at: now, by: writer)
        let kinds = StartData.kinds(at: now, by: writer)
        let ids = areas.map(\.meta.id) + kinds.map(\.meta.id)
        XCTAssertEqual(Set(ids).count, 14, "fourteen records, fourteen ids")

        let snapshot = Snapshot(timeZoneId: "Europe/Berlin",
                                dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                                areas: areas, kinds: kinds, tasks: [], slots: [], events: [],
                                repeatRules: [], rules: [], autonomy: [])
        XCTAssertEqual(snapshot.validate(), [], "the seeded library must be a valid snapshot on its own")
    }



    func test_theStartListIsTheSameOnEveryDeviceAndEveryCall() {
        XCTAssertEqual(StartData.areas(at: now, by: writer), StartData.areas(at: now, by: writer))
        XCTAssertEqual(StartData.kinds(at: now, by: writer), StartData.kinds(at: now, by: writer))


        let other = Fx.at("2027-03-29 14:30")
        let otherWriter = Writer.device("another-device")
        XCTAssertEqual(StartData.areas(at: other, by: otherWriter).map(\.meta.id),
                       StartData.areas(at: now, by: writer).map(\.meta.id))
        XCTAssertEqual(StartData.kinds(at: other, by: otherWriter).map(\.meta.id),
                       StartData.kinds(at: now, by: writer).map(\.meta.id))
        XCTAssertNotEqual(StartData.areas(at: other, by: otherWriter), StartData.areas(at: now, by: writer),
                          "the clock and the writer do arrive in the record")
    }


    func test_aSeededRecordIsNewAndNotYetSynced() {
        for meta in StartData.areas(at: now, by: writer).map(\.meta) + StartData.kinds(at: now, by: writer).map(\.meta) {
            XCTAssertEqual(meta.createdAt, now)
            XCTAssertEqual(meta.updatedAt, now)
            XCTAssertEqual(meta.updatedBy, writer)
            XCTAssertEqual(meta.version, 0, "0 = never synced")
            XCTAssertFalse(meta.deleted)
        }
    }
}
