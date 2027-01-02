import XCTest
@testable import TideCore






final class AutonomyTests: XCTestCase {



    private let moveReason = "study block gives way to a new event"
    private var moveKind: MoveKind { MoveKind(kindId: Fx.id(2), reason: moveReason) }
    private var otherMoveKind: MoveKind {
        MoveKind(kindId: Fx.id(2), reason: "study block gives way to an overrun")
    }

    private func counter(_ kind: MoveKind, streak: Int, automatic: Bool,
                         deleted: Bool = false) -> AutonomyCounter {
        var meta = Fx.meta(800)
        meta.deleted = deleted
        return AutonomyCounter(meta: meta, moveKind: kind, streak: streak, automatic: automatic)
    }

    private func snap(_ autonomy: [AutonomyCounter]) -> Snapshot {
        Snapshot(timeZoneId: "Europe/Berlin", dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                 areas: [Fx.area()], kinds: [Fx.kind()], tasks: [Fx.task()], slots: [], events: [],
                 repeatRules: [], rules: [], autonomy: autonomy)
    }


    private func answer(_ accepted: Bool, to kind: MoveKind, in snapshot: Snapshot) -> AutonomyCounter {
        Autonomy.afterAnswer(accepted: accepted, moveKind: kind, in: snapshot,
                             now: Fx.at("2027-03-29 09:00"), by: .device("iphone"), newId: Fx.id(900))
    }

    private var plainTask: TideTask { Fx.task() }




