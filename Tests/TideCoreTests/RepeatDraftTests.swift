import XCTest
@testable import TideCore








final class RepeatDraftTests: XCTestCase {

    private let now = Fx.at("2027-01-01 08:00")
    private let writer = Writer.device("test-device")

    private func rule(_ type: RepeatType, lead: Int = 0, n: Int = 9) -> RepeatRule {
        RepeatRule(meta: Fx.meta(n), type: type, leadDays: lead)
    }




    func test_A2_12_aRuleSaysWhichOfTheFourChoicesItIs() {
        XCTAssertEqual(RepeatDraft.choice(of: nil), .none)
        XCTAssertEqual(RepeatDraft.choice(of: rule(.fixed(isoWeekday: 1, minuteOfDay: 420))), .fixed)
        XCTAssertEqual(RepeatDraft.choice(of: rule(.sinceDone(intervalDays: 14))), .sinceDone)
        XCTAssertEqual(RepeatDraft.choice(of: rule(.countPerPeriod(count: 4, periodDays: 7))), .countPerPeriod)
        XCTAssertEqual(RepeatDraft.Choice.allCases.count, 4, "the sheet offers exactly these four")
    }


    func test_A2_12_everyChoiceStartsAsAStorableRule() {
        XCTAssertNil(RepeatDraft.empty(.none, now: now, by: writer))
        for choice in RepeatDraft.Choice.allCases where choice != .none {
            let start = RepeatDraft.empty(choice, id: Fx.id(9), now: now, by: writer)
            XCTAssertNotNil(start, "\(choice) has no start value")
            guard let start else { continue }
            XCTAssertEqual(RepeatDraft.choice(of: start), choice)
            XCTAssertEqual(RepeatDraft.problems(start), [], "\(choice) starts unstorable")
            XCTAssertEqual(start.leadDays, 0, "a new rule has no lead time until the user sets one")
        }
    }










    func test_A2_12_preparedRepairsEveryFieldTheStoreWouldReject() {
        let tooSmall = [rule(.fixed(isoWeekday: 0, minuteOfDay: -5), lead: -3),
                        rule(.sinceDone(intervalDays: 0), lead: -1),
                        rule(.countPerPeriod(count: 0, periodDays: 0), lead: -1)]
        let aboveTheSteppers = [rule(.fixed(isoWeekday: 9, minuteOfDay: 5000), lead: 9_999),
                                rule(.sinceDone(intervalDays: 10_000), lead: 9_999),
                                rule(.countPerPeriod(count: 999, periodDays: 10_000), lead: 9_999)]
        for broken in tooSmall + aboveTheSteppers {
            let fixed = RepeatDraft.prepared(broken)
            XCTAssertEqual(RepeatDraft.problems(fixed), [],
                           "prepared left a rule the store rejects: \(fixed.type)")
            XCTAssertEqual(RepeatDraft.choice(of: fixed), RepeatDraft.choice(of: broken),
                           "repairing must not change which kind of rule it is")
            XCTAssertGreaterThanOrEqual(fixed.leadDays, RepeatDraft.leadDaysRange.lowerBound,
                                        "a lead time is never negative")
        }
        for storable in aboveTheSteppers.filter({ RepeatDraft.problems($0).isEmpty }) {
            XCTAssertEqual(RepeatDraft.prepared(storable).leadDays, storable.leadDays,
                           "a storable lead time above the stepper's range was rewritten")
        }





        guard case let .fixed(weekday, minute) =
                RepeatDraft.prepared(rule(.fixed(isoWeekday: 9, minuteOfDay: 5000))).type else {
            return XCTFail("prepared changed the kind of a fixed rule")
        }
        XCTAssertEqual(weekday, RepeatDraft.weekdayRange.upperBound)
        XCTAssertEqual(minute, RepeatDraft.minuteOfDayRange.upperBound)
        guard case let .countPerPeriod(small, smallPeriod) =
                RepeatDraft.prepared(rule(.countPerPeriod(count: 0, periodDays: 0))).type else {
            return XCTFail("prepared changed the kind of a count rule")
        }
        XCTAssertEqual(small, RepeatDraft.countRange.lowerBound)
        XCTAssertEqual(smallPeriod, RepeatDraft.periodDaysRange.lowerBound)
        XCTAssertEqual(RepeatDraft.prepared(rule(.sinceDone(intervalDays: 0), lead: -1)).leadDays, 0,
                       "a negative lead is no lead, not the top of the range")
    }












