import XCTest
@testable import TideCore











final class TaskViewsTests: XCTestCase {




    private func areas() -> [Area] {
        var privat = Fx.area(51, name: "Privat")
        privat.color = "#AA3355"
        var arbeit = Fx.area(61, name: "Arbeit")
        arbeit.color = "#44AA88"
        return [Fx.area(), privat, arbeit]
    }


    private func kinds() -> [Kind] {
        var sport = Fx.kind(52, name: "Sport", area: 51)
        sport.needsTick = false
        sport.isRoutine = true
        return [Fx.kind(), sport]
    }





    private func tasks() -> [TideTask] {
        let study = Fx.task()

        var run = Fx.task(53, title: "Laufen", kind: 52, area: 51)
        run.deadline = nil
        run.deadlineHard = false
        run.durationMin = 40

        var tax = Fx.task(54, title: "Steuer")
        tax.kindId = nil
        tax.areaId = nil
        tax.deadline = Fx.at("2027-03-31 12:00")
        tax.deadlineHard = false
        tax.durationIsEstimate = true
        tax.durationMin = 10

        var flight = Fx.task(55, title: "Flug buchen", kind: 2, area: 61)
        flight.deadline = nil
        flight.deadlineHard = false

        var dentist = Fx.task(56, title: "Zahnarzt anrufen", kind: 2, area: 1)
        dentist.areaId = Fx.id(99)          
        dentist.deadline = nil
        dentist.deadlineHard = false
        dentist.pinnedStart = Fx.at("2027-03-31 14:00")

        var done = Fx.task(57, title: "Erledigt")
        done.status = .done
        var dropped = Fx.task(58, title: "Verworfen")
        dropped.status = .dropped
        var inbox = Fx.task(59, title: "Posteingang")
        inbox.status = .inbox
        var gone = Fx.task(60, title: "Geloescht")
        gone.meta.deleted = true

        return [study, run, tax, flight, dentist, done, dropped, inbox, gone]
    }

    private func slot(_ n: Int, task: Int, _ start: String, _ end: String,
                      state: SlotState = .planned, deleted: Bool = false) -> Slot {
        var meta = Fx.meta(n)
        meta.deleted = deleted
        return Slot(meta: meta, taskId: Fx.id(task), start: Fx.at(start), end: Fx.at(end),
                    ekEventId: nil, state: state, movedBy: nil)
    }



    private func world() -> Snapshot {
        var lecture = Fx.event(4, title: "Vorlesung", start: "2027-03-29 11:00", end: "2027-03-29 12:30")
        lecture.calendarId = "cal-uni"

        return Snapshot(
            timeZoneId: "Europe/Berlin",
            dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
            areas: areas(), kinds: kinds(), tasks: tasks(),
            slots: [slot(100, task: 3, "2027-03-29 09:00", "2027-03-29 10:30"),
                    slot(101, task: 53, "2027-03-30 18:00", "2027-03-30 18:40", state: .moved),
                    slot(102, task: 55, "2027-04-07 09:00", "2027-04-07 10:30")],
            events: [lecture],
            repeatRules: [], rules: [], autonomy: [])
    }

    private let monday = Fx.at("2027-03-29 12:00")

    private func titles(_ cards: [TaskCard]) -> [String] { cards.map(\.title) }



    private func day(_ week: TaskWeek, _ index: Int) throws -> TaskWeekDay {
        try XCTUnwrap(week.days.indices.contains(index) ? week.days[index] : nil,
                      "the week has no day \(index): it holds \(week.days.count)")
    }

    private func column(_ board: TaskBoard, area: Int?) -> TaskColumn? {
        board.columns.first { $0.areaId == area.map { Fx.id($0) } }
    }



