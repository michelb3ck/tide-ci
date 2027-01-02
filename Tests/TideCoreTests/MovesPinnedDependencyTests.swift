import XCTest
@testable import TideCore































final class MovesPinnedDependencyTests: XCTestCase {


    private var waitingKind: Kind {
        var k = Fx.kind(7, name: "ohne Puffer")
        k.learned = LearnedKindParams(durationMean: 60, durationSpread: 0, bufferBeforeMin: 0,
                                      bufferAfterMin: 0, prepMin: 0, maxBlockMin: 240)
        return k
    }


    private var pinnedKind: Kind {
        var k = Fx.kind(8, name: "mit Nachlauf")
        k.learned = LearnedKindParams(durationMean: 60, durationSpread: 0, bufferBeforeMin: 0,
                                      bufferAfterMin: 30, prepMin: 0, maxBlockMin: 240)
        return k
    }

    private func blocker(_ n: Int, _ a: String, _ b: String) -> ExternalEvent {
        ExternalEvent(ekEventId: "ek-\(n)", calendarId: "cal-uni", title: "b\(n)",
                      start: Fx.at(a), end: Fx.at(b), isAllDay: false, isBlocker: true)
    }

    private func slot(_ n: Int, task: Int, _ a: String, _ b: String) -> Slot {
        Slot(meta: Fx.meta(n), taskId: Fx.id(task), start: Fx.at(a), end: Fx.at(b),
             ekEventId: nil, state: .planned, movedBy: nil)
    }

    private func day() -> Snapshot {
        var pinned = Fx.task(20)
        pinned.meta = Fx.meta(20)
        pinned.kindId = Fx.id(8)
        pinned.areaId = Fx.id(1)
        pinned.durationMin = 60
        pinned.status = .planned
        pinned.pinnedStart = Fx.at("2027-03-29 12:00")
        pinned.deadline = Fx.at("2027-03-31 18:00")
        pinned.deadlineHard = false
        pinned.dependsOn = []

        var waiting = Fx.task(21)
        waiting.meta = Fx.meta(21)
        waiting.kindId = Fx.id(7)
        waiting.areaId = Fx.id(1)
        waiting.durationMin = 60
        waiting.status = .planned
        waiting.pinnedStart = nil
        waiting.deadline = Fx.at("2027-03-31 18:00")
        waiting.deadlineHard = false
        waiting.dependsOn = [Fx.id(20)]

        return Snapshot(timeZoneId: "Europe/Berlin",
                        dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                        areas: [Fx.area()], kinds: [waitingKind, pinnedKind],
                        tasks: [pinned, waiting],
                        slots: [slot(120, task: 21, "2027-03-29 08:00", "2027-03-29 08:30"),
                                slot(121, task: 21, "2027-03-29 13:15", "2027-03-29 14:15")],
                        events: [blocker(1, "2027-03-29 10:00", "2027-03-29 12:00"),
                                 blocker(2, "2027-03-29 14:15", "2027-05-01 00:00")],
                        repeatRules: [], rules: [], autonomy: [])
    }

    func test_678_aKeptBlockKeepsTheGapAfterAPinnedPrerequisiteWithNoBlockOfItsOwn() throws {
        let snapshot = day()
        XCTAssertEqual(snapshot.validate(), [], "the day itself is a valid snapshot")



        XCTAssertEqual(snapshot.slots.filter { $0.taskId == Fx.id(20) }, [],
                       "the pinned prerequisite has no planned block at all, so endBeforePlan is nil")
        XCTAssertEqual(pinnedKind.learned.bufferAfterMin, 30, "the gap the day wants is the pinned kind's")
        XCTAssertEqual(waitingKind.learned.bufferBeforeMin, 0, "and the waiting kind asks for none itself")

        let result = Moves.afterDayOff(TimeWindow(start: Fx.at("2027-03-29 07:00"),
                                                  end: Fx.at("2027-03-29 10:00")),
                                       in: snapshot, now: Fx.at("2027-03-29 07:00"))



        XCTAssertEqual((result.automatic + result.proposed).map(\.taskId), [],
                       "60 minutes from 13:30 run past the blocker, so there is no new place: \(result)")
        XCTAssertEqual(result.warnings.map { [$0.reason, $0.taskId] as [AnyHashable] },
                       [[PlanWarning.Reason.noPlaceFound, Fx.id(21)]],
                       "and the waiting work is told so: \(result)")




        XCTAssertEqual(Set(result.removed), [Fx.id(120), Fx.id(121)],
                       "13:15 is a quarter of an hour after 13:00 and the two kinds want half an "
                       + "hour, so the block may not stay: \(result)")
    }
}
