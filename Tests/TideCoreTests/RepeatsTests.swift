import XCTest
@testable import TideCore








final class RepeatsTests: XCTestCase {

    private let berlin = Fx.berlin



    private func rule(_ n: Int, _ type: RepeatType, leadDays: Int = 0) -> RepeatRule {
        RepeatRule(meta: Fx.meta(n), type: type, leadDays: leadDays)
    }


    private func slot(_ n: Int, _ task: TideTask, _ start: String, _ end: String,
                      state: SlotState, deleted: Bool = false) -> Slot {
        var meta = Fx.meta(n)
        meta.deleted = deleted
        return Slot(meta: meta, taskId: task.meta.id, start: Fx.at(start), end: Fx.at(end),
                    ekEventId: nil, state: state, movedBy: nil)
    }



    func test_A2_12_aFixedRuleGivesTheNextMatchingWeekdayAndTime() throws {

        let r = rule(20, .fixed(isoWeekday: 1, minuteOfDay: 18 * 60 + 30))
        let due = try XCTUnwrap(Repeats.next(r, after: Fx.at("2027-01-06 09:00"),
                                            doneDates: [], in: berlin))

        XCTAssertEqual(due.due, Fx.at("2027-01-11 18:30"), "the next Monday at 18:30")
        XCTAssertEqual(due.appears, due.due, "no lead time, so it appears when it is due")
        XCTAssertEqual(due.owed, 1, "a fixed rule owes exactly the one occurrence")
    }

    func test_A2_12_aFixedRuleSkipsTheMomentItIsAskedAbout() throws {
        let r = rule(21, .fixed(isoWeekday: 1, minuteOfDay: 18 * 60 + 30))

        let due = try XCTUnwrap(Repeats.next(r, after: Fx.at("2027-01-11 18:30"),
                                            doneDates: [], in: berlin))

        XCTAssertEqual(due.due, Fx.at("2027-01-18 18:30"))
    }

    func test_A2_12_aFixedRuleKeepsItsWallClockTimeAcrossTheDstChange() throws {

        let r = rule(22, .fixed(isoWeekday: 7, minuteOfDay: 10 * 60))
        let due = try XCTUnwrap(Repeats.next(r, after: Fx.at("2027-03-21 10:01"),
                                            doneDates: [], in: berlin))

        XCTAssertEqual(due.due, Fx.at("2027-03-28 10:00"), "still 10:00 in the morning, not 11:00")
        XCTAssertEqual(due.due.timeIntervalSince(Fx.at("2027-03-21 10:00")), 7 * 86_400 - 3_600,
                       "that week really is an hour short: the wall clock is kept, not the seconds")
    }



    func test_A2_12_aSinceDoneRuleCountsFromTheRealCompletionAndLeadsTheLeadDays() throws {


        let r = rule(23, .sinceDone(intervalDays: 42), leadDays: 28)
        let due = try XCTUnwrap(Repeats.next(r, after: Fx.at("2027-01-20 09:00"),
                                            doneDates: [Fx.at("2027-01-10 11:00")], in: berlin))

        XCTAssertEqual(due.due, Fx.at("2027-02-21 11:00"),
                       "42 whole local days after the real appointment, same time of day")
        XCTAssertEqual(due.appears, Fx.at("2027-01-24 11:00"), "28 days before it is due")
        XCTAssertEqual(due.owed, 1)
    }

    func test_A2_12_aSinceDoneRuleTakesTheLatestCompletionWhateverTheOrder() throws {
        let r = rule(24, .sinceDone(intervalDays: 42), leadDays: 28)
        let due = try XCTUnwrap(Repeats.next(r, after: Fx.at("2027-01-20 09:00"),
                                            doneDates: [Fx.at("2027-01-05 20:00"),
                                                        Fx.at("2027-01-10 11:00"),
                                                        Fx.at("2026-12-01 09:00")], in: berlin))

        XCTAssertEqual(due.due, Fx.at("2027-02-21 11:00"),
                       "the latest completion decides, however the list is sorted")
    }

