import XCTest
@testable import TideCore







final class PlannerTests: XCTestCase {




    private var closedArea: Area {
        var a = Fx.area(9, name: "Arbeit")
        a.allowPlacement = false
        return a
    }

    private func task(_ n: Int, minutes: Int = 90, deadline: String? = nil, hard: Bool = false,
                      important: Bool = false, pinned: String? = nil, dependsOn: [UUID] = [],
                      status: TaskStatus = .open, area: Int = 1, deleted: Bool = false) -> TideTask {
        var t = Fx.task(n)
        var meta = Fx.meta(n)
        meta.deleted = deleted
        t.meta = meta
        t.durationMin = minutes
        t.deadline = deadline.map(Fx.at)
        t.deadlineHard = hard
        t.important = important
        t.pinnedStart = pinned.map(Fx.at)
        t.dependsOn = dependsOn
        t.status = status
        t.areaId = Fx.id(area)
        return t
    }

    private func slot(_ n: Int, task: Int, _ a: String, _ b: String, _ state: SlotState = .planned) -> Slot {
        Slot(meta: Fx.meta(n), taskId: Fx.id(task), start: Fx.at(a), end: Fx.at(b),
             ekEventId: nil, state: state, movedBy: nil)
    }

    private func event(_ n: Int, _ a: String, _ b: String) -> ExternalEvent {
        ExternalEvent(ekEventId: "ek-\(n)", calendarId: "cal-uni", title: "e\(n)",
                      start: Fx.at(a), end: Fx.at(b), isAllDay: false, isBlocker: false)
    }

    private func snap(_ tasks: [TideTask], slots: [Slot] = [], events: [ExternalEvent] = []) -> Snapshot {
        Snapshot(timeZoneId: "Europe/Berlin", dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                 areas: [Fx.area(), closedArea], kinds: [Fx.kind()], tasks: tasks, slots: slots,
                 events: events, repeatRules: [], rules: [], autonomy: [])
    }


    private func place(_ n: Int, _ a: String, _ b: String, pinned: Bool = false) -> Placement {
        Placement(taskId: Fx.id(n), start: Fx.at(a), end: Fx.at(b), pinned: pinned)
    }




