import XCTest
@testable import TideCore




final class PlanOrderTests: XCTestCase {




    private func task(_ n: Int, deadline: String? = nil, hard: Bool = false, important: Bool = false,
                      dependsOn: [UUID] = [], status: TaskStatus = .open, deleted: Bool = false) -> TideTask {
        var t = Fx.task(n)
        var meta = Fx.meta(n)
        meta.deleted = deleted
        t.meta = meta
        t.deadline = deadline.map(Fx.at)
        t.deadlineHard = hard
        t.important = important
        t.dependsOn = dependsOn
        t.status = status
        return t
    }

    private func slot(_ n: Int, task: Int, _ state: SlotState = .moved, deleted: Bool = false) -> Slot {
        var meta = Fx.meta(n)
        meta.deleted = deleted
        return Slot(meta: meta, taskId: Fx.id(task), start: Fx.at("2027-03-10 09:00"),
                    end: Fx.at("2027-03-10 10:00"), ekEventId: nil, state: state, movedBy: .nutzer)
    }

    private func snap(_ tasks: [TideTask], slots: [Slot] = []) -> Snapshot {
        Snapshot(timeZoneId: "Europe/Berlin", dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                 areas: [Fx.area()], kinds: [Fx.kind()], tasks: tasks, slots: slots, events: [],
                 repeatRules: [], rules: [], autonomy: [])
    }

    private func order(_ s: Snapshot) -> [UUID] { PlanOrder.order(s).tasks.map(\.meta.id) }




    func test_A2_10_hardDeadlineBeatsACloserSoftDeadline() {
        let s = snap([task(10, deadline: "2027-03-20 18:00", hard: false),
                      task(11, deadline: "2027-03-31 18:00", hard: true)])
        XCTAssertEqual(order(s), [Fx.id(11), Fx.id(10)])
    }


    func test_A2_10_closestDeadlineFirstAmongTasksOfTheSameHardness() {
        let hard = snap([task(10, deadline: "2027-03-31 18:00", hard: true),
                         task(11, deadline: "2027-03-25 18:00", hard: true)])
        XCTAssertEqual(order(hard), [Fx.id(11), Fx.id(10)])
        let soft = snap([task(12, deadline: "2027-03-30 18:00"),
                         task(13, deadline: "2027-03-22 18:00")])
        XCTAssertEqual(order(soft), [Fx.id(13), Fx.id(12)])
    }


    func test_A2_10_aTaskWithoutADeadlineComesLast() {
        let s = snap([task(10), task(11, deadline: "2027-06-30 18:00")])
        XCTAssertEqual(order(s), [Fx.id(11), Fx.id(10)])
    }






    func test_A2_10_theHardFlagWithoutADeadlineIsIgnored() {
        let hardNoDeadline = task(10, deadline: nil, hard: true)
        let softWithDeadline = task(11, deadline: "2027-06-30 18:00", hard: false)
        XCTAssertEqual(order(snap([hardNoDeadline, softWithDeadline])), [Fx.id(11), Fx.id(10)])
        XCTAssertEqual(order(snap([softWithDeadline, hardNoDeadline])), [Fx.id(11), Fx.id(10)])
    }


    func test_A2_10_movedMostOftenDecidesWhenTheDeadlinesAreEqual() {
        let s = snap([task(10, deadline: "2027-03-31 18:00", hard: true),
                      task(11, deadline: "2027-03-31 18:00", hard: true)],
                     slots: [slot(50, task: 11), slot(51, task: 11),
                             slot(52, task: 10)])
        XCTAssertEqual(order(s), [Fx.id(11), Fx.id(10)])
    }


    func test_A2_10_onlyUndeletedMovedSlotsCountAsAMove() {
        let s = snap([task(10, deadline: "2027-03-31 18:00", hard: true),
                      task(11, deadline: "2027-03-31 18:00", hard: true)],
                     slots: [slot(50, task: 10),
                             slot(51, task: 11), slot(52, task: 11, .moved, deleted: true),
                             slot(53, task: 11, .planned), slot(54, task: 11, .missed),
                             slot(55, task: 11, .done), slot(56, task: 11, .running)])

        XCTAssertEqual(order(s), [Fx.id(10), Fx.id(11)])
    }


    func test_A2_10_importantOverridesEverything() {
        let s = snap([task(10, deadline: "2027-03-20 18:00", hard: true),
                      task(11, important: true)])
        XCTAssertEqual(order(s), [Fx.id(11), Fx.id(10)])
    }