    func test_A2_12_aSinceDoneRuleWithNoCompletionIsDueAtOnce() throws {
        let r = rule(25, .sinceDone(intervalDays: 42), leadDays: 28)
        let after = Fx.at("2027-01-20 09:00")
        let due = try XCTUnwrap(Repeats.next(r, after: after, doneDates: [], in: berlin))

        XCTAssertEqual(due.due, after, "the user made the rule because the thing is due")
        XCTAssertLessThan(due.appears, after,
                          "a rule with no history has already appeared: nothing is clamped")
    }






    func test_A2_12_aFixedRuleLandsOnTheFullMinuteWhateverSecondItIsAskedAt() throws {
        let r = rule(25, .fixed(isoWeekday: 1, minuteOfDay: 18 * 60 + 30))
        let askedAt = Fx.at("2027-01-06 09:00").addingTimeInterval(37.5)
        let due = try XCTUnwrap(Repeats.next(r, after: askedAt, doneDates: [], in: berlin))

        XCTAssertEqual(due.due, Fx.at("2027-01-11 18:30"), "18:30:00, not 18:30:37.5")
    }



    func test_A2_12_aCountPerPeriodRuleSpreadsTheInstancesOverThePeriod() throws {

        let r = rule(26, .countPerPeriod(count: 4, periodDays: 7))
        let due = try XCTUnwrap(Repeats.next(r, after: Fx.at("2027-01-01 09:00"),
                                            doneDates: [], in: berlin))

        XCTAssertEqual(due.due, Fx.at("2027-01-01 00:00"), "day 0 of the period that holds the day")
        XCTAssertEqual(due.owed, 4, "all four of this period are still owed")
    }

    func test_A2_12_aCountPerPeriodRuleCountsOnlyWhatWasDoneInsideThePeriod() throws {
        let r = rule(27, .countPerPeriod(count: 4, periodDays: 7))
        let due = try XCTUnwrap(Repeats.next(r, after: Fx.at("2027-01-02 12:00"),
                                            doneDates: [Fx.at("2026-12-30 10:00"),   
                                                        Fx.at("2027-01-01 10:00"),
                                                        Fx.at("2027-01-02 10:00")], in: berlin))

        XCTAssertEqual(due.due, Fx.at("2027-01-04 00:00"),
                       "two of four done, so the third one belongs to day 3 of the period")
        XCTAssertEqual(due.owed, 2, "what was done before this period owes nothing to it")
    }

    func test_A2_12_aFullPeriodPushesTheNextInstanceIntoTheNextPeriod() throws {
        let r = rule(28, .countPerPeriod(count: 4, periodDays: 7))
        let due = try XCTUnwrap(Repeats.next(r, after: Fx.at("2027-01-05 09:00"),
                                            doneDates: [Fx.at("2027-01-01 10:00"),
                                                        Fx.at("2027-01-02 10:00"),
                                                        Fx.at("2027-01-03 10:00"),
                                                        Fx.at("2027-01-04 10:00")], in: berlin))

        XCTAssertEqual(due.due, Fx.at("2027-01-08 00:00"), "day 0 of the next period")
        XCTAssertEqual(due.owed, 4, "the next period owes its full count again")
    }

    func test_A2_12_aCountPerPeriodRuleNeverPlansIntoADayThatHasGoneBy() throws {

        let r = rule(29, .countPerPeriod(count: 4, periodDays: 7))
        let due = try XCTUnwrap(Repeats.next(r, after: Fx.at("2027-01-06 09:00"),
                                            doneDates: [], in: berlin))

        XCTAssertEqual(due.due, Fx.at("2027-01-06 00:00"), "today, not day 0 of the period")
        XCTAssertEqual(due.owed, 4, "and all four are still owed, however few days are left")
    }





