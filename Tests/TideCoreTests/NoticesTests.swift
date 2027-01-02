import XCTest
@testable import TideCore













final class NoticesTests: XCTestCase {




    private func uni() -> Area { Fx.area(1, name: "Uni") }


    private func privat(lead: Int = 0, events: Bool = true, tasks: Bool = true, visible: Bool = true) -> Area {
        var a = Fx.area(51, name: "Privat")
        a.sourceCalendarIds = ["cal-privat"]
        a.notifyLeadMin = lead
        a.notifyEvents = events
        a.notifyTasks = tasks
        a.visibleByDefault = visible
        return a
    }


    private func task(_ n: Int, area: Int?, title: String = "Lernen Analysis", duration: Int = 90,
                      status: TaskStatus = .open) -> TideTask {
        var t = Fx.task(n, title: title, kind: 2, area: area ?? 1)
        t.areaId = area.map { Fx.id($0) }
        t.deadline = nil
        t.durationMin = duration
        t.status = status
        return t
    }

    private func slot(_ n: Int, task t: Int, _ start: String, _ end: String,
                      state: SlotState = .planned) -> Slot {
        Slot(meta: Fx.meta(n), taskId: Fx.id(t), start: Fx.at(start), end: Fx.at(end),
             ekEventId: nil, state: state, movedBy: nil)
    }

    private func event(_ n: Int, calendar: String, _ start: String, _ end: String,
                       title: String = "Vorlesung", allDay: Bool = false) -> ExternalEvent {
        ExternalEvent(ekEventId: "ek-\(n)", calendarId: calendar, title: title,
                      start: Fx.at(start), end: Fx.at(end), isAllDay: allDay, isBlocker: false)
    }

    private func snap(areas: [Area], tasks: [TideTask] = [], slots: [Slot] = [],
                      events: [ExternalEvent] = [], kinds: [Kind] = [Fx.kind()]) -> Snapshot {
        Snapshot(timeZoneId: "Europe/Berlin",
                 dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                 areas: areas, kinds: kinds, tasks: tasks, slots: slots, events: events,
                 repeatRules: [], rules: [], autonomy: [])
    }


    private func silentKind(_ n: Int = 2, deleted: Bool = false) -> Kind {
        var k = Fx.kind(n, name: "Vorlesung")
        k.notifySilent = true
        k.meta.deleted = deleted
        return k
    }


    private func notices(_ bundles: [NoticeBundle]) -> [Notice] { bundles.flatMap(\.notices) }

    private func subjects(_ bundles: [NoticeBundle]) -> [NoticeSubject] { notices(bundles).map(\.subject) }



