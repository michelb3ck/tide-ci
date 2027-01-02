import XCTest
@testable import TideCore

final class SkeletonTests: XCTestCase {
    func roundTrip<T: Codable & Equatable>(_ value: T, file: StaticString = #filePath, line: UInt = #line) throws {
        let data = try TideJSON.encoder.encode(value)
        let back = try TideJSON.decoder.decode(T.self, from: data)
        XCTAssertEqual(back, value, "round trip changed \(T.self)", file: file, line: line)
    }

    func test_entities_roundTripThroughJSON() throws {
        try roundTrip(Fx.area())
        try roundTrip(Fx.kind())
        try roundTrip(Fx.task())
        try roundTrip(Fx.event(start: "2027-03-29 10:00", end: "2027-03-29 11:30"))
        try roundTrip(Slot(meta: Fx.meta(10), taskId: Fx.id(3), start: Fx.at("2027-03-29 12:00"),
                           end: Fx.at("2027-03-29 13:30"), ekEventId: "ek-slot", state: .planned, movedBy: nil))
        try roundTrip(RepeatRule(meta: Fx.meta(11), type: .sinceDone(intervalDays: 180), leadDays: 35))
        try roundTrip(RepeatRule(meta: Fx.meta(12), type: .fixed(isoWeekday: 1, minuteOfDay: 9 * 60), leadDays: 0))
        try roundTrip(RepeatRule(meta: Fx.meta(13), type: .countPerPeriod(count: 4, periodDays: 7), leadDays: 0))
        try roundTrip(Rule(meta: Fx.meta(14), text: "Kein Lernblock direkt nach dem Gym",
                           form: .object(["notAfterKind": .string("gym"), "gapMin": .number(60)]),
                           source: .claude, active: true))
        try roundTrip(AutonomyCounter(meta: Fx.meta(15), moveKind: MoveKind(kindId: Fx.id(2), reason: "new event"), streak: 9, automatic: false))
        try roundTrip(Fx.snapshot())
    }


