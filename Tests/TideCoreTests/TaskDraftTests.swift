import XCTest
@testable import TideCore








final class TaskDraftTests: XCTestCase {



    private func unmeasuredKind(_ n: Int = 2, name: String = "Besorgung", minutes: Int = 45) -> Kind {
        var k = Fx.kind(n, name: name)
        k.defaultDurationMin = minutes
        k.learned = .start(forDurationMin: minutes)
        return k
    }

    private let now = Fx.at("2027-01-02 09:00")
    private let writer = Writer.device("test-device")



    func test_A2_3_aTaskOfAKindStartsWithThatKindsEstimateAndIsMarkedAsOne() {
        let kind = unmeasuredKind()
        let task = TaskDraft.empty(id: Fx.id(10), of: kind, now: now, by: writer)

        XCTAssertEqual(task.durationMin, 45, "the estimate of the kind, not the 30 of no kind")
        XCTAssertTrue(task.durationIsEstimate, "nobody said how long it takes, so it is an estimate")
        XCTAssertEqual(task.kindId, kind.meta.id)
        XCTAssertEqual(task.areaId, kind.defaultAreaId, "a new task starts in its kind's area")
    }

    func test_A2_3_theEstimateIsTheLearnedMeanAndNotTheDefaultDuration() {


        let kind = Fx.kind()                       
        XCTAssertFalse(kind.learned.isUnmeasured, "the fixture is a measured kind")

        let task = TaskDraft.empty(id: Fx.id(11), of: kind, now: now, by: writer)

        XCTAssertEqual(task.durationMin, 95, "the estimate is what was learned, not what is set")
        XCTAssertTrue(task.durationIsEstimate)
    }

    func test_A2_3_aTaskOfNoKindStartsWithTheGeneralDurationAndIsStillAnEstimate() {
        let task = TaskDraft.empty(id: Fx.id(12), of: nil, now: now, by: writer)

        XCTAssertEqual(task.durationMin, TaskDraft.startDurationMin)
        XCTAssertEqual(TaskDraft.startDurationMin, 30)
        XCTAssertTrue(task.durationIsEstimate, "there is nothing to estimate from, so it is a guess")
        XCTAssertNil(task.kindId)
        XCTAssertNil(task.areaId)


        XCTAssertTrue(task.validationProblems().isEmpty, "a duration of 0 would not be storable")
    }

    func test_aKindWithANonsenseEstimateDoesNotMakeAnUnstorableTask() {

        var kind = unmeasuredKind()
        kind.learned.durationMean = 0

        let task = TaskDraft.empty(id: Fx.id(13), of: kind, now: now, by: writer)

        XCTAssertEqual(task.durationMin, TaskDraft.startDurationMin,
                       "0 minutes is no estimate: fall back to the general duration")
        XCTAssertTrue(task.validationProblems().isEmpty, "the duration is a storable one")
    }



    func test_A2_3_aTypedDurationIsUsedAsGivenAndIsNoEstimateAnyMore() {
        let kind = unmeasuredKind()
        let task = TaskDraft.empty(id: Fx.id(14), of: kind, now: now, by: writer)

        let out = TaskDraft.correct(task, to: 20, of: kind)

        XCTAssertEqual(out.task.durationMin, 20)
        XCTAssertFalse(out.task.durationIsEstimate, "the user said it, so it is not estimated")
    }



    func test_A2_3_correctingAnEstimateChangesWhatTheNextTaskOfThatKindStartsWith() throws {
        let kind = unmeasuredKind()                                  
        let first = TaskDraft.empty(id: Fx.id(15), of: kind, now: now, by: writer)

        let out = TaskDraft.correct(first, to: 20, of: kind)

        let taught = try XCTUnwrap(out.kind, "a corrected estimate has to teach its kind")
        XCTAssertEqual(taught.learned.durationMean, 20, "the next estimate of that kind")
        XCTAssertEqual(taught.defaultDurationMin, 20,
                       "and the default duration with it, or KindDraft.prepared would undo this")
        XCTAssertTrue(taught.learned.isUnmeasured,
                      "a correction is not a measurement: phase 2 still has nothing")
        XCTAssertEqual(taught.meta.id, kind.meta.id, "the same record, not a new one")


        let second = TaskDraft.empty(id: Fx.id(16), of: taught, now: now, by: writer)
        XCTAssertEqual(second.durationMin, 20)
        XCTAssertTrue(second.durationIsEstimate)
    }

