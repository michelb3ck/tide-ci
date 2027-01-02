import XCTest
@testable import TideCore








final class RoutineTests: XCTestCase {

    private let now = Fx.at("2027-01-11 20:00")
    private let writer = Writer.device("test-device")


    private func routineKind(_ n: Int = 60) -> Kind {
        var k = Fx.kind(n, name: "Sport")
        k.isRoutine = true
        k.needsTick = false
        return k
    }

    private func task(_ n: Int, kind: Kind, status: TaskStatus = .planned, deleted: Bool = false) -> TideTask {
        var t = Fx.task(n, title: "Sport \(n)", kind: 60)
        t.kindId = kind.meta.id
        t.status = status
        t.meta.deleted = deleted
        return t
    }

    private func slot(_ n: Int, _ task: TideTask, _ start: String, _ end: String,
                      state: SlotState = .planned, movedBy: Mover? = nil,
                      deleted: Bool = false) -> Slot {
        var meta = Fx.meta(n)
        meta.deleted = deleted
        return Slot(meta: meta, taskId: task.meta.id, start: Fx.at(start), end: Fx.at(end),
                    ekEventId: nil, state: state, movedBy: movedBy)
    }

    private func snapshot(_ kinds: [Kind], _ tasks: [TideTask], _ slots: [Slot]) -> Snapshot {
        var s = Fx.snapshot()
        s.kinds = kinds
        s.tasks = tasks
        s.slots = slots
        s.events = []
        return s
    }



    func test_A2_13_aRoutineSlotThatPassedUnmovedCountsAsDone() throws {
        let kind = routineKind()
        let t = task(61, kind: kind)
        let s = slot(62, t, "2027-01-11 18:00", "2027-01-11 19:00")

        let ticks = Routines.passed(snapshot([kind], [t], [s]), now: now)

        XCTAssertEqual(ticks.count, 1, "the gym happened: nobody has to tick it off")
        XCTAssertEqual(ticks.first?.slotId, s.meta.id)
        XCTAssertEqual(ticks.first?.taskId, t.meta.id)
        XCTAssertEqual(ticks.first?.at, Fx.at("2027-01-11 19:00"),
                       "it counted as done when the slot ended, not when somebody looked")
    }

    func test_A2_13_aMovedRoutineDoesNotCountAsDoneAndIsAskedAboutInstead() throws {
        let kind = routineKind()
        let t = task(63, kind: kind)
        let s = slot(64, t, "2027-01-11 18:00", "2027-01-11 19:00", movedBy: .nutzer)
        let snap = snapshot([kind], [t], [s])

        XCTAssertTrue(Routines.passed(snap, now: now).isEmpty,
                      "a routine that was moved did not simply happen")
        XCTAssertEqual(Moves.questions(snap, now: now).map(\.slotId), [s.meta.id],
                       "and it is the missed-slot question that asks about it (A2.7)")
    }

    func test_A2_13_aRoutineSlotThatIsStillToComeCountsAsNothing() throws {
        let kind = routineKind()
        let t = task(65, kind: kind)
        let s = slot(66, t, "2027-01-11 21:00", "2027-01-11 22:00")

        XCTAssertTrue(Routines.passed(snapshot([kind], [t], [s]), now: now).isEmpty,
                      "a slot that has not ended yet has passed nothing")
    }

    func test_A2_13_aTaskThatNeedsATickIsNeverDoneByItself() throws {

        let kind = Fx.kind(67, name: "Lernblock")
        XCTAssertFalse(kind.isRoutine, "the fixture is no routine")
        let t = task(68, kind: kind)
        let s = slot(69, t, "2027-01-11 18:00", "2027-01-11 19:00")

        XCTAssertTrue(Routines.passed(snapshot([kind], [t], [s]), now: now).isEmpty,
                      "work that needs a tick is never done by the clock alone")
    }

    func test_A2_13_onlyAPlannedSlotCanStillPass() throws {
        let kind = routineKind()
        var tasks: [TideTask] = []
        var slots: [Slot] = []

        for (i, state) in [SlotState.done, .missed, .running, .moved].enumerated() {
            let t = task(70 + i * 2, kind: kind)
            tasks.append(t)
            slots.append(slot(71 + i * 2, t, "2027-01-11 18:00", "2027-01-11 19:00", state: state))
        }

        XCTAssertTrue(Routines.passed(snapshot([kind], tasks, slots), now: now).isEmpty,
                      "counting a routine twice would make the app's own log wrong")
    }

