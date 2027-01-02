import Foundation
import XCTest
import TideCore
@testable import TideStore


final class StoreTests: XCTestCase {
    let clock = TestClock()
    func store(_ path: String? = nil) throws -> LocalStore {
        try path.map { try LocalStore(path: $0, deviceId: "iphone", now: clock.fn) } ?? LocalStore.inMemory(deviceId: "iphone", now: clock.fn)
    }

    func test_A19_1_localWriteIsVisibleAndQueued() throws {
        let s = try store()
        let r = try s.put("task", idA, ["title": .string("Milk"), "durationMin": .int(10)])
        XCTAssertEqual(r.fields["title"], .string("Milk"))
        XCTAssertEqual(r.meta.updatedBy, .device("iphone"))
        XCTAssertEqual(r.meta.version, 0)
        XCTAssertEqual(try s.record("task", idA)?.fields, ["title": .string("Milk"), "durationMin": .int(10)])
        let q = try s.pending()
        XCTAssertEqual(q.count, 1)
        XCTAssertEqual(q[0].type, "task")
        XCTAssertEqual(q[0].id, wireId(idA))
        XCTAssertEqual(q[0].set, ["title": .string("Milk"), "durationMin": .int(10)])
        XCTAssertNil(q[0].delete)
        XCTAssertEqual(q[0].updatedAt, TideDate.format(clock.now))
        XCTAssertNotNil(UUID(uuidString: q[0].changeId))
    }

    func test_A19_1_onlyChangedFieldsAreQueued() throws {
        let s = try store()
        _ = try s.put("task", idA, ["title": .string("Milk"), "durationMin": .int(10)])
        clock.advance(5)
        _ = try s.put("task", idA, ["title": .string("Milk"), "durationMin": .int(15)])
        _ = try s.put("task", idA, ["durationMin": .number(15)])          
        let q = try s.pending()
        XCTAssertEqual(q.count, 2)
        XCTAssertEqual(q[1].set, ["durationMin": .int(15)])
    }

    func test_A19_1_clearedOptionalFieldIsSentAsNull() throws {
        let s = try store()
        _ = try s.put("task", idA, ["title": .string("Milk"), "deadline": .string("2027-01-20T10:00:00.000Z")])
        clock.advance(1)
        let r = try s.put("task", idA, ["deadline": .null])
        XCTAssertNil(r.fields["deadline"])                                  
        XCTAssertEqual(try s.pending().last?.set, ["deadline": .null])
    }

    func test_A19_1_typedSaveSendsOnlyDifferencesAndClearsNil() throws {
        let s = try store()
        let meta = RecordMeta(id: idA, createdAt: clock.now, updatedAt: clock.now, updatedBy: .device("iphone"), version: 0, deleted: false)
        var t = TideTask(meta: meta, title: "Essay", kindId: nil, areaId: nil, durationMin: 60, durationIsEstimate: true,
                         deadline: clock.now.addingTimeInterval(86400), deadlineHard: false, important: true, pinnedStart: nil,
                         repeatRuleId: nil, dependsOn: [idB], groupId: nil, groupIndex: nil, groupTotal: nil, status: .open,
                         inboxQuestion: nil, note: "", subSteps: [], createdVia: .app, sourceReminderId: nil)
        _ = try s.save(t, as: "task")
        clock.advance(60)
        t.deadline = nil
        t.title = "Essay draft"
        _ = try s.save(t, as: "task")
        XCTAssertEqual(try s.pending().last?.set, ["deadline": .null, "title": .string("Essay draft")])
        let back = try XCTUnwrap(try s.record("task", idA)).decode(TideTask.self)
        XCTAssertEqual(back.title, "Essay draft")
        XCTAssertNil(back.deadline)
        XCTAssertEqual(back.durationMin, 60)
    }


