import XCTest
@testable import TideCore









final class CalendarSourceTests: XCTestCase {

    private func cal(_ id: String, _ title: String, writable: Bool = true,
                     subscribed: Bool = false, source: String = "iCloud") -> CalendarDescriptor {
        CalendarDescriptor(id: id, title: title, isWritable: writable,
                           isSubscribed: subscribed, sourceName: source)
    }

    private func row(_ id: String, in calendarId: String, _ title: String,
                     _ start: String, _ end: String, allDay: Bool = false) -> RawCalendarEvent {
        RawCalendarEvent(eventId: id, calendarId: calendarId, title: title,
                         start: Fx.at(start), end: Fx.at(end), isAllDay: allDay)
    }



    private func world() -> [CalendarDescriptor] {
        [cal("cal-uni", "Uni"),
         cal("cal-privat", "Privat"),
         cal("cal-familie", "Familie", writable: false),
         cal("cal-feiertage", "Feiertage", writable: false, subscribed: true, source: "Abonniert")]
    }



    func test_onlyACalendarThatAllowsChangesIsWritable() {
        let writable = CalendarRead.writable(world())

        XCTAssertEqual(writable.map(\.id), ["cal-uni", "cal-privat"],
                       "a read-only shared calendar and a subscribed feed are not written to")
        XCTAssertEqual(CalendarRead.writable([]).count, 0)
    }

    func test_aSubscribedCalendarThatIsWritableIsStillWritable() {

        let odd = cal("cal-shared-writable", "Geteilt", writable: true, subscribed: true)
        XCTAssertEqual(CalendarRead.writable([odd]).map(\.id), ["cal-shared-writable"])
    }

    func test_writableIsAStrictSubsetOfTheCalendarsThatWereHandedIn() {



        let all = world()
        let writable = CalendarRead.writable(all)
        for one in writable {
            XCTAssertTrue(all.contains(one), "\(one.id) is not one of the calendars that were handed in")
        }
        XCTAssertLessThan(writable.count, all.count, "this world has read-only calendars in it")
    }



    func test_theOwnCalendarIsFoundByItsName() {
        let withTide = world() + [cal("cal-tide", CalendarRead.tideCalendarName)]
        XCTAssertEqual(CalendarRead.tideCalendar(in: withTide)?.id, "cal-tide")
    }

    func test_thereIsNoOwnCalendarWhenNoneIsNamedThat() {

        XCTAssertNil(CalendarRead.tideCalendar(in: world()))
    }

    func test_aReadOnlyCalendarNamedTideIsNotTheOwnCalendar() {


        let foreign = cal("cal-foreign-tide", CalendarRead.tideCalendarName, writable: false)
        XCTAssertNil(CalendarRead.tideCalendar(in: world() + [foreign]))
    }

    func test_theOwnCalendarIsFoundAmongSeveralWritableOnes() {
        let withTide = [cal("cal-tide", CalendarRead.tideCalendarName)] + world()
        XCTAssertEqual(CalendarRead.tideCalendar(in: withTide)?.title, CalendarRead.tideCalendarName)
    }










    func test_aCalendarNamedTydeInAForeignSourceIsNotTheOwnCalendar() {
        for source in ["Google", "Exchange", "Yahoo", "Abonniert", ""] {
            let foreign = cal("cal-foreign", CalendarRead.tideCalendarName, source: source)
            XCTAssertNil(CalendarRead.tideCalendar(in: world() + [foreign]),
                         "a calendar titled Tyde in the source \(source) was adopted as the own one")
        }
    }



    func test_theOwnCalendarMayLiveInTheLocalSource() {
        let local = cal("cal-local-tide", CalendarRead.tideCalendarName, source: "Local")
        XCTAssertEqual(CalendarRead.tideCalendar(in: world() + [local])?.id, "cal-local-tide")
    }




    func test_theICloudOwnCalendarWinsOverALocalOne() {
        let local = cal("cal-local-tide", CalendarRead.tideCalendarName, source: "Local")
        let cloud = cal("cal-cloud-tide", CalendarRead.tideCalendarName, source: "iCloud")
        XCTAssertEqual(CalendarRead.tideCalendar(in: [local] + world() + [cloud])?.id,
                       "cal-cloud-tide", "the source order is not iCloud before Local")
    }