    func test_repeatRule_goldenJSON() throws {
        let rule = RepeatRule(meta: Fx.meta(11), type: .sinceDone(intervalDays: 180), leadDays: 35)
        let json = String(decoding: try TideJSON.encoder.encode(rule), as: UTF8.self)
        XCTAssertEqual(json, #"{"leadDays":35,"meta":{"createdAt":"2027-01-01T07:00:00.000Z","deleted":false,"id":"00000000-0000-0000-0000-000000000011","updatedAt":"2027-01-01T07:00:00.000Z","updatedBy":"server","version":11},"params":{"intervalDays":180},"type":"sinceDone"}"#)
        let fixed = RepeatRule(meta: Fx.meta(12), type: .fixed(isoWeekday: 1, minuteOfDay: 540), leadDays: 0)
        let fj = try JSONSerialization.jsonObject(with: TideJSON.encoder.encode(fixed)) as! [String: Any]
        XCTAssertEqual(fj["type"] as? String, "fixed")
        XCTAssertEqual((fj["params"] as? [String: Int]) ?? [:], ["isoWeekday": 1, "minuteOfDay": 540])
    }

    func test_writer_isEncodedAsPlainString() throws {
        let json = String(decoding: try TideJSON.encoder.encode([Writer.device("iphone-1"), .claude, .server]), as: UTF8.self)
        XCTAssertEqual(json, #"["device:iphone-1","claude","server"]"#)
        XCTAssertThrowsError(try TideJSON.decoder.decode(Writer.self, from: Data(#""somebody""#.utf8)))
    }

    func test_action_usesTheSharedFormat() throws {
        let a = Action(op: .move, target: .record(Fx.id(3)), data: ["start": .string("2027-03-29T12:00:00Z")],
                       reason: "new event overlaps", explicitFromNutzer: false)
        let obj = try JSONSerialization.jsonObject(with: TideJSON.encoder.encode(a)) as! [String: Any]
        XCTAssertEqual(Set(obj.keys), ["op", "target", "data", "reason", "explicitFromNutzer"])
        XCTAssertEqual(obj["op"] as? String, "move")
        XCTAssertEqual(ActionOp.allCases.map(\.rawValue),
                       ["create_task", "create_event", "move", "update", "complete", "delete", "add_note", "set_rule"])
        try roundTrip(a)
        let empty = Action(op: .create_task, target: nil, data: [:], reason: "", explicitFromNutzer: true)
        let emptyObj = try JSONSerialization.jsonObject(with: TideJSON.encoder.encode(empty)) as! [String: Any]
        XCTAssertTrue(emptyObj["target"] is NSNull, "target must be present as null")
        try roundTrip(empty)
    }

    func test_plan_isDeterministic() throws {
        let s = Fx.snapshot(); let now = Fx.at("2027-03-28 20:00")
        let first = Planner.plan(s, now: now)
        XCTAssertEqual(first, Planner.plan(s, now: now))
        let reloaded = try TideJSON.decoder.decode(Snapshot.self, from: TideJSON.encoder.encode(s))
        XCTAssertEqual(first, Planner.plan(reloaded, now: now))
        XCTAssertEqual(first, Planner.plan(s, now: now), "no hidden state between calls")
    }

    func test_simulatedClock_advancesAcrossDST() {
        var clock = SimulatedClock(start: Fx.at("2027-03-27 09:00"))   
        clock.advance(days: 1, in: Fx.berlin)
        XCTAssertEqual(Fx.cal.component(.hour, from: clock.now), 9, "same wall-clock time after DST change")
        XCTAssertEqual(clock.now.timeIntervalSince(Fx.at("2027-03-27 09:00")), 23 * 3600)
        clock.advance(seconds: 1800)
        XCTAssertEqual(Fx.cal.component(.minute, from: clock.now), 30)
    }

    func test_tideCalendar_weekStartsMondayInGivenZone() {
        XCTAssertEqual(Fx.cal.firstWeekday, 2)
        XCTAssertEqual(Fx.cal.timeZone.identifier, "Europe/Berlin")
    }

    func test_snapshot_rejectsUnknownTimeZone() {
        var s = Fx.snapshot(); s.timeZoneId = "Mars/Olympus"
        XCTAssertNil(s.timeZone)
        XCTAssertEqual(Fx.snapshot().timeZone?.identifier, "Europe/Berlin")
    }



    func decode<T: Decodable>(_ t: T.Type, _ json: String) throws -> T { try TideJSON.decoder.decode(t, from: Data(json.utf8)) }
    func keys<T: Encodable>(_ v: T) throws -> Set<String> {
        Set((try JSONSerialization.jsonObject(with: TideJSON.encoder.encode(v)) as! [String: Any]).keys)
    }

    func test_dates_keepMillisecondsAndAcceptPythonForms() throws {
        let d = Date(timeIntervalSince1970: 1_800_000_000.75)
        XCTAssertEqual(String(decoding: try TideJSON.encoder.encode([d]), as: UTF8.self), #"["2027-01-15T08:00:00.750Z"]"#)
        XCTAssertEqual(try decode([Date].self, #"["2027-01-15T08:00:00.750Z"]"#), [d])
        let py = try decode([Date].self, #"["2027-01-01T07:00:00.123456+00:00"]"#)[0]
        XCTAssertEqual(py.timeIntervalSince1970, Fx.at("2027-01-01 08:00").timeIntervalSince1970 + 0.123456, accuracy: 1e-6)
        XCTAssertEqual(try decode([Date].self, #"["2027-01-01T08:00:00+01:00"]"#)[0], Fx.at("2027-01-01 08:00"))
        XCTAssertEqual(try decode([Date].self, #"["2027-01-01T07:00:00Z"]"#)[0], Fx.at("2027-01-01 08:00"))
        XCTAssertThrowsError(try decode([Date].self, #"["2027-13-01T07:00:00Z"]"#))
        XCTAssertThrowsError(try decode([Date].self, #"["2027-02-30T07:00:00Z"]"#))
        XCTAssertThrowsError(try decode([Date].self, #"["yesterday"]"#))
        XCTAssertEqual(TideDate.normalize(Date(timeIntervalSince1970: 1_800_000_000.123456)).timeIntervalSince1970, 1_800_000_000.123, accuracy: 1e-6)
        XCTAssertEqual(JSONValue.int(60), .number(60), "numbers compare by value")
        XCTAssertEqual(Set([JSONValue.int(60), .number(60)]).count, 1, "hash agrees with ==")
        XCTAssertNotEqual(JSONValue.int(9_007_199_254_740_993), .number(9_007_199_254_740_992))
        XCTAssertEqual(try decode([JSONValue].self, "[9007199254740993]"), [.int(9_007_199_254_740_993)])
    }






    func test_dates_normalizeRoundsTheMillisecondAndAgreesWithTheWire() {
        let up = Date(timeIntervalSince1970: 1_800_000_000.0005)
        let down = Date(timeIntervalSince1970: 1_800_000_000.0004)

        XCTAssertEqual(TideDate.normalize(up).timeIntervalSince1970, 1_800_000_000.001, accuracy: 1e-6,
                       "half a millisecond up is a whole one")
        XCTAssertEqual(TideDate.normalize(down).timeIntervalSince1970, 1_800_000_000.000, accuracy: 1e-6,
                       "and it is rounding, not always up")
        XCTAssertEqual(TideDate.format(up), "2027-01-15T08:00:00.001Z")
        XCTAssertEqual(TideDate.parse(TideDate.format(up))?.timeIntervalSince1970,
                       TideDate.normalize(up).timeIntervalSince1970,
                       "what the wire carries and what the clock stamps are the same instant")
    }





    func test_dates_aTimestampWithSomethingBehindItIsNoDate() {
        XCTAssertNotNil(TideDate.parse("2027-01-15T08:00:00.750Z"), "the premise: the clean form reads")

        for bad in ["2027-01-15T08:00:00.750Zx", "2027-01-15T08:00:00Z ", "2027-01-15T08:00:00ZZ",
                    "2027-01-15T08:00:00Z2027-01-15T08:00:00Z", "2027-01-15T08:00:00+01:00x"] {
            XCTAssertNil(TideDate.parse(bad), "\(bad) is not a date")
        }
        XCTAssertThrowsError(try decode([Date].self, #"["2027-01-15T08:00:00.750Zx"]"#),
                             "and the decoder says so too")
    }

    func test_repeatRule_rejectsOutOfRangeValues() {
        let m = #""meta":{"createdAt":"2027-01-01T07:00:00Z","deleted":false,"id":"00000000-0000-0000-0000-000000000001","updatedAt":"2027-01-01T07:00:00Z","updatedBy":"server","version":1}"#
        for bad in [#""type":"fixed","params":{"isoWeekday":8,"minuteOfDay":60}"#,
                    #""type":"fixed","params":{"isoWeekday":0,"minuteOfDay":60}"#,
                    #""type":"fixed","params":{"isoWeekday":1,"minuteOfDay":1440}"#,
                    #""type":"sinceDone","params":{"intervalDays":0}"#,
                    #""type":"countPerPeriod","params":{"count":0,"periodDays":7}"#,
                    #""type":"weekly","params":{}"#] {
            XCTAssertThrowsError(try decode(RepeatRule.self, "{\(m),\(bad),\"leadDays\":0}"), bad)
        }
        XCTAssertThrowsError(try decode(RepeatRule.self, "{\(m),\"type\":\"sinceDone\",\"params\":{\"intervalDays\":7},\"leadDays\":-1}"))
        XCTAssertNoThrow(try decode(RepeatRule.self, "{\(m),\"type\":\"sinceDone\",\"params\":{\"intervalDays\":7},\"leadDays\":3}"))
    }

    func test_taskGroup_isFlatAndValidated() throws {
        var t = Fx.task(); t.groupId = Fx.id(50); t.groupIndex = 2; t.groupTotal = 4
        let k = try keys(t)
        XCTAssertTrue(k.isSuperset(of: ["groupId", "groupIndex", "groupTotal"])); XCTAssertFalse(k.contains("group"))
        XCTAssertEqual(t.validationProblems(), [])
        t.groupIndex = 5; XCTAssertFalse(t.validationProblems().isEmpty, "index above total")
        t.groupIndex = nil; XCTAssertFalse(t.validationProblems().isEmpty, "groupId without index")
    }





    func test_task_ofNoLengthIsInvalid() {
        var t = Fx.task()
        t.durationMin = 0
        XCTAssertFalse(t.validationProblems().isEmpty, "zero minutes is no duration")
        t.durationMin = -30
        XCTAssertFalse(t.validationProblems().isEmpty, "and neither is a negative one")
        t.durationMin = 1
        XCTAssertEqual(t.validationProblems(), [], "one minute is a duration, so the rule is > 0 and not >= 0")
    }





    func test_taskGroup_anIndexBelowOneIsOutOfRange() {
        var t = Fx.task(); t.groupId = Fx.id(50); t.groupTotal = 2

        t.groupIndex = 1
        XCTAssertEqual(t.validationProblems(), [], "the premise: 1 of 2 is a sane triple")
        t.groupIndex = 0
        XCTAssertFalse(t.validationProblems().isEmpty, "0 of 2: a group counts from one")
        t.groupIndex = -1
        XCTAssertFalse(t.validationProblems().isEmpty, "-1 of 2 as well")
    }

    func test_wireFormat_keysAndEnumValuesArePinned() throws {
        XCTAssertEqual(try keys(Fx.area()), ["meta", "name", "color", "sourceCalendarIds", "visibleByDefault", "allowPlacement",
            "allowMove", "notifyEvents", "notifyTasks", "notifyLeadMin", "startBufferMin", "members"])
        XCTAssertEqual(try keys(Fx.kind()), ["meta", "name", "defaultAreaId", "needsTick", "isRoutine", "defaultDurationMin",
            "learned", "onTheWayNeed", "notifySilent"])  
        var full = Fx.task(); full.pinnedStart = Fx.at("2027-03-29 08:00"); full.repeatRuleId = Fx.id(11)
        full.groupId = Fx.id(50); full.groupIndex = 1; full.groupTotal = 2; full.inboxQuestion = "Wann?"; full.sourceReminderId = "r1"
        XCTAssertEqual(try keys(full), ["meta", "title", "kindId", "areaId", "durationMin", "durationIsEstimate", "deadline",
            "deadlineHard", "important", "pinnedStart", "repeatRuleId", "dependsOn", "groupId", "groupIndex", "groupTotal",
            "status", "inboxQuestion", "note", "subSteps", "createdVia", "sourceReminderId"])
        XCTAssertEqual(try keys(Slot(meta: Fx.meta(10), taskId: Fx.id(3), start: Fx.at("2027-03-29 12:00"), end: Fx.at("2027-03-29 13:00"),
            ekEventId: "e", state: .planned, movedBy: .app)), ["meta", "taskId", "start", "end", "ekEventId", "state", "movedBy"])
        XCTAssertEqual(try keys(MoveKind(kindId: Fx.id(2), reason: "new event")), ["kindId", "reason"])
        XCTAssertEqual(try keys(Proposal(meta: Fx.meta(20), createdBy: .app, actions: [], reason: "r",
            moveKind: MoveKind(kindId: Fx.id(2), reason: "x"), status: .open)), ["meta", "createdBy", "actions", "reason", "moveKind", "status"])
        XCTAssertEqual(TaskStatus.allCases.map(\.rawValue), ["inbox", "open", "planned", "done", "dropped"])
        XCTAssertEqual(CreatedVia.allCases.map(\.rawValue), ["app", "siri", "share", "claude", "mcp", "migration"])
        XCTAssertEqual(SlotState.allCases.map(\.rawValue), ["planned", "running", "done", "missed", "moved"])
        XCTAssertEqual(Mover.allCases.map(\.rawValue), ["nutzer", "app", "claude"])
        XCTAssertEqual(OnTheWayNeed.allCases.map(\.rawValue), ["none", "handsfree", "phone", "reading"])
        XCTAssertEqual(RuleSource.allCases.map(\.rawValue), ["claude", "nutzer"])
        XCTAssertEqual(ProposalStatus.allCases.map(\.rawValue), ["open", "accepted", "declined", "expired"])
        XCTAssertEqual(ProposalAuthor.allCases.map(\.rawValue), ["app", "claude"])
    }


    func test_missingOptionalKey_decodesAsNil() throws {
        var t = Fx.task(); t.deadline = nil
        let json = String(decoding: try TideJSON.encoder.encode(t), as: UTF8.self)
        XCTAssertFalse(json.contains("\"deadline\""))
        XCTAssertNil(try decode(TideTask.self, json).deadline)
    }

    func test_snapshot_holdsRepeatRulesAndFindsDanglingReferences() {
        var s = Fx.snapshot()
        XCTAssertEqual(s.validate(), [])
        s.tasks[0].repeatRuleId = Fx.id(99)
        XCTAssertEqual(s.validate().count, 1)
        s.repeatRules = [RepeatRule(meta: Fx.meta(99), type: .sinceDone(intervalDays: 30), leadDays: 7)]
        XCTAssertEqual(s.validate(), [])
        s.tasks[0].kindId = Fx.id(98); s.tasks[0].dependsOn = [Fx.id(97)]
        s.slots = [Slot(meta: Fx.meta(30), taskId: Fx.id(96), start: Fx.at("2027-03-29 12:00"), end: Fx.at("2027-03-29 13:00"),
                        ekEventId: nil, state: .planned, movedBy: nil)]
        XCTAssertEqual(s.validate().count, 3, "unknown kind, unknown dependency, slot of unknown task")
    }



    func test_action_targetsRecordsAndCalendarEvents() throws {
        let ev = Action(op: .move, target: .event(ekEventId: "A1B2:C3", occurrenceStart: nil), data: ["start": .string("x")], reason: "r", explicitFromNutzer: true)
        let obj = try JSONSerialization.jsonObject(with: TideJSON.encoder.encode(ev)) as! [String: Any]
        XCTAssertEqual(obj["target"] as? String, "event:A1B2:C3")
        XCTAssertEqual(try TideJSON.decoder.decode(Action.self, from: TideJSON.encoder.encode(ev)), ev)
        let rec = Action(op: .complete, target: .record(Fx.id(3)), data: [:], reason: "", explicitFromNutzer: false)
        let robj = try JSONSerialization.jsonObject(with: TideJSON.encoder.encode(rec)) as! [String: Any]
        XCTAssertEqual(robj["target"] as? String, "00000000-0000-0000-0000-000000000003")
        XCTAssertNotNil(robj["data"] as? [String: Any], "data is always an object")
        XCTAssertThrowsError(try decode(Action.self, #"{"op":"move","target":"not-a-uuid","data":{},"reason":"","explicitFromNutzer":false}"#))
        XCTAssertThrowsError(try decode(Action.self, #"{"op":"move","target":null,"data":[1],"reason":"","explicitFromNutzer":false}"#))
        XCTAssertThrowsError(try decode(Action.self, #"{"op":"move","target":"event:","data":{},"reason":"","explicitFromNutzer":false}"#))
    }



    func test_actionTarget_namesOneOccurrenceOfARecurringEvent() throws {
        let tue = ActionTarget.event(ekEventId: "LEC-1", occurrenceStart: Fx.at("2027-03-30 10:00"))
        let thu = ActionTarget.event(ekEventId: "LEC-1", occurrenceStart: Fx.at("2027-04-01 10:00"))
        let tj = String(decoding: try TideJSON.encoder.encode([tue]), as: UTF8.self)
        XCTAssertEqual(tj, #"["event:LEC-1@2027-03-30T08:00:00.000Z"]"#)
        XCTAssertNotEqual(tj, String(decoding: try TideJSON.encoder.encode([thu]), as: UTF8.self))
        XCTAssertEqual(try decode([ActionTarget].self, tj), [tue])
        XCTAssertEqual(try decode([ActionTarget].self, #"["event:id@with-at"]"#), [.event(ekEventId: "id@with-at", occurrenceStart: nil)])
    }










    func test_actionTarget_theOccurrenceIsSplitOffAtTheLastAt() throws {
        let target = ActionTarget.event(ekEventId: "id@with-at", occurrenceStart: Fx.at("2027-03-30 10:00"))
        let text = #"["event:id@with-at@2027-03-30T08:00:00.000Z"]"#

        XCTAssertEqual(try decode([ActionTarget].self, text), [target], "the last @ is the separator")
        XCTAssertEqual(String(decoding: try TideJSON.encoder.encode([target]), as: UTF8.self), text,
                       "and it is written the same way round")
    }






    func test_actionTarget_anEmptyEventIdIsRefusedWhenItIsWritten() {
        XCTAssertThrowsError(try TideJSON.encoder.encode([ActionTarget.event(ekEventId: "", occurrenceStart: nil)]),
                             "writing \"event:\" would be a target nothing can read back")
        XCTAssertThrowsError(try decode([ActionTarget].self, #"["event:"]"#),
                             "the read side, for the symmetry this test is about")
    }

    func test_uuids_areReadInAnyCase() throws {
        XCTAssertEqual(try decode([ActionTarget].self, #"["00000000-0000-0000-0000-00000000000a"]"#), [.record(UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!)])
        var t = Fx.task(); t.kindId = UUID(uuidString: "abcdef00-0000-0000-0000-000000000001")
        let json = String(decoding: try TideJSON.encoder.encode(t), as: UTF8.self)
        let lower = try Regex(#"[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}"#)
        let lowered = json.replacing(lower) { $0.output[0].substring.map { $0.lowercased() } ?? "" }
        XCTAssertNotEqual(lowered, json, "test must really change the case")
        let back = try decode(TideTask.self, lowered)
        XCTAssertEqual(back.kindId, t.kindId)
    }

    func test_repeatRule_invalidValuesCannotBeWritten() {
        for type in [RepeatType.fixed(isoWeekday: 0, minuteOfDay: 60), .fixed(isoWeekday: 1, minuteOfDay: 1440),
                     .sinceDone(intervalDays: 0), .countPerPeriod(count: 3, periodDays: 0)] {
            XCTAssertThrowsError(try TideJSON.encoder.encode(RepeatRule(meta: Fx.meta(1), type: type, leadDays: 0)), "\(type)")
        }
        XCTAssertThrowsError(try TideJSON.encoder.encode(RepeatRule(meta: Fx.meta(1), type: .sinceDone(intervalDays: 7), leadDays: -1)))
    }

    func test_snapshot_checksMoveKindsAndGroupsAcrossTasks() {
        var s = Fx.snapshot()
        s.autonomy = [AutonomyCounter(meta: Fx.meta(40), moveKind: MoveKind(kindId: Fx.id(77), reason: "x"), streak: 3, automatic: false)]
        XCTAssertEqual(s.validate().count, 1, "unknown kind in move kind")
        s.autonomy = []
        var a = Fx.task(60); a.groupId = Fx.id(70); a.groupIndex = 1; a.groupTotal = 2
        var b = Fx.task(61); b.groupId = Fx.id(70); b.groupIndex = 2; b.groupTotal = 2
        s.tasks += [a, b]; XCTAssertEqual(s.validate(), [])
        b.groupTotal = 3; s.tasks[2] = b
        XCTAssertEqual(s.validate().count, 1, "different totals in one group")
        b.groupTotal = 2; b.groupIndex = 1; s.tasks[2] = b
        XCTAssertEqual(s.validate().count, 1, "two blocks 1/2")
    }




    func test_snapshot_findsAKindWhoseDefaultAreaIsGone() throws {
        var s = Fx.snapshot()
        let kind = try XCTUnwrap(s.kinds.first)
        let area = try XCTUnwrap(s.areas.first)
        func withDefaultArea(_ areaId: UUID?) -> [Kind] {
            s.kinds.map { k in
                var k = k
                if k.meta.id == kind.meta.id { k.defaultAreaId = areaId }
                return k
            }
        }
        s.kinds = withDefaultArea(area.meta.id)
        XCTAssertEqual(s.validate(), [], "an area that is there is no problem")
        s.kinds = withDefaultArea(Fx.id(88))
        XCTAssertEqual(s.validate(), ["kind \(kind.meta.id): unknown area \(Fx.id(88))"])
        s.kinds = withDefaultArea(nil)
        XCTAssertEqual(s.validate(), [], "no default area is no problem either")
    }





    func test_snapshot_theProblemsOfTwoGroupsComeBackInGroupIdOrder() {
        var s = Fx.snapshot()
        var a = Fx.task(60); a.groupId = Fx.id(70); a.groupIndex = 1; a.groupTotal = 2
        var b = Fx.task(61); b.groupId = Fx.id(70); b.groupIndex = 2; b.groupTotal = 3
        var c = Fx.task(62); c.groupId = Fx.id(71); c.groupIndex = 1; c.groupTotal = 2
        var d = Fx.task(63); d.groupId = Fx.id(71); d.groupIndex = 2; d.groupTotal = 4
        s.tasks += [d, c, b, a]
        XCTAssertEqual(s.validate(), ["group \(Fx.id(70)): different totals [2, 3]",
                                      "group \(Fx.id(71)): different totals [2, 4]"],
                       "the group id orders them, not the order the tasks are listed in")
    }

    func test_writer_emptyDeviceIdCannotBeWritten() {
        XCTAssertThrowsError(try TideJSON.encoder.encode([Writer.device("")]))
    }












    func test_writer_emptyDeviceIdCannotBeRead() throws {
        XCTAssertThrowsError(try TideJSON.decoder.decode(Writer.self, from: Data(#""device:""#.utf8))) { error in
            guard case DecodingError.dataCorrupted = error else {
                return XCTFail("an empty device id is refused as \(error), not as corrupted data")
            }
        }
        XCTAssertEqual(try TideJSON.decoder.decode(Writer.self, from: Data(#""device:x""#.utf8)),
                       .device("x"),
                       "the shortest legal device id is thrown away with the empty one")
    }
















    func test_systemClock_handsOutATimeTheWireFormatCanCarry() throws {
        let clock = SystemClock()
        let taken = (0..<20).map { _ in clock.now }
        XCTAssertEqual(taken.count, 20, "no sample was taken, so nothing was measured")
        let back = try taken.map {
            try TideJSON.decoder.decode(Date.self, from: TideJSON.encoder.encode($0))
        }
        XCTAssertEqual(back, taken,
                       "SystemClock hands out a time finer than the wire format carries, so a "
                       + "value this device wrote does not come back as it wrote it")
    }

    func test_proposalAndSubSteps_roundTrip() throws {
        try roundTrip(Proposal(meta: Fx.meta(20), createdBy: .claude,
            actions: [Action(op: .move, target: .record(Fx.id(3)), data: ["minutes": .int(30)], reason: "gym ran over", explicitFromNutzer: false)],
            reason: "Lernblock verschieben", moveKind: MoveKind(kindId: Fx.id(2), reason: "overrun"), status: .open))
        var t = Fx.task(); t.subSteps = [SubStep(text: "Skript lesen", done: true), SubStep(text: "Aufgaben", done: false)]
        try roundTrip(t)
    }

    func test_simulatedClock_regularAutumnAndSet() {
        var c = SimulatedClock(start: Fx.at("2027-10-30 09:00"))          
        c.advance(days: 1, in: Fx.berlin)
        XCTAssertEqual(c.now.timeIntervalSince(Fx.at("2027-10-30 09:00")), 25 * 3600)
        XCTAssertEqual(Fx.cal.component(.hour, from: c.now), 9)
        c.advance(days: 1, in: Fx.berlin)
        XCTAssertEqual(c.now, Fx.at("2027-11-01 09:00")); XCTAssertEqual(c.now.timeIntervalSince(Fx.at("2027-10-31 09:00")), 24 * 3600)
        c.set(Fx.at("2028-01-01 00:00")); XCTAssertEqual(c.now, Fx.at("2028-01-01 00:00"))
    }

    func test_tideCalendar_usesGivenZoneAndISOWeeks() {
        let ny = TideCalendar.make(timeZone: TimeZone(identifier: "America/New_York")!)
        XCTAssertEqual(ny.timeZone.identifier, "America/New_York")
        let d = Fx.at("2027-01-01 12:00")                                
        XCTAssertEqual(Fx.cal.component(.weekOfYear, from: d), 53, "ISO: 1 Jan 2027 is in week 53")
        XCTAssertEqual(Fx.cal.component(.weekOfYear, from: Fx.at("2027-01-04 12:00")), 1)
    }







    func test_kind_aRecordWrittenBeforeTheFieldStillDecodes() throws {
        var obj = try JSONSerialization.jsonObject(with: TideJSON.encoder.encode(Fx.kind())) as! [String: Any]
        XCTAssertNotNil(obj.removeValue(forKey: "notifySilent"), "the encoder writes the key")
        let old = try JSONSerialization.data(withJSONObject: obj)

        let back = try TideJSON.decoder.decode(Kind.self, from: old)
        XCTAssertFalse(back.notifySilent, "a kind written before the field is not silent")
        XCTAssertEqual(back, Fx.kind(), "and nothing else about it changed")
    }



    func test_kind_notifySilentIsReadWhenPresentAndStillTypeChecked() throws {
        func withKey(_ raw: String) throws -> Data {
            var obj = try JSONSerialization.jsonObject(with: TideJSON.encoder.encode(Fx.kind())) as! [String: Any]
            obj["notifySilent"] = try JSONSerialization.jsonObject(with: Data(raw.utf8), options: [.fragmentsAllowed])
            return try JSONSerialization.data(withJSONObject: obj)
        }
        XCTAssertTrue(try TideJSON.decoder.decode(Kind.self, from: try withKey("true")).notifySilent)
        XCTAssertFalse(try TideJSON.decoder.decode(Kind.self, from: try withKey("false")).notifySilent)
        XCTAssertThrowsError(try TideJSON.decoder.decode(Kind.self, from: try withKey("\"yes\"")),
                             "a string is not a Bool and stays an error")
        XCTAssertThrowsError(try TideJSON.decoder.decode(Kind.self, from: try withKey("1")),
                             "a number is not a Bool and stays an error")
    }


    func test_kind_roundTripsWithTheFlagEitherWay() throws {
        var silent = Fx.kind(); silent.notifySilent = true
        try roundTrip(silent)
        try roundTrip(Fx.kind())
        XCTAssertTrue(try keys(silent).contains("notifySilent"))
    }





    func test_kind_nothingStartsSilent() {
        let now = Fx.at("2027-03-29 08:00")
        let writer = Writer.device("iphone")
        XCTAssertFalse(KindDraft.empty(now: now, by: writer).notifySilent, "a new kind is not silent")
        for kind in StartData.kinds(at: now, by: writer) {
            XCTAssertFalse(kind.notifySilent, "the seeded kind \(kind.name) must not start silent")
        }
    }
}
