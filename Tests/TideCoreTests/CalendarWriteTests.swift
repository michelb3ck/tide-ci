import XCTest
@testable import TideCore












final class CalendarWriteTests: XCTestCase {




    private let t0 = Date(timeIntervalSince1970: 1_807_218_000)

    private func id(_ n: Int) -> UUID {
        UUID(uuidString: "00000000-0000-0000-0000-" + String(format: "%012d", n))!
    }

    private func cal(_ title: String, _ ident: String, writable: Bool = true,
                     subscribed: Bool = false, source: String = "iCloud") -> CalendarDescriptor {
        CalendarDescriptor(id: ident, title: title, isWritable: writable,
                           isSubscribed: subscribed, sourceName: source)
    }


    private func slot(_ n: Int, task: Int, at offsetMin: Int, eventId: String? = nil,
                      minutes: Int = 60) -> Slot {
        let start = t0.addingTimeInterval(Double(offsetMin) * 60)
        return Slot(meta: RecordMeta(id: id(n), createdAt: t0, updatedAt: t0,
                                     updatedBy: .device("test"), version: 1, deleted: false),
                    taskId: id(task), start: start,
                    end: start.addingTimeInterval(Double(minutes) * 60),
                    ekEventId: eventId, state: .planned, movedBy: nil)
    }

    private func row(_ eventId: String, _ title: String, at offsetMin: Int, minutes: Int = 60,
                     calendarId: String = "cal-tyde") -> RawCalendarEvent {
        let start = t0.addingTimeInterval(Double(offsetMin) * 60)
        return RawCalendarEvent(eventId: eventId, calendarId: calendarId, title: title,
                                start: start, end: start.addingTimeInterval(Double(minutes) * 60),
                                isAllDay: false)
    }

    private var titles: [UUID: String] { [id(90): "Lernen Analysis", id(91): "Protokoll schreiben"] }



    func test_theCalendarTydeIsTheTargetWhenItIsThere() {
        let calendars = [cal("Privat", "cal-1"), cal("Tyde", "cal-tyde"), cal("Familie", "cal-2")]

        XCTAssertEqual(CalendarWrite.target(in: calendars), .existing(calendarId: "cal-tyde"))
    }

    func test_aCalendarNamedTydeThatMayNotBeWrittenIntoIsNotTheTarget() {
        let calendars = [cal("Tyde", "cal-readonly", writable: false), cal("Privat", "cal-1")]

        XCTAssertEqual(CalendarWrite.target(in: calendars), .create(sourceName: "iCloud"),
                       "a calendar Tyde may not write into cannot hold its slots")
    }





    func test_aCalendarNamedTydeInAForeignSourceIsNotTheTarget() {
        let calendars = [cal("Tyde", "cal-exchange-tyde", source: "Exchange"),
                         cal("Privat", "cal-1", source: "iCloud")]

        XCTAssertEqual(CalendarWrite.target(in: calendars), .create(sourceName: "iCloud"),
                       "a calendar titled Tyde in a work account was taken as the app's own")
    }


    func test_aForeignTydeWithNoUsableSourceIsStillImpossible() {
        let calendars = [cal("Tyde", "cal-google-tyde", source: "Google"),
                         cal("Arbeit", "cal-2", source: "Exchange")]

        XCTAssertEqual(CalendarWrite.target(in: calendars), .impossible)
    }

    func test_withoutTydeTheICloudSourceIsTheOneToMakeItIn() {
        let calendars = [cal("Privat", "cal-1", source: "Local"),
                         cal("Familie", "cal-2", source: "iCloud")]

        XCTAssertEqual(CalendarWrite.target(in: calendars), .create(sourceName: "iCloud"))
    }

    func test_withoutAnICloudOrLocalSourceThereIsNowhereToMakeTydeIn() {
        let calendars = [cal("Privat", "cal-1", source: "Zuhause"),
                         cal("Arbeit", "cal-2", source: "Exchange")]

        XCTAssertEqual(CalendarWrite.target(in: calendars), .impossible,
                       "spec chapter 1: the slots live in an own iCloud calendar, and the work "
                       + "account is out of scope -- an Exchange source may not hold them")
    }