    func test_A2_2_aTaskIsPlacedAtTheEarliestFreeTimeAfterNow() {
        let r = Planner.plan(snap([task(10)]), now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 08:00", "2027-03-29 09:30")])
        XCTAssertEqual(r.warnings, [])
        XCTAssertEqual(r.changes, [])
        XCTAssertEqual(r.proposals, [])
    }


    func test_A2_1_aTaskGoesAroundAnEventAndKeepsItsBuffer() {
        let s = snap([task(10)], events: [event(1, "2027-03-29 10:00", "2027-03-29 11:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 09:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 11:10", "2027-03-29 12:40")])
    }



    func test_A2_1_aTaskOfAnAreaThatForbidsPlacementIsNotPlaced() {
        let s = snap([task(10, area: 9), task(11)])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(11, "2027-03-29 08:00", "2027-03-29 09:30")])
        XCTAssertEqual(r.warnings, [])
    }



    func test_A2_1_nothingIsPlacedIntoSleepAndTheBufferAfterSleepCounts() {
        let r = Planner.plan(snap([task(10)]), now: Fx.at("2027-03-29 23:30"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-30 07:10", "2027-03-30 08:40")])
    }


    func test_A2_2_tasksArePlacedInPriorityOrderWithoutOverlap() {
        let s = snap([task(10, deadline: "2027-06-30 18:00"),
                      task(11, deadline: "2027-04-30 18:00", hard: true)])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(11, "2027-03-29 08:00", "2027-03-29 09:30"),
                                      place(10, "2027-03-29 09:45", "2027-03-29 11:15")])
    }




    func test_plan_aTaskThatAlreadyHasAPlannedSlotIsNotPlacedAgain() {
        let s = snap([task(10), task(11, status: .planned)],
                     slots: [slot(50, task: 11, "2027-03-29 09:00", "2027-03-29 10:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 10:15", "2027-03-29 11:45")])
        XCTAssertEqual(r.warnings, [])
    }


    func test_A2_2_aTaskThatFitsNowhereInTheHorizonIsReported() {
        let r = Planner.plan(snap([task(10, minutes: 20 * 60)]), now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [])
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .noPlaceFound, taskId: Fx.id(10), moveCandidateSlotIds: [])])
    }


    func test_A2_2_onlyOpenTasksArePlaced() {
        let s = snap([task(10, status: .inbox), task(11, status: .done), task(12, status: .dropped),
                      task(13, deleted: true), task(14)])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(14, "2027-03-29 08:00", "2027-03-29 09:30")])
    }



    func test_A2_4_aPinnedTaskStaysExactlyAtItsTimeEvenInsideAnEvent() {
        let s = snap([task(10), task(11, pinned: "2027-03-29 10:00")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 11:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 08:00", "2027-03-29 09:30"),
                                      place(11, "2027-03-29 10:00", "2027-03-29 11:30", pinned: true)])
        XCTAssertEqual(r.warnings, [])
    }


    func test_A2_4_aPinnedTaskInAnAreaThatForbidsPlacementIsStillPlaced() {
        let s = snap([task(10, pinned: "2027-03-29 10:00", area: 9)])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 10:00", "2027-03-29 11:30", pinned: true)])
    }



    func test_A2_4_aPinnedTaskThatIsOverIsNotPlacedAndOneThatRunsIs() {
        let s = snap([task(10, pinned: "2027-03-29 06:00"), task(11, pinned: "2027-03-29 07:30")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(11, "2027-03-29 07:30", "2027-03-29 09:00", pinned: true)])
        XCTAssertEqual(r.warnings, [])
    }


    func test_A2_4_aPinnedTaskBlocksTheOtherPlacements() {
        let s = snap([task(10, deadline: "2027-03-29 23:00", hard: true),
                      task(11, pinned: "2027-03-29 08:30")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(11, "2027-03-29 08:30", "2027-03-29 10:00", pinned: true),
                                      place(10, "2027-03-29 10:15", "2027-03-29 11:45")])
    }






    func test_A2_8_noRoomBeforeTheDeadlineWarnsAndNamesWhatToMove() {
        let s = snap([task(10, deadline: "2027-03-29 12:00", hard: true),
                      task(20, status: .planned), task(21, status: .planned)],
                     slots: [slot(50, task: 20, "2027-03-29 08:00", "2027-03-29 10:00"),
                             slot(51, task: 21, "2027-03-29 10:00", "2027-03-29 12:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .deadlineUnreachable, taskId: Fx.id(10),
                                                moveCandidateSlotIds: [Fx.id(50), Fx.id(51)])])
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 12:15", "2027-03-29 13:45")])
    }


    func test_A2_8_anEventInTheWayIsNoMoveCandidate() {
        let s = snap([task(10, deadline: "2027-03-29 10:00", hard: true)],
                     events: [event(1, "2027-03-29 08:00", "2027-03-29 10:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .deadlineUnreachable, taskId: Fx.id(10),
                                                moveCandidateSlotIds: [])])

        XCTAssertEqual(r.placements, [place(10, "2027-03-29 10:10", "2027-03-29 11:40")])
    }

    func test_A2_8_aTaskThatFitsBeforeItsDeadlineWarnsNothing() {
        let s = snap([task(10, deadline: "2027-03-29 18:00", hard: true)])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 08:00", "2027-03-29 09:30")])
        XCTAssertEqual(r.warnings, [])
    }



    func test_A2_14_aTaskStartsAfterTheSlotOfTheTaskItDependsOn() {
        let s = snap([task(10, deadline: "2027-04-30 18:00", hard: true, dependsOn: [Fx.id(11)]),
                      task(11)])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(11, "2027-03-29 08:00", "2027-03-29 09:30"),
                                      place(10, "2027-03-29 09:45", "2027-03-29 11:15")])
        XCTAssertEqual(r.warnings, [])
    }


    func test_A2_14_anExistingSlotOfTheDependencyDelaysTheTask() {
        let s = snap([task(10, dependsOn: [Fx.id(11)]), task(11, status: .planned)],
                     slots: [slot(50, task: 11, "2027-03-29 14:00", "2027-03-29 15:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 15:15", "2027-03-29 16:45")])
    }


    func test_A2_14_aTaskWhoseDependencyWasNotPlacedIsNotPlacedEither() {
        let s = snap([task(10, dependsOn: [Fx.id(11)]), task(11, area: 9)])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [])
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .dependencyNotPlaced, taskId: Fx.id(10),
                                                moveCandidateSlotIds: [])])
    }


    func test_A2_14_aDependencyThatIsDoneDoesNotDelay() {
        let s = snap([task(10, dependsOn: [Fx.id(12)]), task(12, status: .done)])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 08:00", "2027-03-29 09:30")])
        XCTAssertEqual(r.warnings, [])
    }



    func test_A2_14_aDependencyCycleIsReportedAndBothTasksArePlaced() {
        let s = snap([task(10, dependsOn: [Fx.id(11)]),
                      task(11, deadline: "2027-04-30 18:00", hard: true, dependsOn: [Fx.id(10)])])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(11, "2027-03-29 08:00", "2027-03-29 09:30"),
                                      place(10, "2027-03-29 09:45", "2027-03-29 11:15")])
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .dependencyCycle, taskId: Fx.id(11),
                                               moveCandidateSlotIds: [])])
    }



    func test_A2_16_theSameSnapshotAlwaysGivesTheSameResult() throws {
        let tasks = [task(10, deadline: "2027-03-30 12:00", hard: true), task(11), task(12, important: true),
                     task(13, pinned: "2027-03-29 16:00"), task(14, dependsOn: [Fx.id(11)])]
        let now = Fx.at("2027-03-29 08:00")
        let first = Planner.plan(snap(tasks), now: now)
        XCTAssertEqual(first, Planner.plan(snap(tasks), now: now))
        XCTAssertEqual(first, Planner.plan(snap(tasks.reversed()), now: now), "the input order must not matter")
        let reloaded = try TideJSON.decoder.decode(Snapshot.self, from: TideJSON.encoder.encode(snap(tasks)))
        XCTAssertEqual(first, Planner.plan(reloaded, now: now), "a snapshot through the wire format is the same")
        XCTAssertFalse(first.placements.isEmpty)
    }





    func test_A2_16_threeMonthsOfSimulatedLifeStayConsistent() {
        var rnd = Lcg(seed: 20_261_219)
        var clock = SimulatedClock(start: Fx.at("2027-01-04 07:00"))
        var tasks: [TideTask] = []
        var slots: [Slot] = []
        var events: [ExternalEvent] = []
        var nextTask = 1_000, nextSlot = 500_000, nextEvent = 1
        var placed = 0, warned = 0, slowest = 0.0
        var pinnedPlaced = 0, closedTasks = 0

        for day in 0..<90 {

            for _ in 0..<rnd.next(3) {
                let hour = 8 + rnd.next(10)
                let start = clock.now.addingTimeInterval(Double(hour - 7) * 3600)
                events.append(ExternalEvent(ekEventId: "ek-\(nextEvent)", calendarId: "cal-uni", title: "e",
                                            start: start, end: start.addingTimeInterval(Double(1 + rnd.next(2)) * 3600),
                                            isAllDay: false, isBlocker: rnd.next(4) == 0))
                nextEvent += 1
            }

            for _ in 0..<rnd.next(3) {
                var t = task(nextTask, minutes: 30 + 15 * rnd.next(6))
                if rnd.next(3) > 0 {
                    t.deadline = clock.now.addingTimeInterval(Double(1 + rnd.next(20)) * 86_400)
                    t.deadlineHard = rnd.next(2) == 0
                }
                t.important = rnd.next(10) == 0


                if rnd.next(5) == 0 {
                    t.pinnedStart = clock.now.addingTimeInterval(Double(rnd.next(10)) * 86_400
                                                                 + Double(1 + rnd.next(10)) * 3_600)
                }
                if rnd.next(4) == 0, t.pinnedStart == nil {
                    t.areaId = closedArea.meta.id
                    closedTasks += 1
                }
                if let last = tasks.last, rnd.next(5) == 0 { t.dependsOn = [last.meta.id] }
                tasks.append(t)
                nextTask += 1
            }

            let snapshot = Snapshot(timeZoneId: "Europe/Berlin",
                                    dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                                    areas: [Fx.area(), closedArea], kinds: [Fx.kind()], tasks: tasks,
                                    slots: slots, events: events, repeatRules: [], rules: [], autonomy: [])
            let t0 = Date()
            let result = Planner.plan(snapshot, now: clock.now)
            slowest = max(slowest, Date().timeIntervalSince(t0))






            let busy = Availability.busyBlocks(snapshot, from: clock.now,
                                              to: clock.now.addingTimeInterval(120 * 86_400))
            let pinnedStartById = Dictionary(uniqueKeysWithValues:
                tasks.compactMap { t in t.pinnedStart.map { (t.meta.id, $0) } })
            let closedFree = Set(tasks.filter { $0.pinnedStart == nil && $0.areaId == closedArea.meta.id }
                .map(\.meta.id))
            for p in result.placements {
                XCTAssertLessThan(p.start, p.end, "empty placement on day \(day)")
                XCTAssertEqual(p.pinned, pinnedStartById[p.taskId] != nil,
                               "the pinned flag of \(p.taskId) is wrong on day \(day)")
                if p.pinned {
                    XCTAssertEqual(p.start, pinnedStartById[p.taskId],
                                   "a pinned task does not sit at its own time on day \(day)")
                    pinnedPlaced += 1
                    continue
                }
                XCTAssertFalse(closedFree.contains(p.taskId),
                               "a task of the closed area was planned on day \(day)")
                for b in busy where p.start < b.end && b.start < p.end {
                    XCTFail("placement \(p.taskId) overlaps a busy block on day \(day)")
                }
                for other in result.placements
                where other.taskId != p.taskId && other.start < p.end && p.start < other.end {
                    XCTFail("placement \(p.taskId) overlaps \(other.taskId) on day \(day)")
                }
            }




            let openIds = Set(tasks.filter { $0.status == .open }.map(\.meta.id))
            let hasSlot = Set(slots.filter { $0.state == .planned || $0.state == .running || $0.state == .done }
                .map(\.taskId))
            let silent = closedFree.union(tasks.filter { t in
                t.pinnedStart.map { $0.addingTimeInterval(Double(t.durationMin) * 60) <= clock.now } ?? false
            }.map(\.meta.id))
            let answered = Set(result.placements.map(\.taskId)).union(result.warnings.map(\.taskId))
            XCTAssertTrue(openIds.subtracting(hasSlot).subtracting(silent).isSubset(of: answered),
                          "a task was lost on day \(day)")
            placed += result.placements.count
            warned += result.warnings.count


            for p in result.placements {
                slots.append(Slot(meta: Fx.meta(nextSlot), taskId: p.taskId, start: p.start, end: p.end,
                                  ekEventId: nil, state: .planned, movedBy: nil))
                nextSlot += 1
                if let i = tasks.firstIndex(where: { $0.meta.id == p.taskId }) { tasks[i].status = .planned }
            }
            let dayEnd = clock.now.addingTimeInterval(16 * 3600)
            for i in slots.indices where slots[i].state == .planned && slots[i].end <= dayEnd {
                let roll = rnd.next(10)
                if roll < 6 {
                    slots[i].state = .done
                    if let j = tasks.firstIndex(where: { $0.meta.id == slots[i].taskId }) { tasks[j].status = .done }
                } else if roll < 8 {
                    slots[i].state = .moved
                    if let j = tasks.firstIndex(where: { $0.meta.id == slots[i].taskId }) { tasks[j].status = .open }
                } else {
                    slots[i].state = .missed
                    if let j = tasks.firstIndex(where: { $0.meta.id == slots[i].taskId }) { tasks[j].status = .open }
                }
            }
            clock.advance(days: 1, in: Fx.berlin)
        }

        XCTAssertGreaterThan(placed, 50, "the simulation placed almost nothing: it tests too little")
        XCTAssertGreaterThan(pinnedPlaced, 10, "almost no pinned task was placed: A2.4 is not tested here")
        XCTAssertGreaterThan(closedTasks, 10, "almost no task of the closed area: A2.1 is not tested here")
        XCTAssertLessThan(slowest, 1.0, "one re-plan took \(slowest) s, the limit is 1 s")
        XCTAssertGreaterThan(tasks.count, 50)
        _ = warned
    }





    func test_A2_14_anIgnoredCycleEdgeDoesNotBlockThePlacement() {
        let s = snap([task(10, deadline: "2027-03-29 12:00", hard: true, dependsOn: [Fx.id(11)]),
                      task(11, minutes: 60, pinned: "2027-03-29 06:00", dependsOn: [Fx.id(10)])])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 08:00", "2027-03-29 09:30")])
        XCTAssertEqual(r.warnings.map(\.reason), [.dependencyCycle])
    }



    func test_A2_14_anIgnoredCycleEdgeDoesNotDelayThePlacement() {
        let s = snap([task(10, deadline: "2027-03-29 12:00", hard: true, dependsOn: [Fx.id(11)]),
                      task(11, dependsOn: [Fx.id(10)])],
                     slots: [slot(50, task: 11, "2027-03-29 14:00", "2027-03-29 15:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 08:00", "2027-03-29 09:30")])
        XCTAssertEqual(r.warnings.map(\.reason), [.dependencyCycle])
    }



    func test_A2_14_aDoneDependencyWithAFutureSlotDoesNotDelay() {
        let s = snap([task(10, deadline: "2027-03-29 12:00", hard: true, dependsOn: [Fx.id(11)]),
                      task(11, status: .done)],
                     slots: [slot(50, task: 11, "2027-03-29 14:00", "2027-03-29 15:00", .done)])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 08:00", "2027-03-29 09:30")])
        XCTAssertEqual(r.warnings, [])
    }



    func test_A2_8_noPlaceInTheWholeHorizonStillSaysWhatToMove() {
        let s = snap([task(10, deadline: "2027-03-29 12:00", hard: true), task(20)],
                     slots: [slot(50, task: 20, "2027-03-29 08:00", "2027-03-29 12:00")],
                     events: [event(1, "2027-03-29 12:00", "2027-05-20 08:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [])
        XCTAssertEqual(r.warnings.map(\.reason), [.noPlaceFound])
        XCTAssertEqual(r.warnings.first?.moveCandidateSlotIds, [Fx.id(50)])
    }


    func test_A2_8_aDeadlineThatIsAlreadyPastProposesNothing() {
        let s = snap([task(10, deadline: "2027-03-29 10:00", hard: true), task(20)],
                     slots: [slot(50, task: 20, "2027-03-29 09:00", "2027-03-29 13:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 12:00"))
        XCTAssertEqual(r.warnings.map(\.reason), [.deadlineUnreachable])
        XCTAssertEqual(r.warnings.first?.moveCandidateSlotIds, [])
    }



    func test_A2_8_aSlotThatBlocksOnlyThroughTheBufferIsAMoveCandidate() {
        let s = snap([task(10, deadline: "2027-03-29 09:30", hard: true), task(20)],
                     slots: [slot(50, task: 20, "2027-03-29 09:30", "2027-03-29 10:30")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.warnings.map(\.reason), [.deadlineUnreachable])
        XCTAssertEqual(r.warnings.first?.moveCandidateSlotIds, [Fx.id(50)])
    }



    func test_A2_2_theBufferOfTheWorkBeforeCountsAgainstTheNextPlacement() {
        var gym = Fx.kind(2, name: "Gym")
        gym.learned.bufferBeforeMin = 15
        gym.learned.bufferAfterMin = 30
        var reading = Fx.kind(3, name: "Lesen")
        reading.learned.bufferBeforeMin = 0
        reading.learned.bufferAfterMin = 0
        var a = task(10, minutes: 60); a.kindId = gym.meta.id
        var b = task(11, minutes: 60); b.kindId = reading.meta.id
        var s = snap([a, b]); s.kinds = [gym, reading]
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 08:00", "2027-03-29 09:00"),
                                      place(11, "2027-03-29 09:30", "2027-03-29 10:30")])
    }



    func test_A2_2_theBufferBeforeExistingWorkCountsAgainstTheNewPlacement() {
        var gym = Fx.kind(2, name: "Gym")
        gym.learned.bufferBeforeMin = 15
        gym.learned.bufferAfterMin = 30
        var reading = Fx.kind(3, name: "Lesen")
        reading.learned.bufferBeforeMin = 0
        reading.learned.bufferAfterMin = 0
        var planned = task(20, minutes: 60, status: .planned); planned.kindId = gym.meta.id
        var fresh = task(10, minutes: 120); fresh.kindId = reading.meta.id
        var s = snap([fresh, planned], slots: [slot(50, task: 20, "2027-03-29 10:00", "2027-03-29 11:00")])
        s.kinds = [gym, reading]
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 11:30", "2027-03-29 13:30")])
    }



    func test_A2_4_aPinnedTaskWithASlotAtAnotherTimeIsPlacedAtItsPinnedTime() {
        let s = snap([task(10, minutes: 90, pinned: "2027-03-29 14:00")],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 14:00", "2027-03-29 15:30", pinned: true)])
        XCTAssertEqual(r.warnings, [])
    }


    func test_A2_4_aPinnedTaskWhoseSlotIsRunningKeepsIt() {
        let s = snap([task(10, minutes: 90, pinned: "2027-03-29 14:00")],
                     slots: [slot(50, task: 10, "2027-03-29 07:30", "2027-03-29 09:00", .running)])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [])
    }



    func test_A2_4_aPinnedPlacementThatOverlapsPlannedWorkIsReported() {
        let s = snap([task(10, minutes: 60, pinned: "2027-03-29 10:30"), task(11)],
                     slots: [slot(50, task: 11, "2027-03-29 10:00", "2027-03-29 11:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements.first, place(10, "2027-03-29 10:30", "2027-03-29 11:30", pinned: true))
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .pinnedOverlap, taskId: Fx.id(10),
                                                moveCandidateSlotIds: [Fx.id(50)])])
    }


    func test_A2_4_twoTasksPinnedOverEachOtherAreReported() {
        let s = snap([task(10, minutes: 60, pinned: "2027-03-29 09:00"),
                      task(11, minutes: 60, pinned: "2027-03-29 09:30")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements.count, 2)
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .pinnedOverlap, taskId: Fx.id(11),
                                                moveCandidateSlotIds: [])])
    }



    func test_A2_16_aTaskWithoutADurationIsReportedNotDropped() {
        let r = Planner.plan(snap([task(10, minutes: 0)]), now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [])
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .noPlaceFound, taskId: Fx.id(10),
                                                moveCandidateSlotIds: [])])
    }



    func test_A2_1_theDefaultAreaOfTheKindCanForbidPlacement() {
        let closedKind = Fx.kind(2, name: "Arbeit-Block", area: 9)
        var t = task(10)
        t.areaId = nil
        t.kindId = closedKind.meta.id
        var s = snap([t])
        s.kinds = [closedKind]
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [])
    }



    func test_A2_2_nothingIsPlacedBeyondTheHorizon() {
        let s = snap([task(10)], events: [event(1, "2027-03-29 08:00", "2027-05-20 08:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [])
        XCTAssertEqual(r.warnings.map(\.reason), [.noPlaceFound])
    }



    func test_A2_16_aPlanWithThreeHundredOpenTasksStaysUnderASecond() {
        let s = snap((0..<300).map { task(1_000 + $0, minutes: 60) })
        let t0 = Date()
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        let seconds = Date().timeIntervalSince(t0)
        XCTAssertGreaterThan(r.placements.count, 100, "the test placed almost nothing: it measures too little")
        XCTAssertLessThan(seconds, 1.0, "one re-plan with 300 open tasks took \(seconds) s, the limit is 1 s")
    }



    func test_A2_16_aPlanWithManyUnreachableDeadlinesStaysUnderASecond() {



        let sameDeadline = "2027-04-19 04:00"
        var tasks = (0..<200).map { task(1_000 + $0, minutes: 60, deadline: sameDeadline, hard: true) }
        var slots: [Slot] = []
        let base = Fx.at("2027-03-29 08:00")
        for i in 0..<500 {
            tasks.append(task(5_000 + i, minutes: 60, deadline: sameDeadline, hard: true, status: .planned))
            let start = base.addingTimeInterval(Double(i) * 3_600)
            slots.append(Slot(meta: Fx.meta(50_000 + i), taskId: Fx.id(5_000 + i), start: start,
                              end: start.addingTimeInterval(3_600), ekEventId: nil,
                              state: .planned, movedBy: nil))
        }
        let s = snap(tasks, slots: slots)
        let t0 = Date()
        let r = Planner.plan(s, now: base)
        let seconds = Date().timeIntervalSince(t0)
        XCTAssertFalse(r.warnings.isEmpty, "no deadline was reported: the test measures too little")
        XCTAssertLessThan(seconds, 1.0,
                          "one re-plan with 700 tying hard deadlines took \(seconds) s, the limit is 1 s")
    }


    func test_A2_2_aDeadlineAfterTheHorizonIsStillPlacedEarly() {
        let r = Planner.plan(snap([task(10, deadline: "2027-06-30 18:00", hard: true)]),
                             now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 08:00", "2027-03-29 09:30")])
        XCTAssertEqual(r.warnings, [])
    }








    func test_A2_2_theBufferAfterOfTheKindDecidesOnItsOwn() {
        var reading = Fx.kind(2, name: "Lesen")
        reading.learned.bufferBeforeMin = 0
        reading.learned.bufferAfterMin = 45
        var t = task(10, minutes: 60)
        t.kindId = reading.meta.id
        var s = snap([t], events: [event(1, "2027-03-29 09:40", "2027-03-29 11:00")])
        s.kinds = [reading]
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 11:00", "2027-03-29 12:00")])
        XCTAssertEqual(r.warnings, [])
    }





    func test_A2_8_anUnreachableSoftDeadlineIsReportedTooAndTheTaskIsStillPlaced() {
        let s = snap([task(10, minutes: 90, deadline: "2027-03-29 09:30", hard: false), task(20)],
                     slots: [slot(50, task: 20, "2027-03-29 08:00", "2027-03-29 12:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 12:15", "2027-03-29 13:45")])
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .deadlineUnreachable, taskId: Fx.id(10),
                                                moveCandidateSlotIds: [Fx.id(50)])])
    }







    func test_A2_14_aDependencyWithTwoSlotsIsWaitedForUntilItsLastOne() {
        let s = snap([task(10, minutes: 30, dependsOn: [Fx.id(11)]), task(11)],
                     slots: [slot(51, task: 11, "2027-03-29 14:00", "2027-03-29 15:00"),
                             slot(50, task: 11, "2027-03-29 10:00", "2027-03-29 11:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 15:15", "2027-03-29 15:45")],
                       "after the last block of the work it waits for, with that kind's buffer")
        XCTAssertEqual(r.warnings, [])
    }




    func test_A2_4_WorkThatOnlyTouchesThePinnedBlockIsNoOverlap() {
        let s = snap([task(10, minutes: 60, pinned: "2027-03-29 10:00"), task(11), task(12)],
                     slots: [slot(50, task: 11, "2027-03-29 11:00", "2027-03-29 12:00"),
                             slot(51, task: 12, "2027-03-29 09:00", "2027-03-29 10:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 10:00", "2027-03-29 11:00", pinned: true)])
        XCTAssertEqual(r.warnings, [],
                       "the one slot starts where the pinned work ends, the other ends where it starts")
    }





    func test_A2_8_aTaskWithoutAGroupGetsNoGroupBreakInTheMoveList() {
        var zero = Fx.kind()
        zero.learned.bufferBeforeMin = 0
        zero.learned.bufferAfterMin = 0
        var s = snap([task(10, deadline: "2027-03-29 09:00", hard: true), task(20)],
                     slots: [slot(50, task: 20, "2027-03-29 09:00", "2027-03-29 10:00")])
        s.kinds = [zero]

        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))

        XCTAssertEqual(r.warnings.map(\.reason), [.deadlineUnreachable],
                       "ninety minutes do not fit into the hour before the deadline")
        XCTAssertEqual(r.warnings.first?.moveCandidateSlotIds, [],
                       "a slot that begins when the deadline passes is not in the way of it")
    }





    func test_A2_4_aPinnedTimeThatEndsExactlyNowIsOver() {
        let s = snap([task(10, minutes: 60, pinned: "2027-03-29 07:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [])
        XCTAssertEqual(r.warnings, [])
    }




    func test_A2_4_aPinnedTasksOwnPlannedSlotIsNoClash() {
        let s = snap([task(10, minutes: 60, pinned: "2027-03-29 10:30")],
                     slots: [slot(50, task: 10, "2027-03-29 11:00", "2027-03-29 12:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 10:30", "2027-03-29 11:30", pinned: true)])
        XCTAssertEqual(r.warnings, [])
    }



    func test_A2_4_twoClashingSlotsAtTheSameStartAreNamedInUuidOrder() {
        let s = snap([task(10, minutes: 60, pinned: "2027-03-29 10:30"), task(11), task(12)],
                     slots: [slot(51, task: 12, "2027-03-29 10:00", "2027-03-29 11:00"),
                             slot(50, task: 11, "2027-03-29 10:00", "2027-03-29 11:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .pinnedOverlap, taskId: Fx.id(10),
                                                moveCandidateSlotIds: [Fx.id(50), Fx.id(51)])])
    }



    func test_A2_14_aTaskWaitsForTheLatestOfItsDependencies() {
        let s = snap([task(10, minutes: 60, dependsOn: [Fx.id(11), Fx.id(12)]), task(11), task(12)],
                     slots: [slot(50, task: 11, "2027-03-29 14:00", "2027-03-29 15:00"),
                             slot(51, task: 12, "2027-03-29 09:00", "2027-03-29 10:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 15:15", "2027-03-29 16:15")])
        XCTAssertEqual(r.warnings, [])
    }



    func test_A2_4_twoTasksPinnedToTheSameMinuteAreListedInUuidOrder() {
        let s = snap([task(11, minutes: 60, important: true, pinned: "2027-03-29 10:00"),
                      task(10, minutes: 60, pinned: "2027-03-29 10:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.placements, [place(10, "2027-03-29 10:00", "2027-03-29 11:00", pinned: true),
                                      place(11, "2027-03-29 10:00", "2027-03-29 11:00", pinned: true)])
    }



    func test_A2_8_twoWarningsOfOneTaskAreOrderedByReason() {
        let s = snap([task(10, minutes: 0, dependsOn: [Fx.id(11)]), task(11, dependsOn: [Fx.id(10)])])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        let mine = r.warnings.filter { $0.taskId == Fx.id(10) }.map(\.reason)
        XCTAssertEqual(mine, [.dependencyCycle, .noPlaceFound])
    }




    func test_A2_8_moveCandidatesStopAtTheHorizonNotAtAFarDeadline() {
        let s = snap([task(10, deadline: "2027-05-10 12:00", hard: true), task(20), task(30)],
                     slots: [slot(50, task: 20, "2027-03-29 09:00", "2027-03-29 10:00"),
                             slot(51, task: 30, "2027-05-01 10:00", "2027-05-01 11:00")],
                     events: [event(1, "2027-03-29 08:00", "2027-06-01 08:00")])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .noPlaceFound, taskId: Fx.id(10),
                                                moveCandidateSlotIds: [Fx.id(50)])],
                       "slot 51 lies past the horizon and is not something to move")
    }



    func test_A2_14_aCycleIsReportedOncePerTaskEvenWithTwoDroppedEdges() {
        let s = snap([task(10, dependsOn: [Fx.id(11), Fx.id(12)]),
                      task(11, dependsOn: [Fx.id(10)]), task(12, dependsOn: [Fx.id(10)])])
        let r = Planner.plan(s, now: Fx.at("2027-03-29 08:00"))
        let cycles = r.warnings.filter { $0.reason == .dependencyCycle }.map(\.taskId)
        XCTAssertEqual(cycles.count, Set(cycles).count, "a task is named at most once: \(cycles)")
    }
}


struct Lcg {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next(_ bound: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(bound))
    }
}
