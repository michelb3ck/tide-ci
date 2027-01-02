import XCTest
@testable import TideCore



















final class MovesEqualStartOrderTests: XCTestCase {

    private func slot(_ n: Int, task: Int) -> Slot {
        Slot(meta: Fx.meta(n), taskId: Fx.id(task), start: Fx.at("2027-03-29 08:00"),
             end: Fx.at("2027-03-29 09:00"), ekEventId: nil, state: .planned, movedBy: nil)
    }

    private func dropped(_ n: Int, _ title: String) -> TideTask {
        var t = Fx.task(n, title: title)
        t.meta = Fx.meta(n)
        t.durationMin = 60
        t.status = .dropped
        t.deadlineHard = false
        return t
    }

    private func day(slots: [Slot]) -> Snapshot {
        Snapshot(timeZoneId: "Europe/Berlin",
                 dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                 areas: [Fx.area()], kinds: [Fx.kind()],
                 tasks: [dropped(40, "Verworfen A"), dropped(41, "Verworfen B")],
                 slots: slots, events: [], repeatRules: [], rules: [], autonomy: [])
    }

    func test_808_twoBlocksThatBeginInTheSameMinuteGiveTheSameResultInEitherInputOrder() throws {
        let a = slot(160, task: 40)
        let b = slot(161, task: 41)
        XCTAssertEqual(a.start, b.start, "the two blocks really begin in the same minute")
        XCTAssertLessThan(Fx.id(160).uuidString, Fx.id(161).uuidString,
                          "and the tiebreak's own order is 160 before 161")

        let forwards = day(slots: [a, b])
        let backwards = day(slots: [b, a])
        XCTAssertEqual(forwards.validate(), [], "the day itself is a valid snapshot")
        XCTAssertEqual(backwards.validate(), [], "in either order")
        XCTAssertEqual(Set(forwards.slots), Set(backwards.slots),
                       "the two builds differ in the order of the blocks and in nothing else")

        let span = TimeWindow(start: Fx.at("2027-03-29 08:00"), end: Fx.at("2027-03-29 10:00"))
        let now = Fx.at("2027-03-29 07:00")
        let one = Moves.afterDayOff(span, in: forwards, now: now)
        let other = Moves.afterDayOff(span, in: backwards, now: now)



        XCTAssertEqual(one.removed.count, 2, "both dead blocks are gone: \(one)")


        XCTAssertEqual(one, other, "the input order may not reach the result: \(one) / \(other)")
        XCTAssertEqual(one.removed, [Fx.id(160), Fx.id(161)],
                       "and the order is the tiebreak's, not the input's: \(one)")
        XCTAssertEqual(other.removed, [Fx.id(160), Fx.id(161)],
                       "also when they arrive the other way round: \(other)")
    }
}
