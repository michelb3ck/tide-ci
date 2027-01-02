import XCTest
@testable import TideCore









final class KindDraftTests: XCTestCase {

    private let now = Fx.at("2027-01-01 08:00")
    private let writer = Writer.device("test-device")





    func test_A2_3_aNewKindEstimatesTheDurationItStartsWith() {
        let kind = KindDraft.empty(now: now, by: writer)
        XCTAssertEqual(kind.name, "")
        XCTAssertNil(kind.defaultAreaId)
        XCTAssertFalse(kind.needsTick)
        XCTAssertFalse(kind.isRoutine)
        XCTAssertEqual(kind.defaultDurationMin, 30, "the start duration")
        XCTAssertEqual(kind.learned.durationMean, 30, "the estimate is the duration, not a guess")
        XCTAssertEqual(kind.learned.maxBlockMin, 30, "one block may be the whole task")
        XCTAssertTrue(kind.learned.isUnmeasured, "nothing was measured yet")
    }





    func test_A2_3_aSavedKindEstimatesTheDurationTheUserChose() {
        var draft = KindDraft.empty(now: now, by: writer)
        draft.name = "Hausarbeit"
        draft.defaultDurationMin = 240

        let kind = KindDraft.prepared(draft)

        XCTAssertEqual(kind.defaultDurationMin, 240)
        XCTAssertEqual(kind.learned.durationMean, 240,
                       "a kind of 240 minutes must not be estimated at 30")
    }



    func test_A2_11_theBlockMaximumFollowsTheDurationWhileNothingIsMeasured() {
        var draft = KindDraft.empty(now: now, by: writer)
        draft.name = "Hausarbeit"
        draft.defaultDurationMin = 240

        XCTAssertEqual(KindDraft.prepared(draft).learned.maxBlockMin, 240)
    }



    func test_A2_3_anEditedKindTakesItsWholeStartBlockFromTheNewDuration() {
        var kind = StartData.kinds(at: now, by: writer).first { $0.name == "Lernblock" }!
        XCTAssertEqual(kind.learned.durationMean, 90, "what the start list wrote")

        kind.defaultDurationMin = 45
        let saved = KindDraft.prepared(kind)

        XCTAssertEqual(saved.learned, .start(forDurationMin: 45),
                       "mean, maximum and the rest of an unmeasured block")
    }




    func test_A2_3_aMeasuredKindKeepsItsLearnedValues() {
        var kind = StartData.kinds(at: now, by: writer).first { $0.name == "Lernblock" }!
        kind.learned.durationSpread = 12
        kind.learned.bufferAfterMin = 15
        XCTAssertFalse(kind.learned.isUnmeasured)

        kind.defaultDurationMin = 45
        let saved = KindDraft.prepared(kind)

        XCTAssertEqual(saved.learned.durationMean, 90, "the measurement stands")
        XCTAssertEqual(saved.learned.durationSpread, 12)
        XCTAssertEqual(saved.learned.bufferAfterMin, 15)
        XCTAssertEqual(saved.defaultDurationMin, 45, "the duration the user chose is still stored")
    }



    func test_A2_3_everyStartKindIsUnmeasuredAndSurvivesPreparing() {
        for kind in StartData.kinds(at: now, by: writer) {
            XCTAssertTrue(kind.learned.isUnmeasured, "\(kind.name)")
            XCTAssertEqual(KindDraft.prepared(kind), kind, "\(kind.name): nothing to repair")
        }
    }




    func test_A2_13_aPreparedRoutineCarriesNoTick() {
        var draft = KindDraft.empty(now: now, by: writer)
        draft.name = "Sport"
        draft.isRoutine = true
        draft.needsTick = true

        let kind = KindDraft.prepared(draft)

        XCTAssertTrue(kind.isRoutine)
        XCTAssertFalse(kind.needsTick, "a routine is done when its slot passes unmoved")
    }