    func test_A0_2_nineAcceptedMovesStillAskAndTheTenthMakesTheKindAutomatic() {
        var s = snap([])
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: s), .ask,
                       "a kind of move without a counter is asked")
        for i in 1...9 {
            let c = answer(true, to: moveKind, in: s)
            XCTAssertEqual(c.streak, i, "accepted \(i) times in a row")
            XCTAssertFalse(c.automatic, "\(i) accepted moves are not yet ten")
            s = snap([c])
            XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: s), .ask,
                           "after \(i) accepted moves the app still asks")
        }
        let tenth = answer(true, to: moveKind, in: s)
        XCTAssertEqual(tenth.streak, 10)
        XCTAssertTrue(tenth.automatic, "the tenth OK in a row makes the kind of move automatic")
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: snap([tenth])), .automatic)
    }


    func test_A0_2_oneNoResetsTheStreakAndAnAutomaticKindFallsBackToAsking() {
        let afterNine = answer(false, to: moveKind, in: snap([counter(moveKind, streak: 9, automatic: false)]))
        XCTAssertEqual(afterNine.streak, 0)
        XCTAssertFalse(afterNine.automatic)
        XCTAssertEqual(afterNine.meta.id, Fx.id(800), "the counter of that kind of move is updated, not replaced")

        let undone = answer(false, to: moveKind, in: snap([counter(moveKind, streak: 12, automatic: true)]))
        XCTAssertEqual(undone.streak, 0)
        XCTAssertFalse(undone.automatic)
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: snap([undone])), .ask)
    }


    func test_A0_2_theStreakIsPerKindOfMoveNotPerTaskKind() {
        let s = snap([counter(moveKind, streak: 10, automatic: true)])
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: s), .automatic)
        XCTAssertEqual(Autonomy.decide(moveKind: otherMoveKind, task: plainTask, in: s), .ask,
                       "another reason is another kind of move and has its own streak")
        let first = answer(true, to: otherMoveKind, in: s)
        XCTAssertEqual(first.streak, 1)
        XCTAssertFalse(first.automatic)
        XCTAssertEqual(first.meta.id, Fx.id(900), "a kind of move without a counter gets a new one")
        XCTAssertEqual(first.moveKind, otherMoveKind)
    }


    func test_A0_2_aDeletedCounterIsIgnored() {
        let gone = snap([counter(moveKind, streak: 20, automatic: true, deleted: true)])
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: gone), .ask)
        let fresh = answer(true, to: moveKind, in: gone)
        XCTAssertEqual(fresh.streak, 1, "the streak of a deleted counter is not continued")
        XCTAssertEqual(fresh.meta.id, Fx.id(900), "a deleted counter is not revived")
    }




    func test_A0_3_anAutomaticKindSwitchedOffAsksAgain() {
        let off = Autonomy.switchedOff(moveKind: moveKind,
                                       in: snap([counter(moveKind, streak: 14, automatic: true)]),
                                       now: Fx.at("2027-03-29 09:00"), by: .device("iphone"),
                                       newId: Fx.id(900))
        XCTAssertFalse(off.automatic)
        XCTAssertEqual(off.streak, 0, "the row starts again, or the next OK would switch the kind back on")
        XCTAssertEqual(off.meta.id, Fx.id(800))
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: snap([off])), .ask)

        let oneOK = answer(true, to: moveKind, in: snap([off]))
        XCTAssertEqual(oneOK.streak, 1)
        XCTAssertFalse(oneOK.automatic, "one OK after a switch-off is not ten in a row")
    }







    func test_A0_3_anAutomaticKindIsNotSwitchedOffByAnAcceptedAnswer() {
        let low = counter(moveKind, streak: 3, automatic: true)
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: snap([low])), .automatic)
        let afterOK = answer(true, to: moveKind, in: snap([low]))
        XCTAssertTrue(afterOK.automatic, "an OK never withdraws automatic: only a switch-off does")
        XCTAssertEqual(afterOK.streak, 4)
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: snap([afterOK])), .automatic)

        let afterNo = answer(false, to: moveKind, in: snap([low]))
        XCTAssertFalse(afterNo.automatic)
        XCTAssertEqual(afterNo.streak, 0)
    }




    func test_A0_4_theDoneAloneEntryCarriesTimeItemAndReason() throws {
        let action = Action(op: .move, target: .record(Fx.id(50)),
                            data: ["start": .string("2027-03-29T14:00:00.000Z")],
                            reason: moveReason, explicitFromNutzer: false)
        let entry = try XCTUnwrap(
            Autonomy.logEntry(for: action, id: Fx.id(910), at: Fx.at("2027-03-29 09:05"),
                              by: .device("iphone"),
                              before: ["start": .string("2027-03-29T10:00:00.000Z")],
                              after: ["start": .string("2027-03-29T14:00:00.000Z")]),
            "an action with a target always gets its entry")
        XCTAssertEqual(entry.meta.id, Fx.id(910))
        XCTAssertEqual(entry.time, Fx.at("2027-03-29 09:05"))
        XCTAssertEqual(entry.actor, .app, "the app did it alone, not Nutzer and not Claude")
        XCTAssertEqual(entry.action, .move)
        XCTAssertEqual(entry.itemRef, .record(Fx.id(50)))
        XCTAssertEqual(entry.reason, moveReason)
        XCTAssertEqual(entry.before["start"], .string("2027-03-29T10:00:00.000Z"))
        XCTAssertEqual(entry.after["start"], .string("2027-03-29T14:00:00.000Z"))
        XCTAssertNil(entry.reaction, "nobody reacted to it: the app asked nobody")

        let back = try TideJSON.decoder.decode(LogEntry.self, from: TideJSON.encoder.encode(entry))
        XCTAssertEqual(back, entry, "the log entry survives the wire format unchanged")
    }




    func test_A0_5_aPinnedTaskAndAnEventAreNeverMovedAutomatically() {
        let s = snap([counter(moveKind, streak: 30, automatic: true)])
        var pinned = Fx.task()
        pinned.pinnedStart = Fx.at("2027-03-29 16:00")
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: pinned, in: s), .ask,
                       "a task Nutzer pinned to a time is never moved alone")
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: nil, in: s), .ask,
                       "no task means a calendar event, and the app never moves events")
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: s), .automatic,
                       "a task that is neither pinned nor an event follows the counter")
    }







    func test_A0_3_twoCountersOfOneKindDoNotLetTheOrderDecide() {
        let first = counter(moveKind, streak: 14, automatic: true)
        var second = counter(moveKind, streak: 14, automatic: true)
        second.meta.id = Fx.id(801)

        let off = Autonomy.switchedOff(moveKind: moveKind, in: snap([first, second]),
                                       now: Fx.at("2027-03-29 09:00"), by: .device("iphone"),
                                       newId: Fx.id(900))
        XCTAssertEqual(off.meta.id, Fx.id(800), "the counter with the lowest id is the one that is updated")
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: snap([off, second])), .ask,
                       "one counter of that kind is switched off, so the app asks")
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: snap([second, off])), .ask,
                       "the order of the records must not decide it")

        let no = answer(false, to: moveKind, in: snap([second, first]))
        XCTAssertEqual(no.meta.id, Fx.id(800), "a No updates the same counter, whatever the order")
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: snap([no, second])), .ask)
    }


    func test_A0_2_twoCountersThatAgreeAreAutomatic() {
        let first = counter(moveKind, streak: 14, automatic: true)
        var second = counter(moveKind, streak: 11, automatic: true)
        second.meta.id = Fx.id(801)
        XCTAssertEqual(Autonomy.decide(moveKind: moveKind, task: plainTask, in: snap([first, second])),
                       .automatic)
    }



    func test_A0_4_anActionWithoutATargetGivesNoEntry() {
        let action = Action(op: .move, target: nil, data: ["start": .string("2027-03-29T14:00:00.000Z")],
                            reason: moveReason, explicitFromNutzer: false)
        XCTAssertNil(Autonomy.logEntry(for: action, id: Fx.id(910), at: Fx.at("2027-03-29 09:05"),
                                       by: .device("iphone"), before: [:], after: [:]),
                     "no item, no entry: the log never points at itself")
    }
}
