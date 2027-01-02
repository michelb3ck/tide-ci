import XCTest
@testable import TideCore









final class RemindersSourceTests: XCTestCase {

    private let now = Fx.at("2027-01-04 09:00")
    private let writer = Writer.device("d1")
    private let inbox = "list-inbox"


    private func ids(_ reminderId: String) -> UUID {
        Fx.id(["r1": 901, "r2": 902, "r3": 903, "r4": 904, "r5": 905][reminderId] ?? 999)
    }

    private func row(_ id: String, list: String? = nil, title: String = "Milch kaufen",
                     notes: String = "", completed: Bool = false,
                     due: Date? = nil, dueHasTime: Bool = false, priority: Int = 0) -> RawReminder {
        RawReminder(reminderId: id, listId: list ?? inbox, title: title, notes: notes,
                    isCompleted: completed, due: due, dueHasTime: dueHasTime, priority: priority)
    }

    private func plan(_ rows: [RawReminder], stored: Set<String> = []) -> ReminderImport {
        RemindersRead.plan(rows, inboxListId: inbox, storedReminderIds: stored,
                           now: now, by: writer, idFor: ids)
    }



    func test_aNewInboxItemBecomesAnInboxTaskThatNamesItsReminder() {
        let out = plan([row("r1", title: "Milch kaufen")])
        XCTAssertEqual(out.toCreate.count, 1)
        guard let task = out.toCreate.first else { return XCTFail("no task was created") }
        XCTAssertEqual(task.title, "Milch kaufen")
        XCTAssertEqual(task.status, .inbox)
        XCTAssertEqual(task.createdVia, .siri)
        XCTAssertEqual(task.sourceReminderId, "r1")
        XCTAssertNil(task.inboxQuestion)
    }

    func test_theTaskIdIsTheOneTheCallerHandsIn() {
        let out = plan([row("r2")])
        XCTAssertEqual(out.toCreate.compactMap { $0.meta.id }, [Fx.id(902)])
    }

    func test_theTitleIsTrimmed() {
        let out = plan([row("r1", title: "  Milch kaufen\n")])
        XCTAssertEqual(out.toCreate.compactMap(\.title), ["Milch kaufen"])
    }

    func test_theNotesBecomeTheTasksNote() {
        let out = plan([row("r1", notes: "beim Edeka")])
        XCTAssertEqual(out.toCreate.compactMap(\.note), ["beim Edeka"])
    }

    func test_theDurationStartsAtTheAppsUnknownDurationAndStaysAnEstimate() {
        let out = plan([row("r1")])
        XCTAssertEqual(out.toCreate.compactMap(\.durationMin), [TaskDraft.startDurationMin])
        XCTAssertEqual(out.toCreate.compactMap(\.durationIsEstimate), [true])
    }

    func test_anItemWithAClockTimeIsPinnedToIt() {
        let out = plan([row("r1", due: Fx.at("2027-01-05 18:30"), dueHasTime: true)])
        XCTAssertEqual(out.toCreate.compactMap(\.pinnedStart), [Fx.at("2027-01-05 18:30")])
        XCTAssertEqual(out.toCreate.compactMap(\.deadline), [])
    }

    func test_anItemWithADayAndNoTimeBecomesASoftDeadline() {
        let out = plan([row("r1", due: Fx.at("2027-01-05 00:00"), dueHasTime: false)])
        XCTAssertEqual(out.toCreate.compactMap(\.deadline), [Fx.at("2027-01-05 00:00")])
        XCTAssertEqual(out.toCreate.compactMap(\.deadlineHard), [false])
        XCTAssertEqual(out.toCreate.compactMap(\.pinnedStart), [])
    }

    func test_anItemWithNoDueDateHasNeitherAPinnedStartNorADeadline() {
        let out = plan([row("r1")])
        XCTAssertEqual(out.toCreate.count, 1)
        XCTAssertEqual(out.toCreate.compactMap(\.pinnedStart), [])
        XCTAssertEqual(out.toCreate.compactMap(\.deadline), [])
    }

    func test_aHighPriorityItemIsImportant() {
        let out = plan([row("r1", priority: 1), row("r2", priority: 4)])
        XCTAssertEqual(out.toCreate.compactMap(\.important), [true, true])
    }

    func test_anItemWithNoHighPriorityIsNotImportant() {
        let out = plan([row("r1", priority: 0), row("r2", priority: 5), row("r3", priority: 9)])
        XCTAssertEqual(out.toCreate.compactMap(\.important), [false, false, false])
    }