    func test_A2_3_whatKindDraftPreparedDoesCannotUndoACorrection() throws {
        let kind = unmeasuredKind()
        let task = TaskDraft.empty(id: Fx.id(17), of: kind, now: now, by: writer)
        let taught = try XCTUnwrap(TaskDraft.correct(task, to: 20, of: kind).kind)


        let saved = KindDraft.prepared(taught)

        XCTAssertEqual(saved.learned.durationMean, 20, "saving the kind must not reset the estimate")
        XCTAssertEqual(saved.defaultDurationMin, 20)
    }

    func test_A2_3_correctingADurationThatWasNoEstimateTeachesNothing() {
        let kind = unmeasuredKind()
        var task = TaskDraft.empty(id: Fx.id(18), of: kind, now: now, by: writer)
        task = TaskDraft.correct(task, to: 20, of: kind).task        

        let again = TaskDraft.correct(task, to: 25, of: kind)        

        XCTAssertEqual(again.task.durationMin, 25)
        XCTAssertNil(again.kind,
                     "nothing was estimated, so nothing was wrong: this errand is not every errand")
    }

    func test_A2_3_aCorrectionLeavesAMeasuredKindAlone() {
        let kind = Fx.kind()                                         
        let task = TaskDraft.empty(id: Fx.id(19), of: kind, now: now, by: writer)

        let out = TaskDraft.correct(task, to: 20, of: kind)

        XCTAssertEqual(out.task.durationMin, 20, "the task itself always takes the new value")
        XCTAssertNil(out.kind, "what a correction does to a real measurement is phase 2's question")
    }

    func test_A2_3_aCorrectionToTheValueTheKindAlreadyHasTeachesNothing() {
        let kind = unmeasuredKind()                                  
        let task = TaskDraft.empty(id: Fx.id(20), of: kind, now: now, by: writer)

        let out = TaskDraft.correct(task, to: 45, of: kind)

        XCTAssertFalse(out.task.durationIsEstimate, "the user confirmed it, so it is his value now")
        XCTAssertNil(out.kind, "nothing to write: the kind already says 45")
    }

    func test_A2_3_aCorrectionOnATaskOfNoKindTeachesNothingAndDoesNotCrash() {
        let task = TaskDraft.empty(id: Fx.id(21), of: nil, now: now, by: writer)

        let out = TaskDraft.correct(task, to: 20, of: nil)

        XCTAssertEqual(out.task.durationMin, 20)
        XCTAssertNil(out.kind, "there is no kind to teach")
    }

    func test_aCorrectionToZeroOrLessIsNotTaken() {
        let kind = unmeasuredKind()
        let task = TaskDraft.empty(id: Fx.id(22), of: kind, now: now, by: writer)

        let out = TaskDraft.correct(task, to: 0, of: kind)

        XCTAssertEqual(out.task.durationMin, 45, "a task with 0 minutes is not storable at all")
        XCTAssertTrue(out.task.durationIsEstimate, "and nothing the user said was taken")
        XCTAssertNil(out.kind)
    }



    func test_changingTheKindMovesAnEstimateAndTheAreaWithIt() {
        let first = unmeasuredKind(2, name: "Besorgung", minutes: 45)
        var second = unmeasuredKind(5, name: "Lernblock", minutes: 90)
        second.defaultAreaId = Fx.id(7)
        let task = TaskDraft.empty(id: Fx.id(23), of: first, now: now, by: writer)

        let out = TaskDraft.withKind(second, task, previous: first)

        XCTAssertEqual(out.kindId, second.meta.id)
        XCTAssertEqual(out.durationMin, 90, "the estimate follows the new kind")
        XCTAssertTrue(out.durationIsEstimate)
        XCTAssertEqual(out.areaId, Fx.id(7), "and so does the area, because the user chose neither")
    }

