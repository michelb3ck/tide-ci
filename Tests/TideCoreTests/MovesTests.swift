import XCTest
@testable import TideCore






final class MovesTests: XCTestCase {



    private func task(_ n: Int, minutes: Int = 90, deadline: String? = nil, hard: Bool = false,
                      pinned: String? = nil, status: TaskStatus = .planned, kind: Int = 2,
                      important: Bool = false, dependsOn: [UUID] = [], area: Int? = nil) -> TideTask {
        var t = Fx.task(n)
        t.meta = Fx.meta(n)
        t.durationMin = minutes
        t.deadline = deadline.map(Fx.at)
        t.deadlineHard = hard
        t.pinnedStart = pinned.map(Fx.at)
        t.status = status
        t.kindId = Fx.id(kind)
        t.important = important
        t.dependsOn = dependsOn
        t.areaId = area.map(Fx.id)
        return t
    }


    private var closedArea: Area {
        var a = Fx.area(3, name: "Privat")
        a.allowPlacement = false
        return a
    }
    private var routineKind: Kind {
        var k = Fx.kind(4, name: "gym")
        k.isRoutine = true
        k.needsTick = false
        return k
    }

    private func slot(_ n: Int, task: Int, _ a: String, _ b: String, _ state: SlotState = .planned) -> Slot {
        Slot(meta: Fx.meta(n), taskId: Fx.id(task), start: Fx.at(a), end: Fx.at(b),
             ekEventId: nil, state: state, movedBy: nil)
    }

    private func event(_ n: Int, _ a: String, _ b: String) -> ExternalEvent {
        ExternalEvent(ekEventId: "ek-\(n)", calendarId: "cal-uni", title: "e\(n)",
                      start: Fx.at(a), end: Fx.at(b), isAllDay: false, isBlocker: false)
    }

    private func snap(_ tasks: [TideTask], slots: [Slot] = [], events: [ExternalEvent] = [],
                      areas: [Area] = [Fx.area()], kinds: [Kind] = [Fx.kind()]) -> Snapshot {
        Snapshot(timeZoneId: "Europe/Berlin", dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                 areas: areas, kinds: kinds, tasks: tasks, slots: slots,
                 events: events, repeatRules: [], rules: [], autonomy: [])
    }

    private func window(_ a: String, _ b: String) -> TimeWindow {
        TimeWindow(start: Fx.at(a), end: Fx.at(b))
    }


    private func moveKind(_ reason: String) -> MoveKind { MoveKind(kindId: Fx.id(2), reason: reason) }

    private func move(_ slotId: Int, task: Int, from: TimeWindow, to: TimeWindow, reason: String,
                      alsoRemoves: [Int] = []) -> SlotMove {
        SlotMove(slotId: Fx.id(slotId), taskId: Fx.id(task), from: from, to: to,
                 moveKind: moveKind(reason), reason: reason,
                 alsoRemoves: alsoRemoves.map(Fx.id))
    }


    private let allowAll: MoveGate = { _, _, _ in true }






    func test_A2_5_aNewEventOverASlotProposesAMoveAndNeverMovesTheEvent() {
        let s = snap([task(10)], slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(r.proposed, [move(50, task: 10,
                                         from: window("2027-03-29 10:00", "2027-03-29 11:30"),
                                         to: window("2027-03-29 12:10", "2027-03-29 13:40"),
                                         reason: MoveReason.newEvent)])
        XCTAssertEqual(r.automatic, [])
        XCTAssertEqual(r.warnings, [])
        XCTAssertEqual(r.questions, [])
    }










    func test_A2_14_aMoveOfATaskWithNoKindIsAskedEvenWhenTheGateAllowsEverything() {
        var noKind = task(10)
        noKind.kindId = nil
        let s = snap([noKind], slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"), gate: allowAll)
        XCTAssertEqual(r.automatic, [],
                       "a move of a task with no kind was carried out without asking")
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(50)],
                       "the move of a task with no kind was not proposed either")
        XCTAssertNil(r.proposed.first?.moveKind,
                     "a task with no kind was given a kind of move, so the streak would count it")
    }


    func test_A2_5_anEventOverAnotherEventMovesNothing() {
        let s = snap([task(10)], slots: [slot(50, task: 10, "2027-03-29 15:00", "2027-03-29 16:30")],
                     events: [event(1, "2027-03-29 10:00", "2027-03-29 11:00"),
                              event(2, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(2, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 09:00"))
        XCTAssertEqual(r, .empty)
    }



    func test_A2_5_anAutomaticKindOfMoveIsCarriedOutWithoutAsking() {
        let s = snap([task(10)], slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"), gate: allowAll)
        XCTAssertEqual(r.automatic, [move(50, task: 10,
                                          from: window("2027-03-29 10:00", "2027-03-29 11:30"),
                                          to: window("2027-03-29 12:10", "2027-03-29 13:40"),
                                          reason: MoveReason.newEvent)])
        XCTAssertEqual(r.proposed, [])
    }



    func test_A2_5_aPinnedTaskIsNotMovedAndTheClashIsReported() {
        let s = snap([task(10, pinned: "2027-03-29 10:00")],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"), gate: allowAll)
        XCTAssertEqual(r.automatic, [])
        XCTAssertEqual(r.proposed, [])
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .pinnedOverlap, taskId: Fx.id(10),
                                                moveCandidateSlotIds: [Fx.id(50)])])
    }


    func test_A2_5_aSlotWithNoFreePlaceInTheHorizonIsReported() {
        let s = snap([task(10, minutes: 20 * 60)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-30 06:00")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(r.proposed, [])
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .noPlaceFound, taskId: Fx.id(10),
                                                moveCandidateSlotIds: [])])
    }





    func test_A2_7_aMissedSlotAsksExactlyOnceAndNeverAgain() {
        let s = snap([task(10)], slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30", .missed)])
        let now = Fx.at("2027-03-29 12:00")
        XCTAssertEqual(Moves.questions(s, now: now),
                       [SlotQuestion(slotId: Fx.id(50), taskId: Fx.id(10),
                                     slot: window("2027-03-29 08:00", "2027-03-29 09:30"))])
        XCTAssertEqual(Moves.questions(s, now: now, alreadyAsked: [Fx.id(50)]), [])
    }



    func test_A2_7_aPlannedSlotThatIsOverAsksAndDoneOrMovedWorkDoesNot() {
        var deleted = slot(53, task: 13, "2027-03-29 08:00", "2027-03-29 09:00")
        deleted.meta.deleted = true
        let s = snap([task(10), task(11), task(12), task(13)],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30"),
                             slot(51, task: 11, "2027-03-29 08:00", "2027-03-29 09:30", .done),
                             slot(52, task: 12, "2027-03-29 08:00", "2027-03-29 09:30", .moved),
                             deleted])
        XCTAssertEqual(Moves.questions(s, now: Fx.at("2027-03-29 12:00")).map(\.slotId), [Fx.id(50)])
    }


    func test_A2_7_aRunningOrFutureSlotIsNotMissed() {
        let s = snap([task(10), task(11)],
                     slots: [slot(50, task: 10, "2027-03-29 11:00", "2027-03-29 12:30", .running),
                             slot(51, task: 11, "2027-03-29 14:00", "2027-03-29 15:30")])
        XCTAssertEqual(Moves.questions(s, now: Fx.at("2027-03-29 12:00")), [])
    }


    func test_A2_7_everyMissedSlotAsksOnceInTheOrderOfTheDay() {
        let s = snap([task(10), task(11)],
                     slots: [slot(51, task: 11, "2027-03-29 10:00", "2027-03-29 11:00", .missed),
                             slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30", .missed)])
        XCTAssertEqual(Moves.questions(s, now: Fx.at("2027-03-29 12:00")).map(\.slotId),
                       [Fx.id(50), Fx.id(51)])
    }





    func test_A2_7_twoSlotsThatPassedAtTheSameMinuteAreOrderedById() {
        let first = slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30", .missed)
        let second = slot(51, task: 11, "2027-03-29 08:00", "2027-03-29 09:00", .missed)
        let now = Fx.at("2027-03-29 12:00")
        XCTAssertEqual(Moves.questions(snap([task(10), task(11)], slots: [first, second]),
                                       now: now).map(\.slotId),
                       [Fx.id(50), Fx.id(51)], "the tie is broken by slot id")
        XCTAssertEqual(Moves.questions(snap([task(10), task(11)], slots: [second, first]),
                                       now: now).map(\.slotId),
                       [Fx.id(50), Fx.id(51)], "and the same id order whichever way they come in")
    }






    func test_A2_7_aPlannedSlotThatEndsExactlyNowAsks() {
        let s = snap([task(10)], slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30")])
        XCTAssertEqual(Moves.questions(s, now: Fx.at("2027-03-29 09:30")).map(\.slotId),
                       [Fx.id(50)], "a planned slot that ends at this very minute has passed")
        XCTAssertEqual(Moves.questions(s, now: Fx.at("2027-03-29 09:29")), [],
                       "one minute earlier it is still ahead, so nothing is asked")
    }




    func test_A2_6_anOverrunThatOnlyEatsFreeTimeProposesNothing() {
        let s = snap([task(10), task(11, minutes: 60)],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30", .running),
                             slot(51, task: 11, "2027-03-29 14:00", "2027-03-29 15:00")])
        let r = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 10:00"),
                                   in: s, now: Fx.at("2027-03-29 09:40"))
        XCTAssertEqual(r, .empty)
    }




    private var kindWithLeadIn: Kind {
        var k = Fx.kind(6, name: "mit Vorlauf")
        k.learned = LearnedKindParams(durationMean: 60, durationSpread: 0, bufferBeforeMin: 60,
                                      bufferAfterMin: 0, prepMin: 0, maxBlockMin: 60)
        return k
    }





    func test_A2_6_workThatEndsExactlyOnTimeIsNoOverrun() {
        let s = snap([task(10, minutes: 60), task(11, minutes: 60, kind: 6)],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:00", .running),
                             slot(51, task: 11, "2027-03-29 09:30", "2027-03-29 10:30")],
                     kinds: [Fx.kind(), kindWithLeadIn])
        let now = Fx.at("2027-03-29 08:50")
        XCTAssertEqual(Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 09:00"),
                                          in: s, now: now), .empty,
                       "the work ends when it was planned to, so nothing is at risk")
        XCTAssertNotEqual(Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 09:01"),
                                             in: s, now: now), .empty,
                          "one minute more really does eat the run-up of the work after it, so "
                          + "this day is built so that the guard is the only thing that answers")
    }






