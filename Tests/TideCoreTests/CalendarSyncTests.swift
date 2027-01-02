import XCTest
@testable import TideCore









final class CalendarSyncTests: XCTestCase {


    private let t0 = Date(timeIntervalSince1970: 1_807_218_000)
    private var now: Date { t0.addingTimeInterval(86_400) }
    private let writer: Writer = .device("iphone")

    private func id(_ n: Int) -> UUID {
        UUID(uuidString: "00000000-0000-0000-0000-" + String(format: "%012d", n))!
    }

    private func meta(_ n: Int, deleted: Bool = false) -> RecordMeta {
        RecordMeta(id: id(n), createdAt: t0, updatedAt: t0, updatedBy: .device("mac"),
                   version: 7, deleted: deleted)
    }

    private func slot(_ n: Int, task: Int, at offsetMin: Int, eventId: String? = nil,
                      minutes: Int = 60, state: SlotState = .planned,
                      movedBy: Mover? = nil, deleted: Bool = false) -> Slot {
        let start = t0.addingTimeInterval(Double(offsetMin) * 60)
        return Slot(meta: meta(n, deleted: deleted), taskId: id(task), start: start,
                    end: start.addingTimeInterval(Double(minutes) * 60),
                    ekEventId: eventId, state: state, movedBy: movedBy)
    }

    private func row(_ eventId: String, at offsetMin: Int, minutes: Int = 60,
                     title: String = "Lernen Analysis", isAllDay: Bool = false) -> RawCalendarEvent {
        let start = t0.addingTimeInterval(Double(offsetMin) * 60)
        return RawCalendarEvent(eventId: eventId, calendarId: "cal-tyde", title: title,
                                start: start, end: start.addingTimeInterval(Double(minutes) * 60),
                                isAllDay: isAllDay)
    }



    private func written(_ slots: [Slot]) -> [UUID: TimeWindow] {
        Dictionary(uniqueKeysWithValues: slots.compactMap { slot in
            slot.ekEventId == nil ? nil : (slot.meta.id, TimeWindow(start: slot.start, end: slot.end))
        })
    }

    private func task(_ n: Int, status: TaskStatus = .planned, pinnedStart: Date? = nil,
                      question: String? = nil) -> TideTask {
        TideTask(meta: meta(n), title: "Lernen Analysis", kindId: nil, areaId: nil, durationMin: 60,
                 durationIsEstimate: false, deadline: nil, deadlineHard: false, important: false,
                 pinnedStart: pinnedStart, repeatRuleId: nil, dependsOn: [], groupId: nil,
                 groupIndex: nil, groupTotal: nil, status: status, inboxQuestion: question,
                 note: "", subSteps: [], createdVia: .app, sourceReminderId: nil)
    }



    func test_anEventThatStillSaysWhatTydeWroteIsUntouched() {
        let slots = [slot(1, task: 90, at: 0, eventId: "ev-1")]

        let back = CalendarSync.readBack(slots: slots, existing: [row("ev-1", at: 0)],
                                         lastWritten: written(slots))

        XCTAssertEqual(back.unchanged, [id(1)])
        XCTAssertEqual(back.moved, [])
        XCTAssertEqual(back.lost, [])
        XCTAssertEqual(back.withoutEvent, [])
        XCTAssertEqual(back.withoutBaseline, [])
    }

    func test_anEventAwayFromWhatTydeWroteIsAMoveWithTheCalendarsOwnTimes() {
        let slots = [slot(1, task: 90, at: 0, eventId: "ev-1")]

        let back = CalendarSync.readBack(slots: slots, existing: [row("ev-1", at: 90, minutes: 45)],
                                         lastWritten: written(slots))

        XCTAssertEqual(back.moved, [SlotMovedOutside(slotId: id(1), taskId: id(90), eventId: "ev-1",
                                                     newStart: t0.addingTimeInterval(90 * 60),
                                                     newEnd: t0.addingTimeInterval(135 * 60))])
        XCTAssertEqual(back.unchanged, [])
    }