    func test_A2_12_preparedRepairsOnlyWhatTheStoreRejects() {
        let big = rule(.sinceDone(intervalDays: 730), lead: 90)
        XCTAssertEqual(RepeatDraft.problems(big), [], "730 days with 90 days of lead is storable")
        XCTAssertEqual(RepeatDraft.prepared(big), big, "prepared changed a rule the store accepts")
        XCTAssertEqual(RepeatDraft.word(for: big), "Alle 730 Tage nach Erledigung",
                       "the row reported a number the rule does not carry")
        XCTAssertEqual(RepeatDraft.leadWord(90), "Erscheint 90 Tage vorher")

        let manyTimes = rule(.countPerPeriod(count: 100, periodDays: 400))
        XCTAssertEqual(RepeatDraft.problems(manyTimes), [])
        XCTAssertEqual(RepeatDraft.prepared(manyTimes), manyTimes)
        XCTAssertEqual(RepeatDraft.word(for: manyTimes), "100 × in 400 Tagen")


        XCTAssertEqual(RepeatDraft.problems(RepeatDraft.prepared(rule(.sinceDone(intervalDays: 0)))), [])
        guard case let .fixed(weekday, minute) =
                RepeatDraft.prepared(rule(.fixed(isoWeekday: 9, minuteOfDay: 5000))).type else {
            return XCTFail("prepared changed the kind of a fixed rule")
        }
        XCTAssertEqual(weekday, 7, "the weekday's range is the store's own, so both ends hold")
        XCTAssertEqual(minute, 1439, "the minute of the day is the store's own range too")
    }


    func test_A2_12_preparedLeavesAGoodRuleAlone() {
        let good = rule(.countPerPeriod(count: 4, periodDays: 7), lead: 3)
        XCTAssertEqual(RepeatDraft.prepared(good), good)
    }


    func test_A2_12_problemsAgreeWithTheStore() throws {
        XCTAssertFalse(RepeatDraft.problems(rule(.sinceDone(intervalDays: 0))).isEmpty)
        let good = RepeatDraft.prepared(rule(.sinceDone(intervalDays: 0)))
        XCTAssertEqual(RepeatDraft.problems(good), [])
        XCTAssertNoThrow(try JSONEncoder().encode(good), "problems passed a rule the store rejects")
    }









    func test_A2_12_aStepperRangeStretchesToHoldWhatIsThere() {
        XCTAssertEqual(RepeatDraft.stepperRange(RepeatDraft.intervalDaysRange, holding: 730), 1...730)
        XCTAssertEqual(RepeatDraft.stepperRange(RepeatDraft.leadDaysRange, holding: 90), 0...90)
        XCTAssertEqual(RepeatDraft.stepperRange(RepeatDraft.countRange, holding: 4),
                       RepeatDraft.countRange, "a value inside the range must not widen it")
        XCTAssertEqual(RepeatDraft.stepperRange(RepeatDraft.intervalDaysRange, holding: 0), 0...365,
                       "a value under the range is held too, so the control can be moved at all")
        for range in [RepeatDraft.intervalDaysRange, RepeatDraft.countRange,
                      RepeatDraft.periodDaysRange, RepeatDraft.leadDaysRange] {
            for value in [range.lowerBound, range.upperBound, range.upperBound + 1] {
                XCTAssertTrue(RepeatDraft.stepperRange(range, holding: value).contains(value),
                              "a stepper would clamp \(value) away on the first tap")
            }
        }
    }