    func test_A2_10_importantTasksAreOrderedByTheSameRuleAmongThemselves() {
        let s = snap([task(10, deadline: "2027-03-31 18:00", hard: false, important: true),
                      task(11, deadline: "2027-04-30 18:00", hard: true, important: true),
                      task(12, deadline: "2027-03-01 18:00", hard: true)])
        XCTAssertEqual(order(s), [Fx.id(11), Fx.id(10), Fx.id(12)])
    }


    func test_A2_10_tiesAreBrokenByIdSoTheOrderIsDeterministic() {
        let a = task(10, deadline: "2027-03-31 18:00", hard: true)
        let b = task(11, deadline: "2027-03-31 18:00", hard: true)
        XCTAssertEqual(order(snap([b, a])), [Fx.id(10), Fx.id(11)])
        XCTAssertEqual(order(snap([a, b])), [Fx.id(10), Fx.id(11)])
    }





    func test_A2_10_fiveFreeTasksKeepThePriorityOrderExactly() {
        let s = snap([task(10, deadline: "2027-05-01 18:00"), task(11, deadline: "2027-01-01 18:00"),
                      task(12, deadline: "2027-02-01 18:00"), task(13, deadline: "2027-03-01 18:00"),
                      task(14, deadline: "2027-04-01 18:00")])
        XCTAssertEqual(order(s), [Fx.id(11), Fx.id(12), Fx.id(13), Fx.id(14), Fx.id(10)])
    }


    func test_A2_10_onlyOpenAndPlannedTasksAreOrdered() {
        let s = snap([task(10, status: .open), task(11, status: .planned), task(12, status: .inbox),
                      task(13, status: .done), task(14, status: .dropped),
                      task(15, status: .open, deleted: true)])
        XCTAssertEqual(order(s), [Fx.id(10), Fx.id(11)])
    }

    func test_A2_10_anEmptySnapshotGivesAnEmptyOrder() {
        let s = snap([])
        XCTAssertEqual(order(s), [])
        XCTAssertEqual(PlanOrder.order(s).ignoredDependencies, [])
    }


    func test_A2_10_comesFirstIsThePriorityRuleWithoutDependencies() {
        let waiting = task(10, deadline: "2027-03-20 18:00", hard: true, dependsOn: [Fx.id(11)])
        let blocker = task(11)
        let s = snap([waiting, blocker])
        XCTAssertTrue(PlanOrder.comesFirst(waiting, blocker, in: s))
        XCTAssertFalse(PlanOrder.comesFirst(blocker, waiting, in: s))
        XCTAssertFalse(PlanOrder.comesFirst(waiting, waiting, in: s))

        XCTAssertEqual(order(s), [Fx.id(11), Fx.id(10)])
    }






    func test_A2_10_theSnapshotOverloadCountsTheSameMovesAsTheOrder() {
        let a = task(10, deadline: "2027-03-31 18:00", hard: true)
        let b = task(11, deadline: "2027-03-31 18:00", hard: true)



        let s = snap([a, b], slots: [slot(50, task: 10),
                                     slot(51, task: 11, .moved, deleted: true),
                                     slot(56, task: 11, .moved, deleted: true),
                                     slot(52, task: 11, .planned), slot(53, task: 11, .missed),
                                     slot(54, task: 11, .done), slot(55, task: 11, .running)])
        XCTAssertTrue(PlanOrder.comesFirst(a, b, in: s))
        XCTAssertFalse(PlanOrder.comesFirst(b, a, in: s))
        XCTAssertEqual(order(s), [Fx.id(10), Fx.id(11)])

        let foreign = snap([a, b], slots: [slot(50, task: 11)])
        XCTAssertFalse(PlanOrder.comesFirst(a, b, in: foreign))
        XCTAssertTrue(PlanOrder.comesFirst(b, a, in: foreign))
    }



    func test_A2_14_aTaskComesAfterTheTaskItDependsOn() {
        let s = snap([task(10, deadline: "2027-03-20 18:00", hard: true, dependsOn: [Fx.id(11)]),
                      task(11)])
        XCTAssertEqual(order(s), [Fx.id(11), Fx.id(10)])
        XCTAssertEqual(PlanOrder.order(s).ignoredDependencies, [])
    }


