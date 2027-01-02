import XCTest
@testable import TideCore













final class NoticeScheduleTests: XCTestCase {




    private let t0 = Date(timeIntervalSince1970: 1_798_536_000)

    private func slotId(_ n: Int) -> UUID {
        UUID(uuidString: "00000000-0000-0000-0000-" + String(format: "%012d", n))!
    }


    private func taskNotice(_ n: Int, at offsetMin: Int, title: String = "Lernen Analysis",
                            actions: [NoticeAction] = [.start, .later, .done],
                            areaId: UUID? = nil, isReminder: Bool = false) -> Notice {
        Notice(subject: .slotStart(slotId: slotId(n)),
               fireAt: t0.addingTimeInterval(Double(offsetMin) * 60),
               title: title, areaId: areaId, actions: actions, isReminder: isReminder)
    }


    private func eventNotice(_ n: Int, at offsetMin: Int, title: String = "Vorlesung") -> Notice {
        Notice(subject: .eventStart(ekEventId: "ev-\(n)"),
               fireAt: t0.addingTimeInterval(Double(offsetMin) * 60),
               title: title, areaId: nil, actions: [], isReminder: false)
    }

    private func bundle(_ notices: [Notice]) -> NoticeBundle {
        NoticeBundle(fireAt: notices.map(\.fireAt).min() ?? t0, notices: notices)
    }


    private func plan() -> [NoticeBundle] {
        [bundle([eventNotice(1, at: 10)]),
         bundle([taskNotice(2, at: 60), taskNotice(3, at: 62, title: "Protokoll schreiben")]),
         bundle([taskNotice(4, at: 180, isReminder: true)])]
    }



    func test_everyBundleBecomesOneRequestInThePlansOwnOrder() {
        let requests = NoticeSchedule.requests(for: plan())

        XCTAssertEqual(requests.count, 3)
        XCTAssertEqual(requests.map(\.fireAt), plan().map(\.fireAt))
        XCTAssertEqual(requests.map { $0.notices.map(\.subject) }, plan().map { $0.notices.map(\.subject) })
        XCTAssertEqual(Set(requests.map(\.id)).count, 3, "two requests of one plan may not share an identifier")
    }

    func test_aRequestNeedsActionsExactlyWhenOneOfItsNoticesCarriesButtons() {
        let requests = NoticeSchedule.requests(for: [
            bundle([eventNotice(1, at: 10)]),
            bundle([taskNotice(2, at: 60)]),
            bundle([eventNotice(3, at: 120), taskNotice(4, at: 121)])
        ])

        XCTAssertEqual(requests.map(\.needsActions), [false, true, true])
    }

    func test_anEmptyPlanHandsOverNothing() {
        XCTAssertEqual(NoticeSchedule.requests(for: []), [])
    }



    func test_theSameBundleBuiltTwiceGetsTheSameIdentifier() {
        let first = NoticeSchedule.requests(for: plan()).map(\.id)
        let second = NoticeSchedule.requests(for: plan()).map(\.id)

        XCTAssertEqual(first, second)
    }

    func test_anIdentifierCarriesNoneOfTheUsersOwnText() throws {
        let requests = NoticeSchedule.requests(for: [bundle([taskNotice(2, at: 60, title: "Zahnarzt Dr. Meier")])])

        let request = try XCTUnwrap(requests.first)
        XCTAssertFalse(request.id.contains("Zahnarzt"))
        XCTAssertFalse(request.id.contains("Meier"))
    }

    func test_everySingleDifferenceInABundleChangesItsIdentifier() {
        func id(_ notices: [Notice]) -> String {
            NoticeSchedule.requests(for: [bundle(notices)]).first?.id ?? ""
        }
        let base = id([taskNotice(2, at: 60)])

        XCTAssertNotEqual(base, id([taskNotice(2, at: 61)]), "another fire time is another request")
        XCTAssertNotEqual(base, id([taskNotice(3, at: 60)]), "another subject is another request")
        XCTAssertNotEqual(base, id([taskNotice(2, at: 60, title: "Protokoll schreiben")]),
                          "a renamed task would otherwise keep a request whose text is stale")
        XCTAssertNotEqual(base, id([taskNotice(2, at: 60, actions: [.done])]), "other buttons are another request")
        XCTAssertNotEqual(base, id([taskNotice(2, at: 60, areaId: slotId(9))]), "another area is another request")
        XCTAssertNotEqual(base, id([taskNotice(2, at: 60, isReminder: true)]),
                          "the reminder of a notice is not the notice")
        XCTAssertNotEqual(base, id([taskNotice(2, at: 60), taskNotice(3, at: 62)]),
                          "a second notice in the bundle is another request")
        XCTAssertNotEqual(id([taskNotice(2, at: 60), taskNotice(3, at: 62)]),
                          id([taskNotice(3, at: 62), taskNotice(2, at: 60)]),
                          "the order inside a bundle is what the device reads out, so it is part of the request")
    }