    func test_anEventThatOnlyGotLongerIsAMoveToo() {
        let slots = [slot(1, task: 90, at: 0, eventId: "ev-1")]

        let back = CalendarSync.readBack(slots: slots, existing: [row("ev-1", at: 0, minutes: 90)],
                                         lastWritten: written(slots))

        XCTAssertEqual(back.moved.map(\.newEnd), [t0.addingTimeInterval(90 * 60)])
        XCTAssertEqual(back.unchanged, [], "the start alone does not say the event is untouched")
    }





    func test_anEventThatOnlyStartsLaterIsAMoveToo() {
        let slots = [slot(1, task: 90, at: 0, eventId: "ev-1")]

        let back = CalendarSync.readBack(slots: slots, existing: [row("ev-1", at: 30, minutes: 30)],
                                         lastWritten: written(slots))

        XCTAssertEqual(back.moved, [SlotMovedOutside(slotId: id(1), taskId: id(90), eventId: "ev-1",
                                                     newStart: t0.addingTimeInterval(30 * 60),
                                                     newEnd: t0.addingTimeInterval(60 * 60))],
                       "it ends at the same minute as before, so the start is the only thing that "
                       + "says Nutzer touched it")
        XCTAssertEqual(back.unchanged, [], "the end alone does not say the event is untouched")
    }





    func test_thePlanMovingOnItsOwnIsNotAMoveOfNutzers() {
        let replanned = slot(1, task: 90, at: 120, eventId: "ev-1")
        let whatWeWrote = [id(1): TimeWindow(start: t0, end: t0.addingTimeInterval(3600))]

        let back = CalendarSync.readBack(slots: [replanned], existing: [row("ev-1", at: 0)],
                                         lastWritten: whatWeWrote)

        XCTAssertEqual(back.moved, [], "the calendar still says exactly what Tyde put there")
        XCTAssertEqual(back.unchanged, [id(1)], "the write half will push the new time out")
    }

    func test_aSlotWithAnEventButNoBaselineDecidesNothing() {
        let back = CalendarSync.readBack(slots: [slot(1, task: 90, at: 0, eventId: "ev-1")],
                                         existing: [row("ev-1", at: 300)], lastWritten: [:])

        XCTAssertEqual(back.withoutBaseline, [id(1)])
        XCTAssertEqual(back.moved, [], "with no baseline a difference cannot be told from his hand")
        XCTAssertEqual(back.unchanged, [])
        XCTAssertEqual(back.lost, [])
    }

    func test_anEventWithAnotherTitleIsNoMove() {
        let slots = [slot(1, task: 90, at: 0, eventId: "ev-1")]

        let back = CalendarSync.readBack(slots: slots,
                                         existing: [row("ev-1", at: 0, title: "etwas anderes")],
                                         lastWritten: written(slots))

        XCTAssertEqual(back.unchanged, [id(1)], "the title belongs to the write half, not here")
        XCTAssertEqual(back.moved, [])
    }

    func test_anEventThatIsGoneIsALoss() {
        let slots = [slot(1, task: 90, at: 0, eventId: "ev-1")]

        let back = CalendarSync.readBack(slots: slots, existing: [row("ev-2", at: 0)],
                                         lastWritten: written(slots))

        XCTAssertEqual(back.lost, [SlotLostOutside(slotId: id(1), taskId: id(90), eventId: "ev-1")])
        XCTAssertEqual(back.unchanged, [])
        XCTAssertEqual(back.moved, [])
    }

    func test_aSlotWithNoEventYetHasNothingToReadBack() {
        let back = CalendarSync.readBack(slots: [slot(1, task: 90, at: 0)], existing: [],
                                         lastWritten: [:])

        XCTAssertEqual(back.withoutEvent, [id(1)])
        XCTAssertEqual(back.lost, [], "a slot that was never written is not a slot somebody deleted")
        XCTAssertEqual(back.withoutBaseline, [], "a slot with no event needs no baseline")
    }

    func test_aTombstoneSlotIsInNoListAtAll() {
        let slots = [slot(1, task: 90, at: 0, eventId: "ev-1", deleted: true),
                     slot(2, task: 91, at: 120, deleted: true)]

        let back = CalendarSync.readBack(slots: slots, existing: [row("ev-1", at: 0)],
                                         lastWritten: written(slots))

        XCTAssertEqual(back, CalendarReadBack(moved: [], lost: [], unchanged: [], withoutEvent: [],
                                              withoutBaseline: []))
    }