    func test_theSourcesThatMayHoldTheOwnCalendarAreICloudAndLocal() {
        XCTAssertEqual(CalendarRead.sourcesInOrder, ["iCloud", "Local"])
    }






    func test_theOwnCalendarIsCalledTyde() {
        XCTAssertEqual(CalendarRead.tideCalendarName, "Tyde")
    }



    private func events(_ rows: [RawCalendarEvent], blockers: Set<String> = [],
                        tide: String? = "cal-tide") -> [ExternalEvent] {
        CalendarRead.externalEvents(from: rows, calendars: world() + [cal("cal-tide", CalendarRead.tideCalendarName)],
                                   blockerCalendarIds: blockers, tideCalendarId: tide)
    }




    func test_anEventKeepsItsIdItsCalendarItsTitleAndItsTimes() throws {
        let made = events([row("ek-1", in: "cal-uni", "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:30")])

        XCTAssertEqual(made.count, 1)
        let one = try XCTUnwrap(made.first)
        XCTAssertEqual(one.ekEventId, "ek-1")
        XCTAssertEqual(one.calendarId, "cal-uni",
                       "the calendar id travels: CalendarViews reads the area off it (CalendarViews.swift:306)")
        XCTAssertEqual(one.title, "Vorlesung")
        XCTAssertEqual(one.start, Fx.at("2027-03-29 10:00"))
        XCTAssertEqual(one.end, Fx.at("2027-03-29 11:30"))
        XCTAssertFalse(one.isAllDay)
    }

    func test_anEventOfASharedReadOnlyCalendarIsReadLikeAnyOther() throws {



        let made = events([row("ek-fam", in: "cal-familie", "Oma Geburtstag",
                               "2027-03-29 16:00", "2027-03-29 18:00"),
                           row("ek-feier", in: "cal-feiertage", "Karfreitag",
                               "2027-03-26 00:00", "2027-03-27 00:00", allDay: true)])

        XCTAssertEqual(made.map(\.ekEventId), ["ek-feier", "ek-fam"])
        let family = try XCTUnwrap(made.first { $0.calendarId == "cal-familie" })
        XCTAssertEqual(family.title, "Oma Geburtstag")
    }

    func test_anEventOfTheOwnCalendarIsNotAnExternalEvent() {



        let made = events([row("ek-slot", in: "cal-tide", "Lernen Analysis", "2027-03-29 09:00", "2027-03-29 10:30"),
                           row("ek-1", in: "cal-uni", "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:30")])

        XCTAssertEqual(made.map(\.ekEventId), ["ek-1"])
    }

    func test_withoutAnOwnCalendarEveryEventIsExternal() {


        let made = events([row("ek-1", in: "cal-uni", "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:30"),
                           row("ek-slot", in: "cal-tide", "Lernen Analysis",
                               "2027-03-29 09:00", "2027-03-29 10:30"),
                           row("ek-2", in: "cal-privat", "Zahnarzt", "2027-03-29 14:00", "2027-03-29 15:00")],
                          tide: nil)

        XCTAssertEqual(made.map(\.ekEventId), ["ek-slot", "ek-1", "ek-2"],
                       "the row of the calendar named Tide is external too, because no id says otherwise")
    }

    func test_aRowFromACalendarThatWasNotHandedInIsDropped() {


        let made = events([row("ek-1", in: "cal-uni", "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:30"),
                           row("ek-x", in: "cal-weg", "Unbekannt", "2027-03-29 12:00", "2027-03-29 13:00")])

        XCTAssertEqual(made.map(\.ekEventId), ["ek-1"])
    }

    func test_everyOccurrenceOfARepeatingEventIsKept() {





        let made = events([row("ek-vl", in: "cal-uni", "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:30"),
                           row("ek-vl", in: "cal-uni", "Vorlesung", "2027-04-05 10:00", "2027-04-05 11:30"),
                           row("ek-vl", in: "cal-uni", "Vorlesung", "2027-04-12 10:00", "2027-04-12 11:30")])

        XCTAssertEqual(made.count, 3, "three occurrences of one series are three appointments")
        XCTAssertEqual(made.map(\.start), [Fx.at("2027-03-29 10:00"),
                                           Fx.at("2027-04-05 10:00"),
                                           Fx.at("2027-04-12 10:00")])
    }

    func test_theSameOccurrenceArrivesOnlyOnce() {


        let made = events([row("ek-1", in: "cal-uni", "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:30"),
                           row("ek-1", in: "cal-uni", "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:30")])

        XCTAssertEqual(made.count, 1)
    }