    func test_aLaterNoticeOfABundleThatMovesChangesItsIdentifier() {
        func id(_ notices: [Notice]) -> String {
            NoticeSchedule.requests(for: [bundle(notices)]).first?.id ?? ""
        }
        let before = id([taskNotice(2, at: 60), taskNotice(3, at: 62, title: "Protokoll schreiben")])
        let after = id([taskNotice(2, at: 60), taskNotice(3, at: 63, title: "Protokoll schreiben")])

        XCTAssertNotEqual(before, after,
                          "the bundle still fires at 60, but its second notice says another time, "
                          + "so the pending request no longer says the same thing")
    }

    func test_aTitleThatHoldsASeparatorCannotForgeAnotherBundlesIdentifier() {



        let forged = "\t-\t\t-\n1:00000000-0000-0000-0000-000000000003\t"
        let one = NoticeSchedule.requests(for: [bundle([
            taskNotice(2, at: 60, title: forged, actions: [])
        ])])
        let two = NoticeSchedule.requests(for: [bundle([
            taskNotice(2, at: 60, title: "", actions: []),
            taskNotice(3, at: 60, title: "", actions: [])
        ])])

        XCTAssertNotEqual(one.first?.id, two.first?.id,
                          "two bundles that say different things may not share an identifier")
    }



    func test_aPlanThatHasNotChangedSchedulesAndCancelsNothing() {
        let pending = NoticeSchedule.requests(for: plan()).map(\.id)

        let diff = NoticeSchedule.reconcile(planned: plan(), pending: pending)

        XCTAssertEqual(diff.toSchedule, [])
        XCTAssertEqual(diff.toCancel, [])
        XCTAssertEqual(diff.unchanged, pending)
    }

    func test_nothingPendingMeansTheWholePlanIsScheduled() {
        let diff = NoticeSchedule.reconcile(planned: plan(), pending: [])

        XCTAssertEqual(diff.toSchedule, NoticeSchedule.requests(for: plan()))
        XCTAssertEqual(diff.toCancel, [])
        XCTAssertEqual(diff.unchanged, [])
    }

    func test_aNoticeThatLeavesThePlanIsCancelledAndTheRestIsLeftAlone() {
        let before = NoticeSchedule.requests(for: plan())
        let after = Array(plan().dropLast())

        let diff = NoticeSchedule.reconcile(planned: after, pending: before.map(\.id))

        XCTAssertEqual(diff.toCancel, [before[2].id])
        XCTAssertEqual(diff.toSchedule, [])
        XCTAssertEqual(diff.unchanged, [before[0].id, before[1].id])
    }

    func test_aRenamedTaskCancelsTheStaleRequestAndSchedulesTheNewOne() {
        let before = NoticeSchedule.requests(for: [bundle([taskNotice(2, at: 60)])])
        let after = [bundle([taskNotice(2, at: 60, title: "Protokoll schreiben")])]

        let diff = NoticeSchedule.reconcile(planned: after, pending: before.map(\.id))

        XCTAssertEqual(diff.toCancel, [before[0].id])
        XCTAssertEqual(diff.toSchedule, NoticeSchedule.requests(for: after))
        XCTAssertEqual(diff.unchanged, [])
    }

    func test_anIdentifierThePlanDoesNotKnowIsCancelled() {
        let requests = NoticeSchedule.requests(for: plan())

        let diff = NoticeSchedule.reconcile(planned: plan(),
                                            pending: requests.map(\.id) + ["tyde.notice.deadbeefdeadbeef"])

        XCTAssertEqual(diff.toCancel, ["tyde.notice.deadbeefdeadbeef"])
        XCTAssertEqual(diff.toSchedule, [])
        XCTAssertEqual(diff.unchanged, requests.map(\.id))
    }

    func test_theOrderAndRepetitionsOfThePendingListChangeNothing() {
        let requests = NoticeSchedule.requests(for: plan())
        let shuffled = [requests[2].id, "x-one", requests[0].id, "x-one", requests[2].id]

        let diff = NoticeSchedule.reconcile(planned: plan(), pending: shuffled)

        XCTAssertEqual(diff.toSchedule, [requests[1]])
        XCTAssertEqual(diff.toCancel, ["x-one"], "an identifier is cancelled once, however often it is pending")
        XCTAssertEqual(diff.unchanged, [requests[0].id, requests[2].id],
                       "what is unchanged is read in the plan's order, not the pending list's")
    }

    func test_anEmptyPlanCancelsEverythingThatIsPending() {
        let requests = NoticeSchedule.requests(for: plan())

        let diff = NoticeSchedule.reconcile(planned: [], pending: requests.map(\.id))

        XCTAssertEqual(diff.toSchedule, [])
        XCTAssertEqual(diff.toCancel, requests.map(\.id).sorted())
        XCTAssertEqual(diff.unchanged, [])
    }

    func test_twoCallsOnTheSameInputAnswerEqually() {
        let pending = [NoticeSchedule.requests(for: plan())[1].id, "x-one"]

        XCTAssertEqual(NoticeSchedule.reconcile(planned: plan(), pending: pending),
                       NoticeSchedule.reconcile(planned: plan(), pending: pending))
    }
}