    func test_A2_13_aTombstoneAndATaskThatIsAlreadyOverCountAsNothing() throws {
        let kind = routineKind()
        let deletedSlotTask = task(80, kind: kind)
        let deletedTask = task(82, kind: kind, deleted: true)
        let doneTask = task(84, kind: kind, status: .done)
        let droppedTask = task(86, kind: kind, status: .dropped)
        let slots = [
            slot(81, deletedSlotTask, "2027-01-11 18:00", "2027-01-11 19:00", deleted: true),
            slot(83, deletedTask, "2027-01-11 18:00", "2027-01-11 19:00"),
            slot(85, doneTask, "2027-01-11 18:00", "2027-01-11 19:00"),
            slot(87, droppedTask, "2027-01-11 18:00", "2027-01-11 19:00")
        ]

        let snap = snapshot([kind], [deletedSlotTask, deletedTask, doneTask, droppedTask], slots)

        XCTAssertTrue(Routines.passed(snap, now: now).isEmpty,
                      "a tombstone is not work, and work that is over is not done again")
    }

    func test_A2_13_aSlotWhoseKindTheSnapshotDoesNotKnowCountsAsNothing() throws {
        let kind = routineKind()
        let t = task(88, kind: kind)
        let s = slot(89, t, "2027-01-11 18:00", "2027-01-11 19:00")

        let snap = snapshot([], [t], [s])

        XCTAssertTrue(Routines.passed(snap, now: now).isEmpty,
                      "an unknown kind is not a routine, and it is not a crash either")
    }

    func test_A2_13_everySlotOfOneRoutineCountsAndTheOrderIsTheClocks() throws {
        let kind = routineKind()
        let t = task(90, kind: kind)
        let later = slot(91, t, "2027-01-11 18:00", "2027-01-11 19:00")
        let earlier = slot(92, t, "2027-01-10 18:00", "2027-01-10 19:00")

        let ticks = Routines.passed(snapshot([kind], [t], [later, earlier]), now: now)

        XCTAssertEqual(ticks.map(\.slotId), [earlier.meta.id, later.meta.id],
                       "two gym slots are two things that happened, oldest first")
        XCTAssertEqual(ticks.map(\.taskId), [t.meta.id, t.meta.id])
    }





    func test_A2_13_aSlotThatEndsExactlyNowHasPassed() {
        let kind = routineKind()
        let t = task(66, kind: kind)
        let endsNow = slot(67, t, "2027-01-11 19:00", "2027-01-11 20:00")
        XCTAssertEqual(Routines.passed(snapshot([kind], [t], [endsNow]), now: now).count, 1,
                       "the slot's end is the moment it counts, not the first moment after it")
        XCTAssertEqual(Routines.passed(snapshot([kind], [t], [endsNow]),
                                       now: now.addingTimeInterval(-1)).count, 0,
                       "a second earlier the gym is still running")
    }





    func test_A2_13_slotsThatEndTogetherAreOrderedBySlotId() {
        let kind = routineKind()
        let first = task(68, kind: kind)
        let second = task(69, kind: kind)
        let a = slot(70, first, "2027-01-11 18:00", "2027-01-11 19:00")
        let b = slot(71, second, "2027-01-11 17:00", "2027-01-11 19:00")
        XCTAssertEqual(Routines.passed(snapshot([kind], [first, second], [a, b]), now: now)
                        .map(\.slotId), [a.meta.id, b.meta.id])
        XCTAssertEqual(Routines.passed(snapshot([kind], [first, second], [b, a]), now: now)
                        .map(\.slotId), [a.meta.id, b.meta.id],
                       "the order of the slots in the snapshot must not decide it")
    }



