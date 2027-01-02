import XCTest
@testable import TideCore



final class AvailabilityTests: XCTestCase {

    private func snap(slots: [Slot] = [], events: [ExternalEvent] = [],
                      wake: Int = 7 * 60, sleep: Int = 23 * 60) -> Snapshot {
        Snapshot(timeZoneId: "Europe/Berlin", dayLimits: DayLimits(wakeMinute: wake, sleepMinute: sleep),
                 areas: [Fx.area()], kinds: [Fx.kind()], tasks: [], slots: slots, events: events,
                 repeatRules: [], rules: [], autonomy: [])
    }

    private func win(_ a: String, _ b: String) -> TimeWindow {
        TimeWindow(start: Fx.at(a), end: Fx.at(b))
    }

    private func slot(_ n: Int, _ a: String, _ b: String, _ state: SlotState, deleted: Bool = false) -> Slot {
        var meta = Fx.meta(n)
        meta.deleted = deleted
        return Slot(meta: meta, taskId: Fx.id(3), start: Fx.at(a), end: Fx.at(b),
                    ekEventId: nil, state: state, movedBy: nil)
    }

    private func event(_ n: Int, _ a: String, _ b: String, blocker: Bool = false, allDay: Bool = false) -> ExternalEvent {
        ExternalEvent(ekEventId: "ek-\(n)", calendarId: "cal-uni", title: "e\(n)",
                      start: Fx.at(a), end: Fx.at(b), isAllDay: allDay, isBlocker: blocker)
    }



    func test_A2_1_sleepTimeIsBusyAndMergesAcrossMidnight() {
        let s = snap()
        let from = Fx.at("2027-04-05 00:00"), to = Fx.at("2027-04-07 00:00")
        XCTAssertEqual(Availability.busyBlocks(s, from: from, to: to),
                       [win("2027-04-05 00:00", "2027-04-05 07:00"),
                        win("2027-04-05 23:00", "2027-04-06 07:00"),
                        win("2027-04-06 23:00", "2027-04-07 00:00")])
        XCTAssertEqual(Availability.freeWindows(s, from: from, to: to),
                       [win("2027-04-05 07:00", "2027-04-05 23:00"),
                        win("2027-04-06 07:00", "2027-04-06 23:00")])
        XCTAssertEqual(win("2027-04-05 07:00", "2027-04-05 23:00").minutes, 16 * 60)
    }

    func test_A2_1_eventsAndBlockersAreBusyAndOverlapsMerge() {
        let s = snap(events: [event(1, "2027-04-05 10:00", "2027-04-05 11:30"),
                              event(2, "2027-04-05 11:00", "2027-04-05 13:00", blocker: true)])
        let from = Fx.at("2027-04-05 07:00"), to = Fx.at("2027-04-05 23:00")
        XCTAssertEqual(Availability.busyBlocks(s, from: from, to: to),
                       [win("2027-04-05 10:00", "2027-04-05 13:00")])
        XCTAssertEqual(Availability.freeWindows(s, from: from, to: to),
                       [win("2027-04-05 07:00", "2027-04-05 10:00"),
                        win("2027-04-05 13:00", "2027-04-05 23:00")])
    }

    func test_A2_1_plannedAndRunningSlotsBlockOthersDoNot() {
        let s = snap(slots: [slot(10, "2027-04-05 09:00", "2027-04-05 09:30", .running),
                             slot(11, "2027-04-05 14:00", "2027-04-05 15:00", .planned),
                             slot(12, "2027-04-05 16:00", "2027-04-05 17:00", .done),
                             slot(13, "2027-04-05 18:00", "2027-04-05 19:00", .moved),
                             slot(14, "2027-04-05 20:00", "2027-04-05 21:00", .missed)])
        XCTAssertEqual(Availability.freeWindows(s, from: Fx.at("2027-04-05 07:00"), to: Fx.at("2027-04-05 23:00")),
                       [win("2027-04-05 07:00", "2027-04-05 09:00"),
                        win("2027-04-05 09:30", "2027-04-05 14:00"),
                        win("2027-04-05 15:00", "2027-04-05 23:00")])
    }

