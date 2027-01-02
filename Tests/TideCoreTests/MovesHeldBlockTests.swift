import XCTest
@testable import TideCore
























final class MovesHeldBlockTests: XCTestCase {



    private func task(_ n: Int, minutes: Int = 90, deadline: String? = nil, hard: Bool = false,
                      kind: Int = 2, important: Bool = false, dependsOn: [UUID] = [],
                      area: Int? = nil) -> TideTask {
        var t = Fx.task(n)
        t.meta = Fx.meta(n)
        t.durationMin = minutes
        t.deadline = deadline.map(Fx.at)
        t.deadlineHard = hard
        t.status = .planned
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


    private var plainKind: Kind {
        var plain = Fx.kind(5, name: "ohne Puffer")
        plain.learned = .start(forDurationMin: 60)
        return plain
    }

    private func slot(_ n: Int, task: Int, _ a: String, _ b: String) -> Slot {
        Slot(meta: Fx.meta(n), taskId: Fx.id(task), start: Fx.at(a), end: Fx.at(b),
             ekEventId: nil, state: .planned, movedBy: nil)
    }

    private func event(_ n: Int, _ a: String, _ b: String) -> ExternalEvent {
        ExternalEvent(ekEventId: "ek-\(n)", calendarId: "cal-uni", title: "e\(n)",
                      start: Fx.at(a), end: Fx.at(b), isAllDay: false, isBlocker: false)
    }

    private func blocker(_ n: Int, _ a: String, _ b: String) -> ExternalEvent {
        ExternalEvent(ekEventId: "ek-\(n)", calendarId: "cal-uni", title: "b\(n)",
                      start: Fx.at(a), end: Fx.at(b), isAllDay: false, isBlocker: true)
    }

    private func snap(_ tasks: [TideTask], slots: [Slot] = [], events: [ExternalEvent] = [],
                      areas: [Area] = [Fx.area()], kinds: [Kind] = [Fx.kind()]) -> Snapshot {
        Snapshot(timeZoneId: "Europe/Berlin",
                 dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                 areas: areas, kinds: kinds, tasks: tasks, slots: slots,
                 events: events, repeatRules: [], rules: [], autonomy: [])
    }

    private func window(_ a: String, _ b: String) -> TimeWindow {
        TimeWindow(start: Fx.at(a), end: Fx.at(b))
    }











    func test_aPastBlockOfTheRetriedTaskDoesNotStopItsRetry() throws {
        let x = task(10, minutes: 30, deadline: "2027-03-29 11:00", hard: true, kind: 5,
                     important: true, area: 1)
        let a = task(11, minutes: 60, deadline: "2027-03-29 12:30", hard: true, kind: 5,
                     important: true, area: 1)
        let t = task(12, minutes: 60, deadline: "2027-03-29 13:30", hard: true, kind: 5, area: 1)
        let c = task(13, minutes: 60, kind: 5, dependsOn: [Fx.id(10)], area: 3)
        let b = task(14, minutes: 60, kind: 5, dependsOn: [Fx.id(11)], area: 3)

        let arriving = event(1, "2027-03-29 08:00", "2027-03-29 10:00")
        let yesterday = Slot(meta: Fx.meta(106), taskId: Fx.id(12),
                             start: Fx.at("2027-03-28 08:00"), end: Fx.at("2027-03-28 08:30"),
                             ekEventId: nil, state: .done, movedBy: nil)
        let snapshot = snap([x, a, t, c, b],
                            slots: [slot(100, task: 10, "2027-03-29 08:00", "2027-03-29 08:30"),
                                    slot(101, task: 11, "2027-03-29 08:30", "2027-03-29 09:30"),
                                    slot(102, task: 12, "2027-03-29 09:30", "2027-03-29 10:00"),
                                    slot(103, task: 12, "2027-03-29 12:30", "2027-03-29 13:00"),
                                    slot(104, task: 13, "2027-03-29 10:30", "2027-03-29 11:30"),
                                    slot(105, task: 14, "2027-03-29 11:30", "2027-03-29 12:30"),
                                    yesterday],
                            events: [arriving,
                                     blocker(2, "2027-03-29 13:30", "2027-05-01 00:00")],
                            areas: [Fx.area(), closedArea], kinds: [plainKind])

        for (name, result) in [("afterNewEvent",
                                Moves.afterNewEvent(arriving, in: snapshot,
                                                    now: Fx.at("2027-03-29 08:00"))),
                               ("afterDayOff",
                                Moves.afterDayOff(window("2027-03-29 08:00", "2027-03-29 10:00"),
                                                  in: snapshot,
                                                  now: Fx.at("2027-03-29 08:00")))] {
            let tMove = (result.automatic + result.proposed).first { $0.taskId == Fx.id(12) }
            XCTAssertNotNil(tMove,
                            "\(name): a block T finished yesterday says nothing about today, so the "
                            + "retry has to place T all the same: \(result)")
            XCTAssertFalse(result.warnings.contains { $0.taskId == Fx.id(12)
                                                      && $0.reason == .noPlaceFound },
                           "\(name): T is placed, so it keeps no noPlaceFound: \(result)")
        }
    }



    func test_aTaskIsPlacedIntoAWindowThatHoldsItsOwnKeptBlock() throws {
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
                                    slot(103, task: 12, "2027-03-29 12:30", "2027-03-29 13:00"),
                                    slot(104, task: 13, "2027-03-29 10:30", "2027-03-29 11:30"),
                                    slot(105, task: 14, "2027-03-29 11:30", "2027-03-29 12:30")],
                            events: [arriving,
                                     blocker(2, "2027-03-29 13:30", "2027-05-01 00:00")],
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
                           "\(name): 12:30-13:30 is T's own half hour plus the free one behind it, "
                           + "so there is a place for T: \(result)")
            let tMove = (result.automatic + result.proposed).first { $0.taskId == Fx.id(12) }
            XCTAssertNotNil(tMove, "\(name): T has a new place: \(result)")
            if let move = tMove {
                XCTAssertLessThanOrEqual(move.to.end, Fx.at("2027-03-29 13:30"),
                                         "\(name): T reaches its hard deadline: \(result)")
                XCTAssertEqual(move.to.end.timeIntervalSince(move.to.start), 60 * 60,
                               "\(name): T is placed whole, not cut to the free half: \(result)")

                XCTAssertTrue(move.alsoRemoves.contains(Fx.id(103))
                                || result.removed.contains(Fx.id(103)),
                              "\(name): T's old block 103 goes with the move: \(result)")
            }
        }
    }



























    func test_theRetryNeverPutsTwoBlocksCloserThanTheirKindsWant() throws {

        var k6 = Fx.kind(6, name: "mit Puffer")
        k6.learned = LearnedKindParams(durationMean: 60, durationSpread: 0, bufferBeforeMin: 15,
                                       bufferAfterMin: 15, prepMin: 0, maxBlockMin: 240)
        XCTAssertEqual(k6.learned.bufferBeforeMin, 15, "the fixture needs a kind with a buffer")
        XCTAssertEqual(k6.learned.bufferAfterMin, 15, "the fixture needs a kind with a buffer")

        func t(_ n: Int, minutes: Int, area: Int, hard: String? = nil) -> TideTask {
            var t = Fx.task(n)
            t.meta = Fx.meta(n)
            t.durationMin = minutes
            t.kindId = Fx.id(6)
            t.areaId = Fx.id(area)
            t.status = .planned
            t.pinnedStart = nil
            t.dependsOn = []
            t.important = n == 12 || n == 20
            t.deadlineHard = hard != nil
            t.deadline = hard.map(Fx.at) ?? Fx.at("2027-04-10 18:00")
            return t
        }
        let arriving = event(1, "2027-03-29 08:00", "2027-03-29 10:00")
        let snapshot = snap([t(12, minutes: 90, area: 1),
                             t(13, minutes: 60, area: 1, hard: "2027-03-29 13:30"),
                             t(14, minutes: 30, area: 1),
                             t(20, minutes: 60, area: 3)],
                            slots: [slot(100, task: 12, "2027-03-29 08:00", "2027-03-29 09:00"),
                                    slot(101, task: 12, "2027-03-29 10:00", "2027-03-29 11:30"),
                                    slot(102, task: 13, "2027-03-29 09:00", "2027-03-29 09:30"),
                                    slot(103, task: 13, "2027-03-29 11:30", "2027-03-29 12:00"),
                                    slot(104, task: 14, "2027-03-29 09:30", "2027-03-29 10:00"),
                                    slot(105, task: 20, "2027-03-29 13:00", "2027-03-29 13:30")],
                            events: [arriving,
                                     blocker(2, "2027-03-29 14:00", "2027-05-01 00:00")],
                            areas: [Fx.area(), closedArea], kinds: [k6])
        XCTAssertEqual(snapshot.validate(), [], "the day itself is a valid snapshot")

        for (name, result) in [("afterNewEvent",
                                Moves.afterNewEvent(arriving, in: snapshot,
                                                    now: Fx.at("2027-03-29 08:00"))),
                               ("afterDayOff",
                                Moves.afterDayOff(window("2027-03-29 08:00", "2027-03-29 10:00"),
                                                  in: snapshot,
                                                  now: Fx.at("2027-03-29 08:00")))] {
            let moves = result.automatic + result.proposed


            let thirteen = moves.first { $0.taskId == Fx.id(13) }
            XCTAssertEqual(thirteen?.to.start, Fx.at("2027-03-29 11:45"),
                           "\(name): the premise of this day is #13 at 11:45: \(result)")



            let gone = Set(result.removed + moves.map(\.slotId) + moves.flatMap(\.alsoRemoves))
            var blocks: [(UUID, Date, Date)] = moves.map { ($0.taskId, $0.to.start, $0.to.end) }
            blocks += snapshot.slots.filter { !gone.contains($0.meta.id) }
                .map { ($0.taskId, $0.start, $0.end) }





            for i in blocks.indices {
                for j in blocks.indices where i < j && blocks[i].0 != blocks[j].0 {
                    let (a, b) = (blocks[i], blocks[j])
                    let gap = max(b.1.timeIntervalSince(a.2), a.1.timeIntervalSince(b.2))
                    XCTAssertGreaterThanOrEqual(
                        gap, 15 * 60,
                        "\(name): two blocks of different work want 15 minutes between them, and "
                        + "these keep \(Int(gap / 60)): "
                        + "\(a.0.uuidString.suffix(2)) \(a.1)-\(a.2), "
                        + "\(b.0.uuidString.suffix(2)) \(b.1)-\(b.2): \(result)")
                }
            }
        }
    }
}