    func test_A5_1_eventFiresItsAreasLeadBeforeTheStart() {
        let s = snap(areas: [uni()], events: [event(4, calendar: "cal-uni", "2027-03-29 10:00", "2027-03-29 11:30")])
        let plan = Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])

        XCTAssertEqual(plan.count, 1)
        XCTAssertEqual(subjects(plan), [.eventStart(ekEventId: "ek-4")])
        XCTAssertEqual(notices(plan).first?.fireAt, Fx.at("2027-03-29 09:50"))
        XCTAssertEqual(notices(plan).first?.title, "Vorlesung")
        XCTAssertEqual(notices(plan).first?.areaId, Fx.id(1))
        XCTAssertEqual(notices(plan).first?.actions, [], "an event notice asks nothing, so it carries no button")
        XCTAssertEqual(notices(plan).first?.isReminder, false)
    }

    func test_A5_1_aLeadOfZeroFiresAtTheStartItself() {
        let s = snap(areas: [uni(), privat(lead: 0)],
                     events: [event(5, calendar: "cal-privat", "2027-03-29 10:00", "2027-03-29 11:00", title: "Zahnarzt")])
        let plan = Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])

        XCTAssertEqual(notices(plan).map(\.fireAt), [Fx.at("2027-03-29 10:00")])
        XCTAssertEqual(notices(plan).first?.areaId, Fx.id(51))
    }

    func test_A5_1_eventInNoAreaFiresTenMinutesBefore() {
        let s = snap(areas: [uni()],
                     events: [event(6, calendar: "cal-fremd", "2027-03-29 10:00", "2027-03-29 11:00", title: "Geburtstag")])
        let plan = Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])

        XCTAssertEqual(notices(plan).map(\.fireAt), [Fx.at("2027-03-29 09:50")])
        XCTAssertNil(notices(plan).first?.areaId)
    }

    func test_A5_1_slotFiresAtItsStartWithNoLead() {
        let s = snap(areas: [uni()], tasks: [task(3, area: 1)],
                     slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30")])
        let plan = Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])

        XCTAssertEqual(subjects(plan), [.slotStart(slotId: Fx.id(10))])
        XCTAssertEqual(notices(plan).first?.fireAt, Fx.at("2027-03-29 14:00"))
        XCTAssertEqual(notices(plan).first?.title, "Lernen Analysis")
        XCTAssertEqual(notices(plan).first?.actions, [.start, .later, .done])
    }

    func test_A5_1_allDayEventGetsNoNotice() {
        let s = snap(areas: [uni()],
                     events: [event(7, calendar: "cal-uni", "2027-03-29 00:00", "2027-03-30 00:00",
                                    title: "Feiertag", allDay: true)])
        XCTAssertEqual(Notices.plan(s, now: Fx.at("2027-03-28 20:00"), receipts: []), [])
    }

    func test_A5_1_firstNoticeWhoseMomentHasPassedIsDropped() {
        let s = snap(areas: [uni()], tasks: [task(3, area: 1)],
                     slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30")])
        XCTAssertEqual(Notices.plan(s, now: Fx.at("2027-03-29 14:20"), receipts: []), [],
                       "the app has no business firing 'it starts now' into the past")
    }



    private func slotWorld() -> Snapshot {
        snap(areas: [uni()], tasks: [task(3, area: 1)],
             slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30")])
    }

    func test_A5_3_noReactionGivesExactlyOneReminderTenMinutesLater() {
        let receipt = NoticeReceipt(subject: .slotStart(slotId: Fx.id(10)),
                                    deliveredAt: Fx.at("2027-03-29 14:00"), wasReminder: false, reaction: nil)
        let plan = Notices.plan(slotWorld(), now: Fx.at("2027-03-29 14:02"), receipts: [receipt])

        XCTAssertEqual(plan.count, 1)
        XCTAssertEqual(notices(plan).count, 1)
        XCTAssertEqual(notices(plan).first?.fireAt, Fx.at("2027-03-29 14:10"))
        XCTAssertEqual(notices(plan).first?.isReminder, true)
        XCTAssertEqual(notices(plan).first?.actions, [.start, .later, .done])
    }

    func test_A5_3_afterTheReminderNothingFollows() {
        let receipts = [
            NoticeReceipt(subject: .slotStart(slotId: Fx.id(10)), deliveredAt: Fx.at("2027-03-29 14:00"),
                          wasReminder: false, reaction: nil),
            NoticeReceipt(subject: .slotStart(slotId: Fx.id(10)), deliveredAt: Fx.at("2027-03-29 14:10"),
                          wasReminder: true, reaction: nil)
        ]
        XCTAssertEqual(Notices.plan(slotWorld(), now: Fx.at("2027-03-29 14:30"), receipts: receipts), [])
    }

    func test_A5_3_aReactionEndsIt() {
        for reaction in NoticeAction.allCases {
            let receipt = NoticeReceipt(subject: .slotStart(slotId: Fx.id(10)),
                                        deliveredAt: Fx.at("2027-03-29 14:00"), wasReminder: false,
                                        reaction: reaction)
            XCTAssertEqual(Notices.plan(slotWorld(), now: Fx.at("2027-03-29 14:20"), receipts: [receipt]), [],
                           "a reaction of \(reaction.rawValue) is an answer")
        }
    }

    func test_A5_3_anOverdueReminderIsStillPlanned() {
        let receipt = NoticeReceipt(subject: .slotStart(slotId: Fx.id(10)),
                                    deliveredAt: Fx.at("2027-03-29 14:00"), wasReminder: false, reaction: nil)
        let plan = Notices.plan(slotWorld(), now: Fx.at("2027-03-29 16:00"), receipts: [receipt])

        XCTAssertEqual(notices(plan).count, 1, "a reminder is owed from the moment the first notice went unanswered")
        XCTAssertEqual(notices(plan).first?.isReminder, true)



        XCTAssertEqual(notices(plan).first?.fireAt, Fx.at("2027-03-29 16:00"))
        XCTAssertGreaterThanOrEqual(notices(plan).first?.fireAt ?? .distantPast, Fx.at("2027-03-29 16:00"),
                                    "no notice is ever planned into the past")
    }

    func test_A5_3_aReminderDropsWhenItsSubjectIsGone() {
        let receipt = NoticeReceipt(subject: .slotStart(slotId: Fx.id(10)),
                                    deliveredAt: Fx.at("2027-03-29 14:00"), wasReminder: false, reaction: nil)
        for state in [SlotState.done, .missed, .moved] {
            let s = snap(areas: [uni()], tasks: [task(3, area: 1)],
                         slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30", state: state)])
            XCTAssertEqual(Notices.plan(s, now: Fx.at("2027-03-29 14:20"), receipts: [receipt]), [],
                           "a slot that is \(state.rawValue) has been answered somewhere else")
        }
    }

    func test_A5_3_anEventNeverRepeats() {
        let s = snap(areas: [uni()], events: [event(4, calendar: "cal-uni", "2027-03-29 10:00", "2027-03-29 11:30")])
        let receipt = NoticeReceipt(subject: .eventStart(ekEventId: "ek-4"),
                                    deliveredAt: Fx.at("2027-03-29 09:50"), wasReminder: false, reaction: nil)
        XCTAssertEqual(Notices.plan(s, now: Fx.at("2027-03-29 10:05"), receipts: [receipt]), [],
                       "an event notice asks nothing, so there is no reaction to miss")
    }



    func test_A5_4_silentTasksSilencesTheSlotAndTheDeadline() {
        var area = uni()
        area.notifyTasks = false
        var t = task(3, area: 1, duration: 90)
        t.deadline = Fx.at("2027-03-29 22:00")
        let s = snap(areas: [area], tasks: [t],
                     slots: [slot(10, task: 3, "2027-03-29 21:00", "2027-03-29 22:00")])
        XCTAssertEqual(Notices.plan(s, now: Fx.at("2027-03-29 20:00"), receipts: []), [])
    }

    func test_A5_4_silentEventsSilencesOnlyTheEvents() {
        var area = uni()
        area.notifyEvents = false
        let s = snap(areas: [area], tasks: [task(3, area: 1)],
                     slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30")],
                     events: [event(4, calendar: "cal-uni", "2027-03-29 10:00", "2027-03-29 11:30")])
        let plan = Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])

        XCTAssertEqual(subjects(plan), [.slotStart(slotId: Fx.id(10))])
    }




    func test_A5_4_aSilentKindSilencesTheSlotAndTheDeadline() {
        var t = task(3, area: 1, duration: 90)
        t.deadline = Fx.at("2027-03-29 22:00")




        let s = snap(areas: [uni()], tasks: [t],
                     slots: [slot(10, task: 3, "2027-03-29 20:00", "2027-03-29 21:30")],
                     kinds: [silentKind()])
        XCTAssertEqual(Notices.plan(s, now: Fx.at("2027-03-29 20:00"), receipts: []), [],
                       "a known routine says nothing, however tight its deadline")
    }



    func test_A5_4_aSilentKindSilencesOnlyItsOwnTasks() {
        var loud = Fx.task(4, title: "Lernblock", kind: 7, area: 1)
        loud.deadline = nil
        loud.durationMin = 90
        var loudKind = Fx.kind(7, name: "Lernblock")
        loudKind.notifySilent = false
        let s = snap(areas: [uni()], tasks: [task(3, area: 1), loud],
                     slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30"),
                             slot(11, task: 4, "2027-03-29 16:00", "2027-03-29 17:30")],
                     kinds: [silentKind(), loudKind])

        XCTAssertEqual(subjects(Notices.plan(s, now: Fx.at("2027-03-29 13:00"), receipts: [])),
                       [.slotStart(slotId: Fx.id(11))],
                       "only the silent kind's own task goes quiet")
    }



    func test_A5_4_aTaskWithoutAKindStillNotifies() {
        var t = task(3, area: 1)
        t.kindId = nil
        let s = snap(areas: [uni()], tasks: [t],
                     slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30")],
                     kinds: [silentKind()])
        XCTAssertEqual(subjects(Notices.plan(s, now: Fx.at("2027-03-29 13:00"), receipts: [])),
                       [.slotStart(slotId: Fx.id(10))])
    }



    func test_A5_4_aSilentKindDoesNotSilenceTheEventsOfItsArea() {
        let s = snap(areas: [uni()], tasks: [], slots: [],
                     events: [event(4, calendar: "cal-uni", "2027-03-29 10:00", "2027-03-29 11:00")],
                     kinds: [silentKind()])
        XCTAssertEqual(subjects(Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])),
                       [.eventStart(ekEventId: "ek-4")])
    }



    func test_A5_4_aDeletedSilentKindSilencesNothing() {
        let s = snap(areas: [uni()], tasks: [task(3, area: 1)],
                     slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30")],
                     kinds: [silentKind(deleted: true)])
        XCTAssertEqual(subjects(Notices.plan(s, now: Fx.at("2027-03-29 13:00"), receipts: [])),
                       [.slotStart(slotId: Fx.id(10))])
    }



    func test_A5_4_aKindTheSnapshotDoesNotCarryStillNotifies() {
        let s = snap(areas: [uni()], tasks: [task(3, area: 1)],
                     slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30")],
                     kinds: [])
        XCTAssertEqual(subjects(Notices.plan(s, now: Fx.at("2027-03-29 13:00"), receipts: [])),
                       [.slotStart(slotId: Fx.id(10))])
    }

    func test_A5_4_aSubjectWithoutAnAreaStillNotifies() {
        let s = snap(areas: [uni()], tasks: [task(3, area: nil)],
                     slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30")])
        let plan = Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])

        XCTAssertEqual(subjects(plan), [.slotStart(slotId: Fx.id(10))], "silence has to be chosen")
        XCTAssertNil(notices(plan).first?.areaId)
    }

    func test_A5_4_hidingAnAreaSilencesNothing() {
        let s = snap(areas: [privat(lead: 10, visible: false)], tasks: [task(53, area: 51)],
                     slots: [slot(10, task: 53, "2027-03-29 14:00", "2027-03-29 15:30")],
                     events: [event(5, calendar: "cal-privat", "2027-03-29 10:00", "2027-03-29 11:00")])
        let plan = Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])

        XCTAssertEqual(subjects(plan).count, 2,
                       "visibleByDefault is what the screens read; notifyEvents/notifyTasks is what the notices read")
    }



    private func twoEvents(_ firstStart: String, _ secondStart: String) -> Snapshot {
        var area = uni()
        area.notifyLeadMin = 0
        return snap(areas: [area],
                    events: [event(4, calendar: "cal-uni", firstStart, "2027-03-29 23:00", title: "Erstes"),
                             event(5, calendar: "cal-uni", secondStart, "2027-03-29 23:00", title: "Zweites")])
    }

    func test_A5_5_fourMinutesApartIsOneBundle() {
        let plan = Notices.plan(twoEvents("2027-03-29 10:00", "2027-03-29 10:04"),
                                now: Fx.at("2027-03-29 08:00"), receipts: [])
        XCTAssertEqual(plan.count, 1)
        XCTAssertEqual(plan.first?.notices.count, 2)
        XCTAssertEqual(plan.first?.fireAt, Fx.at("2027-03-29 10:00"), "a bundle fires with its earliest notice")
    }

    func test_A5_5_fiveMinutesApartIsStillOneBundle() {

        let plan = Notices.plan(twoEvents("2027-03-29 10:00", "2027-03-29 10:05"),
                                now: Fx.at("2027-03-29 08:00"), receipts: [])
        XCTAssertEqual(plan.count, 1, "five minutes apart is within five minutes")
        XCTAssertEqual(plan.first?.notices.count, 2)
    }

    func test_A5_5_sixMinutesApartIsTwoBundles() {
        let plan = Notices.plan(twoEvents("2027-03-29 10:00", "2027-03-29 10:06"),
                                now: Fx.at("2027-03-29 08:00"), receipts: [])
        XCTAssertEqual(plan.map(\.notices.count), [1, 1])
        XCTAssertEqual(plan.map(\.fireAt), [Fx.at("2027-03-29 10:00"), Fx.at("2027-03-29 10:06")])
    }

    func test_A5_5_theWindowIsMeasuredFromTheFirstNoticeAndDoesNotChain() {
        var area = uni()
        area.notifyLeadMin = 0
        let s = snap(areas: [area],
                     events: [event(4, calendar: "cal-uni", "2027-03-29 10:00", "2027-03-29 23:00"),
                              event(5, calendar: "cal-uni", "2027-03-29 10:04", "2027-03-29 23:00"),
                              event(6, calendar: "cal-uni", "2027-03-29 10:08", "2027-03-29 23:00")])
        let plan = Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])

        XCTAssertEqual(plan.map(\.notices.count), [2, 1],
                       "chaining would swallow a whole afternoon into one notification")
        XCTAssertEqual(plan.map(\.fireAt), [Fx.at("2027-03-29 10:00"), Fx.at("2027-03-29 10:08")])
    }

    func test_A5_5_aBundleIsOrderedByTimeThenBySortKey() {
        var area = uni()
        area.notifyLeadMin = 0
        let s = snap(areas: [area], tasks: [task(3, area: 1)],
                     slots: [slot(10, task: 3, "2027-03-29 10:00", "2027-03-29 11:00")],
                     events: [event(4, calendar: "cal-uni", "2027-03-29 10:00", "2027-03-29 11:00")])
        let plan = Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])

        XCTAssertEqual(plan.count, 1)
        XCTAssertEqual(subjects(plan), [.eventStart(ekEventId: "ek-4"), .slotStart(slotId: Fx.id(10))],
                       "the same inputs must always come out in the same order")
    }




    func test_A5_5_theOrderInsideABundleIsTheSortKeyAndNotTheDictionarys() {
        var area = uni()
        area.notifyLeadMin = 0
        let sameMoment = (1...6).map { event($0, calendar: "cal-uni", "2027-03-29 10:00", "2027-03-29 11:00") }
        let s = snap(areas: [area], tasks: [task(3, area: 1)],
                     slots: [slot(10, task: 3, "2027-03-29 10:00", "2027-03-29 11:00")],
                     events: sameMoment)
        let plan = Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])

        XCTAssertEqual(plan.count, 1, "seven notices at one moment are one bundle")
        XCTAssertEqual(subjects(plan),
                       [.eventStart(ekEventId: "ek-1"), .eventStart(ekEventId: "ek-2"),
                        .eventStart(ekEventId: "ek-3"), .eventStart(ekEventId: "ek-4"),
                        .eventStart(ekEventId: "ek-5"), .eventStart(ekEventId: "ek-6"),
                        .slotStart(slotId: Fx.id(10))],
                       "events before slots, and inside a kind by the id: the sortKey, every run")
    }



    func test_aTombstoneProducesNothing() {
        var deletedTask = task(3, area: 1)
        deletedTask.meta.deleted = true
        let withDeletedTask = snap(areas: [uni()], tasks: [deletedTask],
                                   slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30")])
        XCTAssertEqual(Notices.plan(withDeletedTask, now: Fx.at("2027-03-29 08:00"), receipts: []), [])

        var deletedSlot = slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30")
        deletedSlot.meta.deleted = true
        let withDeletedSlot = snap(areas: [uni()], tasks: [task(3, area: 1)], slots: [deletedSlot])
        XCTAssertEqual(Notices.plan(withDeletedSlot, now: Fx.at("2027-03-29 08:00"), receipts: []), [])

        var deletedArea = uni()
        deletedArea.meta.deleted = true
        let withDeletedArea = snap(areas: [deletedArea],
                                   events: [event(4, calendar: "cal-uni", "2027-03-29 10:00", "2027-03-29 11:00")])
        XCTAssertEqual(Notices.plan(withDeletedArea, now: Fx.at("2027-03-29 08:00"), receipts: []), [],
                       "an event of a deleted area hangs on no area that could allow it")
    }

    func test_aTaskThatIsOutProducesNothing() {
        for status in [TaskStatus.inbox, .done, .dropped] {
            let s = snap(areas: [uni()], tasks: [task(3, area: 1, status: status)],
                         slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30")])
            XCTAssertEqual(Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: []), [],
                           "a task with status \(status.rawValue) is not work that starts")
        }
    }




    private func deadlineWorld(_ deadline: String, duration: Int = 90, hard: Bool = true) -> Snapshot {
        var t = task(3, area: 1, duration: duration)
        t.deadline = Fx.at(deadline)
        t.deadlineHard = hard
        return snap(areas: [uni()], tasks: [t])
    }

    func test_deadlineIsTightWhenRoomIsLessThanTwiceWhatIsStillNeeded() {

        let plan = Notices.plan(deadlineWorld("2027-03-29 22:00"), now: Fx.at("2027-03-29 20:00"), receipts: [])

        XCTAssertEqual(subjects(plan), [.deadlineTight(taskId: Fx.id(3))])
        XCTAssertEqual(notices(plan).first?.fireAt, Fx.at("2027-03-29 20:00"), "a tight deadline is news now")
        XCTAssertEqual(notices(plan).first?.actions, [.start, .later, .done])
    }

    func test_deadlineWithRoomToSpareIsSilent() {

        XCTAssertEqual(Notices.plan(deadlineWorld("2027-03-29 23:00"), now: Fx.at("2027-03-29 20:00"), receipts: []), [])
    }

    func test_aSoftDeadlineIsWarnedAboutToo() {
        let plan = Notices.plan(deadlineWorld("2027-03-29 22:00", hard: false),
                                now: Fx.at("2027-03-29 20:00"), receipts: [])
        XCTAssertEqual(subjects(plan), [.deadlineTight(taskId: Fx.id(3))],
                       "deadlineHard changes what the planner may do, not what Nutzer wants to know")
    }

    func test_aDeadlineBeyondTheHorizonIsSilent() {
        XCTAssertEqual(Notices.plan(deadlineWorld("2027-04-20 10:00"), now: Fx.at("2027-03-29 20:00"), receipts: []), [])
    }

    func test_aTaskWithNoDeadlineIsSilent() {
        XCTAssertEqual(Notices.plan(snap(areas: [uni()], tasks: [task(3, area: 1)]),
                                    now: Fx.at("2027-03-29 20:00"), receipts: []), [])
    }

    func test_itsOwnPlannedTimeCountsAsRoomAndItsDoneTimeAsProgress() {
        var t = task(3, area: 1, duration: 90)
        t.deadline = Fx.at("2027-03-29 22:00")

        let s = snap(areas: [uni()], tasks: [t],
                     slots: [slot(11, task: 3, "2027-03-29 18:00", "2027-03-29 19:00", state: .done)])
        XCTAssertEqual(Notices.plan(s, now: Fx.at("2027-03-29 20:00"), receipts: []), [])
    }

    func test_aDeadlineIsWarnedAboutOnlyOnce() {
        let receipt = NoticeReceipt(subject: .deadlineTight(taskId: Fx.id(3)),
                                    deliveredAt: Fx.at("2027-03-29 20:00"), wasReminder: false, reaction: .later)
        XCTAssertEqual(Notices.plan(deadlineWorld("2027-03-29 22:00"), now: Fx.at("2027-03-29 20:30"),
                                    receipts: [receipt]), [])
    }




    func test_aPlannedBlockOfItsOwnCountsAsRoomBeforeTheDeadline() {
        var t = task(3, area: 1, duration: 60)
        t.deadline = Fx.at("2027-03-29 22:00")


        let s = snap(areas: [uni()], tasks: [t],
                     slots: [slot(12, task: 3, "2027-03-29 20:00", "2027-03-29 21:00")])

        XCTAssertFalse(subjects(Notices.plan(s, now: Fx.at("2027-03-29 20:00"), receipts: []))
                           .contains(.deadlineTight(taskId: Fx.id(3))),
                       "a block of its own is room, so this deadline is not tight")
    }



    func test_overlappingBlocksOfOneTaskCountOnceTowardsTheRoom() {
        var t = task(3, area: 1, duration: 70)
        t.deadline = Fx.at("2027-03-29 22:00")


        let s = snap(areas: [uni()], tasks: [t],
                     slots: [slot(12, task: 3, "2027-03-29 20:00", "2027-03-29 21:00"),
                             slot(13, task: 3, "2027-03-29 20:30", "2027-03-29 21:30")])
        XCTAssertTrue(subjects(Notices.plan(s, now: Fx.at("2027-03-29 20:00"), receipts: []))
                          .contains(.deadlineTight(taskId: Fx.id(3))),
                      "overlapping blocks are 90 minutes of room, not 120")
    }



    func test_thePlanKeepsTheEarliestSixtyBundles() {
        var area = uni()
        area.notifyLeadMin = 0
        var events: [ExternalEvent] = []
        var start = Fx.at("2027-03-29 08:00")
        for n in 0..<61 {
            let end = start.addingTimeInterval(20 * 60)
            events.append(ExternalEvent(ekEventId: "ek-\(n)", calendarId: "cal-uni", title: "Termin \(n)",
                                        start: start, end: end, isAllDay: false, isBlocker: false))
            start = start.addingTimeInterval(30 * 60)
        }
        let plan = Notices.plan(snap(areas: [area], events: events), now: Fx.at("2027-03-29 07:00"), receipts: [])

        XCTAssertEqual(plan.count, Notices.maxBundles)
        XCTAssertEqual(plan.count, 60)
        XCTAssertEqual(plan.first?.notices.first?.subject, .eventStart(ekEventId: "ek-0"))
        XCTAssertFalse(subjects(plan).contains(.eventStart(ekEventId: "ek-60")),
                       "a notice you cut is one you cut from the far end")
    }

    func test_thePlanIsDeterministic() {
        var area = uni()
        area.notifyLeadMin = 0
        let s = snap(areas: [area, privat(lead: 15)], tasks: [task(3, area: 1), task(53, area: 51)],
                     slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30"),
                             slot(11, task: 53, "2027-03-29 14:03", "2027-03-29 15:00")],
                     events: [event(4, calendar: "cal-uni", "2027-03-29 10:00", "2027-03-29 11:00"),
                              event(5, calendar: "cal-privat", "2027-03-29 10:02", "2027-03-29 11:00")])
        let now = Fx.at("2027-03-29 08:00")




        let reversed = snap(areas: [privat(lead: 15), area],
                            tasks: [task(53, area: 51), task(3, area: 1)],
                            slots: [slot(11, task: 53, "2027-03-29 14:03", "2027-03-29 15:00"),
                                    slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30")],
                            events: [event(5, calendar: "cal-privat", "2027-03-29 10:02", "2027-03-29 11:00"),
                                     event(4, calendar: "cal-uni", "2027-03-29 10:00", "2027-03-29 11:00")])

        XCTAssertEqual(Notices.plan(s, now: now, receipts: []), Notices.plan(reversed, now: now, receipts: []))
        XCTAssertFalse(Notices.plan(s, now: now, receipts: []).isEmpty)
    }

    func test_theConstantsAreTheOnesTheSpecNames() {
        XCTAssertEqual(Notices.bundleWindowMin, 5)
        XCTAssertEqual(Notices.reminderAfterMin, 10)
        XCTAssertEqual(Notices.defaultEventLeadMin, 10)
    }







    func test_A5_4_aLiveAreaKeepsACalendarATombstoneAlsoClaims() {
        var dead = Fx.area(52, name: "alt")
        dead.sourceCalendarIds = ["cal-uni"]
        dead.meta.deleted = true
        let s = snap(areas: [dead, uni()],
                     events: [event(4, calendar: "cal-uni", "2027-03-29 10:00", "2027-03-29 11:30")])

        let plan = Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])

        XCTAssertEqual(subjects(plan), [.eventStart(ekEventId: "ek-4")])
        XCTAssertEqual(notices(plan).first?.areaId, Fx.id(1), "the live area owns the calendar")
        XCTAssertEqual(notices(plan).first?.fireAt, Fx.at("2027-03-29 09:50"), "so its lead decides")
    }




    func test_A5_3_aReminderIsOwedFromTheFirstOfTwoDeliveries() {
        let early = NoticeReceipt(subject: .slotStart(slotId: Fx.id(10)),
                                  deliveredAt: Fx.at("2027-03-29 14:00"), wasReminder: false, reaction: nil)
        let late = NoticeReceipt(subject: .slotStart(slotId: Fx.id(10)),
                                 deliveredAt: Fx.at("2027-03-29 14:30"), wasReminder: false, reaction: nil)

        for receipts in [[late, early], [early, late]] {
            let plan = Notices.plan(slotWorld(), now: Fx.at("2027-03-29 14:05"), receipts: receipts)
            XCTAssertEqual(notices(plan).map(\.fireAt), [Fx.at("2027-03-29 14:10")],
                           "ten minutes after the first delivery, in either order of the receipts")
            XCTAssertEqual(notices(plan).first?.isReminder, true)
        }
    }




    func test_A5_1_twoEventsWithOneIdAndOneStartGiveTheSameNoticeInEitherOrder() {
        for titles in [["Zweite", "Erste"], ["Erste", "Zweite"]] {
            let s = snap(areas: [uni()],
                         events: [event(4, calendar: "cal-uni", "2027-03-29 10:00", "2027-03-29 11:00",
                                        title: titles[0]),
                                  event(4, calendar: "cal-uni", "2027-03-29 10:00", "2027-03-29 11:00",
                                        title: titles[1])])

            let plan = Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])

            XCTAssertEqual(subjects(plan), [.eventStart(ekEventId: "ek-4")], "one id is one notice")
            XCTAssertEqual(notices(plan).first?.title, "Erste",
                           "the same one every time, whichever record came first")
        }
    }




    func test_A5_1_aTaskThatIsAlreadyPlannedStillGetsItsSlotNotice() {
        let s = snap(areas: [uni()], tasks: [task(3, area: 1, status: .planned)],
                     slots: [slot(10, task: 3, "2027-03-29 14:00", "2027-03-29 15:30")])

        let plan = Notices.plan(s, now: Fx.at("2027-03-29 08:00"), receipts: [])

        XCTAssertEqual(subjects(plan), [.slotStart(slotId: Fx.id(10))])
        XCTAssertEqual(notices(plan).map(\.fireAt), [Fx.at("2027-03-29 14:00")])
        XCTAssertEqual(notices(plan).first?.actions, [.start, .later, .done])
    }
}
