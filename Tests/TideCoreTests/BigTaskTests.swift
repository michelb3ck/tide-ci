import XCTest
@testable import TideCore













final class BigTaskTests: XCTestCase {

    private let now = Fx.at("2027-01-04 08:00")


    private func kind(_ n: Int = 2, maxBlockMin: Int = 120) -> Kind {
        var k = Fx.kind(n, name: "Lernblock")
        k.learned.maxBlockMin = maxBlockMin
        return k
    }

    private func bigTask(_ n: Int = 3, minutes: Int) -> TideTask {
        var t = Fx.task(n, title: "Hausarbeit schreiben")
        t.durationMin = minutes
        t.durationIsEstimate = false
        t.note = "Gliederung steht"
        t.subSteps = [SubStep(text: "Quellen sortieren", done: false)]
        return t
    }



    func test_A2_11_aTaskThatFitsIntoOneBlockIsNotSplit() throws {
        let k = kind()
        let t = bigTask(minutes: 120)

        XCTAssertFalse(BigTasks.isBig(t, of: k), "exactly one block long is not too long")
        XCTAssertNil(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]),
                     "a task that is not big gives no group at all")
    }

    func test_A2_11_aTaskWithoutAKindIsNeverSplit() throws {
        let t = bigTask(minutes: 600)

        XCTAssertFalse(BigTasks.isBig(t, of: nil),
                       "with no kind nothing says how long a block of this work may be")
        XCTAssertNil(BigTasks.split(t, of: nil, ids: [Fx.id(100), Fx.id(101)]))
    }

    func test_A2_11_aKindWithoutALearnedBlockLengthIsNeverSplit() throws {

        let k = kind(maxBlockMin: 0)
        let t = bigTask(minutes: 600)

        XCTAssertFalse(BigTasks.isBig(t, of: k), "0 minutes is no block length")
        XCTAssertNil(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))
    }

    func test_A2_11_aBlockOfAGroupIsNotSplitAgain() throws {
        let k = kind()
        var block = bigTask(minutes: 300)
        block.groupId = Fx.id(99)
        block.groupIndex = 2
        block.groupTotal = 4

        XCTAssertNil(BigTasks.split(block, of: k, ids: [Fx.id(100), Fx.id(101)]),
                     "splitting a block of a group would make a group inside a group")
    }



    func test_A2_11_theBlocksAreEvenAndNoneIsLongerThanTheLearnedMaximum() throws {
        let k = kind()                                   
        let t = bigTask(minutes: 300)                    

        let blocks = try XCTUnwrap(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))

        XCTAssertEqual(blocks.count, 3, "five hours in two-hour blocks is three blocks, not two")
        XCTAssertEqual(blocks.map(\.durationMin), [100, 100, 100],
                       "evenly, not 120 + 120 + 60: a stub block at the end is nobody's plan")
        XCTAssertEqual(blocks.map(\.durationMin).reduce(0, +), 300, "no minute is lost")
        for block in blocks {
            XCTAssertLessThanOrEqual(block.durationMin, k.learned.maxBlockMin)
        }
    }

    func test_A2_11_aRemainderGoesToTheFirstBlocks() throws {
        let k = kind()
        let t = bigTask(minutes: 310)

        let blocks = try XCTUnwrap(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))

        XCTAssertEqual(blocks.map(\.durationMin), [104, 103, 103],
                       "310 in three blocks: the minutes that do not divide go to the front")
        XCTAssertEqual(blocks.map(\.durationMin).reduce(0, +), 310)
    }

    func test_A2_11_theBlocksAreOneGroupAndSayWhichOfHowMany() throws {
        let k = kind()
        let t = bigTask(minutes: 300)

        let blocks = try XCTUnwrap(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))

        XCTAssertEqual(blocks.map(\.meta.id), [t.meta.id, Fx.id(100), Fx.id(101)],
                       "the task the user made stays the first block and keeps its id")
        XCTAssertEqual(blocks.compactMap(\.groupId), Array(repeating: t.meta.id, count: 3),
                       "the group is the task that was split: no extra record and no extra id")
        XCTAssertEqual(blocks.compactMap(\.groupId).count, blocks.count, "every block is in the group")
        XCTAssertEqual(blocks.compactMap(\.groupIndex), [1, 2, 3], "'2 von 3' is readable")
        XCTAssertEqual(blocks.compactMap(\.groupTotal), [3, 3, 3])
    }

    func test_A2_11_everyBlockCarriesTheSameWorkAndOnlyTheFirstKeepsTheNote() throws {
        let k = kind()
        var t = bigTask(minutes: 300)
        t.important = true
        let blocks = try XCTUnwrap(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))

        for block in blocks {
            XCTAssertEqual(block.title, t.title)
            XCTAssertEqual(block.kindId, t.kindId)
            XCTAssertEqual(block.areaId, t.areaId)
            XCTAssertEqual(block.deadline, t.deadline, "the whole work is due, so every block is")
            XCTAssertEqual(block.deadlineHard, t.deadlineHard)
            XCTAssertTrue(block.important)
            XCTAssertEqual(block.status, .open, "a block that was planned is planned again")
            XCTAssertFalse(block.durationIsEstimate, "the user said how long the work is")
        }
        XCTAssertEqual(blocks.first?.note, t.note)
        XCTAssertEqual(blocks.first?.subSteps, t.subSteps)
        XCTAssertEqual(blocks.dropFirst().map(\.note), ["", ""],
                       "the note belongs to the work once, not four times")
        XCTAssertTrue(blocks.dropFirst().allSatisfy { $0.subSteps.isEmpty })
    }

    func test_A2_11_aNewBlockIsANewRecordAndNotACopyOfASyncedOne() throws {



        let k = kind()
        var t = bigTask(minutes: 300)
        t.meta.version = 5

        let blocks = try XCTUnwrap(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))

        XCTAssertEqual(blocks.first?.meta, t.meta, "the first block is the task the user made")
        for block in blocks.dropFirst() {
            XCTAssertEqual(block.meta.createdAt, t.meta.createdAt)
            XCTAssertEqual(block.meta.updatedAt, t.meta.updatedAt)
            XCTAssertEqual(block.meta.updatedBy, t.meta.updatedBy)
            XCTAssertEqual(block.meta.version, 0, "nothing has ever synced this block")
            XCTAssertFalse(block.meta.deleted)
        }
    }

    func test_A2_11_aBlockWaitsForTheBlockBeforeIt() throws {
        let k = kind()
        let t = bigTask(minutes: 300)

        let blocks = try XCTUnwrap(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))

        XCTAssertEqual(blocks.map(\.dependsOn), [[], [t.meta.id], [Fx.id(100)]],
                       "chapter 2 writes blocks as 2/4: the second half is not done first")
    }

    func test_A2_11_tooFewIdsSplitNothingAtAll() throws {
        let k = kind()
        let t = bigTask(minutes: 300)

        XCTAssertEqual(BigTasks.blocksNeeded(t, of: k), 3)
        XCTAssertEqual(BigTasks.idsNeeded(t, of: k), 2, "the first block keeps the task's own id")
        XCTAssertNil(BigTasks.split(t, of: k, ids: [Fx.id(100)]),
                     "two of three blocks would be a group that loses an hour and a half")
    }

    func test_A2_11_aSplitGroupIsAConsistentSnapshot() throws {
        let k = kind()
        let t = bigTask(minutes: 300)
        let blocks = try XCTUnwrap(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))
        var snapshot = Fx.snapshot()
        snapshot.kinds = [k]
        snapshot.tasks = blocks
        snapshot.slots = []
        snapshot.events = []

        XCTAssertEqual(snapshot.validate(), [],
                       "the group rules of the data model hold for what the split produced")
    }

    func test_A2_11_workThatIsOverIsNeverSplitIntoOpenWorkAgain() throws {

        let k = kind()
        for status in [TaskStatus.done, .dropped] {
            var t = bigTask(minutes: 300)
            t.status = status
            XCTAssertFalse(BigTasks.isBig(t, of: k), "\(status) work is over")
            XCTAssertNil(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))
        }
        var deleted = bigTask(minutes: 300)
        deleted.meta.deleted = true
        XCTAssertFalse(BigTasks.isBig(deleted, of: k), "a tombstone is no work either")
        XCTAssertNil(BigTasks.split(deleted, of: k, ids: [Fx.id(100), Fx.id(101)]))
    }

    func test_A2_11_whateverWaitedForTheWholeTaskWaitsForItsLastBlock() throws {



        let k = kind()
        let t = bigTask(minutes: 300)
        var waiting = Fx.task(110, title: "Abgabe hochladen")
        waiting.dependsOn = [t.meta.id]
        var other = Fx.task(111, title: "nichts damit zu tun")
        other.dependsOn = []
        let blocks = try XCTUnwrap(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))
        var snapshot = Fx.snapshot()
        snapshot.kinds = [k]
        snapshot.tasks = [t, waiting, other]
        snapshot.slots = []
        snapshot.events = []

        let updates = BigTasks.successorUpdates(for: blocks, in: snapshot)

        XCTAssertEqual(updates.map(\.meta.id), [waiting.meta.id],
                       "only what really waited for this task is touched")
        XCTAssertEqual(updates.first?.dependsOn, [Fx.id(101)],
                       "it waits for the last block, not for the first hundred minutes")
        XCTAssertTrue(BigTasks.successorUpdates(for: blocks, in: snapshot)
                        .allSatisfy { !$0.dependsOn.contains(t.meta.id) },
                      "and no longer for the id the first block kept")
    }



    func test_A2_11_whatIsLeftOfAGroupIsWhatWasNotDone() throws {
        let k = kind()
        let t = bigTask(minutes: 300)
        var blocks = try XCTUnwrap(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))
        blocks[0].status = .done
        blocks[1].status = .open                       
        blocks[2].status = .planned
        var snapshot = Fx.snapshot()
        snapshot.kinds = [k]
        snapshot.tasks = blocks
        snapshot.slots = []
        snapshot.events = []

        XCTAssertEqual(BigTasks.openBlocks(groupId: t.meta.id, in: snapshot).compactMap(\.groupIndex),
                       [2, 3], "the hours that are left, in the order the group reads")
        XCTAssertEqual(BigTasks.remainingMinutes(groupId: t.meta.id, in: snapshot), 200,
                       "an undone block is still to come, so its time is planned again")
    }

    func test_A2_11_aDroppedBlockAndATombstoneAreNoWorkAtAll() throws {
        let k = kind()
        let t = bigTask(minutes: 300)
        var blocks = try XCTUnwrap(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))
        blocks[1].status = .dropped
        blocks[2].meta.deleted = true
        var snapshot = Fx.snapshot()
        snapshot.kinds = [k]
        snapshot.tasks = blocks
        snapshot.slots = []
        snapshot.events = []

        XCTAssertEqual(BigTasks.openBlocks(groupId: t.meta.id, in: snapshot).compactMap(\.groupIndex),
                       [1], "only the first block is still work")
        XCTAssertEqual(BigTasks.remainingMinutes(groupId: t.meta.id, in: snapshot), 100)
        XCTAssertEqual(BigTasks.remainingMinutes(groupId: Fx.id(98), in: snapshot), 0,
                       "a group the snapshot does not hold owes no minutes")
    }



    func test_A2_11_aTaskThatWasNeverSplitRePointsNothing() throws {





        let k = kind()
        let t = bigTask(minutes: 100)
        var waiting = Fx.task(110, title: "Abgabe hochladen")
        waiting.dependsOn = [t.meta.id]
        var snapshot = Fx.snapshot()
        snapshot.kinds = [k]
        snapshot.tasks = [t, waiting]
        snapshot.slots = []
        snapshot.events = []

        XCTAssertFalse(BigTasks.isBig(t, of: k), "the premise: this task is one block of work")
        XCTAssertEqual(BigTasks.successorUpdates(for: [t], in: snapshot).map(\.meta.id), [],
                       "one block is no split, so nothing waits for anything new")
    }

    func test_A2_11_aTombstonedSuccessorIsNotRePointedAtTheLastBlock() throws {



        let k = kind()
        let t = bigTask(minutes: 300)
        var deletedBefore = Fx.task(109, title: "alte Abgabe")
        deletedBefore.dependsOn = [t.meta.id]
        deletedBefore.meta.deleted = true
        var waiting = Fx.task(110, title: "Abgabe hochladen")
        waiting.dependsOn = [t.meta.id]
        var deletedAfter = Fx.task(111, title: "verworfene Abgabe")
        deletedAfter.dependsOn = [t.meta.id]
        deletedAfter.meta.deleted = true
        let blocks = try XCTUnwrap(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))
        var snapshot = Fx.snapshot()
        snapshot.kinds = [k]
        snapshot.tasks = [t, deletedBefore, waiting, deletedAfter]
        snapshot.slots = []
        snapshot.events = []

        let updates = BigTasks.successorUpdates(for: blocks, in: snapshot)

        XCTAssertEqual(updates.map(\.meta.id), [waiting.meta.id],
                       "only the task that is still there is re-pointed")
        XCTAssertEqual(updates.count, 1, "and it is re-pointed once")
    }

    func test_A2_11_onlyTheFirstBlockKeepsThePinnedStart() throws {



        let k = kind()
        var t = bigTask(minutes: 300)
        t.pinnedStart = Fx.at("2027-01-05 09:00")

        let blocks = try XCTUnwrap(BigTasks.split(t, of: k, ids: [Fx.id(100), Fx.id(101)]))

        XCTAssertEqual(blocks.first?.pinnedStart, t.pinnedStart,
                       "the first block is the task the user pinned")
        XCTAssertEqual(blocks.dropFirst().map(\.pinnedStart), [nil, nil],
                       "a later block has no start of its own yet")
    }

    func test_A2_11_twoBlocksWithTheSamePositionReadInTheOrderOfTheirIds() throws {





        let k = kind()
        let t = bigTask(minutes: 300)
        var high = Fx.task(101, title: "zweite Haelfte")
        high.groupId = t.meta.id
        high.groupIndex = 2
        high.groupTotal = 3
        var low = Fx.task(100, title: "erste Haelfte")
        low.groupId = t.meta.id
        low.groupIndex = 2
        low.groupTotal = 3
        var snapshot = Fx.snapshot()
        snapshot.kinds = [k]
        snapshot.slots = []
        snapshot.events = []

        XCTAssertLessThan(Fx.id(100).uuidString, Fx.id(101).uuidString, "the premise of the order")
        for tasks in [[high, low], [low, high]] {
            snapshot.tasks = tasks
            XCTAssertEqual(BigTasks.openBlocks(groupId: t.meta.id, in: snapshot).map(\.meta.id),
                           [Fx.id(100), Fx.id(101)],
                           "same position, so the smaller id reads first -- in either input order")
        }

        var noIndexHigh = high
        noIndexHigh.groupIndex = nil
        var noIndexLow = low
        noIndexLow.groupIndex = nil
        for tasks in [[noIndexHigh, noIndexLow], [noIndexLow, noIndexHigh]] {
            snapshot.tasks = tasks
            XCTAssertEqual(BigTasks.openBlocks(groupId: t.meta.id, in: snapshot).map(\.meta.id),
                           [Fx.id(100), Fx.id(101)],
                           "two blocks that say no position at all are the same tie")
        }
    }
}
