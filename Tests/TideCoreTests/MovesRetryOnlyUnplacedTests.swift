import XCTest
@testable import TideCore

































final class MovesRetryOnlyUnplacedTests: XCTestCase {


    private var plainKind: Kind {
        var k = Fx.kind(7, name: "ohne Puffer")
        k.learned = LearnedKindParams(durationMean: 60, durationSpread: 0, bufferBeforeMin: 0,
                                      bufferAfterMin: 0, prepMin: 0, maxBlockMin: 600)
        return k
    }

    private func task(_ n: Int, minutes: Int, important: Bool = false,
                      dependsOn: [Int] = []) -> TideTask {
        var t = Fx.task(n, kind: 7)
        t.meta = Fx.meta(n)
        t.durationMin = minutes
        t.deadline = Fx.at("2027-03-31 18:00")
        t.deadlineHard = false
        t.important = important
        t.status = .planned
        t.dependsOn = dependsOn.map(Fx.id)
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

    private func day() -> Snapshot {
        Snapshot(timeZoneId: "Europe/Berlin",
                 dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                 areas: [Fx.area()], kinds: [plainKind],
                 tasks: [task(70, minutes: 150),
                         task(71, minutes: 60, dependsOn: [70]),
                         task(72, minutes: 270, important: true)],
                 slots: [slot(300, task: 70, "2027-03-29 08:00", "2027-03-29 08:20"),
                         slot(301, task: 70, "2027-03-29 12:00", "2027-03-29 12:20"),
                         slot(302, task: 70, "2027-03-29 12:20", "2027-03-29 12:40"),
                         slot(310, task: 71, "2027-03-29 08:20", "2027-03-29 08:40"),
                         slot(311, task: 71, "2027-03-29 15:20", "2027-03-29 16:00"),
                         slot(320, task: 72, "2027-03-29 08:40", "2027-03-29 09:00")],
                 events: [blocker(1, "2027-03-29 10:00", "2027-03-29 12:00"),
                          blocker(2, "2027-03-29 17:00", "2027-05-01 00:00")],
                 repeatRules: [], rules: [], autonomy: [])
    }

    func test_813_aTaskThePlannerPlacedIsNotRetried() throws {
        let snapshot = day()
        XCTAssertEqual(snapshot.validate(), [], "the day itself is a valid snapshot")



        let follower = try XCTUnwrap(snapshot.tasks.first { $0.meta.id == Fx.id(71) })
        XCTAssertEqual(follower.dependsOn, [Fx.id(70)],
                       "#71 waits for #70, so the first pass does not plan it either")
        XCTAssertEqual(snapshot.slots.filter { $0.taskId == Fx.id(70) }
                        .filter { $0.start >= Fx.at("2027-03-29 10:00") }.map(\.meta.id),
                       [Fx.id(301), Fx.id(302)],
                       "#70 holds two blocks the morning off does not touch")
        XCTAssertEqual(snapshot.slots.filter { $0.taskId == Fx.id(71) }
                        .filter { $0.start >= Fx.at("2027-03-29 10:00") }.map(\.meta.id),
                       [Fx.id(311)],
                       "and #71 holds one, so three blocks become busy in one step")

        let result = Moves.afterDayOff(TimeWindow(start: Fx.at("2027-03-29 07:00"),
                                                  end: Fx.at("2027-03-29 10:00")),
                                       in: snapshot, now: Fx.at("2027-03-29 07:00"))




        XCTAssertEqual(result.warnings.map { [$0.reason, $0.taskId] as [AnyHashable] },
                       [[PlanWarning.Reason.noPlaceFound, Fx.id(72)]],
                       "only the important 270-minute task has no place; #70 and #71 do: \(result)")
        XCTAssertEqual(result.automatic.map { Set($0.alsoRemoves) },
                       [[Fx.id(301), Fx.id(302)], [Fx.id(311)]],
                       "and the blocks they held go with their moves: \(result)")



        XCTAssertEqual(result.automatic.map(\.taskId), [Fx.id(70), Fx.id(71)],
                       "both are moved, in slot order: \(result)")
        XCTAssertEqual(result.automatic.map(\.to),
                       [TimeWindow(start: Fx.at("2027-03-29 12:40"), end: Fx.at("2027-03-29 15:10")),
                        TimeWindow(start: Fx.at("2027-03-29 16:00"), end: Fx.at("2027-03-29 17:00"))],
                       "#70 keeps the place the pass found it -- 12:40, behind the blocks it was "
                       + "holding, and not the 12:00 a retry it never needed would give it: \(result)")
        XCTAssertEqual(result.proposed, [], "the day off asks nothing: \(result)")
        XCTAssertEqual(result.removed,
                       [Fx.id(301), Fx.id(302), Fx.id(311), Fx.id(320)],
                       "the blocks that are gone are the two moves' own and #72's morning block: \(result)")
    }
}