    func test_theLocalSourceHoldsTydeWhenThereIsNoICloudOne() {
        let calendars = [cal("Arbeit", "cal-2", source: "Exchange"),
                         cal("Privat", "cal-1", source: "Local")]

        XCTAssertEqual(CalendarWrite.target(in: calendars), .create(sourceName: "Local"),
                       "a simulator and a free Apple ID have no iCloud source at all, and slice "
                       + "1.1b has to be testable there (brief 1.1: a writable local or iCloud source)")
    }

    func test_iCloudBeatsTheLocalSource() {
        let calendars = [cal("Privat", "cal-1", source: "Local"),
                         cal("Familie", "cal-2", source: "iCloud")]

        XCTAssertEqual(CalendarWrite.target(in: calendars), .create(sourceName: "iCloud"),
                       "on a real device the calendar has to reach Apple Calendar and the watch")
    }

    func test_aSecondICloudCalendarDoesNotChangeTheSourceToMakeTydeIn() {
        let calendars = [cal("Arbeit", "cal-2", source: "Exchange"),
                         cal("Privat", "cal-1", source: "iCloud"),
                         cal("Familie", "cal-3", source: "iCloud")]

        XCTAssertEqual(CalendarWrite.target(in: calendars), .create(sourceName: "iCloud"))
    }

    func test_aSubscribedOrReadOnlyCalendarIsNoSourceToMakeTydeIn() {
        let calendars = [cal("Feiertage", "cal-1", subscribed: true, source: "Abos"),
                         cal("Stundenplan", "cal-2", writable: false, source: "Uni")]

        XCTAssertEqual(CalendarWrite.target(in: calendars), .impossible)
        XCTAssertEqual(CalendarWrite.target(in: []), .impossible)
    }



    func test_aSlotSaysItsTasksTitleItsOwnTimesAndTheLinkBackToTheTask() {
        let draft = CalendarWrite.draft(for: slot(1, task: 90, at: 0), title: "Lernen Analysis")

        XCTAssertEqual(draft.slotId, id(1))
        XCTAssertEqual(draft.title, "Lernen Analysis")
        XCTAssertEqual(draft.start, t0)
        XCTAssertEqual(draft.end, t0.addingTimeInterval(3600))
        XCTAssertEqual(draft.url, "tyde://task/00000000-0000-0000-0000-000000000090",
                       "the link back is lower case, and it names the task and not the slot")
    }



    func test_aPlanWithNoEventsYetIsAllToCreate() {
        let slots = [slot(1, task: 90, at: 0), slot(2, task: 91, at: 120)]

        let changes = CalendarWrite.changes(for: slots, titles: titles, existing: [], ours: [])

        XCTAssertEqual(changes.toCreate, slots.map { CalendarWrite.draft(for: $0, title: titles[$0.taskId]!) })
        XCTAssertEqual(changes.toUpdate, [])
        XCTAssertEqual(changes.toDelete, [])
        XCTAssertEqual(changes.unchanged, [])
        XCTAssertEqual(changes.vanished, [])
    }

    func test_anEventThatAlreadySaysTheRightThingIsLeftAlone() {
        let slots = [slot(1, task: 90, at: 0, eventId: "ev-1")]

        let changes = CalendarWrite.changes(for: slots, titles: titles,
                                            existing: [row("ev-1", "Lernen Analysis", at: 0)],
                                            ours: ["ev-1"])

        XCTAssertEqual(changes.unchanged, ["ev-1"])
        XCTAssertEqual(changes.toCreate, [])
        XCTAssertEqual(changes.toUpdate, [])
        XCTAssertEqual(changes.toDelete, [])
    }




    func test_aDifferentTitleStartOrEndIsAChange() {
        let s = slot(1, task: 90, at: 0, eventId: "ev-1")
        func update(_ existing: RawCalendarEvent) -> [SlotEventChange] {
            CalendarWrite.changes(for: [s], titles: titles, existing: [existing], ours: ["ev-1"]).toUpdate
        }
        let wanted = [SlotEventChange(eventId: "ev-1",
                                      draft: CalendarWrite.draft(for: s, title: "Lernen Analysis"))]

        XCTAssertEqual(update(row("ev-1", "Protokoll schreiben", at: 0)), wanted, "a renamed task")
        XCTAssertEqual(update(row("ev-1", "Lernen Analysis", at: 30)), wanted, "a moved slot")
        XCTAssertEqual(update(row("ev-1", "Lernen Analysis", at: 0, minutes: 90)), wanted, "a longer slot")
    }

