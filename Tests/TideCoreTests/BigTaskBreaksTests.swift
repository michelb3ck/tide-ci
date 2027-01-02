import XCTest
@testable import TideCore









final class BigTaskBreaksTests: XCTestCase {

    private var openArea: Area { Fx.area() }


    private func unmeasuredKind(_ n: Int, mean: Int) -> Kind {
        var k = Fx.kind(n, name: "Hausarbeit")
        k.learned = .start(forDurationMin: mean)
        return k
    }

    private func task(_ n: Int, minutes: Int, kind: Kind) -> TideTask {
        var t = Fx.task(n)
        t.meta = Fx.meta(n)
        t.durationMin = minutes
        t.kindId = kind.meta.id
        t.areaId = Fx.id(1)
        t.status = .open
        return t
    }

    private func snap(_ tasks: Array<TideTask>, kinds: Array<Kind>) -> Snapshot {
        Snapshot(timeZoneId: "Europe/Berlin",
                 dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                 areas: [openArea], kinds: kinds, tasks: tasks, slots: [], events: [],
                 repeatRules: [], rules: [], autonomy: [])
    }


    private func gaps(_ result: PlanResult) -> Array<Double> {
        let byStart = result.placements.sorted { $0.start < $1.start }
        return zip(byStart, byStart.dropFirst()).map { $1.start.timeIntervalSince($0.end) }
    }