    func test_A2_6_aBlockThatBeginsExactlyAtTheNewEndKeepsItsPlace() {
        let s = snap([task(10, minutes: 60), task(11, minutes: 60, kind: 6, area: 3)],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:00", .running),
                             slot(51, task: 11, "2027-03-29 09:30", "2027-03-29 10:30")],
                     areas: [Fx.area(), closedArea], kinds: [Fx.kind(), kindWithLeadIn])
        let now = Fx.at("2027-03-29 08:50")
        let touching = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 09:30"),
                                          in: s, now: now)
        XCTAssertEqual(touching.warnings.map(\.reason), [.noPlaceFound],
                       "the premise: the closed area leaves this work no new place at all")
        XCTAssertEqual(touching.removed, [],
                       "the overrun ends where the block begins, so it does not lie on it and the "
                       + "block keeps its place")
        let over = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 09:31"),
                                      in: s, now: now)
        XCTAssertEqual(over.removed, [Fx.id(51)],
                       "one minute more and the overrun really lies on it: then it is gone")
    }




    func test_A2_6_onlyTheBufferOfTheNextWorkCountsNotTheOneOfTheOverrunningTask() {
        let s = snap([task(10), task(11, minutes: 60)],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30", .running),
                             slot(51, task: 11, "2027-03-29 10:45", "2027-03-29 11:45")])
        let now = Fx.at("2027-03-29 09:40")
        XCTAssertEqual(Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 10:35"),
                                          in: s, now: now),
                       .empty, "the gap of 10 minutes the next work wants is still there")
        let risk = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 10:36"),
                                      in: s, now: now)
        XCTAssertEqual(risk.proposed.map(\.slotId), [Fx.id(51)], "one minute less and the next slot is at risk")
        XCTAssertEqual(risk.automatic, [])
    }



    func test_A2_6_theNextSlotAtRiskGivesWayAndTheRunningWorkStays() {
        let s = snap([task(10), task(11, minutes: 60)],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30", .running),
                             slot(51, task: 11, "2027-03-29 10:30", "2027-03-29 11:30")])
        let r = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 10:25"),
                                   in: s, now: Fx.at("2027-03-29 10:00"), gate: allowAll)
        XCTAssertEqual(r.automatic, [move(51, task: 11,
                                          from: window("2027-03-29 10:30", "2027-03-29 11:30"),
                                          to: window("2027-03-29 10:40", "2027-03-29 11:40"),
                                          reason: MoveReason.overrun)])
        XCTAssertEqual(r.proposed, [])
        XCTAssertFalse(r.automatic.contains { $0.slotId == Fx.id(50) }, "the running work is never moved")
    }


    func test_A2_6_onlyTheNextSlotOfTheSameDayIsAtRisk() {
        let s = snap([task(10), task(11, minutes: 60)],
                     slots: [slot(50, task: 10, "2027-03-29 20:00", "2027-03-29 21:30", .running),
                             slot(51, task: 11, "2027-03-30 08:00", "2027-03-30 09:00")])
        let r = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 22:50"),
                                   in: s, now: Fx.at("2027-03-29 22:00"))
        XCTAssertEqual(r, .empty)
    }


    func test_A2_6_anOverrunOfWorkThatIsNotRunningChangesNothing() {
        let s = snap([task(10), task(11, minutes: 60)],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30"),
                             slot(51, task: 11, "2027-03-29 10:00", "2027-03-29 11:00")])
        XCTAssertEqual(Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 10:30"),
                                          in: s, now: Fx.at("2027-03-29 09:40")), .empty)
        XCTAssertEqual(Moves.afterOverrun(slotId: Fx.id(99), newEnd: Fx.at("2027-03-29 10:30"),
                                          in: s, now: Fx.at("2027-03-29 09:40")), .empty)
    }





    func test_A2_9_everythingInTheDayOffIsPlannedAgainAfterIt() {
        let s = snap([task(10), task(11, minutes: 60)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 14:00", "2027-03-29 15:00")])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.automatic, [move(50, task: 10,
                                          from: window("2027-03-29 10:00", "2027-03-29 11:30"),
                                          to: window("2027-03-30 07:10", "2027-03-30 08:40"),
                                          reason: MoveReason.dayOff),
                                     move(51, task: 11,
                                          from: window("2027-03-29 14:00", "2027-03-29 15:00"),
                                          to: window("2027-03-30 08:55", "2027-03-30 09:55"),
                                          reason: MoveReason.dayOff)])
        XCTAssertEqual(r.proposed, [])
        XCTAssertEqual(r.tight, [])
        XCTAssertEqual(r.warnings, [])
    }



    func test_A2_9_onlyAHardDeadlineThatIsOutOfReachIsReported() {
        let s = snap([task(10, deadline: "2027-03-29 23:00", hard: true),
                      task(11, minutes: 60, deadline: "2027-03-29 23:00")],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 14:00", "2027-03-29 15:00")])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.automatic.map(\.slotId), [Fx.id(50), Fx.id(51)])
        XCTAssertEqual(r.tight, [TightDeadline(taskId: Fx.id(10), deadline: Fx.at("2027-03-29 23:00"),
                                               newEnd: Fx.at("2027-03-30 08:40"),
                                               oldEnd: Fx.at("2027-03-29 11:30"))])
    }



    func test_A2_9_workWithNoPlaceLeftIsReportedWithoutANewEnd() {
        let s = snap([task(10, minutes: 20 * 60, deadline: "2027-03-29 23:00", hard: true)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-30 06:00")])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.automatic, [])
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .noPlaceFound, taskId: Fx.id(10),
                                                moveCandidateSlotIds: [])])
        XCTAssertEqual(r.tight, [TightDeadline(taskId: Fx.id(10), deadline: Fx.at("2027-03-29 23:00"),
                                               newEnd: nil, oldEnd: Fx.at("2027-03-30 06:00"))])
    }



    func test_A2_9_pinnedRunningAndDoneWorkIsNotDropped() {
        let s = snap([task(10, pinned: "2027-03-29 16:00"), task(11, minutes: 60), task(12, minutes: 60)],
                     slots: [slot(50, task: 10, "2027-03-29 16:00", "2027-03-29 17:30"),
                             slot(51, task: 11, "2027-03-29 09:00", "2027-03-29 10:00", .running),
                             slot(52, task: 12, "2027-03-29 11:00", "2027-03-29 12:00", .done)])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r, .empty)
    }




    func test_A2_9_aSecondBlockOfTheSameTaskIsRemovedNotLost() {
        let s = snap([task(10)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 10:45"),
                             slot(51, task: 10, "2027-03-29 14:00", "2027-03-29 14:45")])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.automatic, [move(50, task: 10,
                                          from: window("2027-03-29 10:00", "2027-03-29 10:45"),
                                          to: window("2027-03-30 07:10", "2027-03-30 08:40"),
                                          reason: MoveReason.dayOff, alsoRemoves: [51])])
        XCTAssertEqual(r.removed, [Fx.id(51)])
        XCTAssertEqual(r.warnings, [])
    }





    func test_A2_4_aMoveNeverLandsOnAPinnedSlotTheSameEventCovers() {
        let s = snap([task(10, minutes: 180, pinned: "2027-03-29 10:15"), task(11, minutes: 60)],
                     slots: [slot(50, task: 10, "2027-03-29 10:15", "2027-03-29 13:15"),
                             slot(51, task: 11, "2027-03-29 09:00", "2027-03-29 10:00")],
                     events: [event(1, "2027-03-29 09:30", "2027-03-29 11:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 09:30", "2027-03-29 11:00"),
                                    in: s, now: Fx.at("2027-03-29 09:00"))
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(51)])
        let to = r.proposed.first!.to
        XCTAssertFalse(to.start < Fx.at("2027-03-29 13:15") && Fx.at("2027-03-29 10:15") < to.end,
                       "the move landed on the pinned slot: \(to)")
        XCTAssertEqual(r.warnings.map(\.reason), [.pinnedOverlap])
    }



    func test_A2_5_anAllDayEventThatIsNoBlockerAndAnEmptyEventMoveNothing() {
        let s = snap([task(10)], slots: [slot(50, task: 10, "2027-03-29 14:00", "2027-03-29 15:30")])
        var allDay = event(1, "2027-03-29 00:00", "2027-03-30 00:00")
        allDay.isAllDay = true
        XCTAssertEqual(Moves.afterNewEvent(allDay, in: s, now: Fx.at("2027-03-29 08:00")), .empty)
        let empty = event(2, "2027-03-29 14:30", "2027-03-29 14:30")
        XCTAssertEqual(Moves.afterNewEvent(empty, in: s, now: Fx.at("2027-03-29 08:00")), .empty)
    }



    func test_A2_5_aSecondOccurrenceOfARepeatingEventIsBusyToo() {
        let s = snap([task(10)],
                     slots: [slot(50, task: 10, "2027-03-30 10:00", "2027-03-30 11:30")],
                     events: [event(1, "2027-03-29 10:00", "2027-03-29 11:00"),
                              event(2, "2027-03-30 07:00", "2027-03-30 10:00")])
        let second = ExternalEvent(ekEventId: "ek-1", calendarId: "cal-uni", title: "e1",
                                   start: Fx.at("2027-03-30 10:00"), end: Fx.at("2027-03-30 11:00"),
                                   isAllDay: false, isBlocker: false)
        let r = Moves.afterNewEvent(second, in: s, now: Fx.at("2027-03-30 08:00"))
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(50)])
        let to = r.proposed.first!.to
        XCTAssertGreaterThanOrEqual(to.start, Fx.at("2027-03-30 11:00"),
                                    "the move landed on the new occurrence: \(to)")
    }



    func test_A2_14_aMovedSlotNeverLandsBeforeTheTaskItDependsOn() {
        let s = snap([task(10, minutes: 60), task(11, minutes: 60, dependsOn: [Fx.id(10)])],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:00"),
                             slot(51, task: 11, "2027-03-29 13:00", "2027-03-29 14:00")],
                     events: [event(1, "2027-03-29 13:00", "2027-03-29 14:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 13:00", "2027-03-29 14:00"),
                                    in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(51)])
        XCTAssertGreaterThanOrEqual(r.proposed.first!.to.start, Fx.at("2027-03-29 11:00"),
                                    "the dependent work was moved in front of the task it waits for")
    }



    func test_A2_10_whenTwoSlotsGiveWayTheMoreUrgentOneGetsTheFreeTime() {
        let s = snap([task(10), task(11, deadline: "2027-03-29 14:00", hard: true, important: true)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 12:00", "2027-03-29 13:30")],
                     events: [event(1, "2027-03-29 14:00", "2027-03-29 23:00"),
                              event(2, "2027-03-29 10:00", "2027-03-29 14:00")])
        let r = Moves.afterNewEvent(event(2, "2027-03-29 10:00", "2027-03-29 14:00"),
                                    in: s, now: Fx.at("2027-03-29 08:00"))
        let byTask = Dictionary(uniqueKeysWithValues: r.proposed.map { ($0.taskId, $0.to) })
        XCTAssertNotNil(byTask[Fx.id(11)], "the work with the hard deadline was not moved")
        XCTAssertLessThanOrEqual(byTask[Fx.id(11)]!.end, Fx.at("2027-03-29 14:00"),
                                 "the hard deadline lost the free time to the task without one")
        XCTAssertGreaterThan(byTask[Fx.id(10)]!.start, byTask[Fx.id(11)]!.start)
    }



    func test_A2_8_aMovePastADeadlineIsReportedWithTheListOfWhatToMove() {
        let s = snap([task(10, deadline: "2027-03-29 14:00", hard: true), task(20, minutes: 180)],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30"),
                             slot(51, task: 20, "2027-03-29 11:00", "2027-03-29 14:00")],
                     events: [event(1, "2027-03-29 08:00", "2027-03-29 11:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 08:00", "2027-03-29 11:00"),
                                    in: s, now: Fx.at("2027-03-29 08:00"))
        let warning = r.warnings.first { $0.taskId == Fx.id(10) }
        XCTAssertEqual(warning?.reason, .deadlineUnreachable)
        XCTAssertEqual(warning?.moveCandidateSlotIds, [Fx.id(51)])
    }



    func test_A2_6_everySlotTheOverrunReachesGivesWay() {
        let s = snap([task(10), task(11, minutes: 30), task(12, minutes: 60)],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30", .running),
                             slot(51, task: 11, "2027-03-29 09:45", "2027-03-29 10:15"),
                             slot(52, task: 12, "2027-03-29 10:30", "2027-03-29 11:30")],
                     kinds: [Fx.kind()])
        let r = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 10:45"),
                                   in: s, now: Fx.at("2027-03-29 09:00"))
        XCTAssertEqual(Set(r.proposed.map(\.slotId)), [Fx.id(51), Fx.id(52)])
        for m in r.proposed {
            XCTAssertGreaterThanOrEqual(m.to.start, Fx.at("2027-03-29 10:45"),
                                        "a slot was moved into the running work")
        }
    }



    func test_A2_6_aSlotThatIsAlreadyOverDoesNotHideTheSlotAtRisk() {
        let s = snap([task(10), task(11, minutes: 30), task(12, minutes: 60)],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30", .running),
                             slot(51, task: 11, "2027-03-29 09:45", "2027-03-29 10:15"),
                             slot(52, task: 12, "2027-03-29 10:30", "2027-03-29 11:30")])
        let r = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 10:25"),
                                   in: s, now: Fx.at("2027-03-29 10:20"))
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(52)])
    }



    func test_A2_6_anOverrunOverMidnightReachesTheNextSlot() {
        let s = snap([task(10), task(11, minutes: 60)],
                     slots: [slot(50, task: 10, "2027-03-29 23:00", "2027-03-29 23:50", .running),
                             slot(51, task: 11, "2027-03-30 00:10", "2027-03-30 01:10")])
        let r = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-30 00:30"),
                                   in: s, now: Fx.at("2027-03-29 23:40"))
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(51)])
    }



    func test_A2_9_openWorkWithoutASlotDoesNotTakeTheTimeOfTheMovedWork() {
        let s = snap([task(10, deadline: "2027-03-30 09:00", hard: true),
                      task(20, status: .open, important: true)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.automatic.map(\.to), [window("2027-03-30 07:10", "2027-03-30 08:40")])
        XCTAssertEqual(r.tight, [])
        XCTAssertEqual(r.warnings, [])
    }



    func test_A2_9_aTaskWithABlockOutsideTheDayOffIsPlannedAgainToo() {
        let s = snap([task(10)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 10:45"),
                             slot(51, task: 10, "2027-03-30 10:00", "2027-03-30 10:45")])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.automatic.map(\.slotId), [Fx.id(50)])
        XCTAssertEqual(r.removed, [Fx.id(51)])
        XCTAssertEqual(r.warnings, [])
    }



    func test_A2_9_workThatWaitsForMovedWorkIsMovedWithIt() {
        let s = snap([task(10), task(11, dependsOn: [Fx.id(10)])],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-30 07:10", "2027-03-30 08:40")])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        let byTask = Dictionary(uniqueKeysWithValues: r.automatic.map { ($0.taskId, $0.to) })
        XCTAssertNotNil(byTask[Fx.id(11)], "the work that waits was not planned again")
        XCTAssertGreaterThanOrEqual(byTask[Fx.id(11)]!.start, byTask[Fx.id(10)]!.end)
    }



    func test_A2_9_aTaskWithTwoBlocksAndNoPlaceIsReportedOnce() {
        let s = snap([task(10, minutes: 20 * 60, deadline: "2027-03-29 23:00", hard: true)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:00"),
                             slot(51, task: 10, "2027-03-29 14:00", "2027-03-29 15:00")])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.warnings.filter { $0.taskId == Fx.id(10) }.count, 1)
        XCTAssertEqual(r.tight.count, 1)
    }



    func test_A2_1_aMoveRespectsAnAreaThatForbidsPlacement() {
        let s = snap([task(10, area: 3)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")],
                     areas: [Fx.area(), closedArea])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"), gate: allowAll)
        XCTAssertEqual(r.automatic, [])
        XCTAssertEqual(r.proposed, [])
        XCTAssertEqual(r.removed, [Fx.id(50)])
        XCTAssertEqual(r.warnings.map(\.taskId), [Fx.id(10)])
    }



    func test_A0_2_renamingAKindKeepsTheKindOfMove() {
        var renamed = Fx.kind()
        renamed.name = "Lernblock"
        let slots = [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")]
        let ev = event(1, "2027-03-29 10:30", "2027-03-29 12:00")
        let before = Moves.afterNewEvent(ev, in: snap([task(10)], slots: slots, events: [ev]),
                                        now: Fx.at("2027-03-29 10:00"))
        let after = Moves.afterNewEvent(ev, in: snap([task(10)], slots: slots, events: [ev],
                                                     kinds: [renamed]),
                                        now: Fx.at("2027-03-29 10:00"))


        XCTAssertEqual(before.proposed.first?.moveKind,
                       MoveKind(kindId: Fx.id(2), reason: MoveReason.newEvent),
                       "the kind by id and the fixed reason key, never the name")
        XCTAssertEqual(before.proposed.first?.moveKind, after.proposed.first?.moveKind)
    }



    func test_A2_7_aRoutineAndWorkThatIsAlreadyDoneAskNothing() {
        var doneTask = task(11)
        doneTask.status = .done
        var deletedTask = task(12)
        deletedTask.meta.deleted = true
        let s = snap([task(10, kind: 4), doneTask, deletedTask],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:00"),
                             slot(51, task: 11, "2027-03-29 08:00", "2027-03-29 09:00"),
                             slot(52, task: 12, "2027-03-29 08:00", "2027-03-29 09:00", .missed)],
                     kinds: [Fx.kind(), routineKind])
        XCTAssertEqual(Moves.questions(s, now: Fx.at("2027-03-29 10:00")), [])
    }







    func test_A2_4_aPinnedSlotTheOverrunReachesIsNotMoved() {
        let s = snap([task(10), task(11, minutes: 60, pinned: "2027-03-29 10:30")],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30", .running),
                             slot(51, task: 11, "2027-03-29 10:30", "2027-03-29 11:30")])
        let r = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 10:45"),
                                   in: s, now: Fx.at("2027-03-29 10:00"), gate: allowAll)
        XCTAssertEqual(r.automatic, [])
        XCTAssertEqual(r.proposed, [])
        XCTAssertEqual(r.removed, [])
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .pinnedOverlap, taskId: Fx.id(11),
                                                moveCandidateSlotIds: [Fx.id(51)])])
    }





    func test_A2_6_aPinnedSlotTheOverrunOnlyReachesByItsBufferIsSilent() {
        let s = snap([task(10), task(11, minutes: 60, pinned: "2027-03-29 10:30")],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30", .running),
                             slot(51, task: 11, "2027-03-29 10:30", "2027-03-29 11:30")])
        let r = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 10:25"),
                                   in: s, now: Fx.at("2027-03-29 10:00"), gate: allowAll)
        XCTAssertEqual(r, .empty, "a pinned time that nothing lies on was reported as a clash")
    }





    func test_A2_6_workOnlyAtRiskByItsBufferKeepsItsPlaceWhenNoNewOneIsFound() {
        let s = snap([task(10), task(11, minutes: 60, area: 3)],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30", .running),
                             slot(51, task: 11, "2027-03-29 10:30", "2027-03-29 11:30")],
                     areas: [Fx.area(), closedArea])
        let r = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 10:25"),
                                   in: s, now: Fx.at("2027-03-29 10:00"), gate: allowAll)
        XCTAssertEqual(r.removed, [], "a block the overrun never reaches was dropped from the plan")
        XCTAssertEqual(r.automatic, [])
        XCTAssertEqual(r.proposed, [])
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .noPlaceFound, taskId: Fx.id(11),
                                                moveCandidateSlotIds: [])])
    }











    func test_A2_16_threeMonthsOfMovesStayConsistent() {
        var rnd = Lcg(seed: 20_261_219)
        var clock = SimulatedClock(start: Fx.at("2027-01-04 07:00"))
        var tasks: [TideTask] = []
        var slots: [Slot] = []
        var events: [ExternalEvent] = []
        var nextTask = 2_000, nextSlot = 700_000, nextEvent = 9_000
        var triggered = 0, movedBlocks = 0, questionsAsked = 0, slowest = 0.0

        func now() -> Date { clock.now }
        func shot() -> Snapshot {
            Snapshot(timeZoneId: "Europe/Berlin",
                     dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                     areas: [Fx.area()], kinds: [Fx.kind()], tasks: tasks, slots: slots,
                     events: events, repeatRules: [], rules: [], autonomy: [])
        }
        func index(ofSlot id: UUID) -> Int? { slots.firstIndex { $0.meta.id == id } }
        func setStatus(_ taskId: UUID, _ status: TaskStatus) {
            if let j = tasks.firstIndex(where: { $0.meta.id == taskId }) { tasks[j].status = status }
        }

        func coveredBy(_ ev: ExternalEvent) -> Set<UUID> {
            guard ev.start < ev.end, !(ev.isAllDay && !ev.isBlocker) else { return [] }
            return Set(slots.filter { s in
                !s.meta.deleted && s.state == .planned && s.end > now()
                    && s.start < ev.end && ev.start < s.end
            }.map(\.meta.id))
        }

        func reachedBy(_ running: Slot, newEnd: Date) -> Set<UUID> {
            Set(slots.filter { s in
                !s.meta.deleted && s.state == .planned && s.end > now()
                    && s.meta.id != running.meta.id && s.start >= running.end && newEnd > s.start
            }.map(\.meta.id))
        }

        func inside(_ off: TimeWindow) -> Set<UUID> {
            Set(slots.filter { s in
                !s.meta.deleted && s.state == .planned && s.end > now()
                    && s.start < off.end && off.start < s.end
                    && tasks.first(where: { $0.meta.id == s.taskId })?.pinnedStart == nil
            }.map(\.meta.id))
        }



        func apply(_ result: MoveResult, day: Int, mustLeave: Set<UUID> = []) {
            for move in result.automatic + result.proposed {
                guard let i = index(ofSlot: move.slotId) else { continue }
                slots[i].state = .moved
                slots.append(Slot(meta: Fx.meta(nextSlot), taskId: move.taskId,
                                  start: move.to.start, end: move.to.end,
                                  ekEventId: nil, state: .planned, movedBy: .app))
                nextSlot += 1
                setStatus(move.taskId, .planned)
                movedBlocks += 1
                XCTAssertLessThan(move.to.start, move.to.end, "empty move on day \(day)")
                XCTAssertGreaterThan(move.to.end, now(), "a move into the past on day \(day)")
            }
            for id in result.removed {
                guard let i = index(ofSlot: id) else { continue }
                slots[i].state = .moved


                let status = tasks.first { $0.meta.id == slots[i].taskId }?.status
                if status != .done && status != .dropped { setStatus(slots[i].taskId, .open) }
            }







            let spokenFor = Set((result.automatic + result.proposed).map(\.slotId))
                .union(result.removed)
                .union(result.warnings.flatMap(\.moveCandidateSlotIds))
            for id in mustLeave.sorted(by: { $0.uuidString < $1.uuidString }) {
                XCTAssertTrue(spokenFor.contains(id),
                              "a block that had to leave got no word on day \(day): \(id)")
            }
            XCTAssertTrue(result.tight.allSatisfy { t in
                tasks.first { $0.meta.id == t.taskId }?.deadlineHard == true
            }, "a soft deadline was reported as tight on day \(day)")
        }

        for day in 0..<90 {



            for _ in 0..<rnd.next(3) {
                let hour = 8 + rnd.next(10)
                let start = now().addingTimeInterval(Double(hour - 7) * 3600)
                let ev = ExternalEvent(ekEventId: "ek-\(nextEvent)", calendarId: "cal-uni",
                                       title: "e", start: start,
                                       end: start.addingTimeInterval(Double(1 + rnd.next(2)) * 3600),
                                       isAllDay: rnd.next(8) == 0, isBlocker: rnd.next(4) == 0)
                nextEvent += 1
                events.append(ev)
                apply(Moves.afterNewEvent(ev, in: shot(), now: now(), gate: allowAll), day: day,
                      mustLeave: coveredBy(ev))
            }
            for _ in 0..<(1 + rnd.next(2)) {
                var t = task(nextTask, minutes: 30 + 15 * rnd.next(5))
                if rnd.next(3) > 0 {
                    t.deadline = now().addingTimeInterval(Double(2 + rnd.next(14)) * 86_400)
                    t.deadlineHard = rnd.next(2) == 0
                }
                t.important = rnd.next(8) == 0
                t.status = .open
                if rnd.next(6) == 0 {
                    t.pinnedStart = now().addingTimeInterval(Double(1 + rnd.next(5)) * 86_400
                                                             + Double(1 + rnd.next(10)) * 3_600)
                }
                if let last = tasks.last, rnd.next(5) == 0, t.pinnedStart == nil {
                    t.dependsOn = [last.meta.id]
                }
                tasks.append(t)
                nextTask += 1
            }

            for p in Planner.plan(shot(), now: now()).placements {
                slots.append(Slot(meta: Fx.meta(nextSlot), taskId: p.taskId, start: p.start, end: p.end,
                                  ekEventId: nil, state: .planned, movedBy: nil))
                nextSlot += 1
                setStatus(p.taskId, .planned)
            }


            let ahead = slots.indices.filter { slots[$0].state == .planned && slots[$0].start > now() }
            let t0 = Date()
            switch rnd.next(4) {
            case 0 where !ahead.isEmpty:

                let victim = slots[ahead[rnd.next(ahead.count)]]
                let ev = ExternalEvent(ekEventId: "ek-\(nextEvent)", calendarId: "cal-uni", title: "neu",
                                       start: victim.start.addingTimeInterval(-900),
                                       end: victim.start.addingTimeInterval(3600),
                                       isAllDay: false, isBlocker: false)
                nextEvent += 1
                events.append(ev)
                apply(Moves.afterNewEvent(ev, in: shot(), now: now(), gate: allowAll), day: day,
                      mustLeave: coveredBy(ev))
                triggered += 1
            case 1 where !ahead.isEmpty:

                let i = ahead[rnd.next(ahead.count)]
                slots[i].state = .running
                let over = slots[i].end.addingTimeInterval(Double(30 + 15 * rnd.next(6)) * 60)
                let reached = reachedBy(slots[i], newEnd: over)
                let r = Moves.afterOverrun(slotId: slots[i].meta.id, newEnd: over, in: shot(),
                                           now: now(), gate: allowAll)
                slots[i].end = over
                apply(r, day: day, mustLeave: reached)
                triggered += 1
            case 2:


                let from = clock.now.addingTimeInterval(86_400)
                let off = TimeWindow(start: from, end: from.addingTimeInterval(86_400))
                apply(Moves.afterDayOff(off, in: shot(), now: now()), day: day,
                      mustLeave: inside(off))
                let stillPinned = Set(tasks.filter { $0.pinnedStart != nil }.map(\.meta.id))
                for s in slots where !s.meta.deleted && s.state == .planned && s.end > now()
                    && !stillPinned.contains(s.taskId)
                    && s.start < off.end && off.start < s.end {
                    XCTFail("work stayed inside the day off on day \(day): \(s.start)")
                }
                triggered += 1
            default:
                questionsAsked += Moves.questions(shot(), now: now()).count
            }
            slowest = max(slowest, Date().timeIntervalSince(t0))



            let pinned = Set(tasks.filter { $0.pinnedStart != nil }.map(\.meta.id))
            let own = slots.filter { s in
                !s.meta.deleted && s.state == .planned && s.end > now()
                    && !pinned.contains(s.taskId)
            }
            let busy = events.filter { !($0.isAllDay && !$0.isBlocker) }
            for (a, first) in own.enumerated() {
                for other in own[(a + 1)...] where first.start < other.end && other.start < first.end {
                    XCTFail("two blocks of the app overlap on day \(day): \(first.start) \(other.start)")
                }
                for e in busy where first.start < e.end && e.start < first.end {
                    XCTFail("a block of the app lies in a busy block on day \(day): \(first.start)")
                }
            }

            for s in slots where !s.meta.deleted && s.state == .planned && s.end > now()
                && pinned.contains(s.taskId) {
                let start = tasks.first { $0.meta.id == s.taskId }?.pinnedStart
                XCTAssertEqual(s.start, start, "a pinned block left its time on day \(day)")
            }


            let dayEnd = now().addingTimeInterval(16 * 3600)
            for i in slots.indices where slots[i].state == .planned && slots[i].end <= dayEnd {
                let roll = rnd.next(10)
                if roll < 6 {
                    slots[i].state = .done
                    setStatus(slots[i].taskId, .done)
                } else if roll < 8 {
                    slots[i].state = .moved
                    setStatus(slots[i].taskId, .open)
                } else {
                    slots[i].state = .missed
                    setStatus(slots[i].taskId, .open)
                }
            }
            clock.advance(days: 1, in: Fx.berlin)
        }

        XCTAssertGreaterThan(triggered, 40, "the simulation hardly ever made the app react")
        XCTAssertGreaterThan(movedBlocks, 20, "almost nothing was moved: the engine is not tested here")
        XCTAssertGreaterThan(questionsAsked, 10, "the missed-slot question never came up")
        XCTAssertLessThan(slowest, 1.0, "one trigger took \(slowest) s, the limit is 1 s")
    }









    func test_A2_5_aPlannedSlotThatIsAlreadyOverDoesNotStopTheMove() {
        let s = snap([task(10)],
                     slots: [slot(49, task: 10, "2027-03-28 09:00", "2027-03-28 10:30"),
                             slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(r.proposed, [move(50, task: 10,
                                         from: window("2027-03-29 10:00", "2027-03-29 11:30"),
                                         to: window("2027-03-29 12:10", "2027-03-29 13:40"),
                                         reason: MoveReason.newEvent)])
        XCTAssertEqual(r.removed, [], "the released block was dropped instead of moved")
        XCTAssertEqual(r.warnings, [])
    }




    func test_A2_5_aRunningBlockStaysBusyAndTheOtherBlockIsPlannedAgain() {
        let s = snap([task(10)],
                     slots: [slot(49, task: 10, "2027-03-29 09:30", "2027-03-29 11:00", .running),
                             slot(51, task: 10, "2027-03-29 14:00", "2027-03-29 15:30")],
                     events: [event(1, "2027-03-29 14:00", "2027-03-29 15:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 14:00", "2027-03-29 15:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(r.proposed, [move(51, task: 10,
                                         from: window("2027-03-29 14:00", "2027-03-29 15:30"),
                                         to: window("2027-03-29 11:15", "2027-03-29 12:45"),
                                         reason: MoveReason.newEvent)])
        XCTAssertEqual(r.removed, [], "the released block was dropped instead of moved")
        XCTAssertEqual(r.warnings, [])
    }







    func test_A2_14_aDependentMoveIsProposedWhileItsDependencyIsOnlyProposed() {
        let waits = task(11, minutes: 60, dependsOn: [Fx.id(10)])
        let s = snap([task(10), waits],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 12:00", "2027-03-29 13:00")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])

        let mixed: MoveGate = { _, task, _ in task?.meta.id == Fx.id(11) }
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"), gate: mixed)
        XCTAssertEqual(r.automatic, [], "a move was carried out alone in front of its dependency")
        XCTAssertEqual(r.proposed, [move(50, task: 10,
                                         from: window("2027-03-29 10:00", "2027-03-29 11:30"),
                                         to: window("2027-03-29 12:10", "2027-03-29 13:40"),
                                         reason: MoveReason.newEvent),
                                    move(51, task: 11,
                                         from: window("2027-03-29 12:00", "2027-03-29 13:00"),
                                         to: window("2027-03-29 13:55", "2027-03-29 14:55"),
                                         reason: MoveReason.newEvent)])
        XCTAssertEqual(r.removed, [])
        XCTAssertEqual(r.warnings, [])
    }



    func test_A2_14_bothMovesRunAloneWhenTheGateAllowsBoth() {
        let waits = task(11, minutes: 60, dependsOn: [Fx.id(10)])
        let s = snap([task(10), waits],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 12:00", "2027-03-29 13:00")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"), gate: allowAll)
        XCTAssertEqual(r.proposed, [])
        XCTAssertEqual(r.automatic.map(\.slotId), [Fx.id(50), Fx.id(51)])
        XCTAssertEqual(r.warnings, [])
    }






    func test_A2_5_aDoneTaskWithAFutureBlockIsNotPlannedAgain() {
        let s = snap([task(10, status: .done)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"), gate: allowAll)
        XCTAssertEqual(r.proposed, [], "finished work is not planned again")
        XCTAssertEqual(r.automatic, [], "and it is not moved alone either")
        XCTAssertEqual(r.removed, [Fx.id(50)], "the block of the finished task has nowhere to go")
        XCTAssertEqual(r.warnings, [], "nothing looked for a place, so no place is missing")
    }



    func test_A2_5_aDroppedTaskDoesNotKeepTheTimeOfTheWorkThatIsPlannedAgain() {
        let s = snap([task(10), task(11, minutes: 45, status: .dropped)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 11:00", "2027-03-29 11:45")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(50)], "only the open work is planned again")
        XCTAssertEqual(r.removed, [Fx.id(51)], "the block of the dropped task is gone")
    }



    func test_A2_5_aDoneDependentIsNotDraggedAlong() {
        let s = snap([task(10), task(12, status: .done, dependsOn: [Fx.id(10)])],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(52, task: 12, "2027-03-29 16:00", "2027-03-29 17:30")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(50)], "only the work that gave way is moved")
        XCTAssertFalse(r.removed.contains(Fx.id(52)), "the block of the finished task keeps its place")
    }




    func test_A2_6_anOverrunThatOnlyReachesClosedWorkChangesNothing() {
        let s = snap([task(10), task(11, minutes: 60, status: .done)],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30", .running),
                             slot(51, task: 11, "2027-03-29 10:45", "2027-03-29 11:45")])
        let r = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 10:36"),
                                   in: s, now: Fx.at("2027-03-29 09:40"))
        XCTAssertEqual(r, .empty, "the block that is at risk belongs to work that is finished")
    }








    func test_A2_10_aReleasedBlockDoesNotCountAsAMoveOfItsOwnTask() {
        let s = snap([task(10), task(11)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(53, task: 10, "2027-03-29 17:00", "2027-03-29 18:30"),
                             slot(51, task: 11, "2027-03-29 11:00", "2027-03-29 12:30"),
                             slot(54, task: 11, "2027-03-28 09:00", "2027-03-28 10:30", .moved)],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        let byTask = Dictionary(r.proposed.map { ($0.taskId, $0) }, uniquingKeysWith: { a, _ in a })
        let moved = try? XCTUnwrap(byTask[Fx.id(11)]?.to.start)
        let giving = try? XCTUnwrap(byTask[Fx.id(10)]?.to.start)
        XCTAssertEqual(r.proposed.count, 2, "both tasks are planned again")
        XCTAssertNotNil(moved); XCTAssertNotNil(giving)
        if let moved, let giving {
            XCTAssertLessThan(moved, giving,
                              "the task with one real move comes before the one that only gave up two blocks")
        }
    }






    func test_A2_14_aDependentThePlannerPutsBackIsNotProposedAsAMove() {
        let s = snap([task(10), task(11, dependsOn: [Fx.id(10)])],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 13:55", "2027-03-29 15:25")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(50)],
                       "only the block the event lies on is moved")
        XCTAssertEqual(r.removed, [], "the dependent keeps its block")
        XCTAssertEqual(r.warnings, [])
    }




    func test_A2_14_aDependentInAClosedAreaKeepsItsBlockWithoutAWarning() {
        let s = snap([task(10), task(11, dependsOn: [Fx.id(10)], area: 3)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 16:00", "2027-03-29 17:30")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")],
                     areas: [Fx.area(), closedArea])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(50)])
        XCTAssertEqual(r.removed, [], "the block in the closed area is not taken away")
        XCTAssertEqual(r.warnings, [], "no place was missing: the work never had to leave")
    }









    func test_A2_5_anEventThatBecameABlockerIsBusyAlthoughTheSnapshotKnowsItsId() {
        var known = event(1, "2027-03-29 00:00", "2027-03-30 00:00")
        known.isAllDay = true
        var blocker = known
        blocker.isBlocker = true
        let s = snap([task(10)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")],
                     events: [known])
        let r = Moves.afterNewEvent(blocker, in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(50)], "the work has to leave the blocked day")
        let to = try? XCTUnwrap(r.proposed.first?.to.start)
        if let to {
            XCTAssertGreaterThanOrEqual(to, Fx.at("2027-03-30 00:00"),
                                        "the new place must not be inside the day that is now busy")
        }
    }






    func test_A2_9_theOldEndOfATaskWithTwoBlocksIsTheEndOfItsLastBlock() {
        let placed = snap([task(10, deadline: "2027-03-29 23:00", hard: true)],
                          slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:00"),
                                  slot(51, task: 10, "2027-03-29 14:00", "2027-03-29 14:30")])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: placed, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.tight.first?.oldEnd, Fx.at("2027-03-29 14:30"),
                       "the work ended with its second block, not with its first")
        XCTAssertEqual(r.automatic.map(\.slotId), [Fx.id(50)], "the two blocks become one again")

        let noPlace = snap([task(10, minutes: 20 * 60, deadline: "2027-03-29 23:00", hard: true)],
                           slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:00"),
                                   slot(51, task: 10, "2027-03-29 14:00", "2027-03-29 15:00")])
        let none = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                     in: noPlace, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(none.tight.first?.oldEnd, Fx.at("2027-03-29 15:00"))
        XCTAssertNil(none.tight.first?.newEnd)
    }







    func test_A2_7_aPassedSlotAndAMovedRoutineDoAsk() {
        var movedRoutine = slot(53, task: 13, "2027-03-29 08:00", "2027-03-29 09:00")
        movedRoutine.movedBy = .app
        let s = snap([task(14), task(13, kind: 4)],
                     slots: [movedRoutine, slot(54, task: 14, "2027-03-29 08:30", "2027-03-29 09:30")],
                     kinds: [Fx.kind(), routineKind])
        XCTAssertEqual(Moves.questions(s, now: Fx.at("2027-03-29 10:00")).map(\.slotId),
                       [Fx.id(53), Fx.id(54)],
                       "the moved routine and the plain slot that passed both ask")
        XCTAssertEqual(Moves.questions(s, now: Fx.at("2027-03-29 10:00"),
                                       alreadyAsked: [Fx.id(53)]).map(\.slotId), [Fx.id(54)],
                       "a slot that was asked once is never asked again (A2.7)")
    }












    func test_A2_14_aBlockThatKeepsItsPlaceIsNoFreeTimeForTheWorkThatGivesWay() {
        let s = snap([task(10), task(11, dependsOn: [Fx.id(10)], area: 3), task(12)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 14:30", "2027-03-29 16:00"),
                             slot(52, task: 12, "2027-03-29 11:00", "2027-03-29 12:00")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")],
                     areas: [Fx.area(), closedArea])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(Set((r.automatic + r.proposed).map(\.taskId)), [Fx.id(10), Fx.id(12)],
                       "both blocks under the event move")
        XCTAssertEqual(r.removed, [], "the block in the closed area keeps its place")
        for m in r.automatic + r.proposed {
            XCTAssertFalse(m.to.start < Fx.at("2027-03-29 16:00") && Fx.at("2027-03-29 14:30") < m.to.end,
                           "a move was planned on top of a block that keeps its place: \(m.to)")
        }
    }




    func test_A2_6_aBlockOnlyAtRiskIsNoFreeTimeForTheWorkThatGivesWay() {
        let s = snap([task(10), task(11, minutes: 60), task(12, minutes: 60, area: 3)],
                     slots: [slot(50, task: 10, "2027-03-29 08:00", "2027-03-29 09:30", .running),
                             slot(51, task: 11, "2027-03-29 09:35", "2027-03-29 10:35"),
                             slot(52, task: 12, "2027-03-29 11:00", "2027-03-29 12:00")],
                     areas: [Fx.area(), closedArea])
        let r = Moves.afterOverrun(slotId: Fx.id(50), newEnd: Fx.at("2027-03-29 10:55"),
                                   in: s, now: Fx.at("2027-03-29 09:40"), gate: allowAll)
        for m in r.automatic + r.proposed {
            XCTAssertFalse(m.to.start < Fx.at("2027-03-29 12:00") && Fx.at("2027-03-29 11:00") < m.to.end,
                           "a move was planned on top of a block that keeps its place: \(m.to)")
        }
    }










    func test_A2_14_aKeptBlockInFrontOfItsDependencyIsReportedAndNotSilent() {
        let s = snap([task(10),
                      task(11, deadline: "2027-03-30 12:00", hard: true,
                           dependsOn: [Fx.id(10)], area: 3)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-30 08:00", "2027-03-30 09:30")],
                     areas: [Fx.area(), closedArea])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        let newEndOfTen = (r.automatic + r.proposed).first { $0.taskId == Fx.id(10) }?.to.end
        XCTAssertNotNil(newEndOfTen, "the work inside the day off is planned again")
        if let newEndOfTen {
            XCTAssertGreaterThan(newEndOfTen, Fx.at("2027-03-30 08:00"),
                                 "the fixture only means something while the dependency lands "
                                 + "after the block its dependent keeps")
        }
        XCTAssertEqual(r.tight.map(\.taskId), [Fx.id(11)],
                       "the dependent cannot stay in front of its dependency and has no other "
                       + "place, so its hard deadline is out of reach (A2.9)")
        XCTAssertNil(r.tight.first?.newEnd, "no place was found for it at all")
        XCTAssertEqual(r.tight.first?.oldEnd, Fx.at("2027-03-30 09:30"))
        XCTAssertEqual(r.warnings.map(\.taskId), [Fx.id(11)],
                       "and Nutzer is told that the work has no place (A2.16: nothing vanishes "
                       + "in silence)")
    }















    func test_A2_14_theGapAKeptBlockNeedsIsTheOneItsDependencysKindWantsAfterIt() {
        let s = snap([task(10), task(11, dependsOn: [Fx.id(10)], area: 3)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 13:52", "2027-03-29 15:22")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")],
                     areas: [Fx.area(), closedArea])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual((r.automatic + r.proposed).first { $0.taskId == Fx.id(10) }?.to.end,
                       Fx.at("2027-03-29 13:40"),
                       "the work that gives way takes the time of a block that cannot stay: 13:52 "
                       + "leaves 12 minutes, less than the 15 the dependency's kind wants after it")
        XCTAssertEqual(r.removed, [Fx.id(51)],
                       "and the kept block itself is gone, which is true under both readings")
    }









    private var sportKind: Kind { Fx.kind(5, name: "sport") }
    private var sportIsAutomatic: MoveGate { { kind, _, _ in kind.kindId == Fx.id(5) } }

    func test_A2_14_anAutomaticMoveWaitsWhenItLandsOnTheOldPlaceOfAProposedOne() {
        let s = snap([task(10), task(11, dependsOn: [Fx.id(10)]), task(12, minutes: 60, kind: 5)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 15:40", "2027-03-29 17:10"),
                             slot(52, task: 12, "2027-03-29 11:00", "2027-03-29 12:00")],
                     events: [event(1, "2027-03-29 10:00", "2027-03-29 12:00")],
                     kinds: [Fx.kind(), sportKind])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:00", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 09:00"), gate: sportIsAutomatic)
        XCTAssertEqual(Set((r.automatic + r.proposed).map(\.taskId)),
                       [Fx.id(10), Fx.id(11), Fx.id(12)], "all three blocks move")
        for m in r.automatic {
            for waiting in r.proposed {
                XCTAssertFalse(waiting.from.start < m.to.end && m.to.start < waiting.from.end,
                               "the move of \(m.taskId) runs alone onto \(waiting.from), which the "
                               + "proposed move of \(waiting.taskId) has not left yet")
            }
        }
        XCTAssertEqual(r.proposed.map(\.taskId).sorted { $0.uuidString < $1.uuidString },
                       [Fx.id(10), Fx.id(11), Fx.id(12)],
                       "the sport block waits, although its own kind of move is automatic")
    }




    func test_A2_14_anAutomaticMoveThatLandsOnFreeTimeStillRunsAlone() {
        let s = snap([task(10), task(11, dependsOn: [Fx.id(10)]), task(12, minutes: 60, kind: 5)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 20:00", "2027-03-29 21:30"),
                             slot(52, task: 12, "2027-03-29 11:00", "2027-03-29 12:00")],
                     events: [event(1, "2027-03-29 10:00", "2027-03-29 12:00")],
                     kinds: [Fx.kind(), sportKind])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:00", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 09:00"), gate: sportIsAutomatic)
        XCTAssertEqual(r.automatic.map(\.taskId), [Fx.id(12)],
                       "nothing is in the way, so the sport block is moved alone")
        XCTAssertEqual(Set(r.proposed.map(\.taskId)), [Fx.id(10), Fx.id(11)])
    }










    func test_A2_8_aTasksOwnPastBlockIsNeverOfferedAsSomethingToMove() {
        let s = snap([task(10, deadline: "2027-03-29 11:00", hard: true)],
                     slots: [slot(49, task: 10, "2027-03-29 08:30", "2027-03-29 10:00"),
                             slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")],
                     events: [event(1, "2027-03-29 10:00", "2027-03-29 11:30")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:00", "2027-03-29 11:30"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(50)], "the block under the event moves")
        XCTAssertEqual(r.warnings.map(\.reason), [.deadlineUnreachable],
                       "90 minutes do not fit before 11:00 any more, so A2.8 reports it")
        XCTAssertFalse(r.warnings.contains { $0.moveCandidateSlotIds.contains(Fx.id(49)) },
                       "the task's own past block must never be offered as something to move")
    }








    func test_A2_5_aPinnedTaskThatIsDoneGetsNoClashWarningAndItsBlockIsGone() {
        let s = snap([task(10, pinned: "2027-03-29 10:00", status: .done)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(r.removed, [Fx.id(50)], "the block of finished work is gone, not moved")
        XCTAssertEqual(r.warnings, [], "no clash is reported about work Nutzer has finished")
        XCTAssertEqual(r.automatic + r.proposed, [], "closed work is never planned again")
    }





    func test_A2_5_aBlockOfADeletedTaskIsGoneAndItsTimeIsFree() {
        var ghost = task(11)
        ghost.meta.deleted = true
        let s = snap([task(10), ghost],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 11:00", "2027-03-29 12:30")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(r.removed, [Fx.id(51)], "the block of the deleted task is gone")
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(50)])
        XCTAssertEqual(r.proposed.first?.to, window("2027-03-29 12:10", "2027-03-29 13:40"),
                       "the dead block no longer blocks the time right after the event")
    }




    private func counter(_ n: Int, _ reason: String, streak: Int, automatic: Bool) -> AutonomyCounter {
        AutonomyCounter(meta: Fx.meta(n), moveKind: moveKind(reason), streak: streak,
                        automatic: automatic)
    }
    private func snapWithAutonomy(_ tasks: [TideTask], slots: [Slot], events: [ExternalEvent],
                                  autonomy: [AutonomyCounter]) -> Snapshot {
        var s = snap(tasks, slots: slots, events: events)
        s.autonomy = autonomy
        return s
    }




    func test_A0_2_theRealGateIsTheDefaultAndCarriesAnAutomaticKindOutAlone() {
        let s = snapWithAutonomy([task(10)],
                                 slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")],
                                 events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")],
                                 autonomy: [counter(60, MoveReason.newEvent, streak: 10,
                                                    automatic: true)])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(r.automatic.map(\.slotId), [Fx.id(50)], "the kind of move runs alone")
        XCTAssertEqual(r.proposed, [], "and nothing is asked")
    }



    func test_A0_3_aKindThatWasSwitchedOffAsksAgain() {
        let off = snapWithAutonomy([task(10)],
                                   slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")],
                                   events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")],
                                   autonomy: [counter(60, MoveReason.newEvent, streak: 0,
                                                      automatic: false)])
        XCTAssertEqual(Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                           in: off, now: Fx.at("2027-03-29 10:00")).proposed
                           .map(\.slotId),
                       [Fx.id(50)], "a kind that is switched off asks")

        let otherReason = snapWithAutonomy([task(10)],
                                           slots: [slot(50, task: 10, "2027-03-29 10:00",
                                                        "2027-03-29 11:30")],
                                           events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")],
                                           autonomy: [counter(60, MoveReason.overrun, streak: 10,
                                                              automatic: true)])
        XCTAssertEqual(Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                           in: otherReason, now: Fx.at("2027-03-29 10:00")).proposed
                           .map(\.slotId),
                       [Fx.id(50)], "the streak of the overrun says nothing about a new event")
    }





    func test_A0_4_everyAutomaticMoveIsInTheDoneAloneLogWithTimeItemAndReason() {
        let s = snapWithAutonomy([task(10)],
                                 slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")],
                                 events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")],
                                 autonomy: [counter(60, MoveReason.newEvent, streak: 10,
                                                    automatic: true)])
        let now = Fx.at("2027-03-29 10:00")
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"), in: s, now: now)
        let written = Moves.records(for: r, at: now, by: .device("iphone"), ids: [Fx.id(70)])
        XCTAssertEqual(written?.log.count, 1, "one entry per move the app made alone")
        XCTAssertEqual(written?.log.first?.time, now)
        XCTAssertEqual(written?.log.first?.itemRef, .record(Fx.id(50)), "the item is the slot")
        XCTAssertEqual(written?.log.first?.reason, MoveReason.newEvent)
        XCTAssertEqual(written?.log.first?.actor, .app)
        XCTAssertNil(written?.log.first?.reaction, "nobody was asked")
        XCTAssertEqual(written?.changes.map(\.op), [.move], "and the move is carried out")
        XCTAssertEqual(written?.changes.first?.target, .record(Fx.id(50)))
        XCTAssertEqual(written?.changes.first?.explicitFromNutzer, false,
                       "the app decided this, not Nutzer")
    }






    func test_A0_4_anAutomaticMoveGetsNoProposalAndAProposedMoveNoLogEntry() {
        let now = Fx.at("2027-03-29 10:00")
        let slots = [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")]
        let events = [event(1, "2027-03-29 10:30", "2027-03-29 12:00")]
        let automatic = snapWithAutonomy([task(10)], slots: slots, events: events,
                                         autonomy: [counter(60, MoveReason.newEvent, streak: 10,
                                                            automatic: true)])
        let alone = Moves.records(for: Moves.afterNewEvent(events[0], in: automatic, now: now),
                                  at: now, by: .device("iphone"), ids: [Fx.id(70)])
        XCTAssertEqual(alone?.proposals, [], "nothing asks, and nothing announces it")
        XCTAssertEqual(alone?.log.count, 1, "the log is where Nutzer finds it")

        let asking = snapWithAutonomy([task(10)], slots: slots, events: events, autonomy: [])
        let asked = Moves.records(for: Moves.afterNewEvent(events[0], in: asking, now: now),
                                  at: now, by: .device("iphone"), ids: [Fx.id(71)])
        XCTAssertEqual(asked?.log, [], "the app did nothing alone, so there is nothing to log")
        XCTAssertEqual(asked?.changes, [], "and nothing is carried out")
        XCTAssertEqual(asked?.proposals.count, 1)
        XCTAssertEqual(asked?.proposals.first?.moveKind, moveKind(MoveReason.newEvent),
                       "the answer raises or resets the streak of this kind of move (A0.2)")
        XCTAssertEqual(asked?.proposals.first?.status, .open)
        XCTAssertEqual(asked?.proposals.first?.createdBy, .app)
        XCTAssertEqual(asked?.proposals.first?.actions.map(\.op), [.move])
    }



    func test_A0_4_tooFewIdsWriteNothingAtAll() {
        let now = Fx.at("2027-03-29 10:00")
        let s = snap([task(10), task(11)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 11:30", "2027-03-29 13:00")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"), in: s, now: now)
        XCTAssertEqual(r.proposed.count, 2, "two blocks give way")
        XCTAssertNil(Moves.records(for: r, at: now, by: .device("iphone"), ids: [Fx.id(70)]),
                     "one id for two proposals writes nothing")
        XCTAssertEqual(Moves.records(for: r, at: now, by: .device("iphone"),
                                     ids: [Fx.id(70), Fx.id(71)])?.proposals.count, 2)
    }




    func test_A0_4_aMoveWithoutAKindStillLogsItsReason() {
        var noKind = task(10)
        noKind.kindId = nil
        let now = Fx.at("2027-03-29 08:00")
        let s = snap([noKind], slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30")])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"), in: s, now: now)
        XCTAssertEqual(r.automatic.map(\.slotId), [Fx.id(50)], "a day off asks nothing")
        XCTAssertNil(r.automatic.first?.moveKind, "no kind, so no streak to count")
        XCTAssertEqual(r.automatic.first?.reason, MoveReason.dayOff)
        let written = Moves.records(for: r, at: now, by: .device("iphone"), ids: [Fx.id(70)])
        XCTAssertEqual(written?.log.first?.reason, MoveReason.dayOff,
                       "the log says why, also without a kind of move")
    }









    func test_A2_14_aDependentWhoseDependencyLostItsPlaceIsToldAboutIt() {
        let s = snap([task(10, area: 3),
                      task(11, deadline: "2027-03-30 12:00", hard: true,
                           dependsOn: [Fx.id(10)], area: 3)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-30 08:00", "2027-03-30 09:30")],
                     areas: [Fx.area(), closedArea])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.removed, [Fx.id(50)], "the work inside the day off has no place and is gone")
        XCTAssertEqual(r.warnings.filter { $0.taskId == Fx.id(11) }.map(\.reason),
                       [.dependencyNotPlaced],
                       "the dependent waits for work that is no longer planned")
        XCTAssertEqual(r.automatic + r.proposed, [], "neither task has a new place")
    }







    func test_A2_14_theTwoWarningsOfOneDependentComeInTheOrderOfTheirReason() {
        let s = snap([task(10),
                      task(11, minutes: 60, pinned: "2027-03-29 20:30",
                           dependsOn: [Fx.id(10), Fx.id(12)]),
                      task(12, area: 3)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 20:30", "2027-03-29 21:30"),
                             slot(52, task: 12, "2027-03-29 12:00", "2027-03-29 13:00")],
                     areas: [Fx.area(), closedArea])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-29 20:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.warnings.filter { $0.taskId == Fx.id(11) }.map(\.reason),
                       [.dependencyLater, .dependencyNotPlaced],
                       "the pinned dependent hears about both of the prerequisites it waits for, "
                       + "in the order of the reason")
    }





    func test_A2_8_aStuckTaskKeepsTheListOfWhatNutzerCouldMove() {
        let s = snap([task(10, minutes: 20 * 60, deadline: "2027-03-29 23:00", hard: true),
                      task(12, minutes: 60)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:00"),
                             slot(51, task: 10, "2027-03-29 14:00", "2027-03-29 15:00"),
                             slot(52, task: 12, "2027-03-29 16:00", "2027-03-29 17:00")],
                     events: [event(1, "2027-03-29 10:30", "2027-03-29 12:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:30", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 09:00"))
        let own = r.warnings.filter { $0.taskId == Fx.id(10) }
        XCTAssertEqual(own.count, 1, "the work that finds no place is reported once")
        XCTAssertFalse(own.first?.moveCandidateSlotIds.isEmpty ?? true,
                       "A2.8 asks for the list of what Nutzer could move instead")
    }









    func test_A2_14_aMoveWaitsWhileSomethingThatDependsOnItWaits() {
        let s = snapWithAutonomy([task(10, kind: 5), task(11, minutes: 60, dependsOn: [Fx.id(10)])],
                                 slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                                         slot(51, task: 11, "2027-03-29 11:45", "2027-03-29 12:45")],
                                 events: [],
                                 autonomy: [AutonomyCounter(meta: Fx.meta(60),
                                                            moveKind: MoveKind(kindId: Fx.id(5),
                                                                               reason: MoveReason.newEvent),
                                                            streak: 10, automatic: true)])
        var withSport = s
        withSport.kinds = [Fx.kind(), sportKind]
        withSport.events.append(event(2, "2027-03-29 12:45", "2027-03-29 13:00"))
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:00", "2027-03-29 11:30"),
                                    in: withSport, now: Fx.at("2027-03-29 09:00"))
        XCTAssertEqual(Set((r.automatic + r.proposed).map(\.taskId)), [Fx.id(10), Fx.id(11)],
                       "both blocks move")
        XCTAssertTrue(r.automatic.isEmpty,
                      "the sport block waits as long as the work that depends on it waits")
        if let prerequisite = r.proposed.first(where: { $0.taskId == Fx.id(10) }),
           let dependent = r.proposed.first(where: { $0.taskId == Fx.id(11) }) {
            XCTAssertGreaterThanOrEqual(dependent.to.start, prerequisite.to.end,
                                        "and the new plan keeps the order (A2.14)")
        }
    }






    func test_A2_9_aPinnedTimeOfClosedWorkIsNoFixedPointInADayOff() {
        var closed = task(11, minutes: 120, pinned: "2027-03-29 13:00", status: .done)
        closed.deadline = nil
        let s = snap([task(10), closed],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 13:00", "2027-03-29 15:00")])
        let r = Moves.afterDayOff(window("2027-03-29 08:00", "2027-03-29 14:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.removed, [Fx.id(51)], "the dead block of finished work is gone")
        XCTAssertEqual(r.automatic.first?.to, window("2027-03-29 14:10", "2027-03-29 15:40"),
                       "and the open work starts right after the day off, not after the dead block")
        XCTAssertEqual(r.warnings, [], "no clash is reported about work Nutzer has finished")
    }








    func test_A0_4_aProposalCarriesTheRemovalOfTheBlocksThatMergeIntoIt() {
        let now = Fx.at("2027-03-29 09:00")
        let s = snap([task(10)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 10:45"),
                             slot(51, task: 10, "2027-03-29 14:00", "2027-03-29 14:45")],
                     events: [event(1, "2027-03-29 10:00", "2027-03-29 11:00")])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:00", "2027-03-29 11:00"), in: s, now: now)
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(50)], "the block under the event moves")
        XCTAssertEqual(r.proposed.first?.alsoRemoves, [Fx.id(51)],
                       "and the second block goes away with it")
        let written = Moves.records(for: r, at: now, by: .device("iphone"),
                                    ids: [Fx.id(70), Fx.id(71)])
        XCTAssertEqual(written?.changes, [], "nothing is carried out before Nutzer answers")
        XCTAssertEqual(written?.proposals.first?.actions.map(\.op), [.move, .delete],
                       "the one proposal moves the first block and takes the second away")
        XCTAssertEqual(written?.proposals.first?.actions.map(\.target),
                       [.record(Fx.id(50)), .record(Fx.id(51))])
    }





    func test_A0_4_everyBlockTheAppTakesAwayAloneIsCarriedOutAndLogged() {
        let now = Fx.at("2027-03-29 08:00")
        let s = snap([task(10)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:00"),
                             slot(51, task: 10, "2027-03-29 14:00", "2027-03-29 14:30")])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"), in: s, now: now)
        XCTAssertEqual(r.automatic.map(\.slotId), [Fx.id(50)])
        XCTAssertEqual(r.removed, [Fx.id(51)])
        let needed = Moves.recordsNeeded(for: r)
        let written = Moves.records(for: r, at: now, by: .device("iphone"),
                                    ids: (0..<needed).map { Fx.id(70 + $0) })
        XCTAssertEqual(written?.changes.map(\.op), [.delete, .move],
                       "the move and the removal are both carried out, the time free first")
        XCTAssertEqual(written?.log.count, written?.changes.count,
                       "one entry per action the app took alone (A0.4)")
        XCTAssertEqual(written?.log.map(\.itemRef), [.record(Fx.id(51)), .record(Fx.id(50))])
        XCTAssertEqual(written?.log.first?.reason, MoveReason.dayOff)
        XCTAssertEqual(written?.log.first?.action, .delete)
    }





    func test_A2_16_aFreedBlockIsTakenAwayBeforeTheMoveThatLandsOnItsTime() {
        let now = Fx.at("2027-03-29 09:00")
        var s = snap([task(11, area: 3), task(12, minutes: 30, kind: 5)],
                     slots: [slot(51, task: 11, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(52, task: 12, "2027-03-29 11:15", "2027-03-29 11:45")],
                     events: [event(1, "2027-03-29 11:00", "2027-03-29 12:00")],
                     areas: [Fx.area(), closedArea], kinds: [Fx.kind(), sportKind])
        s.autonomy = [AutonomyCounter(meta: Fx.meta(60),
                                      moveKind: MoveKind(kindId: Fx.id(5), reason: MoveReason.newEvent),
                                      streak: 10, automatic: true)]
        let r = Moves.afterNewEvent(event(1, "2027-03-29 11:00", "2027-03-29 12:00"), in: s, now: now)
        XCTAssertEqual(r.removed, [Fx.id(51)], "the block in the closed area has to leave and is gone")
        XCTAssertEqual(r.automatic.map(\.slotId), [Fx.id(52)], "the sport block moves alone")
        let needed = Moves.recordsNeeded(for: r)
        let written = Moves.records(for: r, at: now, by: .device("iphone"),
                                    ids: (0..<needed).map { Fx.id(70 + $0) })
        let ops = written?.changes.map { ($0.op, $0.target) } ?? []
        let removeIndex = ops.firstIndex { $0.0 == .delete && $0.1 == .record(Fx.id(51)) }
        let moveIndex = ops.firstIndex { $0.0 == .move && $0.1 == .record(Fx.id(52)) }
        XCTAssertNotNil(removeIndex, "the freed block is really taken away")
        XCTAssertNotNil(moveIndex)
        if let removeIndex, let moveIndex {
            XCTAssertLessThan(removeIndex, moveIndex,
                              "the time is free before anything is planned into it")
        }
    }







    func test_A2_14_aDependentsOldBlockDoesNotPushItsPrerequisiteOut() {
        let s = snap([task(10),
                      task(11, deadline: "2027-03-30 12:00", hard: true, dependsOn: [Fx.id(10)])],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-30 07:10", "2027-03-30 08:40")],
                     events: [event(2, "2027-03-30 08:55", "2027-05-01 00:00")])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual((r.automatic + r.proposed).map(\.taskId), [Fx.id(10)],
                       "the work inside the day off takes the free place of the next morning")
        XCTAssertEqual((r.automatic + r.proposed).first?.to,
                       window("2027-03-30 07:10", "2027-03-30 08:40"))
        XCTAssertEqual(r.removed, [Fx.id(51)],
                       "its dependent cannot keep a place in front of it, so that block is gone")
        XCTAssertEqual(r.tight.map(\.taskId), [Fx.id(11)],
                       "and the hard deadline it can no longer reach is reported (A2.9)")
    }





    func test_A2_14_aChainOfDependentsIsToldDownToTheLastOne() {
        let s = snap([task(10),
                      task(11, dependsOn: [Fx.id(10)], area: 3),
                      task(12, deadline: "2027-03-30 12:00", hard: true, dependsOn: [Fx.id(11)])],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-30 08:00", "2027-03-30 09:30"),
                             slot(52, task: 12, "2027-03-30 09:45", "2027-03-30 11:15")],
                     areas: [Fx.area(), closedArea])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-30 00:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertTrue(r.removed.contains(Fx.id(51)),
                      "the block in the closed area cannot stay in front of the work it waits for")
        XCTAssertFalse(r.warnings.filter { $0.taskId == Fx.id(12) }.isEmpty,
                       "and the last one of the chain is told that it waits for work with no place")
    }








    func test_A2_2_anAutomaticMoveWaitsWhenItLandsInsideTheBufferOfAHeldBlock() {
        var s = snap([task(10), task(11, dependsOn: [Fx.id(10)]),
                      task(12, minutes: 60, kind: 5, important: true)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 13:15", "2027-03-29 14:45"),
                             slot(52, task: 12, "2027-03-29 10:00", "2027-03-29 11:00")],
                     events: [event(1, "2027-03-29 10:00", "2027-03-29 12:00")],
                     kinds: [Fx.kind(), sportKind])
        s.autonomy = [AutonomyCounter(meta: Fx.meta(60),
                                      moveKind: MoveKind(kindId: Fx.id(5), reason: MoveReason.newEvent),
                                      streak: 10, automatic: true)]
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:00", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 09:00"))
        XCTAssertEqual(Set((r.automatic + r.proposed).map(\.taskId)),
                       [Fx.id(10), Fx.id(11), Fx.id(12)], "all three blocks move")
        XCTAssertTrue(r.automatic.isEmpty,
                      "the sport block ends 5 minutes before a block that waits for Nutzer, so it "
                      + "waits with it")
    }











    func test_A2_9_aPinnedDependentIsReportedWhenItsPrerequisiteIsPlannedAfterIt() {
        let s = snap([task(10), task(11, minutes: 60, pinned: "2027-03-29 20:30",
                                     dependsOn: [Fx.id(10)])],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 20:30", "2027-03-29 21:30")])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-29 20:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.automatic, [move(50, task: 10,
                                          from: window("2027-03-29 10:00", "2027-03-29 11:30"),
                                          to: window("2027-03-30 07:10", "2027-03-30 08:40"),
                                          reason: MoveReason.dayOff)],
                       "the work the day off hits still gets its new place")
        XCTAssertEqual(r.proposed, [])
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .dependencyLater, taskId: Fx.id(11),
                                                moveCandidateSlotIds: [Fx.id(50)])],
                       "the pinned dependent now lies before the work it waits for, and that is "
                       + "reported")
    }




    func test_A2_9_aPinnedDependentStaysSilentWhileItsPrerequisiteEndsBeforeIt() {
        let s = snap([task(10, minutes: 60), task(11, minutes: 60, pinned: "2027-03-29 20:30",
                                                 dependsOn: [Fx.id(10)])],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:00"),
                             slot(51, task: 11, "2027-03-29 20:30", "2027-03-29 21:30")])
        let r = Moves.afterDayOff(window("2027-03-29 09:00", "2027-03-29 12:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.automatic.map(\.slotId), [Fx.id(50)])
        XCTAssertEqual(r.automatic.first?.to, window("2027-03-29 12:10", "2027-03-29 13:10"),
                       "the new place is still before the pinned block")
        XCTAssertEqual(r.warnings, [])
    }









    func test_A2_14_aDependentsBlockIsNotDeletedWhileItsPrerequisiteOnlyAsks() {
        let s = snap([task(10), task(11, dependsOn: [Fx.id(10)], area: 3)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 11:45", "2027-03-29 13:15")],
                     events: [event(1, "2027-03-29 10:00", "2027-03-29 11:30")],
                     areas: [Fx.area(), closedArea])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:00", "2027-03-29 11:30"),
                                    in: s, now: Fx.at("2027-03-29 09:00"))
        XCTAssertEqual(r.automatic, [], "nothing runs alone: there is no counter at all")
        XCTAssertEqual(r.proposed.map(\.slotId), [Fx.id(50)])
        XCTAssertEqual(r.removed, [Fx.id(51)], "the dependent's block cannot stay once the move is in")
        XCTAssertEqual(r.proposed.first?.alsoRemoves, [Fx.id(51)],
                       "and it goes away **with** the move, when Nutzer says yes")
        let written = Moves.records(for: r, at: Fx.at("2027-03-29 09:00"), by: .device("iphone"),
                                    ids: (70...79).map(Fx.id))
        XCTAssertEqual(written?.changes, [], "while the question is open the app changes nothing")
        XCTAssertEqual(written?.proposals.count, 1)
    }





    func test_A2_14_aPinnedDependentIsToldWhenItsPrerequisiteLosesItsPlaceAltogether() {
        let s = snap([task(10, area: 3), task(11, minutes: 60, pinned: "2027-03-29 20:30",
                                              dependsOn: [Fx.id(10)])],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 20:30", "2027-03-29 21:30")],
                     areas: [Fx.area(), closedArea])
        let r = Moves.afterDayOff(window("2027-03-29 00:00", "2027-03-29 20:00"),
                                  in: s, now: Fx.at("2027-03-29 08:00"))
        XCTAssertEqual(r.removed, [Fx.id(50)], "the work in the closed area finds no new place")
        XCTAssertEqual(r.warnings, [PlanWarning(reason: .noPlaceFound, taskId: Fx.id(10),
                                                moveCandidateSlotIds: []),
                                    PlanWarning(reason: .dependencyNotPlaced, taskId: Fx.id(11),
                                                moveCandidateSlotIds: [])],
                       "the pinned dependent waits for work that has no place at all")
    }








    func test_A2_2_anAutomaticMoveWaitsForTheBlockAProposalStillHolds() {
        let s = snap([task(10), task(11, minutes: 135, dependsOn: [Fx.id(10)], area: 3),
                      task(12, minutes: 60, kind: 5)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 11:45", "2027-03-29 14:00"),
                             slot(52, task: 12, "2027-03-29 10:00", "2027-03-29 11:00")],
                     events: [event(1, "2027-03-29 10:00", "2027-03-29 11:30")],
                     areas: [Fx.area(), closedArea], kinds: [Fx.kind(), sportKind])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:00", "2027-03-29 11:30"),
                                    in: s, now: Fx.at("2027-03-29 09:00"), gate: sportIsAutomatic)
        XCTAssertEqual(r.proposed.first?.alsoRemoves, [Fx.id(51)],
                       "the dependent's block goes away with the move that pushes it out")


        let held = window("2027-03-29 11:45", "2027-03-29 14:00")
        for move in r.automatic {
            XCTAssertFalse(move.to.start < held.end && held.start < move.to.end,
                           "an automatic move lies on a block that waits for Nutzer's answer")
        }
    }







    func test_A2_14_aForcedRemovalRidesWithTheCauseThatIsCarriedOut() {
        let s = snap([task(10), task(11, minutes: 30, dependsOn: [Fx.id(10), Fx.id(12)], area: 3),
                      task(12, minutes: 60, kind: 5)],
                     slots: [slot(50, task: 10, "2027-03-29 10:00", "2027-03-29 11:30"),
                             slot(51, task: 11, "2027-03-29 12:30", "2027-03-29 13:00"),
                             slot(52, task: 12, "2027-03-29 10:30", "2027-03-29 11:30")],
                     events: [event(1, "2027-03-29 10:00", "2027-03-29 12:00")],
                     areas: [Fx.area(), closedArea], kinds: [Fx.kind(), sportKind])
        let r = Moves.afterNewEvent(event(1, "2027-03-29 10:00", "2027-03-29 12:00"),
                                    in: s, now: Fx.at("2027-03-29 09:00"), gate: sportIsAutomatic)
        XCTAssertEqual(r.removed, [Fx.id(51)])
        XCTAssertEqual(r.automatic.first(where: { $0.taskId == Fx.id(12) })?.alsoRemoves,
                       [Fx.id(51)],
                       "the block goes away with the move that is carried out, not with the one "
                       + "that only asks")
    }














    func test_aTaskThatMayKeepNothingDoesNotGoOnBlockingTheWorkItWaitsFor() throws {
        var plain = Fx.kind(5, name: "ohne Puffer")
        plain.learned = .start(forDurationMin: 60)
        XCTAssertTrue(plain.learned.isUnmeasured, "the fixture needs a kind with no buffers at all")

        let x = task(10, minutes: 30, kind: 5, important: true, area: 1)
        let a = task(11, minutes: 60, deadline: "2027-03-29 11:30", hard: true, kind: 5, area: 1)
        let c = task(12, minutes: 60, kind: 5, dependsOn: [Fx.id(10)], area: 3)
        let b = task(13, minutes: 60, kind: 5, dependsOn: [Fx.id(11)], area: 3)

        let snapshot = snap([x, a, c, b],
                            slots: [slot(100, task: 10, "2027-03-29 08:00", "2027-03-29 08:30"),
                                    slot(101, task: 11, "2027-03-29 08:30", "2027-03-29 09:30"),
                                    slot(102, task: 12, "2027-03-29 09:30", "2027-03-29 10:30"),
                                    slot(103, task: 13, "2027-03-29 10:30", "2027-03-29 11:30")],
                            events: [event(1, "2027-03-29 08:00", "2027-03-29 08:35")],
                            areas: [Fx.area(), closedArea], kinds: [plain])

        let result = Moves.afterNewEvent(snapshot.events[0], in: snapshot,
                                         now: Fx.at("2027-03-29 08:00"))

        let moveOfA = try XCTUnwrap((result.automatic + result.proposed).first { $0.taskId == Fx.id(11) },
                                    "the event lies on A, so A goes somewhere: \(result)")
        XCTAssertLessThanOrEqual(moveOfA.to.end, Fx.at("2027-03-29 11:30"),
                                 "A reaches its hard deadline in the time the follower gives up: \(result)")
        XCTAssertFalse(result.warnings.contains { $0.reason == .deadlineUnreachable
                                                  && $0.taskId == Fx.id(11) },
                       "nothing may warn about a deadline the plan can reach: \(result.warnings)")
    }







    func test_A2_8_aSlotThatHasAlreadyEndedIsNoMoveCandidate() throws {
        var trailing = Fx.kind(6, name: "Nacharbeit")
        trailing.learned = LearnedKindParams(durationMean: 60, durationSpread: 5, bufferBeforeMin: 0,
                                             bufferAfterMin: 30, prepMin: 0, maxBlockMin: 120)
        var plain = Fx.kind(5, name: "ohne Puffer")
        plain.learned = .start(forDurationMin: 100)

        let past = task(20, minutes: 60, kind: 6, area: 1)
        let urgent = task(21, minutes: 100, deadline: "2027-03-29 10:45", hard: true,
                          status: .open, kind: 5, important: true, area: 1)

        let snapshot = snap([past, urgent],
                            slots: [slot(210, task: 20, "2027-03-29 07:45", "2027-03-29 08:45")],
                            areas: [Fx.area()], kinds: [plain, trailing])

        let result = Planner.plan(snapshot, now: Fx.at("2027-03-29 09:00"))


        let warning = try XCTUnwrap(result.warnings.first { $0.taskId == Fx.id(21) },
                                    "the task cannot reach its hard deadline, so A2.8 warns about "
                                    + "it: \(result.warnings)")
        XCTAssertFalse(warning.moveCandidateSlotIds.contains(Fx.id(210)),
                       "a slot that ended at 08:45 is not something Nutzer can move at 09:00: "
                       + "\(warning)")
    }




    private func blocker(_ n: Int, _ a: String, _ b: String) -> ExternalEvent {
        ExternalEvent(ekEventId: "ek-\(n)", calendarId: "cal-uni", title: "b\(n)",
                      start: Fx.at(a), end: Fx.at(b), isAllDay: false, isBlocker: true)
    }




    private func applying(_ result: MoveResult, to snapshot: Snapshot, accepted: Bool) -> Snapshot {
        var out = snapshot
        let waiting = Set(result.proposed.flatMap { $0.alsoRemoves } + result.proposed.map(\.slotId))
        let moves = accepted ? result.automatic + result.proposed : result.automatic
        let byId = Dictionary(moves.map { ($0.slotId, $0) }, uniquingKeysWith: { a, _ in a })
        let gone = Set(result.removed.filter { accepted || !waiting.contains($0) })
        out.slots = snapshot.slots.compactMap { slot in
            if gone.contains(slot.meta.id) { return nil }
            guard let move = byId[slot.meta.id] else { return slot }
            var moved = slot
            moved.start = move.to.start
            moved.end = move.to.end
            return moved
        }
        return out
    }



    private func firstOverlap(in snapshot: Snapshot) -> (Slot, Slot)? {
        let blocks = snapshot.slots
            .filter { !$0.meta.deleted && ($0.state == .planned || $0.state == .running) }
            .sorted { $0.start < $1.start }
        for i in blocks.indices {
            for j in blocks.index(after: i)..<blocks.endIndex {
                guard blocks[j].start < blocks[i].end else { break }
                if blocks[i].taskId != blocks[j].taskId { return (blocks[i], blocks[j]) }
            }
        }
        return nil
    }



    private var plainKind: Kind {
        var plain = Fx.kind(5, name: "ohne Puffer")
        plain.learned = .start(forDurationMin: 60)
        return plain
    }











    func test_aTaskThatKeepsItsBlockAgainIsNotPlannedOverSilently() throws {
        XCTAssertTrue(plainKind.learned.isUnmeasured, "the fixture needs a kind with no buffers")

        let z = task(10, minutes: 30, deadline: "2027-03-29 11:00", hard: true, kind: 5,
                     important: true, area: 1)
        let x = task(11, minutes: 30, deadline: "2027-03-29 12:00", hard: true, kind: 5,
                     important: true, area: 1)
        let y = task(12, minutes: 60, kind: 5, area: 1)
        let f = task(13, minutes: 30, kind: 5, dependsOn: [Fx.id(10)], area: 3)
        let e = task(14, minutes: 30, kind: 5, dependsOn: [Fx.id(11)], area: 3)
        let b = task(15, minutes: 60, kind: 5, dependsOn: [Fx.id(11)], area: 3)

        let snapshot = snap([z, x, y, f, e, b],
                            slots: [slot(100, task: 10, "2027-03-29 08:00", "2027-03-29 08:30"),
                                    slot(101, task: 11, "2027-03-29 08:30", "2027-03-29 09:00"),
                                    slot(102, task: 12, "2027-03-29 09:00", "2027-03-29 10:00"),
                                    slot(103, task: 13, "2027-03-29 10:30", "2027-03-29 11:00"),
                                    slot(104, task: 14, "2027-03-29 11:00", "2027-03-29 11:30"),
                                    slot(105, task: 15, "2027-03-29 11:30", "2027-03-29 12:30")],
                            areas: [Fx.area(), closedArea], kinds: [plainKind])
        XCTAssertNil(firstOverlap(in: snapshot), "the fixture itself must be free of overlaps")

        let result = Moves.afterDayOff(window("2027-03-29 08:00", "2027-03-29 10:00"),
                                       in: snapshot, now: Fx.at("2027-03-29 08:00"))

        for accepted in [false, true] {
            let world = applying(result, to: snapshot, accepted: accepted)
            if let (first, second) = firstOverlap(in: world) {
                XCTFail("two blocks of the app on the same time (accepted: \(accepted)): "
                        + "\(first.start)-\(first.end) and \(second.start)-\(second.end); "
                        + "result: \(result)")
            }
        }
    }











    func test_aStuckTaskDoesNotHoldABlockBusyThatTheSameResultDeletes() throws {
        XCTAssertTrue(plainKind.learned.isUnmeasured, "the fixture needs a kind with no buffers")

        let x = task(10, minutes: 30, kind: 5, important: true, area: 1)
        let a = task(11, minutes: 60, deadline: "2027-03-29 11:30", hard: true, kind: 5, area: 1)
        let c = task(12, minutes: 60, kind: 5, dependsOn: [Fx.id(10)], area: 3)
        let b = task(13, minutes: 60, kind: 5, dependsOn: [Fx.id(11)], area: 3)

        let snapshot = snap([x, a, c, b],
                            slots: [slot(100, task: 10, "2027-03-29 08:00", "2027-03-29 08:30"),
                                    slot(101, task: 11, "2027-03-29 08:30", "2027-03-29 09:30"),
                                    slot(102, task: 12, "2027-03-29 09:30", "2027-03-29 10:30"),
                                    slot(103, task: 13, "2027-03-29 10:30", "2027-03-29 11:30"),
                                    slot(104, task: 13, "2027-03-29 14:00", "2027-03-29 15:00")],
                            events: [event(1, "2027-03-29 08:00", "2027-03-29 08:35")],
                            areas: [Fx.area(), closedArea], kinds: [plainKind])

        let result = Moves.afterNewEvent(snapshot.events[0], in: snapshot,
                                         now: Fx.at("2027-03-29 08:00"))

        let moveOfA = try XCTUnwrap((result.automatic + result.proposed).first { $0.taskId == Fx.id(11) },
                                    "the event lies on A, so A goes somewhere: \(result)")
        XCTAssertLessThanOrEqual(moveOfA.to.end, Fx.at("2027-03-29 11:30"),
                                 "A reaches its hard deadline in the time B's earlier block gives "
                                 + "up: \(result)")
        XCTAssertFalse(result.warnings.contains { $0.reason == .deadlineUnreachable
                                                  && $0.taskId == Fx.id(11) },
                       "nothing may warn about a deadline the plan can reach: \(result.warnings)")
        XCTAssertTrue(result.removed.contains(Fx.id(103)) || moveOfA.alsoRemoves.contains(Fx.id(103))
                      || (result.automatic + result.proposed)
                          .contains { $0.alsoRemoves.contains(Fx.id(103)) },
                      "B's earlier block is the time A takes, so it is handed back: \(result)")
        XCTAssertFalse(result.removed.contains(Fx.id(104)),
                       "B's later block is untouched by all of this: \(result)")
    }












    func test_aFreedBlockMakesTheWarningOfAStuckTaskStale() throws {
        XCTAssertTrue(plainKind.learned.isUnmeasured, "the fixture needs a kind with no buffers")

        let x = task(10, minutes: 30, deadline: "2027-03-29 11:00", hard: true, kind: 5,
                     important: true, area: 1)
        let a = task(11, minutes: 60, deadline: "2027-03-29 11:30", hard: true, kind: 5,
                     important: true, area: 1)
        let c = task(12, minutes: 60, kind: 5, dependsOn: [Fx.id(10)], area: 3)
        let b = task(13, minutes: 60, kind: 5, dependsOn: [Fx.id(11)], area: 3)
        let s = task(14, minutes: 60, deadline: "2027-03-29 12:30", hard: true, kind: 5,
                     dependsOn: [Fx.id(10)], area: 1)

        let arriving = event(1, "2027-03-29 08:00", "2027-03-29 08:35")
        let snapshot = snap([x, a, c, b, s],
                            slots: [slot(100, task: 10, "2027-03-29 08:00", "2027-03-29 08:30"),
                                    slot(101, task: 11, "2027-03-29 08:30", "2027-03-29 09:30"),
                                    slot(102, task: 12, "2027-03-29 09:30", "2027-03-29 10:30"),
                                    slot(103, task: 13, "2027-03-29 10:30", "2027-03-29 11:30"),
                                    slot(104, task: 14, "2027-03-29 11:30", "2027-03-29 12:30")],
                            events: [arriving,
                                     blocker(2, "2027-03-29 12:30", "2027-05-01 00:00")],
                            areas: [Fx.area(), closedArea], kinds: [plainKind])

        let result = Moves.afterNewEvent(arriving, in: snapshot, now: Fx.at("2027-03-29 08:00"))





        let removed = Set(result.removed)
        for warning in result.warnings {
            let named = Set(warning.moveCandidateSlotIds).intersection(removed)
            XCTAssertTrue(named.isEmpty,
                          "A2.8 offers Nutzer a slot this very result deletes: \(warning), "
                          + "removed: \(result.removed)")
        }
        let movedS = (result.automatic + result.proposed).first { $0.taskId == Fx.id(14) }
        if movedS == nil {
            XCTAssertFalse(result.warnings.contains { $0.taskId == Fx.id(14)
                                                      && $0.reason == .noPlaceFound },
                           "S never moved and reaches its deadline where it sits, so there is no "
                           + "place it failed to find: \(result.warnings)")
        }
    }












    func test_aFollowerThatKeepsItsPlaceIsNotToldItFoundNone() throws {
        XCTAssertTrue(plainKind.learned.isUnmeasured, "the fixture needs a kind with no buffers")

        let x = task(10, minutes: 30, deadline: "2027-03-29 11:00", hard: true, kind: 5,
                     important: true, area: 1)
        let a = task(11, minutes: 60, deadline: "2027-03-29 11:30", hard: true, kind: 5,
                     important: true, area: 1)
        let s = task(12, minutes: 60, deadline: "2027-03-29 12:30", hard: true, kind: 5,
                     dependsOn: [Fx.id(10)], area: 1)

        let arriving = event(1, "2027-03-29 08:00", "2027-03-29 08:35")
        let snapshot = snap([x, a, s],
                            slots: [slot(100, task: 10, "2027-03-29 08:00", "2027-03-29 08:30"),
                                    slot(101, task: 11, "2027-03-29 08:30", "2027-03-29 09:30"),
                                    slot(102, task: 12, "2027-03-29 11:30", "2027-03-29 12:30")],
                            events: [arriving,
                                     blocker(2, "2027-03-29 09:30", "2027-03-29 11:30"),
                                     blocker(3, "2027-03-29 12:30", "2027-05-01 00:00")],
                            areas: [Fx.area()], kinds: [plainKind])

        let result = Moves.afterNewEvent(arriving, in: snapshot, now: Fx.at("2027-03-29 08:00"))

        XCTAssertNil((result.automatic + result.proposed).first { $0.taskId == Fx.id(12) },
                     "S is not moved by this trigger: \(result)")
        XCTAssertFalse(result.removed.contains(Fx.id(102)),
                       "S keeps the block it has: \(result)")
        XCTAssertFalse(result.warnings.contains { $0.taskId == Fx.id(12)
                                                  && $0.reason == .noPlaceFound },
                       "S sits exactly where Nutzer left it, after X and inside its hard deadline, "
                       + "so there is no place it failed to find: \(result.warnings)")
    }









    func test_aFollowerIsNotToldItsDependencyIsUnplannedWhenALaterPassPlansIt() throws {
        XCTAssertTrue(plainKind.learned.isUnmeasured, "the fixture needs a kind with no buffers")

        let x = task(10, minutes: 30, deadline: "2027-03-29 10:30", hard: true, kind: 5,
                     important: true, area: 1)
        let a = task(11, minutes: 60, deadline: "2027-03-29 12:15", hard: true, kind: 5,
                     important: true, area: 1)
        let d = task(12, minutes: 30, kind: 5, area: 1)
        let c = task(13, minutes: 60, kind: 5, dependsOn: [Fx.id(10)], area: 3)
        let b = task(14, minutes: 90, kind: 5, dependsOn: [Fx.id(11)], area: 3)
        let s = task(15, minutes: 60, kind: 5, dependsOn: [Fx.id(12)], area: 1)

        let arriving = event(1, "2027-03-29 08:00", "2027-03-29 09:35")
        let snapshot = snap([x, a, d, c, b, s],
                            slots: [slot(100, task: 10, "2027-03-29 08:00", "2027-03-29 08:30"),
                                    slot(101, task: 11, "2027-03-29 08:30", "2027-03-29 09:30"),
                                    slot(105, task: 12, "2027-03-29 09:30", "2027-03-29 10:00"),
                                    slot(102, task: 13, "2027-03-29 10:15", "2027-03-29 11:15"),
                                    slot(103, task: 14, "2027-03-29 11:15", "2027-03-29 12:45"),
                                    slot(104, task: 15, "2027-03-29 12:45", "2027-03-29 13:45")],
                            events: [arriving,
                                     blocker(2, "2027-03-29 13:45", "2027-05-01 00:00")],
                            areas: [Fx.area(), closedArea], kinds: [plainKind])

        let result = Moves.afterNewEvent(arriving, in: snapshot, now: Fx.at("2027-03-29 08:00"))



        let dMove = (result.automatic + result.proposed).first { $0.taskId == Fx.id(12) }
        XCTAssertEqual(dMove?.to, window("2027-03-29 12:15", "2027-03-29 12:45"),
                       "a later pass finds D the free half hour in front of S: \(result)")
        XCTAssertFalse(result.removed.contains(Fx.id(104)),
                       "S keeps the block it has: \(result)")
        XCTAssertFalse(result.warnings.contains { $0.taskId == Fx.id(15)
                                                  && $0.reason == .dependencyNotPlaced },
                       "D is planned before S in the plan that is handed out, so S is not waiting "
                       + "for unplanned work: \(result.warnings)")
    }









    func test_anA2_8ListNeverOffersABlockThisResultDeletesForCertain() throws {
        var buffered = Fx.kind(6, name: "mit Vorlauf")
        buffered.learned = LearnedKindParams(durationMean: 60, durationSpread: 0,
                                             bufferBeforeMin: 60, bufferAfterMin: 0,
                                             prepMin: 0, maxBlockMin: 60)

        let r = task(9, minutes: 30, kind: 5, area: 1)
        let x = task(10, minutes: 60, deadline: "2027-03-29 12:00", hard: true, kind: 5,
                     important: true, area: 1)
        let a = task(11, minutes: 60, deadline: "2027-03-29 13:00", hard: true, kind: 5,
                     important: true, area: 1)
        let sTask = task(14, minutes: 60, deadline: "2027-03-29 14:00", hard: true, kind: 6,
                         area: 1)
        let c = task(12, minutes: 60, kind: 5, dependsOn: [Fx.id(10)], area: 3)
        let b = task(13, minutes: 60, kind: 5, dependsOn: [Fx.id(11)], area: 3)

        let snapshot = snap([r, x, a, sTask, c, b],
                            slots: [slot(99, task: 9, "2027-03-29 07:30", "2027-03-29 08:00", .running),
                                    slot(100, task: 10, "2027-03-29 08:00", "2027-03-29 09:00"),
                                    slot(101, task: 11, "2027-03-29 09:00", "2027-03-29 10:00"),
                                    slot(104, task: 14, "2027-03-29 10:00", "2027-03-29 11:00"),
                                    slot(102, task: 12, "2027-03-29 11:00", "2027-03-29 12:00"),
                                    slot(103, task: 13, "2027-03-29 12:00", "2027-03-29 13:00")],
                            events: [blocker(2, "2027-03-29 14:00", "2027-05-01 00:00")],
                            areas: [Fx.area(), closedArea], kinds: [plainKind, buffered])

        let result = Moves.afterOverrun(slotId: Fx.id(99), newEnd: Fx.at("2027-03-29 09:05"),
                                        in: snapshot, now: Fx.at("2027-03-29 07:45"),
                                        gate: allowAll)




        let goneForCertain = Set(result.removed)
            .subtracting(result.proposed.flatMap { [$0.slotId] + $0.alsoRemoves })
        for warning in result.warnings {
            let offered = Set(warning.moveCandidateSlotIds).intersection(goneForCertain)
            XCTAssertTrue(offered.isEmpty,
                          "A2.8 offers \(offered) to move, and this result has already taken it "
                          + "away for certain (\(warning.reason), task \(warning.taskId)): \(result)")
        }
    }






    func test_aBlockThatLosesItsKeepTwiceDoesNotHoldItsTimeForGood() throws {
        XCTAssertTrue(plainKind.learned.isUnmeasured, "the fixture needs a kind with no buffers")

        let p = task(10, minutes: 30, deadline: "2027-03-29 10:30", hard: true, kind: 5,
                     important: true, area: 1)
        let z = task(11, minutes: 30, deadline: "2027-03-29 11:30", hard: true, kind: 5,
                     important: true, area: 1)
        let x = task(12, minutes: 30, deadline: "2027-03-29 12:30", hard: true, kind: 5,
                     important: true, area: 1)
        let g = task(13, minutes: 30, kind: 5, dependsOn: [Fx.id(10)], area: 3)
        let h = task(14, minutes: 30, kind: 5, dependsOn: [Fx.id(11)], area: 3)
        let c = task(15, minutes: 30, kind: 5, dependsOn: [Fx.id(11)], area: 3)
        let b = task(16, minutes: 60, kind: 5, dependsOn: [Fx.id(12)], area: 3)

        let arriving = event(1, "2027-03-29 08:00", "2027-03-29 10:00")
        let snapshot = snap([p, z, x, g, h, c, b],
                            slots: [slot(100, task: 10, "2027-03-29 08:00", "2027-03-29 08:30"),
                                    slot(101, task: 11, "2027-03-29 08:30", "2027-03-29 09:00"),
                                    slot(102, task: 12, "2027-03-29 09:00", "2027-03-29 09:30"),
                                    slot(103, task: 13, "2027-03-29 10:30", "2027-03-29 11:00"),
                                    slot(104, task: 14, "2027-03-29 11:00", "2027-03-29 11:30"),
                                    slot(105, task: 15, "2027-03-29 11:30", "2027-03-29 12:00"),
                                    slot(106, task: 16, "2027-03-29 12:00", "2027-03-29 13:00")],
                            events: [arriving],
                            areas: [Fx.area(), closedArea], kinds: [plainKind])

        for (name, result) in [("afterNewEvent",
                                Moves.afterNewEvent(arriving, in: snapshot,
                                                    now: Fx.at("2027-03-29 08:00"))),
                               ("afterDayOff",
                                Moves.afterDayOff(window("2027-03-29 08:00", "2027-03-29 10:00"),
                                                  in: snapshot,
                                                  now: Fx.at("2027-03-29 08:00")))] {
            let xMove = (result.automatic + result.proposed).first { $0.taskId == Fx.id(12) }
            XCTAssertNotNil(xMove, "\(name): X has to go somewhere, its old time is gone: \(result)")
            if let end = xMove?.to.end {
                XCTAssertLessThanOrEqual(end, Fx.at("2027-03-29 12:30"),
                                         "\(name): X has a hard deadline at 12:30 and B's 12:00-13:00 "
                                         + "is free in the plan that is handed out: \(result)")
            }
            XCTAssertFalse(result.warnings.contains { $0.taskId == Fx.id(12)
                                                      && $0.reason == .deadlineUnreachable },
                           "\(name): the deadline is reachable: \(result.warnings)")
        }
    }





    func test_workThatKeepsOneBlockAndLosesTheOtherIsStillPlannedIntoFreedTime() throws {
        XCTAssertTrue(plainKind.learned.isUnmeasured, "the fixture needs a kind with no buffers")

        let x = task(10, minutes: 30, deadline: "2027-03-29 11:00", hard: true, kind: 5,
                     important: true, area: 1)
        let a = task(11, minutes: 60, deadline: "2027-03-29 12:30", hard: true, kind: 5,
                     important: true, area: 1)
        let t = task(12, minutes: 60, deadline: "2027-03-29 13:30", hard: true, kind: 5, area: 1)
        let c = task(13, minutes: 60, kind: 5, dependsOn: [Fx.id(10)], area: 3)
        let b = task(14, minutes: 60, kind: 5, dependsOn: [Fx.id(11)], area: 3)

        let arriving = event(1, "2027-03-29 08:00", "2027-03-29 10:00")
        let snapshot = snap([x, a, t, c, b],
                            slots: [slot(100, task: 10, "2027-03-29 08:00", "2027-03-29 08:30"),
                                    slot(101, task: 11, "2027-03-29 08:30", "2027-03-29 09:30"),
                                    slot(102, task: 12, "2027-03-29 09:30", "2027-03-29 10:00"),
                                    slot(103, task: 12, "2027-03-29 14:00", "2027-03-29 14:30"),
                                    slot(104, task: 13, "2027-03-29 10:30", "2027-03-29 11:30"),
                                    slot(105, task: 14, "2027-03-29 11:30", "2027-03-29 12:30")],
                            events: [arriving,
                                     blocker(2, "2027-03-29 13:30", "2027-03-29 14:00"),
                                     blocker(3, "2027-03-29 14:30", "2027-05-01 00:00")],
                            areas: [Fx.area(), closedArea], kinds: [plainKind])

        for (name, result) in [("afterNewEvent",
                                Moves.afterNewEvent(arriving, in: snapshot,
                                                    now: Fx.at("2027-03-29 08:00"))),
                               ("afterDayOff",
                                Moves.afterDayOff(window("2027-03-29 08:00", "2027-03-29 10:00"),
                                                  in: snapshot,
                                                  now: Fx.at("2027-03-29 08:00")))] {
            XCTAssertFalse(result.warnings.contains { $0.taskId == Fx.id(12)
                                                      && $0.reason == .noPlaceFound },
                           "\(name): T loses the half at 09:30 and 12:30-13:30 is free in the plan "
                           + "that is handed out, so there is a place for it: \(result)")


            let tMove = (result.automatic + result.proposed).first { $0.taskId == Fx.id(12) }
            XCTAssertNotNil(tMove, "\(name): T has a new place: \(result)")
            if let to = tMove?.to {
                XCTAssertLessThanOrEqual(to.end, Fx.at("2027-03-29 13:30"),
                                         "\(name): T reaches its hard deadline: \(result)")
            }
        }
    }











    func test_theLoopNeverStopsWithABlockItKeepsButDoesNotHold() throws {
        XCTAssertTrue(plainKind.learned.isUnmeasured, "the fixture needs a kind with no buffers")
        var buffered = Fx.kind(6, name: "mit Vorlauf")
        buffered.learned = LearnedKindParams(durationMean: 30, durationSpread: 0,
                                             bufferBeforeMin: 30, bufferAfterMin: 0,
                                             prepMin: 0, maxBlockMin: 30)

        let z = task(10, minutes: 30, deadline: "2027-03-29 10:00", hard: true, kind: 5,
                     important: true, area: 1)
        let d = task(11, minutes: 90, deadline: "2027-03-29 11:30", hard: true, kind: 5,
                     important: true, dependsOn: [Fx.id(10)], area: 1)
        let y = task(12, minutes: 30, kind: 5, area: 1)
        let f = task(13, minutes: 30, kind: 5, dependsOn: [Fx.id(10)], area: 3)
        let k = task(14, minutes: 30, kind: 6, dependsOn: [Fx.id(11)], area: 3)

        let snapshot = snap([z, d, y, f, k],
                            slots: [slot(100, task: 10, "2027-03-29 08:00", "2027-03-29 08:30"),
                                    slot(102, task: 12, "2027-03-29 08:30", "2027-03-29 09:00"),
                                    slot(103, task: 13, "2027-03-29 09:30", "2027-03-29 10:00"),
                                    slot(101, task: 11, "2027-03-29 10:00", "2027-03-29 11:30"),
                                    slot(104, task: 14, "2027-03-29 11:30", "2027-03-29 12:00")],
                            areas: [Fx.area(), closedArea], kinds: [plainKind, buffered])
        XCTAssertNil(firstOverlap(in: snapshot), "the fixture itself must be free of overlaps")

        let dayOff = Moves.afterDayOff(window("2027-03-29 08:00", "2027-03-29 09:00"),
                                       in: snapshot, now: Fx.at("2027-03-29 08:00"))
        var withEvent = snapshot
        withEvent.events = [blocker(1, "2027-03-29 08:00", "2027-03-29 09:00")]
        let newEvent = Moves.afterNewEvent(withEvent.events[0], in: withEvent,
                                           now: Fx.at("2027-03-29 08:00"))

        for (name, result, world) in [("afterDayOff", dayOff, snapshot),
                                      ("afterNewEvent", newEvent, withEvent)] {
            for accepted in [false, true] {
                let after = applying(result, to: world, accepted: accepted)
                if let (first, second) = firstOverlap(in: after) {
                    XCTFail("\(name): two blocks of the app on the same time (accepted: "
                            + "\(accepted)): \(first.start)-\(first.end) and "
                            + "\(second.start)-\(second.end); result: \(result)")
                }
            }
        }
    }







    func test_aTaskThatIsPlacedIsNeverHandedAWarningFromAnEarlierPass() throws {
        XCTAssertTrue(plainKind.learned.isUnmeasured, "the fixture needs a kind with no buffers")

        let a = task(10, minutes: 90, kind: 5, important: true, area: 1)
        let t = task(11, minutes: 60, deadline: "2027-03-29 11:00", hard: true, kind: 5, area: 1)

        let arriving = event(1, "2027-03-29 08:00", "2027-03-29 10:00")
        let snapshot = snap([a, t],
                            slots: [slot(100, task: 10, "2027-03-29 08:00", "2027-03-29 09:30"),
                                    slot(101, task: 11, "2027-03-29 09:30", "2027-03-29 10:00"),
                                    slot(102, task: 11, "2027-03-29 11:00", "2027-03-29 11:30")],
                            events: [arriving,
                                     blocker(2, "2027-03-29 11:30", "2027-05-01 00:00")],
                            areas: [Fx.area()], kinds: [plainKind])

        for (name, result) in [("afterNewEvent",
                                Moves.afterNewEvent(arriving, in: snapshot,
                                                    now: Fx.at("2027-03-29 08:00"))),
                               ("afterDayOff",
                                Moves.afterDayOff(window("2027-03-29 08:00", "2027-03-29 10:00"),
                                                  in: snapshot,
                                                  now: Fx.at("2027-03-29 08:00")))] {
            for move in result.automatic + result.proposed {
                XCTAssertFalse(result.warnings.contains { $0.taskId == move.taskId
                                                          && $0.reason == .noPlaceFound },
                               "\(name): \(move.taskId) was given a place at \(move.to.start) and "
                               + "told in the same breath that none was found: \(result)")
            }
        }
    }
}