    func test_A2_14_freeTasksKeepThePriorityOrder() {
        let s = snap([task(10, important: true, dependsOn: [Fx.id(11)]),
                      task(11),
                      task(12, deadline: "2027-03-31 18:00", hard: true)])
        XCTAssertEqual(order(s), [Fx.id(12), Fx.id(11), Fx.id(10)])
    }


    func test_A2_14_aChainIsOrderedFromItsEnd() {
        let s = snap([task(10, deadline: "2027-03-20 18:00", hard: true, dependsOn: [Fx.id(11)]),
                      task(11, deadline: "2027-03-25 18:00", hard: true, dependsOn: [Fx.id(12)]),
                      task(12)])
        XCTAssertEqual(order(s), [Fx.id(12), Fx.id(11), Fx.id(10)])
    }



    func test_A2_14_dependenciesOutsideThePlannableSetAreIgnored() {
        let unknown = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        let s = snap([task(10, dependsOn: [Fx.id(13), unknown, Fx.id(11), Fx.id(11)]),
                      task(11, deadline: "2027-03-31 18:00", hard: true),
                      task(13, status: .done)])
        XCTAssertEqual(order(s), [Fx.id(11), Fx.id(10)])
        XCTAssertEqual(PlanOrder.order(s).ignoredDependencies, [])
    }



    func test_A2_14_aCycleIsBrokenByIgnoringTheEdgesThatCloseIt() {
        let s = snap([task(10, dependsOn: [Fx.id(11)]),
                      task(11, deadline: "2027-03-31 18:00", hard: true, dependsOn: [Fx.id(10)]),
                      task(12, deadline: "2027-03-01 18:00", hard: true)])
        let result = PlanOrder.order(s)
        XCTAssertEqual(result.tasks.map(\.meta.id), [Fx.id(12), Fx.id(11), Fx.id(10)])
        XCTAssertEqual(result.ignoredDependencies, [DependencyEdge(task: Fx.id(11), dependsOn: Fx.id(10))])
    }

    func test_A2_14_aTaskThatDependsOnItselfIsStillPlaced() {
        let s = snap([task(10, dependsOn: [Fx.id(10)])])
        let result = PlanOrder.order(s)
        XCTAssertEqual(result.tasks.map(\.meta.id), [Fx.id(10)])
        XCTAssertEqual(result.ignoredDependencies, [DependencyEdge(task: Fx.id(10), dependsOn: Fx.id(10))])
    }






    func test_A2_14_aDuplicatedDependencyIsReportedOnlyOnce() {
        let itself = snap([task(10, dependsOn: [Fx.id(10), Fx.id(10)])])
        XCTAssertEqual(PlanOrder.order(itself).ignoredDependencies,
                       [DependencyEdge(task: Fx.id(10), dependsOn: Fx.id(10))])
        let pair = snap([task(10, important: true, dependsOn: [Fx.id(11), Fx.id(11)]),
                         task(11, dependsOn: [Fx.id(10)])])
        let result = PlanOrder.order(pair)
        XCTAssertEqual(result.tasks.map(\.meta.id), [Fx.id(10), Fx.id(11)])
        XCTAssertEqual(result.ignoredDependencies,
                       [DependencyEdge(task: Fx.id(10), dependsOn: Fx.id(11))])
    }




    func test_A2_14_theIgnoredEdgesOfOneTaskAreReportedInIdOrder() {
        let listed = snap([task(10, important: true, dependsOn: [Fx.id(12), Fx.id(11)]),
                           task(11, dependsOn: [Fx.id(10)]),
                           task(12, dependsOn: [Fx.id(10)])])
        let result = PlanOrder.order(listed)
        XCTAssertEqual(result.tasks.map(\.meta.id), [Fx.id(10), Fx.id(11), Fx.id(12)])
        XCTAssertEqual(result.ignoredDependencies,
                       [DependencyEdge(task: Fx.id(10), dependsOn: Fx.id(11)),
                        DependencyEdge(task: Fx.id(10), dependsOn: Fx.id(12))])
    }