    func test_A19_1_typedSaveKeepsFieldsTheTypeDoesNotKnow() throws {
        let s = try store()
        let meta = RecordMeta(id: idA, createdAt: clock.now, updatedAt: clock.now, updatedBy: .device("iphone"), version: 0, deleted: false)
        var t = TideTask(meta: meta, title: "Essay", kindId: nil, areaId: nil, durationMin: 60, durationIsEstimate: true,
                         deadline: nil, deadlineHard: false, important: true, pinnedStart: nil,
                         repeatRuleId: nil, dependsOn: [], groupId: nil, groupIndex: nil, groupTotal: nil, status: .open,
                         inboxQuestion: nil, note: "", subSteps: [], createdVia: .app, sourceReminderId: nil)
        _ = try s.save(t, as: "task")
        clock.advance(1)
        _ = try s.put("task", idA, ["futureField": .string("red")])
        clock.advance(1)
        t.title = "Essay v2"
        _ = try s.save(t, as: "task")
        XCTAssertEqual(try s.pending().last?.set, ["title": .string("Essay v2")])
        XCTAssertEqual(try s.record("task", idA)?.fields["futureField"], .string("red"))
    }





    func test_A19_1_aDeepBranchIsFoundWhenAShallowSiblingIsVisitedAfterIt() throws {
        let s = try store()
        var deep: JSONValue = .int(1)
        for _ in 0..<62 { deep = .array([deep]) }                   
        XCTAssertThrowsError(try s.put("task", idA, ["x": .array([.int(1), deep])])) {
            XCTAssertEqual($0 as? StoreError, .tooDeep("x"))        
        }
    }



    func test_A19_1_valuesNestedDeeplyInObjectsAreRefusedAsWell() throws {
        let s = try store()
        var v: JSONValue = .int(1)
        for _ in 0..<62 { v = .object(["a": v]) }                   
        XCTAssertNoThrow(try s.put("task", idA, ["x": v]))
        XCTAssertThrowsError(try s.put("task", idB, ["x": .object(["a": v])])) {
            XCTAssertEqual($0 as? StoreError, .tooDeep("x"))
        }
    }


    func test_A19_1_aNonFiniteNumberInsideAnObjectIsRefused() throws {
        let s = try store()
        XCTAssertThrowsError(try s.put("task", idA, ["x": .object(["a": .number(.infinity)])])) {
            XCTAssertEqual($0 as? StoreError, .nonFinite("x"))
        }
    }






    func test_A19_1_typedSaveKeepsForeignFieldsWhenTheRecordCannotBeDecoded() throws {
        let s = try store()
        _ = try s.put("task", idA, ["title": .int(5), "futureField": .string("red")])
        let stored = try XCTUnwrap(try s.record("task", idA))
        XCTAssertThrowsError(try stored.decode(TideTask.self))     
        clock.advance(1)
        let meta = RecordMeta(id: idA, createdAt: clock.now, updatedAt: clock.now, updatedBy: .device("iphone"), version: 0, deleted: false)
        let t = TideTask(meta: meta, title: "Essay", kindId: nil, areaId: nil, durationMin: 60, durationIsEstimate: true,
                         deadline: nil, deadlineHard: false, important: true, pinnedStart: nil,
                         repeatRuleId: nil, dependsOn: [], groupId: nil, groupIndex: nil, groupTotal: nil, status: .open,
                         inboxQuestion: nil, note: "", subSteps: [], createdVia: .app, sourceReminderId: nil)
        _ = try s.save(t, as: "task")
        XCTAssertEqual(try s.record("task", idA)?.fields["futureField"], .string("red"))
        XCTAssertEqual(try s.record("task", idA)?.fields["title"], .string("Essay"))
    }

    func test_A19_1_valuesNestedDeeperThanTheServerAllowsAreRefused() throws {
        let s = try store()
        var v: JSONValue = .int(1)
        for _ in 0..<62 { v = .array([v]) }        
        XCTAssertNoThrow(try s.put("task", idA, ["x": v]))
        XCTAssertThrowsError(try s.put("task", idB, ["x": .array([v])])) { XCTAssertEqual($0 as? StoreError, .tooDeep("x")) }
    }