    func test_aRowNoSlotClaimsIsNotThisFunctionsBusiness() {
        let back = CalendarSync.readBack(slots: [], existing: [row("by-hand", at: 0)],
                                         lastWritten: [:])

        XCTAssertEqual(back, CalendarReadBack(moved: [], lost: [], unchanged: [], withoutEvent: [],
                                              withoutBaseline: []))
    }



    func test_everyListKeepsTheOrderOfTheSlots() {
        let slots = [slot(6, task: 91, at: 600, eventId: "ev-6"), slot(3, task: 91, at: 240, eventId: "ev-3"),
                     slot(9, task: 90, at: 900), slot(1, task: 90, at: 0),
                     slot(2, task: 91, at: 120, eventId: "ev-2"), slot(8, task: 90, at: 840, eventId: "ev-8"),
                     slot(4, task: 90, at: 360, eventId: "ev-4"), slot(7, task: 91, at: 720, eventId: "ev-7"),
                     slot(5, task: 90, at: 480, eventId: "ev-5")]

        var base = written(slots)
        base[id(8)] = nil
        let back = CalendarSync.readBack(
            slots: slots,
            existing: [row("ev-4", at: 400), row("ev-8", at: 840), row("ev-6", at: 600),
                       row("ev-3", at: 240), row("ev-2", at: 130)],
            lastWritten: base)

        XCTAssertEqual(back.moved.map(\.slotId), [id(2), id(4)])
        XCTAssertEqual(back.unchanged, [id(6), id(3)])
        XCTAssertEqual(back.lost.map(\.slotId), [id(7), id(5)])
        XCTAssertEqual(back.withoutEvent, [id(9), id(1)])
        XCTAssertEqual(back.withoutBaseline, [id(8)])
    }

    func test_theSameEventIdTwiceIsReadFromTheFirstRow() {
        let slots = [slot(1, task: 90, at: 0, eventId: "ev-1")]

        let back = CalendarSync.readBack(slots: slots,
                                         existing: [row("ev-1", at: 0), row("ev-1", at: 300)],
                                         lastWritten: written(slots))

        XCTAssertEqual(back.unchanged, [id(1)])
        XCTAssertEqual(back.moved, [])
    }



    func test_aMoveTakesTheNewTimeAndPinsTheTaskToIt() {
        let s = slot(1, task: 90, at: 0, eventId: "ev-1")
        let move = SlotMovedOutside(slotId: id(1), taskId: id(90), eventId: "ev-1",
                                    newStart: t0.addingTimeInterval(90 * 60),
                                    newEnd: t0.addingTimeInterval(135 * 60))

        let (slot2, task2) = CalendarSync.applyMove(move, to: s, task: task(90), now: now, writer: writer)

        XCTAssertEqual(slot2.start, t0.addingTimeInterval(90 * 60))
        XCTAssertEqual(slot2.end, t0.addingTimeInterval(135 * 60))
        XCTAssertEqual(slot2.movedBy, .nutzer)
        XCTAssertEqual(slot2.state, .planned, "a planned slot stays planned; .moved is the app's own case")
        XCTAssertEqual(task2.pinnedStart, t0.addingTimeInterval(90 * 60), "his decision counts as pinned")
        XCTAssertEqual(task2.status, .planned)
        XCTAssertNil(task2.inboxQuestion, "A1.3 asks no question")
    }

    func test_aMoveStampsBothRecordsAndKeepsTheirVersion() {
        let s = slot(1, task: 90, at: 0, eventId: "ev-1")
        let move = SlotMovedOutside(slotId: id(1), taskId: id(90), eventId: "ev-1",
                                    newStart: t0.addingTimeInterval(60), newEnd: t0.addingTimeInterval(3660))

        let (slot2, task2) = CalendarSync.applyMove(move, to: s, task: task(90), now: now, writer: writer)

        XCTAssertEqual([slot2.meta.updatedAt, task2.meta.updatedAt], [now, now])
        XCTAssertEqual(slot2.meta.updatedBy, writer)
        XCTAssertEqual(task2.meta.updatedBy, writer)
        XCTAssertEqual([slot2.meta.version, task2.meta.version], [7, 7], "the version is the server's")
        XCTAssertEqual([slot2.meta.createdAt, task2.meta.createdAt], [t0, t0])
        XCTAssertFalse(slot2.meta.deleted)
    }