    func test_A2_14_aTaskThatOnlyWaitsOnACycleKeepsItsDependency() {
        let s = snap([task(10, important: true, dependsOn: [Fx.id(11)]),
                      task(11, dependsOn: [Fx.id(12)]),
                      task(12, dependsOn: [Fx.id(11)])])
        let result = PlanOrder.order(s)
        let ids = result.tasks.map(\.meta.id)

        XCTAssertEqual(result.ignoredDependencies, [DependencyEdge(task: Fx.id(11), dependsOn: Fx.id(12))])
        XCTAssertEqual(Set(ids), [Fx.id(10), Fx.id(11), Fx.id(12)])
        let at = { (n: Int) in ids.firstIndex(of: Fx.id(n))! }
        XCTAssertLessThan(at(11), at(10), "task 10 depends on 11 and must come after it")
        XCTAssertLessThan(at(11), at(12), "task 12 depends on 11 and must come after it")
    }





    func test_A2_14_aMetDependencyOfTheBrokenTaskIsNotReportedAsIgnored() {
        let s = snap([task(10), task(11, dependsOn: [Fx.id(10), Fx.id(12)]), task(12, dependsOn: [Fx.id(11)])])
        let result = PlanOrder.order(s)
        let ids = result.tasks.map(\.meta.id)
        XCTAssertEqual(result.ignoredDependencies,
                       [DependencyEdge(task: Fx.id(11), dependsOn: Fx.id(12))],
                       "only the cycle edge is ignored; 11's dependency on the placed 10 was met")
        XCTAssertEqual(ids, [Fx.id(10), Fx.id(11), Fx.id(12)])
    }






    func test_A2_14_theCycleIsBrokenAtItsHighestPriorityMemberNotWhereTheWalkEntersIt() {
        let s = snap([task(10, dependsOn: [Fx.id(12)]), task(11, dependsOn: [Fx.id(12)]),
                      task(12, dependsOn: [Fx.id(11)])])
        let result = PlanOrder.order(s)
        XCTAssertEqual(result.ignoredDependencies,
                       [DependencyEdge(task: Fx.id(11), dependsOn: Fx.id(12))],
                       "11 is the higher priority of the cycle 12-11, so 11 loses its dependency")
        XCTAssertEqual(result.tasks.map(\.meta.id), [Fx.id(11), Fx.id(12), Fx.id(10)])
    }





    func test_A2_14_theCycleThatIsBrokenIsReachedByTheHighestPriorityDependency() {
        let s = snap([task(10, important: true, dependsOn: [Fx.id(11), Fx.id(14)]),
                      task(11, dependsOn: [Fx.id(12)]), task(12, dependsOn: [Fx.id(11)]),
                      task(14, dependsOn: [Fx.id(15)]), task(15, dependsOn: [Fx.id(14)])])
        let result = PlanOrder.order(s)
        XCTAssertEqual(result.tasks.map(\.meta.id),
                       [Fx.id(11), Fx.id(12), Fx.id(14), Fx.id(10), Fx.id(15)])
        XCTAssertEqual(result.ignoredDependencies,
                       [DependencyEdge(task: Fx.id(11), dependsOn: Fx.id(12)),
                        DependencyEdge(task: Fx.id(14), dependsOn: Fx.id(15))])
    }


    func test_A2_14_theOrderIsEveryPlannableTaskExactlyOnce() {
        let s = snap([task(10, dependsOn: [Fx.id(11)]), task(11, dependsOn: [Fx.id(12)]),
                      task(12, dependsOn: [Fx.id(10)]), task(13, status: .done)])
        let ids = PlanOrder.order(s).tasks.map(\.meta.id)
        XCTAssertEqual(Set(ids), [Fx.id(10), Fx.id(11), Fx.id(12)])
        XCTAssertEqual(ids.count, 3)
    }

























    func test_A2_10_theReadyOrderHoldsWhenDependenciesReleaseTasksOutOfIndexOrder() {
        let s = snap([task(16), task(13, dependsOn: [Fx.id(10)]), task(11), task(17),
                      task(15, dependsOn: [Fx.id(11)]), task(10), task(14),
                      task(12, dependsOn: [Fx.id(10)])])
        XCTAssertEqual(order(s), (10...17).map(Fx.id),
                       "two tasks that are both ready were placed out of priority order")
    }


    func test_A2_14_aLongChainIsOrderedAndDoesNotHang() {
        let n = 400
        let tasks = (0..<n).map { i in
            task(100 + i, deadline: "2027-03-31 18:00", hard: true,
                 dependsOn: i + 1 < n ? [Fx.id(100 + i + 1)] : [])
        }
        let s = snap(tasks.reversed())
        XCTAssertEqual(order(s), (0..<n).reversed().map { Fx.id(100 + $0) })
    }
}