    func test_A2_13_aCountedRoutineIsOneCompletionAndOneLineInTheDoneAloneLog() throws {
        let kind = routineKind()
        let t = task(93, kind: kind)
        let s = slot(94, t, "2027-01-11 18:00", "2027-01-11 19:00")
        let ticks = Routines.passed(snapshot([kind], [t], [s]), now: now)
        XCTAssertEqual(Routines.recordsNeeded(for: ticks), 1, "one id per tick: its log entry")

        let records = try XCTUnwrap(Routines.records(for: ticks, at: now, by: writer,
                                                    ids: [Fx.id(95)]))

        let change = try XCTUnwrap(records.changes.first)
        XCTAssertEqual(records.changes.count, 1)
        XCTAssertEqual(change.op, .complete, "the app completed it, it did not move it")
        XCTAssertEqual(change.target, .record(t.meta.id),
                       "the log says what was done, and what was done is the task")
        XCTAssertEqual(change.data["slot"], .string(s.meta.id.uuidString),
                       "which slot it was is in the data, so the slot can be closed with it")
        XCTAssertEqual(change.data["at"], .string(TideDate.format(Fx.at("2027-01-11 19:00"))))
        XCTAssertFalse(change.explicitFromNutzer, "nobody said anything: the slot simply passed")

        let entry = try XCTUnwrap(records.log.first)
        XCTAssertEqual(records.log.count, 1, "one 'done alone' line per routine (A0.4)")
        XCTAssertEqual(entry.meta.id, Fx.id(95), "the caller mints the ids, the engine takes them")
        XCTAssertEqual(entry.itemRef, change.target)
        XCTAssertEqual(entry.actor, .app)
        XCTAssertNil(entry.reaction, "nobody was asked")
        XCTAssertEqual(entry.action, .complete)
        XCTAssertEqual(entry.before["slotState"], .string(SlotState.planned.rawValue))
        XCTAssertEqual(entry.after["slotState"], .string(SlotState.done.rawValue))
        XCTAssertNil(entry.after["status"],
                     "the slot is what closes: a repeating routine's task is never done (278b)")
        XCTAssertEqual(entry.reason, Routines.reason)
    }

    func test_A2_13_aRoutineThatRepeatsIsNeverFinishedByOneOfItsSlots() throws {



        let kind = routineKind()
        var t = task(104, kind: kind)
        t.repeatRuleId = Fx.id(105)
        let monday = slot(106, t, "2027-01-11 18:00", "2027-01-11 19:00")
        var wednesday = slot(107, t, "2027-01-13 18:00", "2027-01-13 19:00")
        let rule = RepeatRule(meta: Fx.meta(105), type: .fixed(isoWeekday: 1, minuteOfDay: 18 * 60),
                              leadDays: 0)
        var snap = snapshot([kind], [t], [monday, wednesday])
        snap.repeatRules = [rule]

        let first = Routines.passed(snap, now: Fx.at("2027-01-11 20:00"))
        XCTAssertEqual(first.map(\.slotId), [monday.meta.id])
        let records = try XCTUnwrap(Routines.records(for: first, at: Fx.at("2027-01-11 20:00"),
                                                     by: writer, ids: [Fx.id(108)]))
        XCTAssertNil(records.changes.first?.data["status"],
                     "nothing here says the task is done, because the task repeats")




        if case .string(let raw)? = records.log.first?.after["status"],
           let applied = TaskStatus(rawValue: raw) {
            t.status = applied
        }
        snap.tasks = [t]
        var closed = monday
        closed.state = .done
        snap.slots = [closed, wednesday]
        let second = Routines.passed(snap, now: Fx.at("2027-01-13 20:00"))

        XCTAssertEqual(second.map(\.slotId), [wednesday.meta.id],
                       "the gym on Wednesday happened too")
        wednesday.state = .done
        snap.slots = [closed, wednesday]
        XCTAssertTrue(Routines.passed(snap, now: Fx.at("2027-01-14 20:00")).isEmpty,
                      "and neither of them counts a second time")
    }

    func test_A2_13_theLogSaysWhenTheRoutineHappenedAndNotWhenItWasNoticed() throws {



        let kind = routineKind()
        let t = task(101, kind: kind)
        let s = slot(102, t, "2027-01-11 18:00", "2027-01-11 19:00")
        let noticed = Fx.at("2027-01-14 09:00")
        let ticks = Routines.passed(snapshot([kind], [t], [s]), now: noticed)
        let records = try XCTUnwrap(Routines.records(for: ticks, at: noticed, by: writer,
                                                     ids: [Fx.id(103)]))

        let entry = try XCTUnwrap(records.log.first)
        XCTAssertEqual(entry.time, Fx.at("2027-01-11 19:00"),
                       "the gym was on Monday evening, not on the morning the app was opened")
        XCTAssertEqual(entry.meta.createdAt, noticed,
                       "the record itself was written three days later, and says so")
    }

    func test_A2_13_tooFewIdsWriteNothingAtAll() throws {
        let kind = routineKind()
        let first = task(96, kind: kind)
        let second = task(97, kind: kind)
        let slots = [slot(98, first, "2027-01-11 17:00", "2027-01-11 17:30"),
                     slot(99, second, "2027-01-11 18:00", "2027-01-11 19:00")]
        let ticks = Routines.passed(snapshot([kind], [first, second], slots), now: now)
        XCTAssertEqual(ticks.count, 2)

        XCTAssertNil(Routines.records(for: ticks, at: now, by: writer, ids: [Fx.id(100)]),
                     "writing one of two completions would lose the other one in silence")
    }
}
