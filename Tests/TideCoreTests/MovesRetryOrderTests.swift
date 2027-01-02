import XCTest
@testable import TideCore



































final class MovesRetryOrderTests: XCTestCase {





    private var plainKind: Kind {
        var k = Fx.kind(7, name: "ohne Puffer")
        k.learned = LearnedKindParams(durationMean: 90, durationSpread: 0, bufferBeforeMin: 0,
                                      bufferAfterMin: 0, prepMin: 0, maxBlockMin: 240)
        return k
    }

    private func task(_ n: Int, minutes: Int, deadline: String, important: Bool = false,
                      status: TaskStatus) -> TideTask {
        var t = Fx.task(n)
        t.meta = Fx.meta(n)
        t.durationMin = minutes
        t.deadline = Fx.at(deadline)
        t.deadlineHard = true
        t.important = important
        t.status = status
        t.kindId = Fx.id(7)
        t.areaId = Fx.id(1)
        t.dependsOn = []
        t.pinnedStart = nil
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



    private func day(statusOf12: TaskStatus, statusOf15: TaskStatus) -> Snapshot {
        Snapshot(timeZoneId: "Europe/Berlin",
                 dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                 areas: [Fx.area()], kinds: [plainKind],
                 tasks: [task(16, minutes: 150, deadline: "2027-03-29 15:00", important: true,
                              status: .planned),
                         task(12, minutes: 120, deadline: "2027-03-29 15:00", status: statusOf12),
                         task(15, minutes: 90, deadline: "2027-03-29 15:00", status: statusOf15)],
                 slots: [slot(100, task: 16, "2027-03-29 07:00", "2027-03-29 07:30"),
                         slot(101, task: 12, "2027-03-29 07:30", "2027-03-29 08:00"),
                         slot(102, task: 15, "2027-03-29 08:00", "2027-03-29 08:30"),
                         slot(110, task: 12, "2027-03-29 14:00", "2027-03-29 15:00"),
                         slot(111, task: 15, "2027-03-29 12:30", "2027-03-29 13:00")],
                 events: [blocker(1, "2027-03-29 10:00", "2027-03-29 12:30"),
                          blocker(2, "2027-03-29 15:00", "2027-05-01 00:00")],
                 repeatRules: [], rules: [], autonomy: [])
    }

    private func dayOff(_ snapshot: Snapshot) -> MoveResult {
        Moves.afterDayOff(TimeWindow(start: Fx.at("2027-03-29 07:00"),
                                     end: Fx.at("2027-03-29 10:00")),
                          in: snapshot, now: Fx.at("2027-03-29 07:00"))
    }





    private func assertTheFreedWindowWentTo(_ result: MoveResult, task placed: Int,
                                           from: String, to: String, givingUp: Int,
                                           theOtherHeldTask held: Int, keeping kept: Int,
                                           file: StaticString = #filePath, line: UInt = #line) {
        let moves = result.automatic + result.proposed
        XCTAssertEqual(moves.map(\.taskId), [Fx.id(placed)],
                       "exactly one retry is taken, and it is the task retryOrder names first: \(result)",
                       file: file, line: line)
        XCTAssertEqual(moves.map(\.to.start), [Fx.at(from)],
                       "it starts where its own released block began: \(result)", file: file, line: line)
        XCTAssertEqual(moves.map(\.to.end), [Fx.at(to)],
                       "and it is placed whole: \(result)", file: file, line: line)
        XCTAssertEqual(moves.map { Set($0.alsoRemoves) }, [[Fx.id(givingUp)]],
                       "the block it held goes with the move, or the day holds it twice: \(result)",
                       file: file, line: line)
        XCTAssertEqual(Set(result.warnings.filter { $0.reason == .noPlaceFound }.map(\.taskId)),
                       [Fx.id(held), Fx.id(16)],
                       "the task that was retried second keeps its warning, and #16 never had a "
                       + "place at all: \(result)", file: file, line: line)
        XCTAssertFalse(result.removed.contains(Fx.id(kept)),
                       "and it keeps the block it held: \(result)", file: file, line: line)
    }










    func test_788_aTaskThePlanOrderDoesNotKnowIsRetriedLast() throws {
        let snapshot = day(statusOf12: .inbox, statusOf15: .planned)
        XCTAssertEqual(snapshot.validate(), [], "the day itself is a valid snapshot")

        XCTAssertEqual(Set(PlanOrder.order(snapshot).tasks.map(\.meta.id)), [Fx.id(16), Fx.id(15)],
                       "an .inbox task is no task of PlanOrder.order's")

        assertTheFreedWindowWentTo(dayOff(snapshot), task: 15,
                                   from: "2027-03-29 12:30", to: "2027-03-29 14:00", givingUp: 111,
                                   theOtherHeldTask: 12, keeping: 110)
    }













    func test_789_twoTasksThePlanOrderDoesNotKnowAreRetriedByTheirUuid() throws {
        let snapshot = day(statusOf12: .inbox, statusOf15: .inbox)
        XCTAssertEqual(snapshot.validate(), [], "the day itself is a valid snapshot")

        XCTAssertEqual(PlanOrder.order(snapshot).tasks.map(\.meta.id), [Fx.id(16)],
                       "both held tasks are .inbox, so the order knows neither")
        XCTAssertLessThan(Fx.id(12).uuidString, Fx.id(15).uuidString,
                          "the tiebreak this day reads puts #12 in front of #15")

        assertTheFreedWindowWentTo(dayOff(snapshot), task: 12,
                                   from: "2027-03-29 13:00", to: "2027-03-29 15:00", givingUp: 110,
                                   theOtherHeldTask: 15, keeping: 111)
    }
}