    func test_A2_12_eachRuleKindHasItsOwnWord() {
        XCTAssertEqual(RepeatDraft.word(for: rule(.fixed(isoWeekday: 1, minuteOfDay: 7 * 60))),
                       "Jeden Montag, 7:00")
        XCTAssertEqual(RepeatDraft.word(for: rule(.fixed(isoWeekday: 7, minuteOfDay: 19 * 60 + 5))),
                       "Jeden Sonntag, 19:05")
        XCTAssertEqual(RepeatDraft.word(for: rule(.sinceDone(intervalDays: 14))),
                       "Alle 14 Tage nach Erledigung")
        XCTAssertEqual(RepeatDraft.word(for: rule(.sinceDone(intervalDays: 1))),
                       "Jeden Tag nach Erledigung", "\"Alle 1 Tage\" is not a sentence")
        XCTAssertEqual(RepeatDraft.word(for: rule(.countPerPeriod(count: 4, periodDays: 7))),
                       "4 × in 7 Tagen")
        XCTAssertEqual(RepeatDraft.word(for: rule(.countPerPeriod(count: 3, periodDays: 1))),
                       "3 × pro Tag", "\"in 1 Tagen\" is not a sentence")
    }



    func test_A2_12_theThreeCasesOfAReferenceReadApart() {
        let live = rule(.sinceDone(intervalDays: 14))
        var gone = live
        gone.meta.deleted = true
        XCTAssertEqual(RepeatDraft.word(for: nil, in: [live]), RepeatDraft.noRepeatWord)
        XCTAssertEqual(RepeatDraft.word(for: Fx.id(77), in: [live]), RepeatDraft.unknownRepeatWord)
        XCTAssertEqual(RepeatDraft.word(for: live.meta.id, in: [live]), "Alle 14 Tage nach Erledigung")
        XCTAssertEqual(RepeatDraft.word(for: gone.meta.id, in: [gone]), RepeatDraft.unknownRepeatWord,
                       "a rule the user deleted repeats nothing")
        XCTAssertNotEqual(RepeatDraft.noRepeatWord, RepeatDraft.unknownRepeatWord)
    }


    func test_A2_12_theSpokenFormCarriesNoSymbol() {
        for type in [RepeatType.fixed(isoWeekday: 3, minuteOfDay: 8 * 60 + 30),
                     .sinceDone(intervalDays: 14), .countPerPeriod(count: 4, periodDays: 7)] {
            let spoken = RepeatDraft.spokenWord(for: rule(type))
            XCTAssertFalse(spoken.contains("×"), "\(type) is spoken with a symbol in it")
            XCTAssertFalse(spoken.isEmpty)
        }
        XCTAssertEqual(RepeatDraft.spokenWord(for: rule(.countPerPeriod(count: 4, periodDays: 7))),
                       "4 mal in 7 Tagen")
        XCTAssertEqual(RepeatDraft.spokenWord(for: rule(.fixed(isoWeekday: 3, minuteOfDay: 8 * 60))),
                       "Jeden Mittwoch um 8 Uhr")
        XCTAssertEqual(RepeatDraft.spokenWord(for: rule(.fixed(isoWeekday: 3, minuteOfDay: 8 * 60 + 30))),
                       "Jeden Mittwoch um 8 Uhr 30")
    }


    func test_A2_12_theLeadTimeIsItsOwnSentence() {
        XCTAssertNil(RepeatDraft.leadWord(0))
        XCTAssertEqual(RepeatDraft.leadWord(1), "Erscheint 1 Tag vorher")
        XCTAssertEqual(RepeatDraft.leadWord(28), "Erscheint 28 Tage vorher")
    }