    func test_A2_1_deletedSlotsDoNotBlock() {
        let s = snap(slots: [slot(15, "2027-04-05 10:00", "2027-04-05 11:00", .planned, deleted: true)])
        XCTAssertEqual(Availability.busyBlocks(s, from: Fx.at("2027-04-05 07:00"), to: Fx.at("2027-04-05 23:00")), [])
    }

    func test_A2_1_allDayBlockerBlocksTheDayOtherAllDayEventsDoNot() {
        let s = snap(events: [event(3, "2027-04-05 00:00", "2027-04-06 00:00", blocker: true, allDay: true),
                              event(4, "2027-04-06 00:00", "2027-04-07 00:00", allDay: true)])
        XCTAssertEqual(Availability.freeWindows(s, from: Fx.at("2027-04-05 00:00"), to: Fx.at("2027-04-07 00:00")),
                       [win("2027-04-06 07:00", "2027-04-06 23:00")])
    }


    func test_A2_1_dstSpringForwardDayIsShorter() {
        let s = snap()
        let from = Fx.at("2027-03-28 00:00"), to = Fx.at("2027-03-29 00:00")
        let busy = Availability.busyBlocks(s, from: from, to: to)
        XCTAssertEqual(busy.first?.end.timeIntervalSince(from), 6 * 3600)
        XCTAssertEqual(Availability.freeWindows(s, from: from, to: to),
                       [win("2027-03-28 07:00", "2027-03-28 23:00")])
        let total = (busy + Availability.freeWindows(s, from: from, to: to))
            .reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) }
        XCTAssertEqual(total, 23 * 3600)
    }

    func test_A2_1_anEmptyRangeHasNoWindows() {
        let s = snap()
        XCTAssertEqual(Availability.busyBlocks(s, from: Fx.at("2027-04-05 10:00"), to: Fx.at("2027-04-05 10:00")), [])
        XCTAssertEqual(Availability.freeWindows(s, from: Fx.at("2027-04-05 12:00"), to: Fx.at("2027-04-05 10:00")), [])
    }



    func test_A2_2_earliestFitTakesTheFirstWindowThatHoldsDurationPlusBuffers() {

        let s = snap(events: [event(5, "2027-04-05 09:00", "2027-04-05 10:00"),
                              event(6, "2027-04-05 12:00", "2027-04-05 13:00")])
        let fit = Availability.earliestFit(s, kind: Fx.kind(), minutes: 90,
                                           from: Fx.at("2027-04-05 08:00"), to: Fx.at("2027-04-07 00:00"))
        XCTAssertEqual(fit, win("2027-04-05 10:10", "2027-04-05 11:40"))


        XCTAssertEqual(Availability.earliestFit(s, kind: nil, minutes: 90,
                                                from: Fx.at("2027-04-05 08:00"), to: Fx.at("2027-04-07 00:00")),
                       win("2027-04-05 10:00", "2027-04-05 11:30"))
    }

    func test_A2_2_noBufferIsNeededAgainstTheSearchStart() {

        let s = snap(events: [event(7, "2027-04-05 10:45", "2027-04-05 12:00")])
        XCTAssertEqual(Availability.earliestFit(s, kind: Fx.kind(), minutes: 90,
                                                from: Fx.at("2027-04-05 09:00"), to: Fx.at("2027-04-05 23:00")),
                       win("2027-04-05 09:00", "2027-04-05 10:30"))
    }

    func test_A2_2_nothingFitsReturnsNil() {
        let s = snap()
        XCTAssertNil(Availability.earliestFit(s, kind: Fx.kind(), minutes: 90,
                                              from: Fx.at("2027-04-05 07:00"), to: Fx.at("2027-04-05 08:00")))
    }




    func test_A2_1_awakeWindowCrossesMidnightWhenSleepIsBeforeWake() {
        let s = snap(wake: 22 * 60, sleep: 6 * 60)
        let from = Fx.at("2027-04-05 00:00"), to = Fx.at("2027-04-07 00:00")
        XCTAssertEqual(Availability.busyBlocks(s, from: from, to: to),
                       [win("2027-04-05 06:00", "2027-04-05 22:00"),
                        win("2027-04-06 06:00", "2027-04-06 22:00")])
        XCTAssertEqual(Availability.freeWindows(s, from: from, to: to),
                       [win("2027-04-05 00:00", "2027-04-05 06:00"),
                        win("2027-04-05 22:00", "2027-04-06 06:00"),
                        win("2027-04-06 22:00", "2027-04-07 00:00")])
    }


    func test_A2_1_equalWakeAndSleepBlocksTheWholeDay() {
        let s = snap(wake: 9 * 60, sleep: 9 * 60)
        let from = Fx.at("2027-04-05 00:00"), to = Fx.at("2027-04-06 00:00")
        XCTAssertEqual(Availability.busyBlocks(s, from: from, to: to), [win("2027-04-05 00:00", "2027-04-06 00:00")])
        XCTAssertEqual(Availability.freeWindows(s, from: from, to: to), [])
        XCTAssertNil(Availability.earliestFit(s, kind: nil, minutes: 10, from: from, to: to))
    }


    func test_A2_1_dstFallBackDayIsLonger() {
        let s = snap()
        let from = Fx.at("2027-10-31 00:00"), to = Fx.at("2027-11-01 00:00")
        let busy = Availability.busyBlocks(s, from: from, to: to)
        XCTAssertEqual(busy.first?.end.timeIntervalSince(from), 8 * 3600)
        XCTAssertEqual(Availability.freeWindows(s, from: from, to: to),
                       [win("2027-10-31 07:00", "2027-10-31 23:00")])
        let total = (busy + Availability.freeWindows(s, from: from, to: to))
            .reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) }
        XCTAssertEqual(total, 25 * 3600)
    }



    func test_A2_1_anUnknownTimeZoneFallsBackToUTC() {
        let s = Snapshot(timeZoneId: "Invalid/Zone", dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                         areas: [Fx.area()], kinds: [Fx.kind()], tasks: [], slots: [], events: [],
                         repeatRules: [], rules: [], autonomy: [])
        XCTAssertEqual(s.validate(), ["unknown time zone Invalid/Zone"])

        XCTAssertEqual(Availability.freeWindows(s, from: Fx.at("2027-04-05 02:00"), to: Fx.at("2027-04-06 02:00")),
                       [win("2027-04-05 09:00", "2027-04-06 01:00")])
    }



    func test_A2_1_touchingEventAndSlotBecomeOneBlock() {
        let s = snap(slots: [slot(16, "2027-04-05 11:00", "2027-04-05 12:00", .planned)],
                     events: [event(24, "2027-04-05 10:00", "2027-04-05 11:00")])
        XCTAssertEqual(Availability.busyBlocks(s, from: Fx.at("2027-04-05 07:00"), to: Fx.at("2027-04-05 23:00")),
                       [win("2027-04-05 10:00", "2027-04-05 12:00")])
    }

    func test_A2_1_busyBlocksAreClippedToTheSearchRange() {
        let s = snap(events: [event(25, "2027-04-05 10:00", "2027-04-05 11:00")])
        XCTAssertEqual(Availability.busyBlocks(s, from: Fx.at("2027-04-05 10:30"), to: Fx.at("2027-04-05 10:45")),
                       [win("2027-04-05 10:30", "2027-04-05 10:45")])
        XCTAssertEqual(Availability.freeWindows(s, from: Fx.at("2027-04-05 10:30"), to: Fx.at("2027-04-05 10:45")), [])
    }

    func test_A2_1_aGapUnderOneMinuteIsNoFreeWindow() {
        func second(_ seconds: Double) -> ExternalEvent {
            ExternalEvent(ekEventId: "ek-31", calendarId: "cal-uni", title: "e31",
                          start: Fx.at("2027-04-05 11:00").addingTimeInterval(seconds),
                          end: Fx.at("2027-04-05 12:00"), isAllDay: false, isBlocker: false)
        }
        let first = event(30, "2027-04-05 10:00", "2027-04-05 11:00")
        let from = Fx.at("2027-04-05 07:00"), to = Fx.at("2027-04-05 23:00")
        XCTAssertEqual(Availability.freeWindows(snap(events: [first, second(59)]), from: from, to: to),
                       [win("2027-04-05 07:00", "2027-04-05 10:00"), win("2027-04-05 12:00", "2027-04-05 23:00")])
        XCTAssertEqual(Availability.freeWindows(snap(events: [first, second(60)]), from: from, to: to).count, 3)
    }




    func test_A2_2_bufferAppliesAgainstABusyBlockThatEndsAtTheSearchStart() {
        let s = snap(events: [event(20, "2027-04-05 08:00", "2027-04-05 09:00")])
        XCTAssertEqual(Availability.earliestFit(s, kind: Fx.kind(), minutes: 30,
                                                from: Fx.at("2027-04-05 09:00"), to: Fx.at("2027-04-05 23:00")),
                       win("2027-04-05 09:10", "2027-04-05 09:40"))
    }


    func test_A2_2_bufferAppliesAgainstABusyBlockThatStartsAtTheSearchEnd() {
        let s = snap(events: [event(21, "2027-04-05 11:00", "2027-04-05 12:00")])
        XCTAssertNil(Availability.earliestFit(s, kind: Fx.kind(), minutes: 180,
                                              from: Fx.at("2027-04-05 08:00"), to: Fx.at("2027-04-05 11:00")))
    }


    func test_A2_2_theSlotDoesNotDependOnWhereTheSearchStarts() {
        let s = snap()
        let fromNight = Availability.earliestFit(s, kind: Fx.kind(), minutes: 60,
                                                 from: Fx.at("2027-04-05 00:00"), to: Fx.at("2027-04-05 23:00"))
        let fromWake = Availability.earliestFit(s, kind: Fx.kind(), minutes: 60,
                                                from: Fx.at("2027-04-05 07:00"), to: Fx.at("2027-04-05 23:00"))
        XCTAssertEqual(fromNight, win("2027-04-05 07:10", "2027-04-05 08:10"))
        XCTAssertEqual(fromNight, fromWake)
    }


    func test_A2_2_freeTimeBeforeTheSearchStartCountsTowardsTheBuffer() {
        let s = snap(events: [event(22, "2027-04-05 08:00", "2027-04-05 08:55")])
        XCTAssertEqual(Availability.earliestFit(s, kind: Fx.kind(), minutes: 30,
                                                from: Fx.at("2027-04-05 09:00"), to: Fx.at("2027-04-05 23:00")),
                       win("2027-04-05 09:05", "2027-04-05 09:35"))
    }


    func test_A2_2_noBusyBlockBeforeTheSearchStartNeedsNoBuffer() {
        let s = snap(events: [event(23, "2027-04-05 07:00", "2027-04-05 08:30")])
        XCTAssertEqual(Availability.earliestFit(s, kind: Fx.kind(), minutes: 30,
                                                from: Fx.at("2027-04-05 09:00"), to: Fx.at("2027-04-05 23:00")),
                       win("2027-04-05 09:00", "2027-04-05 09:30"))
    }



    func test_A2_2_aWindowOfExactlyTheNeededLengthFitsOneMinuteLessDoesNot() {
        let from = Fx.at("2027-04-05 10:00"), to = Fx.at("2027-04-05 23:00")
        let morning = event(26, "2027-04-05 09:00", "2027-04-05 10:00")

        XCTAssertEqual(Availability.earliestFit(snap(events: [morning, event(27, "2027-04-05 11:55", "2027-04-05 13:00")]),
                                                kind: Fx.kind(), minutes: 90, from: from, to: to),
                       win("2027-04-05 10:10", "2027-04-05 11:40"))

        XCTAssertEqual(Availability.earliestFit(snap(events: [morning, event(28, "2027-04-05 11:54", "2027-04-05 13:00")]),
                                                kind: Fx.kind(), minutes: 90, from: from, to: to),
                       win("2027-04-05 13:10", "2027-04-05 14:40"))
    }






    func test_A2_16_theCacheGivesTheSameAnswersAsTheSnapshotItself() {
        let s = Snapshot(timeZoneId: "Europe/Berlin",
                         dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                         areas: [Fx.area()], kinds: [Fx.kind()], tasks: [Fx.task(3)],
                         slots: [slot(10, "2027-04-05 09:00", "2027-04-05 10:00", .planned),
                                 slot(11, "2027-04-05 12:00", "2027-04-05 13:00", .planned),
                                 slot(12, "2027-04-06 08:00", "2027-04-06 09:00", .running)],
                         events: [event(1, "2027-04-05 15:00", "2027-04-05 16:00"),
                                  event(2, "2027-04-07 09:00", "2027-04-07 10:00", blocker: true)],
                         repeatRules: [], rules: [], autonomy: [])
        let from = Fx.at("2027-04-05 08:00"), to = Fx.at("2027-04-08 08:00")
        let cache = AvailabilityCache(s, from: from, to: to)
        for minute in [0, 1, 55, 70, 90, 24 * 60, 47 * 60] {
            let start = from.addingTimeInterval(Double(minute) * 60)
            XCTAssertEqual(Availability.busyBlocks(s, from: start, to: to, cache: cache),
                           Availability.busyBlocks(s, from: start, to: to),
                           "the busy blocks differ \(minute) minutes in")
            XCTAssertEqual(Availability.freeWindows(s, from: start, to: to, cache: cache),
                           Availability.freeWindows(s, from: start, to: to),
                           "the free windows differ \(minute) minutes in")
            XCTAssertEqual(Availability.earliestFit(s, kind: Fx.kind(), minutes: 90,
                                                    from: start, to: to, cache: cache),
                           Availability.earliestFit(s, kind: Fx.kind(), minutes: 90, from: start, to: to),
                           "the earliest fit differs \(minute) minutes in")
        }
    }



    func test_A2_16_workAddedToTheCacheBlocksTheNextFitWithItsBuffer() {
        let s = snap()
        let from = Fx.at("2027-04-05 07:00"), to = Fx.at("2027-04-05 23:00")
        var cache = AvailabilityCache(s, from: from, to: to)
        guard let first = Availability.earliestFit(s, kind: Fx.kind(), minutes: 90,
                                                   from: from, to: to, cache: cache) else {
            return XCTFail("nothing fitted into an empty day")
        }

        XCTAssertEqual(first, win("2027-04-05 07:10", "2027-04-05 08:40"))
        cache.add(first, bufferBefore: 10, bufferAfter: 15)

        XCTAssertEqual(Availability.earliestFit(s, kind: Fx.kind(), minutes: 90,
                                                from: from, to: to, cache: cache),
                       win("2027-04-05 08:55", "2027-04-05 10:25"))
    }






    func test_A2_2_aBufferLargerThanTheCachePaddingStillKeepsItsGap() {

        let s = snap()
        var cache = AvailabilityCache(s, from: Fx.at("2027-04-05 07:00"), to: Fx.at("2027-04-05 23:00"))
        cache.add(win("2027-04-05 09:00", "2027-04-05 10:00"), bufferBefore: 90, bufferAfter: 90)


        XCTAssertEqual(Availability.earliestFit(s, kind: Fx.kind(), minutes: 30,
                                                from: Fx.at("2027-04-05 10:30"),
                                                to: Fx.at("2027-04-05 20:00"), cache: cache),
                       win("2027-04-05 11:30", "2027-04-05 12:00"))
    }






    func test_A2_2_workAddedToTheCacheKeepsItsBufferOnTheFallbackPath() {
        let s = snap()
        let from = Fx.at("2027-04-05 07:00"), to = Fx.at("2027-04-05 23:00")

        var big = Fx.kind(7, name: "Sport")
        big.learned.bufferBeforeMin = 60
        big.learned.bufferAfterMin = 60

        var cache = AvailabilityCache(s, from: from, to: to)
        cache.add(win("2027-04-05 09:00", "2027-04-05 10:00"), bufferBefore: 10, bufferAfter: 15)


        var withSlot = s
        withSlot.tasks = [Fx.task(3)]
        withSlot.slots = [slot(20, "2027-04-05 09:00", "2027-04-05 10:00", .planned)]
        let expected = Availability.earliestFit(withSlot, kind: big, minutes: 30, from: from, to: to)
        XCTAssertEqual(expected, win("2027-04-05 11:00", "2027-04-05 11:30"),
                       "the oracle moved: 60 minutes after the added work, 60 before the night")

        XCTAssertEqual(Availability.earliestFit(s, kind: big, minutes: 30, from: from, to: to, cache: cache),
                       expected)
    }

    func test_A2_2_negativeBuffersCountAsZero() {
        var k = Fx.kind()
        k.learned.bufferBeforeMin = -10
        k.learned.bufferAfterMin = -15
        let s = snap(events: [event(29, "2027-04-05 09:00", "2027-04-05 10:00")])
        XCTAssertEqual(Availability.earliestFit(s, kind: k, minutes: 30,
                                                from: Fx.at("2027-04-05 10:00"), to: Fx.at("2027-04-05 23:00")),
                       win("2027-04-05 10:00", "2027-04-05 10:30"))
    }









    func test_A2_16_workAddedToTheCacheIsJoinedWithTheBlockItTouches() {
        let s = snap(slots: [slot(17, "2027-04-05 10:00", "2027-04-05 11:00", .planned)])
        let from = Fx.at("2027-04-05 07:00"), to = Fx.at("2027-04-05 23:00")
        var cache = AvailabilityCache(s, from: from, to: to)
        XCTAssertEqual(Availability.busyBlocks(s, from: from, to: to, cache: cache),
                       [win("2027-04-05 10:00", "2027-04-05 11:00")], "the premise: one block")

        cache.add(win("2027-04-05 09:00", "2027-04-05 10:00"), bufferBefore: 0, bufferAfter: 0)
        cache.add(win("2027-04-05 11:00", "2027-04-05 12:00"), bufferBefore: 0, bufferAfter: 0)

        XCTAssertEqual(Availability.busyBlocks(s, from: from, to: to, cache: cache),
                       [win("2027-04-05 09:00", "2027-04-05 12:00")],
                       "three spans that touch are one busy block, on both sides")
    }





    func test_A2_2_bothSidesOfAnAddedBufferRaiseTheCachesCap() {
        let s = snap()
        let from = Fx.at("2027-04-05 07:00"), to = Fx.at("2027-04-05 23:00")



        var afterOnly = AvailabilityCache(s, from: from, to: to)
        afterOnly.add(win("2027-04-05 09:00", "2027-04-05 10:00"), bufferBefore: 0, bufferAfter: 90)
        XCTAssertEqual(Availability.earliestFit(s, kind: Fx.kind(), minutes: 30,
                                                from: Fx.at("2027-04-05 10:30"),
                                                to: Fx.at("2027-04-05 20:00"), cache: afterOnly),
                       win("2027-04-05 11:30", "2027-04-05 12:00"),
                       "the cap has to grow with bufferAfter on its own")



        XCTAssertEqual(Availability.earliestFit(s, kind: Fx.kind(), minutes: 40,
                                                from: Fx.at("2027-04-05 10:00"),
                                                to: Fx.at("2027-04-05 11:00")),
                       win("2027-04-05 10:00", "2027-04-05 10:40"),
                       "the premise: without that work the hour holds the task")
        var beforeOnly = AvailabilityCache(s, from: from, to: to)
        beforeOnly.add(win("2027-04-05 12:00", "2027-04-05 13:00"), bufferBefore: 90, bufferAfter: 0)
        XCTAssertNil(Availability.earliestFit(s, kind: Fx.kind(), minutes: 40,
                                             from: Fx.at("2027-04-05 10:00"),
                                             to: Fx.at("2027-04-05 11:00"), cache: beforeOnly),
                     "the cap has to grow with bufferBefore on its own")
    }





    func test_A2_16_anEmptyWindowAddedToTheCacheChangesNothing() {
        let s = snap()
        let from = Fx.at("2027-04-05 07:00"), to = Fx.at("2027-04-05 23:00")
        var cache = AvailabilityCache(s, from: from, to: to)
        cache.add(win("2027-04-05 09:00", "2027-04-05 09:00"), bufferBefore: 90, bufferAfter: 90)

        XCTAssertEqual(Availability.busyBlocks(s, from: from, to: to, cache: cache),
                       Availability.busyBlocks(s, from: from, to: to),
                       "an empty window is no busy block")
        XCTAssertEqual(Availability.earliestFit(s, kind: Fx.kind(), minutes: 30,
                                                from: Fx.at("2027-04-05 09:00"),
                                                to: Fx.at("2027-04-05 20:00"), cache: cache),
                       win("2027-04-05 09:00", "2027-04-05 09:30"),
                       "and it asks for no gap either")
    }

    func test_A2_2_aTaskOfNoLengthGetsNoSlot() {
        let s = snap()
        let from = Fx.at("2027-04-05 07:00"), to = Fx.at("2027-04-05 23:00")

        XCTAssertEqual(Availability.earliestFit(s, kind: Fx.kind(), minutes: 1, from: from, to: to),
                       win("2027-04-05 07:10", "2027-04-05 07:11"),
                       "the premise: one minute does find a place")
        XCTAssertNil(Availability.earliestFit(s, kind: Fx.kind(), minutes: 0, from: from, to: to),
                     "a slot of no length answers no question the planner asks")
        XCTAssertNil(Availability.earliestFit(s, kind: Fx.kind(), minutes: -30, from: from, to: to),
                     "and neither does work of less than no time")
    }






    func test_aSpanThatRunsBackwardsIsNoMinutesAtAll() {
        XCTAssertEqual(win("2027-04-05 10:00", "2027-04-05 11:30").minutes, 90, "the premise")
        XCTAssertEqual(win("2027-04-05 11:00", "2027-04-05 10:00").minutes, 0,
                       "an hour backwards is no time, never minus sixty minutes")
        XCTAssertEqual(win("2027-04-05 10:00", "2027-04-05 10:00").minutes, 0)
        XCTAssertEqual(TimeWindow(start: Fx.at("2027-04-05 10:00"),
                                  end: Fx.at("2027-04-05 10:00").addingTimeInterval(-59)).minutes, 0,
                       "and so is less than a minute backwards")
    }




    func test_A2_16_aSearchPastTheCachesRightEdgeReadsTheSnapshotAgain() {
        let s = snap(events: [event(40, "2027-04-05 10:00", "2027-04-05 10:30"),
                              event(41, "2027-04-05 13:00", "2027-04-05 14:00")])

        let cache = AvailabilityCache(s, from: Fx.at("2027-04-05 09:00"), to: Fx.at("2027-04-05 12:00"))
        XCTAssertEqual(Availability.busyBlocks(s, from: Fx.at("2027-04-05 09:00"),
                                               to: Fx.at("2027-04-05 12:00"), cache: cache),
                       [win("2027-04-05 10:00", "2027-04-05 10:30")], "the premise: the cache answers its own range")
        XCTAssertEqual(Availability.busyBlocks(s, from: Fx.at("2027-04-05 09:00"),
                                               to: Fx.at("2027-04-05 15:00"), cache: cache),
                       [win("2027-04-05 10:00", "2027-04-05 10:30"),
                        win("2027-04-05 13:00", "2027-04-05 14:00")],
                       "the second event lies outside the cache, so the cache may not answer this range")
    }



    func test_A2_16_aSearchBeforeTheCachesLeftEdgeReadsTheSnapshotAgain() {
        let s = snap(events: [event(40, "2027-04-05 10:00", "2027-04-05 10:30")])
        let cache = AvailabilityCache(s, from: Fx.at("2027-04-05 09:00"), to: Fx.at("2027-04-05 12:00"))
        XCTAssertEqual(Availability.busyBlocks(s, from: Fx.at("2027-04-05 06:00"),
                                               to: Fx.at("2027-04-05 12:00"), cache: cache),
                       [win("2027-04-05 06:00", "2027-04-05 07:00"),
                        win("2027-04-05 10:00", "2027-04-05 10:30")],
                       "sleep until 07:00 lies before the cache, so the cache may not answer this range")
    }




    func test_A2_1_aTailUnderOneMinuteIsNoFreeWindow() {
        func lastEvent(_ secondsBeforeTo: Double) -> ExternalEvent {
            ExternalEvent(ekEventId: "ek-42", calendarId: "cal-uni", title: "e42",
                          start: Fx.at("2027-04-05 10:00"),
                          end: Fx.at("2027-04-05 12:00").addingTimeInterval(-secondsBeforeTo),
                          isAllDay: false, isBlocker: false)
        }
        let from = Fx.at("2027-04-05 07:00"), to = Fx.at("2027-04-05 12:00")
        XCTAssertEqual(Availability.freeWindows(snap(events: [lastEvent(30)]), from: from, to: to),
                       [win("2027-04-05 07:00", "2027-04-05 10:00")],
                       "thirty seconds at the end of the range are no free window")
        XCTAssertEqual(Availability.freeWindows(snap(events: [lastEvent(60)]), from: from, to: to).count, 2,
                       "the premise: a whole minute at the end is one")
    }
}