    func test_anOccurrenceIsTheIdWithItsStartAndItsEnd() {




        let made = events([row("ek-vl", in: "cal-uni", "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:30"),
                           row("ek-vl", in: "cal-uni", "Vorlesung", "2027-03-29 10:00", "2027-03-29 12:00")])

        XCTAssertEqual(made.map(\.end), [Fx.at("2027-03-29 11:30"), Fx.at("2027-03-29 12:00")],
                       "the same start with another end is another reading, not a duplicate")
    }



    func test_anAllDayEventIsNoBlockerByDefault() throws {


        let made = events([row("ek-holiday", in: "cal-feiertage", "Karfreitag",
                               "2027-03-26 00:00", "2027-03-27 00:00", allDay: true)])

        XCTAssertEqual(made.count, 1, "it is still read: A1.1 reads every calendar")
        let holiday = try XCTUnwrap(made.first)
        XCTAssertTrue(holiday.isAllDay)
        XCTAssertFalse(holiday.isBlocker)
    }

    func test_anAllDayEventOfABlockerCalendarBlocksTheDay() throws {
        let made = events([row("ek-work", in: "cal-privat", "Arbeit",
                               "2027-03-29 00:00", "2027-03-30 00:00", allDay: true)],
                          blockers: ["cal-privat"])

        XCTAssertTrue(try XCTUnwrap(made.first).isBlocker)
    }

    func test_aTimedEventOfABlockerCalendarIsMarkedTooAndBlocksAnyway() throws {



        let made = events([row("ek-work", in: "cal-privat", "Schicht",
                               "2027-03-29 08:00", "2027-03-29 16:00")],
                          blockers: ["cal-privat"])

        let shift = try XCTUnwrap(made.first)
        XCTAssertTrue(shift.isBlocker)
        XCTAssertFalse(shift.isAllDay)
    }

    func test_aBlockerCalendarIdThatNoCalendarHasChangesNothing() throws {
        let made = events([row("ek-1", in: "cal-uni", "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:30")],
                          blockers: ["cal-gibtsnicht"])

        XCTAssertFalse(try XCTUnwrap(made.first).isBlocker)
    }



    func test_theEventsComeInAStableOrderWhateverOrderTheyArrivedIn() {



        let rows = [row("ek-3", in: "cal-privat", "Zahnarzt", "2027-03-29 14:00", "2027-03-29 15:00"),
                    row("ek-1", in: "cal-uni", "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:30"),
                    row("ek-2", in: "cal-uni", "Mensa", "2027-03-29 12:00", "2027-03-29 12:30")]

        XCTAssertEqual(events(rows).map(\.ekEventId), ["ek-1", "ek-2", "ek-3"])
        XCTAssertEqual(events(rows.reversed()).map(\.ekEventId), ["ek-1", "ek-2", "ek-3"],
                       "the same rows in the other order give the same answer")
    }

    func test_twoEventsThatStartTogetherAreOrderedByEndThenTitle() {


        let rows = [row("ek-a", in: "cal-uni", "Bravo", "2027-03-29 10:00", "2027-03-29 12:00"),
                    row("ek-z", in: "cal-uni", "Alpha", "2027-03-29 10:00", "2027-03-29 12:00"),
                    row("ek-s", in: "cal-uni", "Short", "2027-03-29 10:00", "2027-03-29 11:00")]

        XCTAssertEqual(events(rows).map(\.title), ["Short", "Alpha", "Bravo"])
        XCTAssertEqual(events(rows).map(\.ekEventId), ["ek-s", "ek-z", "ek-a"])
    }



    func test_onlyFullAccessLetsTideReadAndWriteOnlyAccessOnlyWrite() {
        XCTAssertTrue(CalendarAccessState.full.canRead)
        XCTAssertTrue(CalendarAccessState.full.canWrite)
        XCTAssertFalse(CalendarAccessState.writeOnly.canRead,
                       "write-only access cannot show an appointment")
        XCTAssertTrue(CalendarAccessState.writeOnly.canWrite,
                      "write-only access may add an event; **where** it may add it is a device fact")
        for state in [CalendarAccessState.notDetermined, .denied] {
            XCTAssertFalse(state.canRead, "\(state)")
            XCTAssertFalse(state.canWrite, "\(state)")
        }
    }
}