    func test_changingTheKindKeepsADurationAndAnAreaTheUserChoseHimself() {
        let first = unmeasuredKind(2, name: "Besorgung", minutes: 45)
        var second = unmeasuredKind(5, name: "Lernblock", minutes: 90)
        second.defaultAreaId = Fx.id(7)
        var task = TaskDraft.empty(id: Fx.id(24), of: first, now: now, by: writer)
        task = TaskDraft.correct(task, to: 20, of: first).task       
        task.areaId = Fx.id(8)                                       

        let out = TaskDraft.withKind(second, task, previous: first)

        XCTAssertEqual(out.durationMin, 20, "he typed it, so a new kind does not overwrite it")
        XCTAssertFalse(out.durationIsEstimate)
        XCTAssertEqual(out.areaId, Fx.id(8), "and the area he picked stays his")
    }

    func test_takingTheKindAwayLeavesAStorableTask() {
        let kind = unmeasuredKind()
        let task = TaskDraft.empty(id: Fx.id(25), of: kind, now: now, by: writer)

        let out = TaskDraft.withKind(nil, task, previous: kind)

        XCTAssertNil(out.kindId)
        XCTAssertEqual(out.durationMin, TaskDraft.startDurationMin)
        XCTAssertTrue(out.durationIsEstimate)
        XCTAssertTrue(out.validationProblems().isEmpty, "the duration is a storable one")
    }



    func test_preparedTrimsTheTitleAndAnEmptyTitleIsNotStorable() {
        var task = TaskDraft.empty(id: Fx.id(26), of: nil, now: now, by: writer)
        task.title = "  Milch kaufen  "

        let out = TaskDraft.prepared(task)

        XCTAssertEqual(out.title, "Milch kaufen")

        var blank = task
        blank.title = "   "
        XCTAssertFalse(TaskDraft.problems(TaskDraft.prepared(blank)).isEmpty,
                       "a task without a title is not a task")
        XCTAssertTrue(TaskDraft.problems(out).isEmpty,
                      "and a trimmed, non-empty title with a duration above 0 is storable")
    }






    func test_aTaskWithNoTitleAtAllIsNotStorable() {
        var task = TaskDraft.empty(id: Fx.id(28), of: nil, now: now, by: writer)

        XCTAssertFalse(TaskDraft.problems(task).isEmpty, "a task without a title is not a task")
        XCTAssertTrue(task.validationProblems().isEmpty,
                      "and the data model itself says nothing about titles (decision 16)")

        task.title = "Milch kaufen"
        task.title = ""                                      
        XCTAssertFalse(TaskDraft.problems(TaskDraft.prepared(task)).isEmpty)
    }




    func test_preparedTrimsEverythingAroundTheTitle() {
        var task = TaskDraft.empty(id: Fx.id(29), of: nil, now: now, by: writer)

        task.title = "   "
        XCTAssertEqual(TaskDraft.prepared(task).title, "", "spaces are not a title")

        task.title = "\n \t"
        XCTAssertEqual(TaskDraft.prepared(task).title, "", "nor are line breaks")
        XCTAssertFalse(TaskDraft.problems(TaskDraft.prepared(task)).isEmpty)

        task.title = "  Milch kaufen\n"
        XCTAssertEqual(TaskDraft.prepared(task).title, "Milch kaufen",
                       "a line break at the end is not part of the name")
    }







    func test_A2_3_confirmingAnOldEstimateDoesNotTeachTheKindBackwards() throws {
        let kind = unmeasuredKind()                                  
        let older = TaskDraft.empty(id: Fx.id(30), of: kind, now: now, by: writer)
        let other = TaskDraft.empty(id: Fx.id(31), of: kind, now: now, by: writer)
        let taught = try XCTUnwrap(TaskDraft.correct(other, to: 20, of: kind).kind)

        let out = TaskDraft.correct(older, to: older.durationMin, of: taught)

        XCTAssertEqual(out.task.durationMin, 45, "the task takes what the user confirmed")
        XCTAssertFalse(out.task.durationIsEstimate)
        XCTAssertNil(out.kind, "he changed nothing on this task, so the kind learns nothing")
        XCTAssertEqual(taught.learned.durationMean, 20, "and the correction of the other task stands")
    }