    func test_aMoveMeantForAnotherSlotOrTaskWritesNothing() {
        let s = slot(1, task: 90, at: 0, eventId: "ev-1")
        let t = task(90)
        let wrongSlot = SlotMovedOutside(slotId: id(2), taskId: id(90), eventId: "ev-1",
                                         newStart: now, newEnd: now)
        let wrongTask = SlotMovedOutside(slotId: id(1), taskId: id(91), eventId: "ev-1",
                                         newStart: now, newEnd: now)

        let a = CalendarSync.applyMove(wrongSlot, to: s, task: t, now: now, writer: writer)
        let b = CalendarSync.applyMove(wrongTask, to: s, task: t, now: now, writer: writer)

        XCTAssertEqual(a.slot, s); XCTAssertEqual(a.task, t)
        XCTAssertEqual(b.slot, s); XCTAssertEqual(b.task, t)
    }



    func test_aLostEventEndsTheSlotAndPutsTheTaskIntoTheInbox() {
        let s = slot(1, task: 90, at: 0, eventId: "ev-1")
        let loss = SlotLostOutside(slotId: id(1), taskId: id(90), eventId: "ev-1")

        let (slot2, task2) = CalendarSync.applyLoss(loss, to: s, task: task(90, pinnedStart: t0),
                                                    question: "Du hast den Termin gelöscht. Neu planen?",
                                                    now: now, writer: writer)

        XCTAssertTrue(slot2.meta.deleted)
        XCTAssertEqual(slot2.start, t0, "its old time stays readable")
        XCTAssertEqual(task2.status, .inbox)
        XCTAssertEqual(task2.inboxQuestion, "Du hast den Termin gelöscht. Neu planen?")
        XCTAssertNil(task2.pinnedStart, "a slot that is gone pins nothing")
        XCTAssertEqual([slot2.meta.updatedAt, task2.meta.updatedAt], [now, now])
        XCTAssertEqual([slot2.meta.version, task2.meta.version], [7, 7])
    }

    func test_aLossMeantForAnotherSlotOrTaskWritesNothing() {
        let s = slot(1, task: 90, at: 0, eventId: "ev-1")
        let t = task(90)

        let a = CalendarSync.applyLoss(SlotLostOutside(slotId: id(2), taskId: id(90), eventId: "ev-1"),
                                       to: s, task: t, question: "x", now: now, writer: writer)
        let b = CalendarSync.applyLoss(SlotLostOutside(slotId: id(1), taskId: id(91), eventId: "ev-1"),
                                       to: s, task: t, question: "x", now: now, writer: writer)

        XCTAssertEqual(a.slot, s); XCTAssertEqual(a.task, t)
        XCTAssertEqual(b.slot, s); XCTAssertEqual(b.task, t)
    }

    func test_nothingPlannedAndNothingInTheCalendarIsNothingToDo() {
        XCTAssertEqual(CalendarSync.readBack(slots: [], existing: [], lastWritten: [:]),
                       CalendarReadBack(moved: [], lost: [], unchanged: [], withoutEvent: [],
                                        withoutBaseline: []))
    }

    func test_twoCallsOnTheSameInputAnswerEqually() {
        let slots = [slot(1, task: 90, at: 0, eventId: "ev-1"), slot(2, task: 91, at: 120, eventId: "ev-2"),
                     slot(3, task: 91, at: 240, eventId: "ev-3"), slot(4, task: 90, at: 360)]
        let existing = [row("ev-2", at: 130), row("ev-1", at: 0)]
        let base = written(slots)

        XCTAssertEqual(CalendarSync.readBack(slots: slots, existing: existing, lastWritten: base),
                       CalendarSync.readBack(slots: slots, existing: existing, lastWritten: base))
    }
}