    func test_A2_12_aDayBeforeTheAnchorBelongsToThePeriodBeforeIt() throws {
        let r = rule(33, .countPerPeriod(count: 4, periodDays: 7))


        let due = try XCTUnwrap(Repeats.next(r, after: Fx.at("2026-12-29 12:00"),
                                            doneDates: [Fx.at("2026-12-26 10:00")], in: berlin))

        XCTAssertEqual(due.owed, 3, "one of the four of that period is done")
        XCTAssertEqual(due.due, Fx.at("2026-12-29 00:00"), "today, not day 1 of a period gone by")
    }




    func test_A2_12_aPeriodHoldsItsOwnFirstInstantAndNotTheNextOnes() throws {
        let r = rule(34, .countPerPeriod(count: 2, periodDays: 7))


        let due = try XCTUnwrap(Repeats.next(r, after: Fx.at("2027-01-02 12:00"),
                                            doneDates: [Fx.at("2027-01-01 00:00"),
                                                        Fx.at("2027-01-08 00:00")], in: berlin))

        XCTAssertEqual(due.owed, 1, "one of the two of this period is done")
        XCTAssertEqual(due.due, Fx.at("2027-01-04 00:00"),
                       "instance 1 of 2 over seven days is day 3 of the period")
    }






    private let havana = TimeZone(identifier: "America/Havana")!

    private func at(_ text: String, in zone: TimeZone) -> Date {
        let f = DateFormatter()
        f.calendar = TideCalendar.make(timeZone: zone)
        f.timeZone = zone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        guard let d = f.date(from: text) else { fatalError("bad fixture date \(text)") }
        return d
    }

    func test_A2_12_aCountPerPeriodRuleCountsWholeLocalDaysWhereMidnightIsSkipped() throws {
        let cal = TideCalendar.make(timeZone: havana)
        XCTAssertEqual(cal.startOfDay(for: at("2027-03-14 12:00", in: havana)),
                       at("2027-03-14 01:00", in: havana),
                       "this test needs a zone whose midnight is skipped on that day")

        var r = rule(30, .countPerPeriod(count: 2, periodDays: 7))
        r.meta.createdAt = at("2027-03-14 08:00", in: havana)


        let due = try XCTUnwrap(Repeats.next(r, after: at("2027-03-21 12:00", in: havana),
                                            doneDates: [at("2027-03-15 10:00", in: havana)],
                                            in: havana))

        XCTAssertEqual(due.owed, 2, "a new period owes its full count, whatever its first day looks like")
        XCTAssertEqual(due.due, at("2027-03-21 00:00", in: havana))
    }

    func test_A2_12_aPeriodThatStartsOnASkippedMidnightStillStartsAtTheStartOfItsDay() throws {
        var r = rule(31, .countPerPeriod(count: 2, periodDays: 7))
        r.meta.createdAt = at("2027-03-07 08:00", in: havana)      


        let due = try XCTUnwrap(Repeats.next(r, after: at("2027-03-14 12:00", in: havana),
                                            doneDates: [at("2027-03-14 10:00", in: havana),
                                                        at("2027-03-21 00:30", in: havana)],
                                            in: havana))

        XCTAssertEqual(due.due, at("2027-03-17 00:00", in: havana),
                       "the start of a day, not the 01:00 that a skipped midnight leaves behind")
        XCTAssertEqual(due.owed, 1, "only one of the two completions is inside this period")
    }






    func test_A2_12_aCompletionInTheFirstHourOfAPeriodDerivedFromASkippedMidnightCounts() throws {
        let cal = TideCalendar.make(timeZone: havana)
        XCTAssertEqual(cal.startOfDay(for: at("2027-03-14 12:00", in: havana)),
                       at("2027-03-14 01:00", in: havana),
                       "this test needs the anchor day itself to be the one with no midnight")

        var r = rule(32, .countPerPeriod(count: 2, periodDays: 7))
        r.meta.createdAt = at("2027-03-14 08:00", in: havana)


        let due = try XCTUnwrap(Repeats.next(r, after: at("2027-03-21 12:00", in: havana),
                                            doneDates: [at("2027-03-21 00:30", in: havana)],
                                            in: havana))

        XCTAssertEqual(due.owed, 1, "one of the two instances of this period is done")
        XCTAssertEqual(due.due, at("2027-03-24 00:00", in: havana),
                       "instance 1 of 2 over seven days is day 3 of the period")
    }



