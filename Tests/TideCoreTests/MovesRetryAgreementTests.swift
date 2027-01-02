import XCTest
@testable import TideCore
































final class MovesRetryAgreementTests: XCTestCase {



    private var plainKind: Kind {
        var k = Fx.kind(7, name: "ohne Puffer")
        k.learned = LearnedKindParams(durationMean: 60, durationSpread: 0, bufferBeforeMin: 0,
                                      bufferAfterMin: 0, prepMin: 0, maxBlockMin: 480)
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
                 tasks: [task(60, minutes: 120),
                         task(61, minutes: 300, dependsOn: [60]),
                         task(62, minutes: 240),
                         task(63, minutes: 300, important: true)],
                 slots: [slot(200, task: 60, "2027-03-29 08:00", "2027-03-29 08:30"),
                         slot(201, task: 60, "2027-03-29 12:00", "2027-03-29 14:00"),
                         slot(202, task: 60, "2027-03-29 16:00", "2027-03-29 17:00"),
                         slot(210, task: 61, "2027-03-29 15:00", "2027-03-29 16:00"),
                         slot(220, task: 62, "2027-03-29 14:00", "2027-03-29 15:00"),
                         slot(221, task: 62, "2027-03-29 08:30", "2027-03-29 09:00"),
                         slot(230, task: 63, "2027-03-29 09:00", "2027-03-29 09:30")],
                 events: [blocker(1, "2027-03-29 10:00", "2027-03-29 12:00"),
                          blocker(2, "2027-03-29 17:00", "2027-05-01 00:00")],
                 repeatRules: [], rules: [], autonomy: [])
    }

    func test_807_aRetryIsDroppedWhenItChangesWhatAThirdTaskKeeps() throws {
        let snapshot = day()
        XCTAssertEqual(snapshot.validate(), [], "the day itself is a valid snapshot")



        let waiting = try XCTUnwrap(snapshot.tasks.first { $0.meta.id == Fx.id(61) })
        XCTAssertEqual(waiting.dependsOn, [Fx.id(60)], "#61 waits for the task that is retried")
        let heldByRetried = snapshot.slots.filter { $0.taskId == Fx.id(60) }
            .filter { $0.start >= Fx.at("2027-03-29 10:00") }
        XCTAssertEqual(heldByRetried.map(\.meta.id), [Fx.id(201), Fx.id(202)],
                       "#60 holds two blocks the morning off does not touch")
        XCTAssertEqual(heldByRetried.map(\.end).max(), Fx.at("2027-03-29 17:00"),
                       "so its work ends at 17:00 while it keeps them")
        let waitingBlock = try XCTUnwrap(snapshot.slots.first { $0.meta.id == Fx.id(210) })
        XCTAssertEqual(waitingBlock.start, Fx.at("2027-03-29 15:00"),
                       "#61's block begins between the end of the place the retry would give #60 "
                       + "(14:00) and the end of the blocks it keeps without that retry (17:00) -- "
                       + "the one window in which the two plans disagree about it")

        let result = Moves.afterDayOff(TimeWindow(start: Fx.at("2027-03-29 07:00"),
                                                  end: Fx.at("2027-03-29 10:00")),
                                       in: snapshot, now: Fx.at("2027-03-29 07:00"))




        XCTAssertEqual(Set(result.warnings.filter { $0.reason == .noPlaceFound }.map(\.taskId)),
                       [Fx.id(60), Fx.id(62), Fx.id(63)],
                       "#60 is told it has no place, like the other two that give way: \(result)")




        XCTAssertEqual(result.automatic, [], "the retry is not taken, so nothing is moved: \(result)")
        XCTAssertEqual(result.proposed, [], "and nothing is proposed either: \(result)")
        XCTAssertEqual(result.removed,
                       [Fx.id(200), Fx.id(221), Fx.id(230), Fx.id(210)],
                       "the three morning blocks are gone and so is #61's, and the two blocks #60 "
                       + "keeps are not: \(result)")
        XCTAssertFalse(result.removed.contains(Fx.id(201)), "#60 keeps 12:00-14:00: \(result)")
        XCTAssertFalse(result.removed.contains(Fx.id(202)), "#60 keeps 16:00-17:00: \(result)")
        XCTAssertEqual(result.warnings.filter { $0.taskId == Fx.id(61) }.map(\.reason),
                       [.dependencyNotPlaced],
                       "and #61 is told why its block went, not that it was moved: \(result)")
    }
}