    func test_anEventOfASlotThatIsGoneIsDeleted() {
        let changes = CalendarWrite.changes(for: [slot(1, task: 90, at: 0, eventId: "ev-1")],
                                            titles: titles,
                                            existing: [row("ev-1", "Lernen Analysis", at: 0),
                                                       row("ev-2", "Protokoll schreiben", at: 120)],
                                            ours: ["ev-1", "ev-2"])

        XCTAssertEqual(changes.toDelete, ["ev-2"], "the task it belonged to is not planned any more")
        XCTAssertEqual(changes.unchanged, ["ev-1"])
    }

    func test_anEventTydeNeverMadeIsNeverDeleted() {
        let changes = CalendarWrite.changes(for: [], titles: titles,
                                            existing: [row("ev-1", "Lernen Analysis", at: 0),
                                                       row("by-hand", "Geburtstag", at: 60)],
                                            ours: ["ev-1"])

        XCTAssertEqual(changes.toDelete, ["ev-1"],
                       "only what Tyde wrote itself; the other one is Nutzer's own event")
    }

    func test_whatIsToBeDeletedIsSaidOnceAndInOneOrder() {
        let rows = [row("ev-3", "c", at: 0), row("ev-1", "a", at: 60), row("ev-2", "b", at: 120)]

        let changes = CalendarWrite.changes(for: [], titles: titles, existing: rows + [rows[0]],
                                            ours: ["ev-1", "ev-2", "ev-3"])

        XCTAssertEqual(changes.toDelete, ["ev-1", "ev-2", "ev-3"])
    }

    func test_aSlotWhoseEventSomebodyDeletedIsReportedAndNotWrittenAgain() {
        let changes = CalendarWrite.changes(for: [slot(1, task: 90, at: 0, eventId: "ev-1")],
                                            titles: titles, existing: [], ours: ["ev-1"])

        XCTAssertEqual(changes.vanished, [id(1)])
        XCTAssertEqual(changes.toCreate, [], "no silent re-planning: the app decides what that means")
        XCTAssertEqual(changes.toDelete, [])
        XCTAssertEqual(changes.unchanged, [])
    }

    func test_aSlotWhoseTaskIsUnknownGetsNoEventAndLosesTheOneItHad() {
        let slots = [slot(1, task: 90, at: 0), slot(2, task: 99, at: 120, eventId: "ev-2")]

        let changes = CalendarWrite.changes(for: slots, titles: titles,
                                            existing: [row("ev-2", "weg", at: 120)],
                                            ours: ["ev-2"])

        XCTAssertEqual(changes.toCreate, [CalendarWrite.draft(for: slots[0], title: "Lernen Analysis")])
        XCTAssertEqual(changes.toDelete, ["ev-2"], "an event with no text to say is worse than none")
        XCTAssertEqual(changes.vanished, [])
    }

    func test_theAnswerKeepsThePlansOwnOrder() {
        let slots = [slot(3, task: 91, at: 240), slot(1, task: 90, at: 0), slot(2, task: 91, at: 120)]

        let changes = CalendarWrite.changes(for: slots, titles: titles, existing: [], ours: [])

        XCTAssertEqual(changes.toCreate.map(\.slotId), [id(3), id(1), id(2)])
    }

    func test_nothingPlannedAndNothingInTheCalendarIsNothingToDo() {
        let changes = CalendarWrite.changes(for: [], titles: [:], existing: [], ours: [])

        XCTAssertEqual(changes, CalendarChanges(toCreate: [], toUpdate: [], toDelete: [],
                                                unchanged: [], vanished: []))
    }

    func test_twoCallsOnTheSameInputAnswerEqually() {
        let slots = [slot(1, task: 90, at: 0, eventId: "ev-1"), slot(2, task: 91, at: 120)]
        let existing = [row("ev-1", "Lernen Analysis", at: 30), row("ev-9", "alt", at: 300),
                        row("ev-4", "alt", at: 360), row("ev-7", "alt", at: 420),
                        row("ev-2", "alt", at: 480), row("ev-5", "alt", at: 540)]
        let ours: Set<String> = ["ev-1", "ev-9", "ev-4", "ev-7", "ev-2", "ev-5"]

        let first = CalendarWrite.changes(for: slots, titles: titles, existing: existing, ours: ours)

        XCTAssertEqual(first.toDelete, ["ev-2", "ev-4", "ev-5", "ev-7", "ev-9"],
                       "five of them are to delete, so an unordered answer would show here")
        XCTAssertEqual(first, CalendarWrite.changes(for: slots, titles: titles, existing: existing,
                                                    ours: ours))
    }