    func test_A2_12_aCompletionIsTheEndOfADoneSlotAndNothingElse() throws {
        var task = Fx.task(30, title: "Zahnarzt")
        let r = rule(31, .sinceDone(intervalDays: 42))
        task.repeatRuleId = r.meta.id
        let slots = [
            slot(32, task, "2027-01-10 10:00", "2027-01-10 11:00", state: .done),
            slot(33, task, "2027-01-11 10:00", "2027-01-11 11:00", state: .planned),
            slot(34, task, "2027-01-12 10:00", "2027-01-12 11:00", state: .missed),
            slot(35, task, "2027-01-13 10:00", "2027-01-13 11:00", state: .moved),
            slot(36, task, "2027-01-14 10:00", "2027-01-14 11:00", state: .running),

            slot(37, task, "2027-01-15 10:00", "2027-01-15 11:00", state: .done, deleted: true)
        ]
        var snapshot = Fx.snapshot()
        snapshot.tasks = [task]
        snapshot.slots = slots
        snapshot.repeatRules = [r]

        XCTAssertEqual(Repeats.doneDates(task, in: snapshot), [Fx.at("2027-01-10 11:00")],
                       "only the end of the one done slot that is not a tombstone")
    }

    func test_A2_12_theNextDateOfATaskIsReadFromItsOwnSnapshot() throws {
        var task = Fx.task(40, title: "Zahnarzt")
        let r = rule(41, .sinceDone(intervalDays: 42), leadDays: 28)
        task.repeatRuleId = r.meta.id
        var snapshot = Fx.snapshot()
        snapshot.tasks = [task]
        snapshot.slots = [slot(42, task, "2027-01-10 10:00", "2027-01-10 11:00", state: .done)]
        snapshot.repeatRules = [r]

        let due = try XCTUnwrap(Repeats.next(for: task, in: snapshot,
                                            now: Fx.at("2027-01-20 09:00")))

        XCTAssertEqual(due.due, Fx.at("2027-02-21 11:00"),
                       "the same answer as the pure call, with the completion read from the slots")
        XCTAssertEqual(due.appears, Fx.at("2027-01-24 11:00"))
    }

    func test_A2_12_aTaskWithoutALivingRuleRepeatsNothing() throws {
        let plain = Fx.task(50, title: "einmal")
        var snapshot = Fx.snapshot()
        snapshot.tasks = [plain]
        snapshot.slots = []
        snapshot.repeatRules = []
        let now = Fx.at("2027-01-20 09:00")

        XCTAssertNil(Repeats.next(for: plain, in: snapshot, now: now),
                     "a task with no repeat rule repeats nothing")

        var dangling = plain
        dangling.repeatRuleId = Fx.id(51)
        snapshot.tasks = [dangling]
        XCTAssertNil(Repeats.next(for: dangling, in: snapshot, now: now),
                     "a rule the snapshot does not hold must not crash a reader")

        var deadRule = rule(52, .sinceDone(intervalDays: 42))
        deadRule.meta.deleted = true
        var withDeadRule = plain
        withDeadRule.repeatRuleId = deadRule.meta.id
        snapshot.tasks = [withDeadRule]
        snapshot.repeatRules = [deadRule]
        XCTAssertNil(Repeats.next(for: withDeadRule, in: snapshot, now: now),
                     "a rule the user deleted repeats nothing")



        var deadTask = plain
        deadTask.meta.deleted = true
        let liveRule = rule(53, .sinceDone(intervalDays: 42))
        deadTask.repeatRuleId = liveRule.meta.id
        snapshot.tasks = [deadTask]
        snapshot.repeatRules = [liveRule]
        XCTAssertNil(Repeats.next(for: deadTask, in: snapshot, now: now),
                     "a task the user deleted repeats nothing")
    }
}
