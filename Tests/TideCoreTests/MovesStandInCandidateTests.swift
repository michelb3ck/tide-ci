import XCTest
@testable import TideCore



























final class MovesStandInCandidateTests: XCTestCase {
    private var plainKind: Kind {
        var k = Fx.kind(7, name: "ohne Puffer")
        k.learned = LearnedKindParams(durationMean: 90, durationSpread: 0, bufferBeforeMin: 0,
                                      bufferAfterMin: 0, prepMin: 0, maxBlockMin: 240)
        return k
    }
    private func task(_ n: Int, minutes: Int, deadline: String, important: Bool = false,
                      status: TaskStatus) -> TideTask {
        var t = Fx.task(n); t.meta = Fx.meta(n); t.durationMin = minutes
        t.deadline = Fx.at(deadline); t.deadlineHard = true; t.important = important
        t.status = status; t.kindId = Fx.id(7); t.areaId = Fx.id(1)
        t.dependsOn = []; t.pinnedStart = nil
        return t
    }
    private func slot(_ n: Int, task: Int, _ a: String, _ b: String) -> Slot {
        Slot(meta: Fx.meta(n), taskId: Fx.id(task), start: Fx.at(a), end: Fx.at(b),
             ekEventId: nil, state: .planned, movedBy: nil)
    }
    private func blocker(_ n: Int, _ a: String, _ b: String) -> ExternalEvent {
        ExternalEvent(ekEventId: "ek-\(n)", calendarId: "cal-uni", title: "b\(n)",
                      start: Fx.at(a), end: Fx.at(b), isAllDay: false, isBlocker: true)
    }
    func test_810_aHeldBlockIsNeverOfferedAsSomethingToMove() throws {
        let snapshot = Snapshot(timeZoneId: "Europe/Berlin",
            dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
            areas: [Fx.area()], kinds: [plainKind],
            tasks: [task(16, minutes: 150, deadline: "2027-03-29 15:00", important: true, status: .planned),
                    task(12, minutes: 120, deadline: "2027-03-29 15:00", status: .inbox),
                    task(15, minutes: 90, deadline: "2027-03-29 15:00", status: .planned)],
            slots: [slot(100, task: 16, "2027-03-29 07:00", "2027-03-29 07:30"),
                    slot(101, task: 12, "2027-03-29 07:30", "2027-03-29 08:00"),
                    slot(102, task: 15, "2027-03-29 08:00", "2027-03-29 08:30"),
                    slot(110, task: 12, "2027-03-29 14:00", "2027-03-29 15:00"),
                    slot(111, task: 15, "2027-03-29 12:30", "2027-03-29 13:00")],
            events: [blocker(1, "2027-03-29 10:00", "2027-03-29 12:00"),
                     blocker(2, "2027-03-29 15:00", "2027-05-01 00:00")],
            repeatRules: [], rules: [], autonomy: [])
        let r = Moves.afterDayOff(TimeWindow(start: Fx.at("2027-03-29 07:00"),
                                             end: Fx.at("2027-03-29 10:00")),
                                  in: snapshot, now: Fx.at("2027-03-29 07:00"))



        XCTAssertEqual(Set(r.warnings.filter { $0.reason == .noPlaceFound }.map(\.taskId)),
                       [Fx.id(15), Fx.id(16)], "#15 finds no place, and #16 never had one: \(r)")
        XCTAssertFalse(r.removed.contains(Fx.id(111)),
                       "#15 keeps its own block at 12:30-13:00, so that block has a stand-in: \(r)")
        XCTAssertEqual(r.removed.contains(Fx.id(110)), true,
                       "and the task that was retried gave its own block up with the move: \(r)")



        XCTAssertEqual(r.warnings.map(\.moveCandidateSlotIds), [[], []],
                       "no warning of this day names a block to move, and above all not #15's own "
                       + "block offered back to #15: \(r)")
    }
}