    func test_aSecondSlotCarryingTheSameEventIdGetsAnEventOfItsOwn() {
        let slots = [slot(1, task: 90, at: 0, eventId: "ev-1"),
                     slot(2, task: 91, at: 120, eventId: "ev-1")]

        let changes = CalendarWrite.changes(for: slots, titles: titles,
                                            existing: [row("ev-1", "Lernen Analysis", at: 0)],
                                            ours: ["ev-1"])

        XCTAssertEqual(changes.unchanged, ["ev-1"], "the first slot keeps the event")
        XCTAssertEqual(changes.toUpdate, [], "one event cannot say two slots, and flipping it "
                                            + "between them on every run is the worst answer")
        XCTAssertEqual(changes.toCreate,
                       [CalendarWrite.draft(for: slots[1], title: "Protokoll schreiben")],
                       "the second slot needs an event of its own")
        XCTAssertEqual(changes.toDelete, [])
    }







    func test_aReadOnlyCalendarInAnOwnSourceIsNoProofThatTheSourceTakesTyde() {
        let calendars = [cal("Familie", "cal-1", writable: false, source: "iCloud"),
                         cal("Geburtstage", "cal-2", writable: false, source: "Local")]

        XCTAssertEqual(CalendarWrite.target(in: calendars), .impossible,
                       "neither calendar may be written into, so neither says the source would "
                       + "take the calendar Tyde")
    }





    func test_aSubscribedCalendarInAnOwnSourceIsNoProofThatTheSourceTakesTyde() {
        let calendars = [cal("Feiertage", "cal-1", subscribed: true, source: "iCloud")]

        XCTAssertEqual(CalendarWrite.target(in: calendars), .impossible,
                       "a feed is not a calendar of Nutzer's own, whatever source it sits in")
    }





    func test_theLinkBackIsLowerCaseEvenWhenTheTasksUuidHasLettersInIt() {
        let taskId = UUID(uuidString: "0ABCDEF0-1234-4321-ABCD-EF0123456789")!
        var s = slot(1, task: 90, at: 0)
        s.taskId = taskId

        XCTAssertEqual(CalendarWrite.draft(for: s, title: "Lernen Analysis").url,
                       "tyde://task/0abcdef0-1234-4321-abcd-ef0123456789",
                       "the uuid is lower case in the link, letters included")
    }





    func test_ofTwoRowsUnderOneEventIdTheFirstIsTheOneCompared() {
        let s = slot(1, task: 90, at: 0, eventId: "ev-1")
        let changes = CalendarWrite.changes(for: [s], titles: titles,
                                            existing: [row("ev-1", "Lernen Analysis", at: 0),
                                                       row("ev-1", "Lernen Analysis", at: 120)],
                                            ours: ["ev-1"])

        XCTAssertEqual(changes.unchanged, ["ev-1"],
                       "the first row says what the slot says, and a second row under the same id "
                       + "does not turn that into a change")
        XCTAssertEqual(changes.toUpdate, [])
        XCTAssertEqual(changes.toCreate, [])
    }




    func test_aSlotThatOnlyStartsAtAnotherTimeIsAChange() {
        let s = slot(1, task: 90, at: 30, eventId: "ev-1", minutes: 30)

        let changes = CalendarWrite.changes(for: [s], titles: titles,
                                            existing: [row("ev-1", "Lernen Analysis", at: 0)],
                                            ours: ["ev-1"])

        XCTAssertEqual(changes.toUpdate,
                       [SlotEventChange(eventId: "ev-1",
                                        draft: CalendarWrite.draft(for: s,
                                                                   title: "Lernen Analysis"))],
                       "the event ends at the same minute and starts half an hour later, so the "
                       + "start is the only thing that says it changed")
        XCTAssertEqual(changes.unchanged, [])
    }





    func test_anEventIdTydeWroteButTheCalendarNoLongerHoldsIsNotDeletedAgain() {
        let changes = CalendarWrite.changes(for: [], titles: titles,
                                            existing: [row("ev-1", "Lernen Analysis", at: 0)],
                                            ours: ["ev-1", "ev-gone"])

        XCTAssertEqual(changes.toDelete, ["ev-1"],
                       "ev-gone is not in the calendar any more, so there is nothing to delete")
    }
}