    func test_A4_5_aDefaultAreaThatIsNotInTheListGetsItsOwnWord() {
        let areas = StartData.areas(at: now, by: writer)
        let uni = areas.first { $0.name == "Uni" }!

        XCTAssertEqual(KindDraft.areaWord(for: uni.meta.id, in: areas), "Uni")
        XCTAssertEqual(KindDraft.areaWord(for: nil, in: areas), KindDraft.noAreaWord,
                       "no area at all")
        XCTAssertEqual(KindDraft.areaWord(for: UUID(), in: areas), KindDraft.unknownAreaWord,
                       "an area that is not in the list reads like \"no area\"")
        XCTAssertNotEqual(KindDraft.noAreaWord, KindDraft.unknownAreaWord,
                          "the two states cannot be told apart by anything a user or a test sees")
    }






    func test_A2_13_switchingRoutineOffAgainGivesTheTickBack() {
        var kind = StartData.kinds(at: now, by: writer).first { $0.name == "Lernblock" }!
        XCTAssertTrue(kind.needsTick, "\"Lernblock\" is the start list's ticked kind")

        kind = KindDraft.withRoutine(true, kind, tickBeforeRoutine: kind.needsTick)
        XCTAssertTrue(kind.isRoutine)
        XCTAssertFalse(kind.needsTick, "a routine needs no tick")

        kind = KindDraft.withRoutine(false, kind, tickBeforeRoutine: true)
        XCTAssertFalse(kind.isRoutine)
        XCTAssertTrue(kind.needsTick, "the tick the kind came with is gone")
    }


    func test_A2_13_switchingRoutineOffAgainInventsNoTick() {
        var kind = StartData.kinds(at: now, by: writer).first { $0.name == "Vorlesung" }!
        XCTAssertFalse(kind.needsTick, "\"Vorlesung\" needs no tick")

        kind = KindDraft.withRoutine(true, kind, tickBeforeRoutine: kind.needsTick)
        kind = KindDraft.withRoutine(false, kind, tickBeforeRoutine: false)

        XCTAssertFalse(kind.isRoutine)
        XCTAssertFalse(kind.needsTick, "a tick appeared out of nothing")
    }











    func test_A2_3_aBlockThatDiffersFromItsStartBlockInAnyFieldIsAMeasuredOne() {
        let start = LearnedKindParams.start(forDurationMin: 90)
        XCTAssertTrue(start.isUnmeasured, "the premise: the start block of its own mean")

        var spread = start;  spread.durationSpread = 12
        var before = start;  before.bufferBeforeMin = 10
        var after = start;   after.bufferAfterMin = 15
        var prep = start;    prep.prepMin = 5
        var maximum = start; maximum.maxBlockMin = 45

        let cases: [(String, LearnedKindParams)] = [("spread", spread), ("buffer before", before),
                                                    ("buffer after", after), ("prep", prep),
                                                    ("block maximum", maximum)]
        XCTAssertEqual(cases.count, 5, "one case per field of the block besides the mean itself")
        XCTAssertEqual(cases.filter { $0.1.isUnmeasured }.map(\.0), [],
                       "each of these was measured, so none of them is a start block any more")
    }






    func test_A2_3_aKindWithAMeasuredRunUpAndNoSpreadKeepsItsBlockWhenItIsSaved() {
        var kind = StartData.kinds(at: now, by: writer).first { $0.name == "Lernblock" }!
        kind.learned.bufferBeforeMin = 10
        XCTAssertEqual(kind.learned.durationSpread, 0,
                       "the premise: only the run-up was measured, so the spread says nothing")

        kind.defaultDurationMin = 45
        let saved = KindDraft.prepared(kind)

        XCTAssertEqual(saved.learned.bufferBeforeMin, 10, "a measured run-up is not thrown away")
        XCTAssertEqual(saved.learned.durationMean, 90, "and the rest of the measurement stands")
        XCTAssertEqual(saved.defaultDurationMin, 45, "the duration the user chose is still stored")
    }


    func test_A2_3_thePreparedNameIsTrimmed() {
        var draft = KindDraft.empty(now: now, by: writer)
        draft.name = "  Lesen  "
        XCTAssertEqual(KindDraft.prepared(draft).name, "Lesen")
    }
}