    func test_anItemOfAnotherListIsNotInTheAnswerAtAll() {
        let out = plan([row("r5", list: "list-family")])
        XCTAssertEqual(out.toCreate, [])
        XCTAssertEqual(out.toDeleteInReminders, [])
        XCTAssertEqual(out.leftAlone, [])
    }

    func test_anItemTheAppAlreadyHoldsIsDeletedInRemindersAndNotImportedAgain() {
        let out = plan([row("r1")], stored: ["r1"])
        XCTAssertEqual(out.toCreate, [])
        XCTAssertEqual(out.toDeleteInReminders, ["r1"])
        XCTAssertEqual(out.leftAlone, [])
    }

    func test_anItemIsNeverCreatedAndDeletedInTheSameAnswer() {
        let out = plan([row("r1"), row("r2")], stored: ["r2"])
        let created = Set(out.toCreate.compactMap(\.sourceReminderId))
        XCTAssertEqual(created.intersection(Set(out.toDeleteInReminders)), [])
        XCTAssertEqual(created, ["r1"])
        XCTAssertEqual(out.toDeleteInReminders, ["r2"])
    }

    func test_aCompletedItemTheAppNeverStoredIsLeftAloneAndNotDeleted() {
        let out = plan([row("r1", completed: true)])
        XCTAssertEqual(out.toCreate, [])
        XCTAssertEqual(out.toDeleteInReminders, [])
        XCTAssertEqual(out.leftAlone, ["r1"])
    }

    func test_aCompletedItemTheAppAlreadyHoldsIsStillDeletedInReminders() {
        let out = plan([row("r1", completed: true)], stored: ["r1"])
        XCTAssertEqual(out.toDeleteInReminders, ["r1"])
        XCTAssertEqual(out.leftAlone, [])
    }

    func test_anItemWhoseTitleIsOnlySpacesIsLeftAloneAndNotDeleted() {
        let out = plan([row("r1", title: "   \n ")])
        XCTAssertEqual(out.toCreate, [])
        XCTAssertEqual(out.toDeleteInReminders, [])
        XCTAssertEqual(out.leftAlone, ["r1"])
    }

    func test_aTombstoneStillSaysTheItemWasStored() {
        var live = Fx.task(3); live.sourceReminderId = "r1"
        var gone = Fx.task(4); gone.sourceReminderId = "r2"; gone.meta.deleted = true
        let plain = Fx.task(5)
        XCTAssertEqual(RemindersRead.storedReminderIds(in: [live, gone, plain]), ["r1", "r2"])
    }



    func test_theSameItemTwiceInOneBatchBecomesOneTask() {
        let out = plan([row("r1", title: "Milch kaufen"), row("r1", title: "Brot kaufen")])
        XCTAssertEqual(out.toCreate.compactMap(\.title), ["Milch kaufen"])
        XCTAssertEqual(out.toDeleteInReminders, [])
        XCTAssertEqual(out.leftAlone, [])
    }

    func test_everyItemOfTheInboxIsInExactlyOneOfTheThreeLists() {
        let rows = [row("r1"), row("r2", completed: true), row("r3", title: "  "),
                    row("r4"), row("r5", list: "list-family")]
        let out = plan(rows, stored: ["r4"])
        let created = out.toCreate.compactMap(\.sourceReminderId)
        XCTAssertEqual(created, ["r1"])
        XCTAssertEqual(out.toDeleteInReminders, ["r4"])
        XCTAssertEqual(out.leftAlone, ["r2", "r3"])
        XCTAssertEqual(Set(created + out.toDeleteInReminders + out.leftAlone).count,
                       created.count + out.toDeleteInReminders.count + out.leftAlone.count)
    }

    func test_theAnswerIsSortedByReminderId() {
        let out = plan([row("r3"), row("r1"), row("r2", completed: true)])
        XCTAssertEqual(out.toCreate.compactMap(\.sourceReminderId), ["r1", "r3"])
        XCTAssertEqual(out.leftAlone, ["r2"])
    }

    func test_theOrderOfTheRowsDoesNotChangeTheAnswer() {
        let rows = [row("r1"), row("r2", completed: true), row("r3"), row("r4")]
        XCTAssertEqual(plan(rows, stored: ["r4"]), plan(rows.reversed(), stored: ["r4"]))
    }

    func test_twoCallsWithTheSameInputGiveTheSameAnswer() {
        let rows = [row("r1"), row("r2", due: Fx.at("2027-01-05 18:00"), dueHasTime: true)]
        XCTAssertEqual(plan(rows), plan(rows))
    }
}