    func test_A2_3_aCorrectionTeachesOnlyTheTasksOwnKind() {
        let own = unmeasuredKind(2, name: "Lernblock", minutes: 90)
        let other = unmeasuredKind(5, name: "Besorgung", minutes: 45)
        let task = TaskDraft.empty(id: Fx.id(32), of: own, now: now, by: writer)

        let out = TaskDraft.correct(task, to: 120, of: other)

        XCTAssertEqual(out.task.durationMin, 120, "the task itself always takes the new value")
        XCTAssertNil(out.kind, "the errands must not learn what a study block takes")
    }













    func test_A2_3_typingTheNumberTheKindAlreadySaysWritesNoKindRecord() throws {
        let kind = unmeasuredKind()                                  
        let older = TaskDraft.empty(id: Fx.id(33), of: kind, now: now, by: writer)
        let other = TaskDraft.empty(id: Fx.id(34), of: kind, now: now, by: writer)
        let taught = try XCTUnwrap(TaskDraft.correct(other, to: 20, of: kind).kind)
        XCTAssertEqual(taught.learned.durationMean, 20, "the premise: the kind now says 20")
        XCTAssertEqual(older.durationMin, 45, "and this task still shows the 45 it was made with")

        let out = TaskDraft.correct(older, to: 20, of: taught)

        XCTAssertEqual(out.task.durationMin, 20, "the task takes the value he typed")
        XCTAssertFalse(out.task.durationIsEstimate)
        XCTAssertNil(out.kind, "the kind already says 20: there is nothing to save")
    }







    func test_choosingAKindWithANonsenseEstimateDoesNotMakeAnUnstorableTask() {
        let first = unmeasuredKind(2, name: "Besorgung", minutes: 45)
        var broken = unmeasuredKind(5, name: "Lernblock", minutes: 90)
        broken.learned.durationMean = 0
        let task = TaskDraft.empty(id: Fx.id(35), of: first, now: now, by: writer)
        XCTAssertTrue(task.durationIsEstimate, "the premise: the duration still follows the kind")

        let out = TaskDraft.withKind(broken, task, previous: first)

        XCTAssertEqual(out.durationMin, TaskDraft.startDurationMin,
                       "0 minutes is no estimate: fall back to the general duration")
        XCTAssertTrue(out.durationIsEstimate)
        XCTAssertTrue(out.validationProblems().isEmpty, "the duration is a storable one")
    }







    func test_changingTheKindGivesATaskWithNoAreaTheNewKindsArea() {
        let first = unmeasuredKind(2, name: "Besorgung", minutes: 45)
        var second = unmeasuredKind(5, name: "Lernblock", minutes: 90)
        second.defaultAreaId = Fx.id(7)
        var task = TaskDraft.empty(id: Fx.id(36), of: first, now: now, by: writer)
        task.areaId = nil                                            
        XCTAssertNotNil(first.defaultAreaId,
                        "the premise: the old kind HAS an area, so the second half answers false")

        let out = TaskDraft.withKind(second, task, previous: first)

        XCTAssertEqual(out.areaId, Fx.id(7), "an empty area is not a choice: it follows the kind")
    }

    func test_aNewTaskIsOpenAndMadeInTheApp() {
        let task = TaskDraft.empty(id: Fx.id(27), of: nil, now: now, by: writer)

        XCTAssertEqual(task.status, .open, "an inbox item is what a sentence makes (package 1.9)")
        XCTAssertEqual(task.createdVia, .app)
        XCTAssertNil(task.deadline)
        XCTAssertFalse(task.deadlineHard)
        XCTAssertNil(task.pinnedStart, "pinning is not in this package")
        XCTAssertTrue(task.subSteps.isEmpty)
        XCTAssertEqual(task.meta.id, Fx.id(27))
    }
}