    func test_A19_1_deletedRecordCanBeRestoredWithTheSameValues() throws {
        let s = try store()
        _ = try s.put("task", idA, ["title": .string("x")])
        clock.advance(1); try s.delete("task", idA)
        clock.advance(1)
        let r = try s.put("task", idA, ["title": .string("x")])
        XCTAssertFalse(r.meta.deleted)
        XCTAssertEqual(try s.pending().last?.set, ["title": .string("x")])
    }

    func test_A19_5_onDiskUnlessInMemoryIsAskedFor() throws {
        let path = tempDir().appendingPathComponent("t.sqlite").path
        _ = try LocalStore(path: path, deviceId: "iphone", now: clock.fn).put("task", idA, ["title": .string("x")])
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
        XCTAssertEqual(try LocalStore(path: path, deviceId: "iphone").record("task", idA)?.fields["title"], .string("x"))
        XCTAssertNil(try LocalStore.inMemory(deviceId: "iphone").record("task", idA))
    }


    func test_A19_1_slotWithoutMoverSavesAndMoves() throws {
        let s = try store()
        let meta = RecordMeta(id: idA, createdAt: clock.now, updatedAt: clock.now, updatedBy: .device("iphone"), version: 0, deleted: false)
        var slot = Slot(meta: meta, taskId: idB, start: clock.now, end: clock.now.addingTimeInterval(3600), ekEventId: nil,
                        state: .planned, movedBy: nil)
        _ = try s.save(slot, as: "slot")
        XCTAssertEqual(try s.pending().last?.set?["movedBy"], .null)
        XCTAssertEqual(try XCTUnwrap(try s.record("slot", idA)).decode(Slot.self).movedBy, nil)
        clock.advance(1)
        slot.start = slot.start.addingTimeInterval(1800)
        _ = try s.save(slot, as: "slot")
        let last = try XCTUnwrap(try s.pending().last?.set)
        XCTAssertEqual(Set(last.keys), ["start", "end", "movedBy"])
        XCTAssertEqual(last["movedBy"], .null)
        clock.advance(1)
        XCTAssertNoThrow(try s.put("slot", idA, ["end": .string("2027-01-15T12:00:00.000Z")]))
    }