    func test_A2_11_twoBlocksOfOneBigTaskAreNeverPlacedBackToBack() throws {
        let kind = unmeasuredKind(70, mean: 100)
        XCTAssertTrue(kind.learned.isUnmeasured, "the fixture has to be a kind nothing was measured for")

        let big = task(80, minutes: 300, kind: kind)
        let blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(81), Fx.id(82)]))
        XCTAssertEqual(blocks.count, 3, "300 minutes at a block length of 100 is three blocks")

        let result = Planner.plan(snap(blocks, kinds: [kind]), now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(result.placements.count, 3, "every block was placed")




        XCTAssertEqual(gaps(result), [900, 900], "an unmeasured kind gets exactly the floor")
        XCTAssertEqual(Planner.groupBreakMin, 15,
                       "the start value of the break between two blocks of one group")
    }





    func test_A2_11_aMeasuredKindKeepsItsOwnBufferBetweenTwoBlocks() throws {
        var kind = Fx.kind(71, name: "Lange Arbeit")
        kind.learned = LearnedKindParams(durationMean: 100, durationSpread: 10, bufferBeforeMin: 5,
                                         bufferAfterMin: 30, prepMin: 0, maxBlockMin: 100)
        XCTAssertFalse(kind.learned.isUnmeasured, "this one is a kind the app has measured")

        let big = task(85, minutes: 300, kind: kind)
        let blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(86), Fx.id(87)]))

        let result = Planner.plan(snap(blocks, kinds: [kind]), now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(result.placements.count, 3, "every block was placed")


        XCTAssertEqual(gaps(result), [1800, 1800],
                       "the break is the larger of the kind's buffer and the floor, not their sum")
    }





    func test_A2_8_whenTheBreaksPutADeadlineOutOfReachThePlannerSaysSo() throws {
        let kind = unmeasuredKind(70, mean: 100)
        var big = task(80, minutes: 300, kind: kind)
        big.deadline = Fx.at("2027-03-29 13:00")               
        big.deadlineHard = true
        var blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(81), Fx.id(82)]))
        XCTAssertEqual(blocks.compactMap(\.deadline), Array(repeating: Fx.at("2027-03-29 13:00"), count: 3),
                       "every block carries the task's deadline")

        let result = Planner.plan(snap(blocks, kinds: [kind]), now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(result.placements.count, 3, "a block out of reach is still placed (A2.8)")
        let late = try XCTUnwrap(result.placements.sorted { $0.start < $1.start }.last)
        XCTAssertGreaterThan(late.end, Fx.at("2027-03-29 13:00"),
                             "the two breaks are what push the last block past the deadline")
        XCTAssertTrue(result.warnings.contains { $0.reason == .deadlineUnreachable
                                                 && $0.taskId == blocks[2].meta.id },
                      "the block that misses its deadline has to say so, warnings: \(result.warnings)")
    }





    func test_A2_11_aPinnedLaterBlockDoesNotPushItsEarlierSiblingsBehindIt() throws {
        let kind = unmeasuredKind(70, mean: 100)
        let big = task(80, minutes: 300, kind: kind)
        var blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(81), Fx.id(82)]))
        XCTAssertEqual(blocks.count, 3)
        blocks[2].pinnedStart = Fx.at("2027-04-02 10:00")       

        let result = Planner.plan(snap(blocks, kinds: [kind]), now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(result.placements.count, 3, "every block was placed")

        let calendar = TideCalendar.make(timeZone: TimeZone(identifier: "Europe/Berlin")!)
        let monday = calendar.startOfDay(for: Fx.at("2027-03-29 08:00"))
        for index in [0, 1] {
            let id = blocks[index].meta.id
            let placement = try XCTUnwrap(result.placements.first { $0.taskId == id })
            XCTAssertEqual(calendar.startOfDay(for: placement.start), monday,
                           "block \(index + 1) was pushed off Monday by the pinned third block")
        }
        XCTAssertEqual(result.warnings, [], "nothing here is unreachable")
    }





    func test_A2_11_aBlockThatIsAlreadyOnTheCalendarStillEarnsItsBreak() throws {
        let kind = unmeasuredKind(70, mean: 100)
        let big = task(80, minutes: 300, kind: kind)
        let blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(81), Fx.id(82)]))

        for state in [SlotState.planned, .running] {
            let held = Slot(meta: Fx.meta(200), taskId: blocks[0].meta.id,
                            start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 09:40"),
                            ekEventId: nil, state: state, movedBy: nil)
            var snapshot = snap(blocks, kinds: [kind])
            snapshot.slots = [held]
            let result = Planner.plan(snapshot, now: Fx.at("2027-03-29 08:00"))

            let second = try XCTUnwrap(result.placements.first { $0.taskId == blocks[1].meta.id })
            let gap = second.start.timeIntervalSince(Fx.at("2027-03-29 09:40"))
            XCTAssertGreaterThanOrEqual(gap, Double(Planner.groupBreakMin) * 60,
                                        "a \(state) block earns the same break: gap \(gap) s")
        }







        let finished = Slot(meta: Fx.meta(200), taskId: blocks[0].meta.id,
                            start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 09:40"),
                            ekEventId: nil, state: .done, movedBy: nil)
        var afterDone = snap(blocks, kinds: [kind])
        afterDone.slots = [finished]
        let doneResult = Planner.plan(afterDone, now: Fx.at("2027-03-29 09:40"))
        let next = try XCTUnwrap(doneResult.placements.first { $0.taskId == blocks[1].meta.id })
        XCTAssertEqual(next.start, Fx.at("2027-03-29 09:55"),
                       "the block after work that has just finished waits the break out")
    }








    func test_A2_11_aBlockFinishedEarlyDoesNotBlockItsSiblingWithABreakFromTheFuture() throws {
        let kind = unmeasuredKind(70, mean: 100)
        var big = task(80, minutes: 200, kind: kind)
        big.deadline = Fx.at("2027-03-29 09:40")
        big.deadlineHard = true
        var blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(81)]))
        XCTAssertEqual(blocks.count, 2, "200 minutes at a block length of 100 is two blocks")
        blocks[0].status = .done

        let early = Slot(meta: Fx.meta(200), taskId: blocks[0].meta.id,
                         start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 09:40"),
                         ekEventId: nil, state: .done, movedBy: nil)
        var snapshot = snap(blocks, kinds: [kind])
        snapshot.slots = [early]

        let result = Planner.plan(snapshot, now: Fx.at("2027-03-29 08:00"))
        let second = try XCTUnwrap(result.placements.first { $0.taskId == blocks[1].meta.id })
        XCTAssertEqual(second.start, Fx.at("2027-03-29 08:00"),
                       "the window of work that is already done is free for its own sibling")
        XCTAssertEqual(result.warnings, [],
                       "a deadline it reaches must not be reported as out of reach: \(result.warnings)")
    }






    func test_A2_8_aSiblingSlotThatBlocksOnlyThroughTheBreakIsAMoveCandidate() throws {
        let kind = unmeasuredKind(70, mean: 100)
        var big = task(80, minutes: 200, kind: kind)
        big.deadline = Fx.at("2027-03-29 09:40")
        big.deadlineHard = true
        var blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(81)]))
        XCTAssertEqual(blocks.count, 2)
        blocks[1].status = .planned



        let sibling = Slot(meta: Fx.meta(200), taskId: blocks[1].meta.id,
                           start: Fx.at("2027-03-29 09:40"), end: Fx.at("2027-03-29 11:20"),
                           ekEventId: nil, state: .planned, movedBy: nil)
        var snapshot = snap(blocks, kinds: [kind])
        snapshot.slots = [sibling]

        let result = Planner.plan(snapshot, now: Fx.at("2027-03-29 08:00"))
        let warning = try XCTUnwrap(result.warnings.first { $0.taskId == blocks[0].meta.id },
                                    "the first block misses its deadline: \(result.warnings)")
        XCTAssertEqual(warning.reason, .deadlineUnreachable)
        XCTAssertEqual(warning.moveCandidateSlotIds, [Fx.id(200)],
                       "the slot that blocks it through the break is what Nutzer could move")
    }



    func test_A2_11_theBlocksKeepTheirOrderAndStayOnOneDay() throws {
        let kind = unmeasuredKind(70, mean: 100)
        let big = task(80, minutes: 300, kind: kind)
        let blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(81), Fx.id(82)]))

        let result = Planner.plan(snap(blocks, kinds: [kind]), now: Fx.at("2027-03-29 08:00"))
        let byStart = result.placements.sorted { $0.start < $1.start }
        XCTAssertEqual(byStart.count, 3)

        let order = byStart.compactMap { p in blocks.first { $0.meta.id == p.taskId }?.groupIndex }
        XCTAssertEqual(order, [1, 2, 3], "the blocks are placed in their own order")

        let calendar = TideCalendar.make(timeZone: TimeZone(identifier: "Europe/Berlin")!)
        let days = Set(byStart.map { calendar.startOfDay(for: $0.start) })
        XCTAssertEqual(days.count, 1, "five hours of work plus two breaks still fit one waking day")
    }








    func test_A2_11_anOverrunningBlockDoesNotRunBackToBackIntoItsNextSibling() throws {
        let kind = unmeasuredKind(70, mean: 100)
        let big = task(80, minutes: 200, kind: kind)
        var blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(81)]))
        XCTAssertEqual(blocks.count, 2)
        blocks[0].status = .planned
        blocks[1].status = .planned

        var snapshot = snap(blocks, kinds: [kind])
        snapshot.slots = [
            Slot(meta: Fx.meta(200), taskId: blocks[0].meta.id,
                 start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 09:40"),
                 ekEventId: nil, state: .running, movedBy: nil),
            Slot(meta: Fx.meta(201), taskId: blocks[1].meta.id,
                 start: Fx.at("2027-03-29 09:55"), end: Fx.at("2027-03-29 11:35"),
                 ekEventId: nil, state: .planned, movedBy: nil),
        ]


        let result = Moves.afterOverrun(slotId: Fx.id(200), newEnd: Fx.at("2027-03-29 09:55"),
                                        in: snapshot, now: Fx.at("2027-03-29 09:40"))
        XCTAssertEqual(result.proposed.map(\.slotId), [Fx.id(201)],
                       "the sibling whose break the overrun ate gives way: \(result)")
        let move = try XCTUnwrap(result.proposed.first)
        XCTAssertEqual(move.to.start, Fx.at("2027-03-29 10:10"),
                       "it goes to the first time that is a full break after the longer block")
    }










    func test_A2_11_anAutomaticMoveKeepsTheBreakFromASiblingThatIsStillAQuestion() throws {
        let kind = unmeasuredKind(70, mean: 100)
        var other = Fx.kind(72, name: "Anruf")
        other.learned = .start(forDurationMin: 100)

        let big = task(80, minutes: 300, kind: kind)
        var blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(81), Fx.id(82)]))
        XCTAssertEqual(blocks.count, 3)
        blocks[0].status = .planned
        blocks[1].status = .done
        blocks[2].status = .planned

        var waiting = task(90, minutes: 100, kind: other)
        waiting.status = .planned
        waiting.dependsOn = [blocks[2].meta.id]

        var snapshot = snap(blocks + [waiting], kinds: [kind, other])
        snapshot.slots = [
            Slot(meta: Fx.meta(200), taskId: blocks[0].meta.id,
                 start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 09:40"),
                 ekEventId: nil, state: .planned, movedBy: nil),
            Slot(meta: Fx.meta(202), taskId: blocks[2].meta.id,
                 start: Fx.at("2027-03-29 09:55"), end: Fx.at("2027-03-29 11:35"),
                 ekEventId: nil, state: .planned, movedBy: nil),
            Slot(meta: Fx.meta(203), taskId: waiting.meta.id,
                 start: Fx.at("2027-03-29 13:30"), end: Fx.at("2027-03-29 15:10"),
                 ekEventId: nil, state: .planned, movedBy: nil),
        ]
        snapshot.events = [ExternalEvent(ekEventId: "ek-1", calendarId: "cal-uni", title: "Termin",
                                         start: Fx.at("2027-03-29 09:30"), end: Fx.at("2027-03-29 11:35"),
                                         isAllDay: false, isBlocker: false)]


        let ownKind = kind.meta.id
        let gate: MoveGate = { _, t, _ in t?.kindId == ownKind }
        let result = Moves.afterNewEvent(snapshot.events[0], in: snapshot,
                                         now: Fx.at("2027-03-29 08:00"), gate: gate)


        XCTAssertTrue(result.proposed.contains { $0.taskId == blocks[2].meta.id },
                      "the third block is the one that waits for an answer: \(result)")
        let held = TimeWindow(start: Fx.at("2027-03-29 09:55"), end: Fx.at("2027-03-29 11:35"))
        for move in result.automatic where blocks.contains(where: { $0.meta.id == move.taskId }) {
            let gap = move.to.start.timeIntervalSince(held.end)
            XCTAssertGreaterThanOrEqual(gap, Double(Planner.groupBreakMin) * 60,
                                        "an automatic sibling landed \(gap) s after the held block: \(move)")
        }
        XCTAssertTrue(result.automatic.allSatisfy { $0.taskId != blocks[0].meta.id },
                      "with nowhere a break away from the held block, the first block waits too: \(result)")
    }












    func test_A2_11_aSiblingMayNotKeepASlotThatLiesInsideTheBreakItWaitsFor() throws {
        let kind = unmeasuredKind(70, mean: 100)
        var big = task(80, minutes: 200, kind: kind)
        big.deadline = Fx.at("2027-03-29 10:00")
        big.deadlineHard = true
        var blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(81)]))
        XCTAssertEqual(blocks.count, 2)
        XCTAssertEqual(blocks[1].dependsOn, [blocks[0].meta.id], "the second block waits for the first")
        blocks[0].status = .planned
        blocks[1].status = .planned
        blocks[1].areaId = Fx.id(2)

        var closed = Fx.area(2, name: "Gesperrt")
        closed.allowPlacement = false

        var snapshot = snap(blocks, kinds: [kind])
        snapshot.areas = [openArea, closed]
        snapshot.slots = [
            Slot(meta: Fx.meta(200), taskId: blocks[0].meta.id,
                 start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 09:40"),
                 ekEventId: nil, state: .planned, movedBy: nil),
            Slot(meta: Fx.meta(201), taskId: blocks[1].meta.id,
                 start: Fx.at("2027-03-29 09:55"), end: Fx.at("2027-03-29 11:35"),
                 ekEventId: nil, state: .planned, movedBy: nil),
        ]
        snapshot.events = [ExternalEvent(ekEventId: "ek-1", calendarId: "cal-uni", title: "Termin",
                                         start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 08:05"),
                                         isAllDay: false, isBlocker: false)]

        let ownKind = kind.meta.id
        let gate: MoveGate = { _, t, _ in t?.kindId == ownKind }
        let result = Moves.afterNewEvent(snapshot.events[0], in: snapshot,
                                         now: Fx.at("2027-03-29 08:00"), gate: gate)

        let first = try XCTUnwrap((result.automatic + result.proposed)
            .first { $0.taskId == blocks[0].meta.id },
                                  "the first block has to go somewhere, the event lies on it: \(result)")
        XCTAssertEqual(first.to.start, Fx.at("2027-03-29 08:05"),
                       "it fits straight after the event and reaches its hard deadline there: \(result)")
        XCTAssertFalse(result.warnings.contains { $0.reason == .deadlineUnreachable
                                                  && $0.taskId == blocks[0].meta.id },
                       "10:00 is reachable, so nothing may warn about it: \(result.warnings)")
    }






    func test_A2_11_anInvalidKeepDoesNotCostTheMovedBlockItsPlace() throws {
        let kind = unmeasuredKind(70, mean: 100)
        let big = task(80, minutes: 200, kind: kind)
        var blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(81)]))
        XCTAssertEqual(blocks.count, 2)
        blocks[0].status = .planned
        blocks[1].status = .planned

        var snapshot = snap(blocks, kinds: [kind])
        snapshot.slots = [
            Slot(meta: Fx.meta(200), taskId: blocks[0].meta.id,
                 start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 09:40"),
                 ekEventId: nil, state: .planned, movedBy: nil),
            Slot(meta: Fx.meta(201), taskId: blocks[1].meta.id,
                 start: Fx.at("2027-03-29 09:55"), end: Fx.at("2027-03-29 11:35"),
                 ekEventId: nil, state: .planned, movedBy: nil),
        ]
        snapshot.events = [
            ExternalEvent(ekEventId: "ek-1", calendarId: "cal-uni", title: "Termin",
                          start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 08:05"),
                          isAllDay: false, isBlocker: false),
            ExternalEvent(ekEventId: "ek-2", calendarId: "cal-uni", title: "Reise",
                          start: Fx.at("2027-03-29 11:35"), end: Fx.at("2027-05-01 00:00"),
                          isAllDay: false, isBlocker: true),
        ]

        let ownKind = kind.meta.id
        let gate: MoveGate = { _, t, _ in t?.kindId == ownKind }
        let result = Moves.afterNewEvent(snapshot.events[0], in: snapshot,
                                         now: Fx.at("2027-03-29 08:00"), gate: gate)

        let first = try XCTUnwrap((result.automatic + result.proposed)
            .first { $0.taskId == blocks[0].meta.id },
                                  "the first block steps aside, it is not thrown away: \(result)")
        XCTAssertEqual(first.to.start, Fx.at("2027-03-29 08:05"),
                       "the five minutes the event takes are all it has to give up: \(result)")
        XCTAssertFalse(result.warnings.contains { $0.reason == .noPlaceFound
                                                  && $0.taskId == blocks[0].meta.id },
                       "there is a place for it, right after the event: \(result.warnings)")
    }









    func test_A2_8_aSiblingSlotThatBlocksThroughItsOwnBufferIsAMoveCandidate() throws {
        var kind = Fx.kind(73, name: "Vorbereitung")
        kind.learned = LearnedKindParams(durationMean: 100, durationSpread: 10, bufferBeforeMin: 30,
                                         bufferAfterMin: 0, prepMin: 0, maxBlockMin: 100)
        var big = task(80, minutes: 200, kind: kind)
        big.deadline = Fx.at("2027-03-29 09:40")
        big.deadlineHard = true
        var blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(81)]))
        XCTAssertEqual(blocks.count, 2)
        blocks[1].status = .planned

        var snapshot = snap(blocks, kinds: [kind])
        snapshot.slots = [Slot(meta: Fx.meta(200), taskId: blocks[1].meta.id,
                               start: Fx.at("2027-03-29 10:00"), end: Fx.at("2027-03-29 11:40"),
                               ekEventId: nil, state: .planned, movedBy: nil)]

        let result = Planner.plan(snapshot, now: Fx.at("2027-03-29 08:00"))
        let warning = try XCTUnwrap(result.warnings.first { $0.taskId == blocks[0].meta.id },
                                    "the first block cannot reach 09:40: \(result.warnings)")
        XCTAssertEqual(warning.reason, .deadlineUnreachable)
        XCTAssertEqual(warning.moveCandidateSlotIds, [Fx.id(200)],
                       "the slot whose own buffer takes the ten minutes is what Nutzer could move")
    }





    func test_A2_8_aSlotWhoseOwnBufferDelaysTheStartIsAMoveCandidate() throws {
        var caller = Fx.kind(74, name: "Anruf")
        caller.learned = LearnedKindParams(durationMean: 60, durationSpread: 5, bufferBeforeMin: 0,
                                           bufferAfterMin: 30, prepMin: 0, maxBlockMin: 120)
        var waitingKind = Fx.kind(75, name: "Antrag")
        waitingKind.learned = LearnedKindParams(durationMean: 100, durationSpread: 5, bufferBeforeMin: 0,
                                                bufferAfterMin: 0, prepMin: 0, maxBlockMin: 120)

        var call = task(90, minutes: 60, kind: caller)
        call.status = .planned
        var waiting = task(91, minutes: 100, kind: waitingKind)
        waiting.dependsOn = [call.meta.id]
        waiting.deadline = Fx.at("2027-03-29 10:45")
        waiting.deadlineHard = true

        var snapshot = snap([call, waiting], kinds: [caller, waitingKind])
        snapshot.slots = [Slot(meta: Fx.meta(210), taskId: call.meta.id,
                               start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 09:00"),
                               ekEventId: nil, state: .planned, movedBy: nil)]

        let result = Planner.plan(snapshot, now: Fx.at("2027-03-29 08:00"))
        let warning = try XCTUnwrap(result.warnings.first { $0.taskId == waiting.meta.id },
                                    "100 minutes from 09:30 do not reach 10:45: \(result.warnings)")
        XCTAssertEqual(warning.reason, .deadlineUnreachable)
        XCTAssertEqual(warning.moveCandidateSlotIds, [Fx.id(210)],
                       "the call it waits for is the slot that could give it the half hour back")
    }







    func test_A2_11_aBlockDroppedForTheBreakAloneWaitsForTheMoveThatCausedIt() throws {
        let kind = unmeasuredKind(70, mean: 100)
        var big = task(80, minutes: 200, kind: kind)
        big.deadline = Fx.at("2027-03-29 10:00")
        big.deadlineHard = true
        var blocks = try XCTUnwrap(BigTasks.split(big, of: kind, ids: [Fx.id(81)]))
        blocks[0].status = .planned
        blocks[1].status = .planned
        blocks[1].areaId = Fx.id(2)

        var closed = Fx.area(2, name: "Gesperrt")
        closed.allowPlacement = false

        var snapshot = snap(blocks, kinds: [kind])
        snapshot.areas = [openArea, closed]
        snapshot.slots = [
            Slot(meta: Fx.meta(200), taskId: blocks[0].meta.id,
                 start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 09:40"),
                 ekEventId: nil, state: .planned, movedBy: nil),
            Slot(meta: Fx.meta(201), taskId: blocks[1].meta.id,
                 start: Fx.at("2027-03-29 09:55"), end: Fx.at("2027-03-29 11:35"),
                 ekEventId: nil, state: .planned, movedBy: nil),
        ]
        snapshot.events = [ExternalEvent(ekEventId: "ek-1", calendarId: "cal-uni", title: "Termin",
                                         start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 08:05"),
                                         isAllDay: false, isBlocker: false)]

        let result = Moves.afterNewEvent(snapshot.events[0], in: snapshot,
                                         now: Fx.at("2027-03-29 08:00"), gate: Moves.alwaysAsk)

        let move = try XCTUnwrap(result.proposed.first { $0.taskId == blocks[0].meta.id },
                                 "with a gate that asks, the first block's move is a question: \(result)")
        XCTAssertTrue(result.automatic.isEmpty, "nothing runs alone here: \(result.automatic)")
        XCTAssertTrue(move.alsoRemoves.contains(Fx.meta(201).id),
                      "the second block is gone **because** of that move, so it waits for the same "
                      + "answer: alsoRemoves \(move.alsoRemoves), removed \(result.removed)")
    }







    func test_theKeepGapIsOnlyAskedOfWorkThisPlanReallyMoved() throws {
        var callKind = Fx.kind(76, name: "Anruf")
        callKind.learned = LearnedKindParams(durationMean: 15, durationSpread: 2, bufferBeforeMin: 0,
                                             bufferAfterMin: 0, prepMin: 0, maxBlockMin: 120)
        var meetingKind = Fx.kind(77, name: "Besprechung")
        meetingKind.learned = LearnedKindParams(durationMean: 40, durationSpread: 5, bufferBeforeMin: 0,
                                                bufferAfterMin: 30, prepMin: 0, maxBlockMin: 120)
        var followerKind = Fx.kind(78, name: "Protokoll")
        followerKind.learned = LearnedKindParams(durationMean: 60, durationSpread: 5, bufferBeforeMin: 0,
                                                 bufferAfterMin: 0, prepMin: 0, maxBlockMin: 120)

        var call = task(92, minutes: 15, kind: callKind)
        call.status = .planned
        var meeting = task(93, minutes: 40, kind: meetingKind)
        meeting.status = .planned
        var follower = task(94, minutes: 60, kind: followerKind)
        follower.status = .planned
        follower.areaId = Fx.id(2)
        follower.dependsOn = [call.meta.id, meeting.meta.id]

        var closed = Fx.area(2, name: "Gesperrt")
        closed.allowPlacement = false

        var snapshot = snap([call, meeting, follower], kinds: [callKind, meetingKind, followerKind])
        snapshot.areas = [openArea, closed]
        snapshot.slots = [
            Slot(meta: Fx.meta(220), taskId: call.meta.id,
                 start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 08:15"),
                 ekEventId: nil, state: .planned, movedBy: nil),


            Slot(meta: Fx.meta(221), taskId: meeting.meta.id,
                 start: Fx.at("2027-03-29 08:20"), end: Fx.at("2027-03-29 09:00"),
                 ekEventId: nil, state: .planned, movedBy: nil),
            Slot(meta: Fx.meta(222), taskId: follower.meta.id,
                 start: Fx.at("2027-03-29 09:10"), end: Fx.at("2027-03-29 10:10"),
                 ekEventId: nil, state: .planned, movedBy: nil),
        ]
        snapshot.events = [ExternalEvent(ekEventId: "ek-1", calendarId: "cal-uni", title: "Termin",
                                         start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 08:05"),
                                         isAllDay: false, isBlocker: false)]

        let result = Moves.afterNewEvent(snapshot.events[0], in: snapshot,
                                         now: Fx.at("2027-03-29 08:00"), gate: Moves.alwaysAsk)

        XCTAssertFalse(result.removed.contains(Fx.meta(222).id),
                       "the follower keeps a place nothing in this plan moved away from it: \(result)")
    }
}
