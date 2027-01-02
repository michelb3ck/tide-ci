import XCTest
@testable import TideCore





















final class MovesClosedDependentTests: XCTestCase {


    private var plainKind: Kind {
        var k = Fx.kind(7, name: "ohne Puffer")
        k.learned = LearnedKindParams(durationMean: 60, durationSpread: 0, bufferBeforeMin: 0,
                                      bufferAfterMin: 0, prepMin: 0, maxBlockMin: 240)
        return k
    }

    private func slot(_ n: Int, task: Int, _ a: String, _ b: String) -> Slot {
        Slot(meta: Fx.meta(n), taskId: Fx.id(task), start: Fx.at(a), end: Fx.at(b),
             ekEventId: nil, state: .planned, movedBy: nil)
    }

    private func waiting(_ n: Int, _ title: String, _ status: TaskStatus) -> TideTask {
        var t = Fx.task(n, title: title, kind: 7)
        t.meta = Fx.meta(n)
        t.durationMin = 60
        t.status = status
        t.deadline = Fx.at("2027-03-31 18:00")
        t.deadlineHard = false
        t.dependsOn = [Fx.id(30)]
        return t
    }

    private func day() -> Snapshot {
        var mover = Fx.task(30, title: "Vorbereitung", kind: 7)
        mover.meta = Fx.meta(30)
        mover.durationMin = 60
        mover.status = .planned
        mover.deadline = Fx.at("2027-03-31 18:00")
        mover.deadlineHard = false
        mover.dependsOn = []

        return Snapshot(timeZoneId: "Europe/Berlin",
                        dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                        areas: [Fx.area()], kinds: [plainKind],
                        tasks: [mover, waiting(31, "Verworfen", .dropped), waiting(32, "Erledigt", .done)],
                        slots: [slot(150, task: 30, "2027-03-29 08:00", "2027-03-29 09:00"),
                                slot(151, task: 31, "2027-03-29 14:00", "2027-03-29 15:00"),
                                slot(152, task: 32, "2027-03-29 16:00", "2027-03-29 17:00")],
                        events: [], repeatRules: [], rules: [], autonomy: [])
    }

    func test_806_closedWorkThatWaitsForAMoverIsNeitherReleasedNorPlannedAgain() throws {
        let snapshot = day()
        let now = Fx.at("2027-03-29 07:00")
        XCTAssertEqual(snapshot.validate(), [], "the day itself is a valid snapshot")





        XCTAssertEqual(snapshot.tasks.map(\.status), [.planned, .dropped, .done],
                       "the two waiting tasks are closed work, the mover is not")
        for id in [Fx.id(31), Fx.id(32)] {
            let task = try XCTUnwrap(snapshot.tasks.first { $0.meta.id == id })
            XCTAssertEqual(task.dependsOn, [Fx.id(30)], "\(task.title) waits for the mover")
            XCTAssertNil(task.pinnedStart, "\(task.title) has no pinned time of its own")
            let ahead = snapshot.slots.filter { $0.taskId == id && $0.state == .planned && $0.end > now }
            XCTAssertEqual(ahead.count, 1, "\(task.title) still holds one planned block ahead of now")
        }

        let result = Moves.afterDayOff(TimeWindow(start: Fx.at("2027-03-29 08:00"),
                                                  end: Fx.at("2027-03-29 10:00")),
                                       in: snapshot, now: now)




        XCTAssertEqual(result.automatic.map(\.slotId), [Fx.id(150)],
                       "the one block in the day off is the one and only move: \(result)")
        XCTAssertEqual(result.automatic.first?.to,
                       TimeWindow(start: Fx.at("2027-03-29 07:00"), end: Fx.at("2027-03-29 08:00")),
                       "and it lands in front of the day off: \(result)")



        XCTAssertEqual(result.removed, [], "no block is taken away: \(result)")
        XCTAssertEqual(result.proposed, [], "the day off asks nothing: \(result)")
        XCTAssertEqual(result.warnings, [], "and it warns about nothing: \(result)")
        XCTAssertEqual(result.tight, [], "no deadline got tight: \(result)")
        XCTAssertEqual(result.questions, [], "no slot passed without a reaction: \(result)")

        let closedTasks = Set([Fx.id(31), Fx.id(32)])
        let closedSlots = Set([Fx.id(151), Fx.id(152)])
        let namedTasks = Set((result.automatic + result.proposed).map(\.taskId))
            .union(result.warnings.map(\.taskId))
            .union(result.tight.map(\.taskId))
        XCTAssertEqual(namedTasks.intersection(closedTasks), [],
                       "no closed task is named anywhere in the result: \(result)")
        let namedSlots = Set((result.automatic + result.proposed).flatMap { [$0.slotId] + $0.alsoRemoves })
            .union(result.removed)
            .union(result.warnings.flatMap(\.moveCandidateSlotIds))
            .union(result.questions.map(\.slotId))
        XCTAssertEqual(namedSlots.intersection(closedSlots), [],
                       "and neither of their blocks is: \(result)")
    }
}