    func test_A19_1_slotPlacementIsQueuedAsUnit() throws {
        let s = try store()
        _ = try s.put("slot", idA, ["taskId": .string(wireId(idB)), "start": .string("2027-01-15T09:00:00.000Z"),
                                   "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("app"), "state": .string("planned")])
        clock.advance(1)
        _ = try s.put("slot", idA, ["start": .string("2027-01-15T09:30:00.000Z")])
        XCTAssertEqual(try s.pending().last?.set, ["start": .string("2027-01-15T09:30:00.000Z"),
                                                   "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("app")])
        XCTAssertThrowsError(try s.put("slot", idB, ["start": .string("2027-01-15T09:00:00.000Z")])) {
            XCTAssertEqual($0 as? StoreError, .placementIncomplete)
        }
    }

    func test_A19_1_appendOnlyRecordsCannotChange() throws {
        let s = try store()
        _ = try s.put("logEntry", idA, ["action": .string("move")])
        XCTAssertThrowsError(try s.put("logEntry", idA, ["action": .string("other")])) { XCTAssertEqual($0 as? StoreError, .appendOnly) }
        XCTAssertThrowsError(try s.delete("logEntry", idA)) { XCTAssertEqual($0 as? StoreError, .appendOnly) }
        XCTAssertEqual(try s.pending().count, 1)
    }

    func test_A19_1_invalidWritesAreRefused() throws {
        let s = try store()
        XCTAssertThrowsError(try s.put("banana", idA, ["a": .int(1)])) { XCTAssertEqual($0 as? StoreError, .unknownType("banana")) }
        for bad in ["meta", "_x", ""] {
            XCTAssertThrowsError(try s.put("task", idA, [bad: .int(1)])) { XCTAssertEqual($0 as? StoreError, .badFieldName(bad)) }
        }
        XCTAssertThrowsError(try s.put("task", idA, ["x": .array([.number(.nan)])])) { XCTAssertEqual($0 as? StoreError, .nonFinite("x")) }
        XCTAssertThrowsError(try s.put("task", idA, [:])) { XCTAssertEqual($0 as? StoreError, .emptyChange) }
        XCTAssertThrowsError(try s.delete("task", idC)) { XCTAssertEqual($0 as? StoreError, .notFound) }
        XCTAssertNil(try s.record("task", idA))
        XCTAssertEqual(try s.pending().count, 0)
    }

    func test_A19_1_editClockIsNewerThanWhatTheDeviceSees() throws {
        let s = try store()
        _ = try s.put("task", idA, ["title": .string("a")])
        let first = try XCTUnwrap(try s.record("task", idA)).meta.updatedAt
        clock.advance(-3600)                                               
        _ = try s.put("task", idA, ["title": .string("b")])
        let q = try s.pending()
        let second = try XCTUnwrap(TideDate.parse(q[1].updatedAt))
        XCTAssertGreaterThan(second, first)
        XCTAssertEqual(try s.record("task", idA)?.meta.updatedAt, second)
    }




    func test_A19_1_secondEditInTheSameMillisecondStillGetsANewerClock() throws {
        let s = try store()
        _ = try s.put("task", idA, ["title": .string("a")])
        let first = try XCTUnwrap(try s.record("task", idA)).meta.updatedAt
        XCTAssertEqual(first, TideDate.normalize(clock.now))               
        _ = try s.put("task", idA, ["title": .string("b")])                
        let second = try XCTUnwrap(try s.record("task", idA)).meta.updatedAt
        XCTAssertGreaterThan(second, first)
        XCTAssertEqual(second.timeIntervalSince(first), 0.001, accuracy: 0.0002)
        XCTAssertEqual(try s.pending().map(\.updatedAt), [TideDate.format(first), TideDate.format(second)])
    }

    func test_A19_1_deleteQueuesTombstone() throws {
        let s = try store()
        _ = try s.put("task", idA, ["title": .string("a")])
        clock.advance(1)
        try s.delete("task", idA)
        XCTAssertEqual(try s.record("task", idA)?.meta.deleted, true)
        XCTAssertEqual(try s.records("task").count, 0)
        XCTAssertEqual(try s.records("task", includeDeleted: true).count, 1)
        let q = try s.pending()
        XCTAssertEqual(q.last?.delete, true)
        XCTAssertNil(q.last?.set)
        try s.delete("task", idA)                                          
        XCTAssertEqual(try s.pending().count, 2)
    }





    func test_A19_1_aListFieldThatGrewOrShrankIsQueued() throws {
        let s = try store()
        let one: JSONValue = .array([.string(wireId(idB))])
        let two: JSONValue = .array([.string(wireId(idB)), .string(wireId(idC))])
        _ = try s.put("task", idA, ["dependsOn": one])
        clock.advance(1)
        _ = try s.put("task", idA, ["dependsOn": two])                     
        XCTAssertEqual(try s.pending().count, 2)
        XCTAssertEqual(try s.pending().last?.set, ["dependsOn": two])
        XCTAssertEqual(try s.record("task", idA)?.fields["dependsOn"], two)
        clock.advance(1)
        _ = try s.put("task", idA, ["dependsOn": one])                     
        XCTAssertEqual(try s.pending().count, 3)
        XCTAssertEqual(try s.record("task", idA)?.fields["dependsOn"], one)
        clock.advance(1)
        _ = try s.put("task", idA, ["dependsOn": one])                     
        XCTAssertEqual(try s.pending().count, 3)
    }




    func test_A19_1_AnObjectFieldThatOnlyGrewIsQueued() throws {
        let s = try store()
        let small: JSONValue = .array([.object(["title": .string("a")])])
        let grown: JSONValue = .array([.object(["title": .string("a"), "done": .bool(true)])])
        _ = try s.put("task", idA, ["subSteps": small])
        clock.advance(1)
        _ = try s.put("task", idA, ["subSteps": grown])
        XCTAssertEqual(try s.pending().count, 2)
        XCTAssertEqual(try s.pending().last?.set, ["subSteps": grown])
        XCTAssertEqual(try s.record("task", idA)?.fields["subSteps"], grown)
        clock.advance(1)
        _ = try s.put("task", idA, ["subSteps": grown])                    
        XCTAssertEqual(try s.pending().count, 2)
    }



    func test_A19_1_recordsComeBackSortedById() throws {
        let s = try store()
        _ = try s.put("task", idC, ["title": .string("c")])                
        _ = try s.put("task", idA, ["title": .string("a")])
        _ = try s.put("task", idB, ["title": .string("b")])
        XCTAssertEqual(try s.records("task").map { wireId($0.id) }, [idA, idB, idC].map(wireId))
    }

    func test_A19_1_idsAreCaseInsensitive() throws {
        let s = try store()
        _ = try s.put("task", idA, ["title": .string("a")])
        let lower = UUID(uuidString: idA.uuidString.lowercased())!
        XCTAssertEqual(try s.record("task", lower)?.fields["title"], .string("a"))
    }



    func test_A19_5_dataAndQueueSurviveReopen() throws {
        let path = tempDir().appendingPathComponent("tide.sqlite").path
        do {
            let s = try store(path)
            _ = try s.put("task", idA, ["title": .string("Milk")])
        }
        let s2 = try store(path)
        XCTAssertEqual(try s2.record("task", idA)?.fields["title"], .string("Milk"))
        XCTAssertEqual(try s2.pending().count, 1)
    }


    func test_A19_5_v1DatabaseOpensWithCurrentSchema() throws {
        let path = tempDir().appendingPathComponent("v1.sqlite").path
        try V1Fixture.write(to: path)
        let s = try store(path)
        let r = try XCTUnwrap(try s.record("task", idA))
        XCTAssertEqual(r.fields["title"], .string("From v1"))
        XCTAssertEqual(r.meta.version, 7)
        XCTAssertEqual(try s.pending().map(\.changeId), [V1Fixture.changeId])
        XCTAssertEqual(try s.syncState().cursor, 7)
        XCTAssertEqual(try s.syncState().epoch, "e1")
    }




    func test_A19_5_v1KindRecordDecodesIntoTheCurrentEntity() throws {
        let path = tempDir().appendingPathComponent("kind-v1.sqlite").path
        try KindV1Fixture.write(to: path)
        let s = try store(path)
        let r = try XCTUnwrap(try s.record("kind", UUID(uuidString: KindV1Fixture.kindId)!))
        XCTAssertNil(r.fields["notifySilent"], "the stored record is the old shape, unchanged")

        let kind = try r.decode(Kind.self)
        XCTAssertFalse(kind.notifySilent, "a kind written before the field is not silent")
        XCTAssertEqual(kind.name, "Vorlesung")
        XCTAssertEqual(kind.defaultAreaId, UUID(uuidString: KindV1Fixture.areaId)!)
        XCTAssertFalse(kind.needsTick)
        XCTAssertTrue(kind.isRoutine)
        XCTAssertEqual(kind.defaultDurationMin, 90)
        XCTAssertEqual(kind.learned, LearnedKindParams(durationMean: 95, durationSpread: 20, bufferBeforeMin: 10,
                                                       bufferAfterMin: 15, prepMin: 0, maxBlockMin: 120))
        XCTAssertNil(kind.checklistTemplateId)
        XCTAssertEqual(kind.onTheWayNeed, .none)
        XCTAssertEqual(kind.meta.version, 3, "the record is read, not rewritten")
    }


    func test_A19_5_newerDatabaseIsRefusedAndKept() throws {
        let path = tempDir().appendingPathComponent("new.sqlite").path
        do {
            let s = try store(path)
            _ = try s.put("task", idA, ["title": .string("keep")])
        }
        try V1Fixture.markFutureMigration(path)
        XCTAssertThrowsError(try store(path)) { XCTAssertEqual($0 as? StoreError, .newerDatabase) }
        try V1Fixture.unmarkFutureMigration(path)
        XCTAssertEqual(try store(path).record("task", idA)?.fields["title"], .string("keep"))
    }
}