    private func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int,
                    in zoneId: String) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: zoneId))
        return try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day,
                                                               hour: hour, minute: minute)))
    }



    func test_everyVisibleAreaIsAColumnByNameAndTheNoAreaColumnIsLast() {
        let board = TaskViews.board(world(), filter: nil)

        XCTAssertEqual(board.columns.map(\.name), ["Arbeit", "Privat", "Uni", KindDraft.noAreaWord],
                       "columns by the area's name, because Area has no order field, and Keiner last")
        XCTAssertNil(board.columns.last?.areaId, "the last column is the one for tasks with no area")
        XCTAssertEqual(column(board, area: 51)?.color, "#AA3355", "a column carries its area's colour")
        XCTAssertEqual(column(board, area: nil)?.color, "", "the no-area column has no colour of its own")
    }

    func test_aVisibleAreaKeepsAnEmptyColumnAndTheNoAreaColumnOnlyExistsWithCards() {
        var snapshot = world()
        snapshot.tasks = [Fx.task()]                       
        let board = TaskViews.board(snapshot, filter: nil)

        XCTAssertEqual(board.columns.map(\.name), ["Arbeit", "Privat", "Uni"],
                       "an area the user made keeps its column, so the Mac's columns do not jump")
        XCTAssertEqual(column(board, area: 61)?.cards.count, 0)
        XCTAssertFalse(board.columns.contains { $0.areaId == nil },
                       "Keiner is the absence of an area, not a thing to keep a place for")
    }

    func test_aCardSaysWhatTheRowHasToShow() throws {
        let board = TaskViews.board(world(), filter: nil)
        let study = try XCTUnwrap(column(board, area: 1)?.cards.first { $0.title == "Lernen Analysis" })

        XCTAssertEqual(study.taskId, Fx.id(3))
        XCTAssertEqual(study.kindName, "study block", "the kind is resolved here, not in a screen")
        XCTAssertEqual(study.durationMin, 90)
        XCTAssertFalse(study.durationIsEstimate)
        XCTAssertEqual(study.deadline, Fx.at("2027-03-31 18:00"))
        XCTAssertTrue(study.deadlineHard)
        XCTAssertFalse(study.isRepeating)
        XCTAssertFalse(study.isPinned)
        XCTAssertNil(study.blockIndex)
        XCTAssertEqual(study.plannedStart, Fx.at("2027-03-29 09:00"), "its slot is its planned start")

        let tax = try XCTUnwrap(column(board, area: nil)?.cards.first)
        XCTAssertEqual(tax.title, "Steuer")
        XCTAssertNil(tax.kindName, "a task without a kind says nothing about one")
        XCTAssertTrue(tax.durationIsEstimate)
        XCTAssertFalse(tax.deadlineHard)
        XCTAssertNil(tax.plannedStart, "nothing is planned for it")
    }

    func test_doneDroppedInboxAndDeletedTasksAreOnNoScreenOfThisTab() {
        let board = TaskViews.board(world(), filter: nil)
        let shown = board.columns.flatMap { titles($0.cards) }

        for title in ["Erledigt", "Verworfen", "Posteingang", "Geloescht"] {
            XCTAssertFalse(shown.contains(title), "\(title) must not be a card")
        }
        XCTAssertEqual(board.cardCount, shown.count)
        XCTAssertEqual(board.cardCount, 5, "the five open tasks of the world, and nothing else")
    }

    func test_aTaskWhoseAreaIsGoneIsInTheNoAreaColumnAndNeverCalledUnknown() {
        let board = TaskViews.board(world(), filter: nil)

        XCTAssertEqual(column(board, area: nil)?.cards.count, 2,
                       "Steuer has no area, and Zahnarzt anrufen points at one that is gone")
        XCTAssertTrue(titles(column(board, area: nil)?.cards ?? []).contains("Zahnarzt anrufen"))
        XCTAssertFalse(board.columns.map(\.name).contains(KindDraft.unknownAreaWord),
                       "Unbekannt is the word for a record that points at nothing, not a column")
    }






    func test_aCardCarriesNoAreaIdWhenItsAreaIsGone() throws {
        var snapshot = world()
        var deletedArea = Fx.area(62, name: "Wegwerf")
        deletedArea.meta.deleted = true
        snapshot.areas.append(deletedArea)
        snapshot.tasks.append(Fx.task(73, title: "Ordner sortieren", kind: 2, area: 62))

        let board = TaskViews.board(snapshot, filter: nil)
        let noArea = try XCTUnwrap(column(board, area: nil))
        XCTAssertTrue(titles(noArea.cards).contains("Ordner sortieren"),
                      "a task of a deleted area belongs in the no-area column")
        XCTAssertTrue(titles(noArea.cards).contains("Zahnarzt anrufen"),
                      "and so does one that points at an area the snapshot never held")
        for card in noArea.cards {
            XCTAssertNil(card.areaId, "\(card.title) sits under Keiner and still names an area")
        }



        let privat = try XCTUnwrap(column(board, area: 51))
        XCTAssertEqual(privat.cards.first?.areaId, Fx.id(51), "a visible area is still on the card")


        let week = TaskViews.week(snapshot, containing: monday, filter: nil)
        let all = week.someday + week.days.flatMap(\.cards)
        let orphan = try XCTUnwrap(all.first { $0.title == "Ordner sortieren" })
        XCTAssertNil(orphan.areaId, "the week kept the area id the board drops")
        let run = try XCTUnwrap(all.first { $0.title == "Laufen" })
        XCTAssertEqual(run.areaId, Fx.id(51), "a visible area survives into the week too")
    }

    func test_aBigTasksBlocksAreOneCardEachAndSayTheirIndex() throws {
        var snapshot = world()
        var first = Fx.task(70, title: "Hausarbeit")
        first.durationMin = 100
        first.groupId = Fx.id(70); first.groupIndex = 1; first.groupTotal = 3
        var second = first
        second.meta = Fx.meta(71); second.groupIndex = 2
        var third = first
        third.meta = Fx.meta(72); third.groupIndex = 3
        snapshot.tasks = [first, second, third]

        let board = TaskViews.board(snapshot, filter: nil)
        let cards = try XCTUnwrap(column(board, area: 1)?.cards)

        XCTAssertEqual(cards.count, 3, "three blocks are three cards, never one merged row")
        XCTAssertEqual(cards.map(\.blockIndex), [1, 2, 3])
        XCTAssertEqual(cards.map(\.blockTotal), [3, 3, 3])
        XCTAssertEqual(board.cardCount, 3, "cardCount counts cards, not tasks of the snapshot")
    }

    func test_aRepeatingTaskSaysSoOnItsCard() throws {
        var snapshot = world()
        var weekly = Fx.task(73, title: "Muell rausbringen")
        weekly.repeatRuleId = Fx.id(74)
        snapshot.tasks = [weekly]

        let board = TaskViews.board(snapshot, filter: nil)
        XCTAssertTrue(try XCTUnwrap(column(board, area: 1)?.cards.first).isRepeating)
    }

    func test_theOrderInsideAColumnIsThePlannersPriorityRule() throws {
        var snapshot = world()
        var important = Fx.task(80, title: "Wichtig ohne Frist")
        important.important = true
        important.deadline = nil; important.deadlineHard = false
        var hardLate = Fx.task(81, title: "Harte Frist spaet")
        hardLate.deadline = Fx.at("2027-04-02 12:00"); hardLate.deadlineHard = true
        var hardEarly = Fx.task(82, title: "Harte Frist frueh")
        hardEarly.deadline = Fx.at("2027-03-30 12:00"); hardEarly.deadlineHard = true
        var soft = Fx.task(83, title: "Weiche Frist")
        soft.deadline = Fx.at("2027-03-29 12:00"); soft.deadlineHard = false
        var none = Fx.task(84, title: "Ohne alles")
        none.deadline = nil; none.deadlineHard = false
        snapshot.tasks = [none, soft, hardLate, hardEarly, important]

        let board = TaskViews.board(snapshot, filter: nil)
        XCTAssertEqual(titles(try XCTUnwrap(column(board, area: 1)?.cards)),
                       ["Wichtig ohne Frist", "Harte Frist frueh", "Harte Frist spaet",
                        "Weiche Frist", "Ohne alles"],
                       "important first, then the hard deadlines by date, then a soft one, then the rest")
    }



    func test_A4_5_aHiddenAreaHasNoColumnAndItsTasksAreOnNoDay() throws {
        let filter = AreaFilter(choices: [Fx.id(61): false])
        let board = TaskViews.board(world(), filter: filter)

        XCTAssertEqual(board.columns.map(\.name), ["Privat", "Uni", KindDraft.noAreaWord],
                       "Arbeit is hidden; the other columns stay exactly as they were")
        XCTAssertFalse(board.columns.flatMap { titles($0.cards) }.contains("Flug buchen"))

        let week = TaskViews.week(world(), containing: Fx.at("2027-04-07 12:00"), filter: filter)
        XCTAssertFalse(week.days.flatMap { titles($0.cards) }.contains("Flug buchen"),
                       "the week it is planned in does not show it either")
        XCTAssertFalse(titles(week.someday).contains("Flug buchen"))


        let shown = TaskViews.week(world(), containing: Fx.at("2027-04-07 12:00"), filter: nil)
        XCTAssertEqual(titles(try day(shown, 2).cards), ["Flug buchen"])
    }

    func test_A4_5_aTaskWithNoAreaIsShownEvenWhenEveryAreaIsHidden() throws {
        let filter = AreaFilter(choices: [Fx.id(1): false, Fx.id(51): false, Fx.id(61): false])
        let board = TaskViews.board(world(), filter: filter)

        XCTAssertEqual(board.columns.count, 1, "only the no-area column is left")
        XCTAssertTrue(titles(try XCTUnwrap(column(board, area: nil)?.cards)).contains("Steuer"),
                      "hiding a task with no area would leave no way back to it")
    }



    func test_aWeekHasSevenDaysFromMondayInTheSnapshotsTimeZone() {
        let week = TaskViews.week(world(), containing: monday, filter: nil)

        XCTAssertEqual(week.weekStart, Fx.at("2027-03-29 00:00"))
        XCTAssertEqual(week.days.count, 7)
        XCTAssertEqual(week.days.map(\.dayStart),
                       (0...6).map { Fx.at("2027-03-29 00:00").addingTimeInterval(Double($0) * 86_400) })
    }

    func test_aWeekThatHoldsTheClockChangeStillHasSevenLocalDayStarts() {

        let week = TaskViews.week(world(), containing: Fx.at("2027-03-24 12:00"), filter: nil)

        XCTAssertEqual(week.weekStart, Fx.at("2027-03-22 00:00"))
        XCTAssertEqual(week.days.count, 7)
        XCTAssertEqual(week.days.last?.dayStart, Fx.at("2027-03-28 00:00"),
                       "a day start is local midnight, never 24 hours after the one before it")
    }

    func test_aTaskIsOnTheDayOfItsSlot() throws {
        let week = TaskViews.week(world(), containing: monday, filter: nil)

        XCTAssertEqual(titles(try day(week, 0).cards), ["Lernen Analysis"])
        XCTAssertFalse(titles(week.someday).contains("Lernen Analysis"))
        XCTAssertEqual(try XCTUnwrap(try day(week, 0).cards.first).plannedStart, Fx.at("2027-03-29 09:00"))
    }

    func test_aMovedMissedOrDeletedSlotIsNoDay() throws {
        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-29 09:00", "2027-03-29 10:30", deleted: true),
                          slot(101, task: 53, "2027-03-30 18:00", "2027-03-30 18:40", state: .missed)]
        let week = TaskViews.week(snapshot, containing: monday, filter: nil)





        XCTAssertFalse(week.days.contains { titles($0.cards).contains("Lernen Analysis") },
                       "a tombstoned slot promises no day")
        XCTAssertFalse(week.days.contains { titles($0.cards).contains("Laufen") },
                       "a missed slot promises no day")


        XCTAssertEqual(titles(try day(week, 2).cards), ["Zahnarzt anrufen"],
                       "a tombstone and a missed slot took the pinned task off its own day")
        XCTAssertTrue(titles(week.someday).contains("Lernen Analysis"))
        XCTAssertTrue(titles(week.someday).contains("Laufen"))
    }

    func test_aRunningSlotIsTheDayItRunsOn() throws {
        var snapshot = world()
        snapshot.slots = [slot(100, task: 3, "2027-03-30 09:00", "2027-03-30 10:30", state: .running)]
        let week = TaskViews.week(snapshot, containing: monday, filter: nil)

        XCTAssertEqual(titles(try day(week, 1).cards), ["Lernen Analysis"], "work in progress is today's")
    }

    func test_aPinnedTaskWithNoSlotIsOnItsPinnedDay() throws {
        let week = TaskViews.week(world(), containing: monday, filter: nil)

        XCTAssertEqual(titles(try day(week, 2).cards), ["Zahnarzt anrufen"], "pinned to Wednesday 14:00")
        XCTAssertTrue(try XCTUnwrap(try day(week, 2).cards.first).isPinned)
    }

    func test_aTaskWithADeadlineButNoDayIsInIrgendwannWithItsDeadlineOnTheCard() throws {
        let week = TaskViews.week(world(), containing: monday, filter: nil)
        let tax = try XCTUnwrap(week.someday.first { $0.title == "Steuer" })

        XCTAssertEqual(tax.deadline, Fx.at("2027-03-31 12:00"),
                       "the deadline is a mark on the card, never the day it is drawn on")
        XCTAssertFalse(titles(try day(week, 2).cards).contains("Steuer"),
                       "Wednesday is when it must be finished, not when it is done")
    }

    func test_aTaskPlannedInAnotherWeekIsInNeitherTheDaysNorIrgendwann() throws {
        let week = TaskViews.week(world(), containing: monday, filter: nil)

        XCTAssertFalse(week.days.flatMap { titles($0.cards) }.contains("Flug buchen"))
        XCTAssertFalse(titles(week.someday).contains("Flug buchen"),
                       "Irgendwann means no day at all, not 'not this week'")

        let next = TaskViews.week(world(), containing: Fx.at("2027-04-07 12:00"), filter: nil)
        XCTAssertEqual(titles(try day(next, 2).cards), ["Flug buchen"], "the arrows reach it")
    }

    func test_theWeeksEventsComeFromTheCalendarAndCarryNoTasks() throws {
        let week = TaskViews.week(world(), containing: monday, filter: nil)

        XCTAssertEqual(try day(week, 0).events.map(\.title), ["Vorlesung"],
                       "the same items CalendarViews.day draws, so the two can never disagree")
        XCTAssertTrue(try day(week, 0).events.allSatisfy { $0.look == .event },
                      "a planned task is a card of this screen, not one of its subtle events")
        XCTAssertTrue(try day(week, 1).events.isEmpty)
    }

    func test_anEmptyWeekIsSevenEmptyDaysAndAnEmptyIrgendwann() {
        var snapshot = world()
        snapshot.tasks = []; snapshot.slots = []; snapshot.events = []
        let week = TaskViews.week(snapshot, containing: monday, filter: nil)

        XCTAssertEqual(week.days.count, 7)
        XCTAssertTrue(week.days.allSatisfy { $0.cards.isEmpty && $0.events.isEmpty })
        XCTAssertTrue(week.someday.isEmpty)
    }

    func test_irgendwannAndEveryDayUseTheSamePriorityRuleAsAColumn() {
        var snapshot = world()
        var important = Fx.task(80, title: "Wichtig")
        important.important = true
        important.deadline = nil; important.deadlineHard = false
        var plain = Fx.task(84, title: "Ohne alles")
        plain.deadline = nil; plain.deadlineHard = false
        snapshot.tasks = [plain, important]
        snapshot.slots = []

        let week = TaskViews.week(snapshot, containing: monday, filter: nil)
        XCTAssertEqual(titles(week.someday), ["Wichtig", "Ohne alles"],
                       "one order in the whole tab, and it is the one the planner acts in")
    }









    func test_aCardTakesTheEarliestActiveSlotAndNotTheLatest() throws {
        var snapshot = world()
        snapshot.slots.append(slot(103, task: 3, "2027-03-31 09:00", "2027-03-31 10:30"))
        snapshot.slots.append(slot(104, task: 55, "2027-04-05 08:00", "2027-04-05 09:00"))

        let board = TaskViews.board(snapshot, filter: nil)
        let study = try XCTUnwrap(column(board, area: 1)?.cards.first { $0.title == "Lernen Analysis" })
        let flight = try XCTUnwrap(column(board, area: 61)?.cards.first { $0.title == "Flug buchen" })
        XCTAssertEqual(study.plannedStart, Fx.at("2027-03-29 09:00"),
                       "the earlier slot came first in the list")
        XCTAssertEqual(flight.plannedStart, Fx.at("2027-04-05 08:00"),
                       "and the earlier slot came last in the list")

        let week = TaskViews.week(snapshot, containing: monday, filter: nil)
        XCTAssertTrue(titles(try day(week, 0).cards).contains("Lernen Analysis"), "Monday keeps it")
        XCTAssertFalse(titles(try day(week, 2).cards).contains("Lernen Analysis"),
                       "and Wednesday, the later slot's day, does not get it")
    }





    func test_aTaskWithBothASlotAndAPinnedStartIsOnTheSlotsDay() throws {
        var snapshot = world()
        var both = Fx.task(81, title: "Beides")
        both.areaId = nil
        both.kindId = nil
        both.deadline = nil
        both.deadlineHard = false
        both.pinnedStart = Fx.at("2027-03-31 14:00")                       
        snapshot.tasks.append(both)
        snapshot.slots.append(slot(105, task: 81, "2027-03-30 09:00", "2027-03-30 10:00"))  

        let week = TaskViews.week(snapshot, containing: monday, filter: nil)
        XCTAssertTrue(titles(try day(week, 1).cards).contains("Beides"),
                      "Tuesday: the day of the slot, which is what the planner really did")
        XCTAssertFalse(titles(try day(week, 2).cards).contains("Beides"),
                       "not Wednesday, which is only where the user pinned it")
    }






    func test_twoAreasWhoseNamesCompareTheSameAreOrderedByTheirId() {
        var snapshot = world()
        snapshot.areas.append(Fx.area(70, name: "uni"))      
        let board = TaskViews.board(snapshot, filter: nil)

        XCTAssertEqual(board.columns.map(\.areaId),
                       [Fx.id(61), Fx.id(51), Fx.id(1), Fx.id(70), nil],
                       "Arbeit, Privat, then the two that compare the same by id, then Keiner")
        XCTAssertEqual(Fx.area(1).name.localizedCaseInsensitiveCompare(Fx.area(70, name: "uni").name),
                       .orderedSame,
                       "the premise: these two names really do compare the same")
    }











    func test_theWeeksDaysAreDayStartsEvenWhenItsMondayHasNoMidnight() throws {
        let tehran = "Asia/Tehran"
        var task = Fx.task(82, title: "Nouruz vorbereiten")
        task.areaId = nil
        task.kindId = nil
        task.deadline = nil
        task.deadlineHard = false
        let tuesday = try at(2021, 3, 23, 9, 0, in: tehran)
        let snapshot = Snapshot(
            timeZoneId: tehran,
            dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
            areas: [], kinds: [], tasks: [task],
            slots: [Slot(meta: Fx.meta(106), taskId: Fx.id(82), start: tuesday,
                         end: tuesday.addingTimeInterval(3600), ekEventId: nil,
                         state: .planned, movedBy: nil)],
            events: [], repeatRules: [], rules: [], autonomy: [])

        let week = TaskViews.week(snapshot, containing: try at(2021, 3, 22, 12, 0, in: tehran),
                                  filter: nil)


        XCTAssertEqual(week.weekStart, try at(2021, 3, 22, 1, 0, in: tehran))
        XCTAssertEqual(try day(week, 0).dayStart, try at(2021, 3, 22, 1, 0, in: tehran))
        XCTAssertEqual(week.days.map(\.dayStart), [try at(2021, 3, 22, 1, 0, in: tehran),
                                                   try at(2021, 3, 23, 0, 0, in: tehran),
                                                   try at(2021, 3, 24, 0, 0, in: tehran),
                                                   try at(2021, 3, 25, 0, 0, in: tehran),
                                                   try at(2021, 3, 26, 0, 0, in: tehran),
                                                   try at(2021, 3, 27, 0, 0, in: tehran),
                                                   try at(2021, 3, 28, 0, 0, in: tehran)],
                       "every day but the first begins at its own midnight")
        XCTAssertEqual(titles(try day(week, 1).cards), ["Nouruz vorbereiten"],
                       "and the card is found under that day, not dropped out of the week")
        XCTAssertTrue(week.someday.isEmpty, "it has a day, so it is not in Irgendwann either")
    }






    func test_aDeletedKindLeavesTheCardWithoutAKindName() throws {
        var snapshot = world()
        snapshot.kinds = snapshot.kinds.map { kind in
            var kind = kind
            if kind.meta.id == Fx.id(2) { kind.meta.deleted = true }
            return kind
        }
        let board = TaskViews.board(snapshot, filter: nil)
        let study = try XCTUnwrap(column(board, area: 1)?.cards.first { $0.title == "Lernen Analysis" })
        let run = try XCTUnwrap(column(board, area: 51)?.cards.first { $0.title == "Laufen" })

        XCTAssertNil(study.kindName, "the kind it points at is a tombstone")
        XCTAssertEqual(run.kindName, "Sport", "and a live kind still gives its name")
    }








    func test_aTaskThePlannerHasPlacedIsStillACardOnThisTab() throws {
        var snapshot = world()
        var planned = Fx.task(62, title: "Vortrag vorbereiten", kind: 2, area: 1)
        planned.status = .planned
        planned.deadline = nil
        planned.deadlineHard = false
        snapshot.tasks.append(planned)
        snapshot.slots.append(slot(103, task: 62, "2027-04-01 09:00", "2027-04-01 10:30"))

        let board = TaskViews.board(snapshot, filter: nil)
        let uni = try XCTUnwrap(column(board, area: 1))
        XCTAssertTrue(titles(uni.cards).contains("Vortrag vorbereiten"),
                      "the Uni column holds it beside the open task of the same area")
        XCTAssertEqual(uni.cards.count, 2)
        XCTAssertEqual(board.cardCount, TaskViews.board(world(), filter: nil).cardCount + 1,
                       "one task more is one card more")

        let week = TaskViews.week(snapshot, containing: monday, filter: nil)
        XCTAssertEqual(titles(try day(week, 3).cards), ["Vortrag vorbereiten"],
                       "and it stands on the Thursday of its slot")
        XCTAssertEqual(try day(week, 3).cards.first?.plannedStart, Fx.at("2027-04-01 09:00"))
    }
}