    func test_A2_12_theFieldWordsAreGermanAtBothEndsOfTheirRange() {
        XCTAssertEqual(RepeatDraft.dayCountWord(1), "1 Tag", "\"1 Tage\" is not German")
        XCTAssertEqual(RepeatDraft.dayCountWord(2), "2 Tage")
        XCTAssertEqual(RepeatDraft.dayCountWord(RepeatDraft.intervalDaysRange.lowerBound), "1 Tag")
        XCTAssertEqual(RepeatDraft.dayCountWord(RepeatDraft.periodDaysRange.upperBound), "365 Tage")
        XCTAssertEqual(RepeatDraft.countWord(1), "1 mal")
        XCTAssertEqual(RepeatDraft.countWord(4), "4 mal")
        for count in RepeatDraft.countRange {
            XCTAssertFalse(RepeatDraft.countWord(count).contains("\u{00D7}"),
                           "a field is read out with a symbol in it (A4.8)")
        }
    }









    func test_A2_12_aPickedTimeAndTheStoredMinuteAgree() {
        let cal = Fx.cal
        for minute in [0, 7 * 60, 9 * 60 + 30, 23 * 60 + 59] {
            for day in ["2027-01-15 00:00", "2027-03-28 00:00", "2027-10-31 00:00"] {
                let shown = RepeatDraft.date(forMinuteOfDay: minute, on: Fx.at(day), calendar: cal)
                XCTAssertEqual(RepeatDraft.minuteOfDay(of: shown, calendar: cal), minute,
                               "\(minute) on \(day) did not come back")
            }
        }








        let skipped = RepeatDraft.date(forMinuteOfDay: 150, on: Fx.at("2027-03-28 00:00"),
                                       calendar: cal)
        XCTAssertEqual(RepeatDraft.minuteOfDay(of: skipped, calendar: cal), 180,
                       "02:30 does not exist on 2027-03-28; the next time that does is 03:00")
        XCTAssertEqual(RepeatDraft.minuteOfDay(
            of: RepeatDraft.date(forMinuteOfDay: 150, on: Fx.at("2027-01-15 00:00"), calendar: cal),
            calendar: cal), 150, "02:30 exists on an ordinary day and must come back unmoved")
    }


    func test_A2_12_aMinuteOutsideTheDayIsClampedNotWrapped() {
        let cal = Fx.cal
        let day = Fx.at("2027-01-15 00:00")
        XCTAssertEqual(RepeatDraft.minuteOfDay(of: RepeatDraft.date(forMinuteOfDay: -30, on: day, calendar: cal),
                                               calendar: cal), 0)
        XCTAssertEqual(RepeatDraft.minuteOfDay(of: RepeatDraft.date(forMinuteOfDay: 5000, on: day, calendar: cal),
                                               calendar: cal), 1439)
    }




    func test_A2_11_aBlockOfAGroupSaysItsPlaceInTheGroup() {
        var block = Fx.task()
        block.groupId = Fx.id(50); block.groupIndex = 2; block.groupTotal = 4
        XCTAssertEqual(TaskDraft.groupWord(for: block), "Teil 2 von 4")
        XCTAssertEqual(TaskDraft.spokenGroupWord(for: block), "Teil 2 von 4",
                       "there is no symbol in it, so the ear gets the same words")
        XCTAssertNil(TaskDraft.groupWord(for: Fx.task()), "a task that is no block is not \"Teil 1 von 1\"")
    }




    func test_A2_11_aGroupThatDoesNotAddUpReadsApart() {
        for (index, total) in [(0, 4), (5, 4), (2, 0), (-1, -1)] {
            var broken = Fx.task()
            broken.groupId = Fx.id(50); broken.groupIndex = index; broken.groupTotal = total
            XCTAssertEqual(TaskDraft.groupWord(for: broken), TaskDraft.unknownGroupWord,
                           "\(index) von \(total) read as a sound group")
        }
        var halfSet = Fx.task()
        halfSet.groupId = Fx.id(50); halfSet.groupIndex = 2; halfSet.groupTotal = nil
        XCTAssertEqual(TaskDraft.groupWord(for: halfSet), TaskDraft.unknownGroupWord)
        XCTAssertNotEqual(TaskDraft.unknownGroupWord, "Teil 2 von 4")






        var idOnly = Fx.task()
        idOnly.groupId = Fx.id(51)
        XCTAssertFalse(idOnly.validationProblems().isEmpty, "the premise: this record is broken")
        XCTAssertEqual(TaskDraft.groupWord(for: idOnly), TaskDraft.unknownGroupWord,
                       "a block with a group id and no place in it read as no block at all")
        var numbersOnly = Fx.task()
        numbersOnly.groupIndex = 2; numbersOnly.groupTotal = 4
        XCTAssertFalse(numbersOnly.validationProblems().isEmpty, "the premise: this record is broken")
        XCTAssertEqual(TaskDraft.groupWord(for: numbersOnly), TaskDraft.unknownGroupWord,
                       "a place in a group that has no id read as a sound block")
        XCTAssertEqual(TaskDraft.spokenGroupWord(for: numbersOnly), TaskDraft.unknownGroupWord,
                       "the ear got a different answer from the eye")
    }











    func test_A2_12_theFooterOnlySaysWhatIsOnTheScreen() {
        let live = rule(.sinceDone(intervalDays: 14))
        let withLead = rule(.sinceDone(intervalDays: 14), lead: 2, n: 10)
        var gone = live
        gone.meta.deleted = true

        XCTAssertEqual(RepeatDraft.footer(for: nil, in: [live]),
                       "Ohne Wiederholung kommt die Aufgabe genau einmal.")
        XCTAssertEqual(RepeatDraft.footer(for: withLead.meta.id, in: [withLead]),
                       "Erscheint 2 Tage vorher. Geplant wird damit noch nichts.")
        XCTAssertEqual(RepeatDraft.footer(for: live.meta.id, in: [live]),
                       "Vorlauf: so viele Tage vorher taucht die Aufgabe auf (0 = am Tag selbst).",
                       "a rule with no lead time yet is what the Vorlauf line is for")

        for dangling in [RepeatDraft.footer(for: Fx.id(77), in: [live]),
                         RepeatDraft.footer(for: gone.meta.id, in: [gone])] {
            XCTAssertFalse(dangling.contains("Vorlauf"),
                           "the footer names a stepper that is not on the screen: " + dangling)
            XCTAssertFalse(dangling.isEmpty, "a row that reads \"Unbekannt\" says nothing about it")
        }
    }









    func test_A2_12_thePickerStandsOnADayThatHasTheMinute() {
        let cal = Fx.cal
        let springForward = Fx.at("2027-03-28 00:00")
        XCTAssertEqual(RepeatDraft.minuteOfDay(
            of: RepeatDraft.pickerDate(forMinuteOfDay: 150, near: springForward, calendar: cal),
            calendar: cal), 150, "the picker showed an hour the rule does not say")


        let ordinary = Fx.at("2027-01-15 00:00")
        let shown = RepeatDraft.pickerDate(forMinuteOfDay: 150, near: ordinary, calendar: cal)
        XCTAssertEqual(cal.startOfDay(for: shown), cal.startOfDay(for: ordinary))
        XCTAssertEqual(RepeatDraft.minuteOfDay(of: shown, calendar: cal), 150)





        for minute in [9 * 60, 150] {
            let shown = RepeatDraft.pickerDate(forMinuteOfDay: minute, near: springForward,
                                               calendar: cal)
            let start = cal.startOfDay(for: shown)
            guard let after = cal.date(byAdding: .day, value: 1, to: start) else {
                return XCTFail("no day after \(start)")
            }
            XCTAssertEqual(after.timeIntervalSince(start), 24 * 60 * 60,
                           "the picker stands on a day that is missing an hour of its own wheel")
            XCTAssertEqual(RepeatDraft.minuteOfDay(of: shown, calendar: cal), minute)
        }


        for minute in [0, 59, 120, 150, 179, 180, 7 * 60, 23 * 60 + 59] {
            XCTAssertEqual(RepeatDraft.minuteOfDay(
                of: RepeatDraft.pickerDate(forMinuteOfDay: minute, near: springForward,
                                           calendar: cal),
                calendar: cal), minute, "\(minute) did not come back on the spring-forward day")
        }
    }
}
