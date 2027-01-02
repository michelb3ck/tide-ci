import XCTest
@testable import TideCore















final class SearchTests: XCTestCase {



    private let now = Fx.at("2027-03-29 12:00")



    private func areas() -> [Area] {
        var uni = Fx.area(1, name: "Uni")
        uni.sourceCalendarIds = ["cal-uni"]
        var privat = Fx.area(51, name: "Privat")
        privat.sourceCalendarIds = ["cal-privat"]
        var weg = Fx.area(61, name: "Weg")
        weg.sourceCalendarIds = ["cal-weg"]
        weg.meta.deleted = true
        return [uni, privat, weg]
    }

    private func task(_ n: Int, _ title: String, status: TaskStatus = .open, area: Int? = 1,
                      note: String = "", steps: [String] = [], inboxQuestion: String? = nil,
                      deadline: String? = nil, pinned: String? = nil, deleted: Bool = false) -> TideTask {
        var t = Fx.task(n, title: title, kind: 2, area: area ?? 1)
        t.areaId = area.map { Fx.id($0) }
        t.status = status
        t.note = note
        t.subSteps = steps.map { SubStep(text: $0, done: false) }
        t.inboxQuestion = inboxQuestion
        t.deadline = deadline.map { Fx.at($0) }
        t.pinnedStart = pinned.map { Fx.at($0) }
        t.meta.deleted = deleted
        return t
    }

    private func slot(_ n: Int, task: Int, _ start: String, _ end: String,
                      state: SlotState = .planned, deleted: Bool = false) -> Slot {
        var meta = Fx.meta(n)
        meta.deleted = deleted
        return Slot(meta: meta, taskId: Fx.id(task), start: Fx.at(start), end: Fx.at(end),
                    ekEventId: nil, state: state, movedBy: nil)
    }

    private func event(_ n: Int, _ title: String, _ start: String, _ end: String,
                       cal: String = "cal-uni", blocker: Bool = false) -> ExternalEvent {
        ExternalEvent(ekEventId: "ek-\(n)", calendarId: cal, title: title,
                      start: Fx.at(start), end: Fx.at(end), isAllDay: false, isBlocker: blocker)
    }

    private func snap(tasks: [TideTask] = [], slots: [Slot] = [],
                      events: [ExternalEvent] = [], areas: [Area]? = nil) -> Snapshot {
        Snapshot(timeZoneId: "Europe/Berlin",
                 dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                 areas: areas ?? self.areas(), kinds: [Fx.kind(2, name: "study block")], tasks: tasks,
                 slots: slots, events: events, repeatRules: [], rules: [], autonomy: [])
    }

    private func hits(_ snapshot: Snapshot, _ query: String,
                      filter: AreaFilter? = nil, limit: Int? = nil) -> SearchResult {
        Search.hits(in: snapshot, query: query, filter: filter, now: now, limit: limit)
    }




    func test_A15_1_aTaskIsFoundByItsTitleAndTheWholeHitIsPinned() {
        let world = snap(tasks: [task(3, "Prüfung Mathe vorbereiten", deadline: "2027-03-31 18:00"),
                                 task(4, "Einkaufen")],
                         events: [event(10, "Vorlesung", "2027-03-29 10:00", "2027-03-29 11:30")])

        let result = hits(world, "prüfung")

        let expected = SearchHit(item: .task(id: Fx.id(3), status: .open),
                                 title: "Prüfung Mathe vorbereiten",
                                 areaId: Fx.id(1), matched: [.title],
                                 time: Fx.at("2027-03-31 18:00"))
        XCTAssertEqual(result.hits, [expected])
        XCTAssertEqual(result.total, 1)
    }



    func test_anEventIsFoundByItsTitleAndSaysThatItIsABlocker() {
        let world = snap(events: [event(95, "Schlafen", "2027-03-30 23:00", "2027-03-31 07:00",
                                        cal: "cal-privat", blocker: true)])

        let result = hits(world, "schlafen")

        let expected = SearchHit(item: .event(ekEventId: "ek-95", isBlocker: true),
                                 title: "Schlafen", areaId: Fx.id(51), matched: [.title],
                                 time: Fx.at("2027-03-30 23:00"))
        XCTAssertEqual(result.hits, [expected])
        XCTAssertEqual(result.total, 1)
    }



    func test_aHitCarriesNoAreaWhenItsAreaIsDeletedOrUnknown() {
        var unknown = task(102, "Karte c")
        unknown.areaId = Fx.id(999)
        let world = snap(tasks: [task(100, "Karte a", area: 1),
                                 task(101, "Karte b", area: 61),
                                 unknown,
                                 task(103, "Karte d", area: nil)])

        let result = hits(world, "karte")

        XCTAssertEqual(result.hits.map(\.title), ["Karte a", "Karte b", "Karte c", "Karte d"])
        XCTAssertEqual(result.hits.map(\.areaId), [Fx.id(1), nil, nil, nil])
    }



    func test_theNoteASubStepAndTheInboxQuestionAreEachSearched() {
        let world = snap(tasks: [task(5, "Alpha", note: "zahnarzt anrufen"),
                                 task(6, "Beta", steps: ["zahnarzt vorbereiten", "andere Sache"]),
                                 task(7, "Gamma", status: .inbox, inboxQuestion: "Welcher zahnarzt?")])

        let result = hits(world, "zahnarzt")

        XCTAssertEqual(result.hits.map(\.title), ["Alpha", "Beta", "Gamma"])
        XCTAssertEqual(result.hits.map(\.matched), [[.note], [.subStep], [.inboxQuestion]])
        XCTAssertEqual(result.total, 3)
    }



    func test_anAreaNameAndAKindNameAreNotSearched() {
        let world = snap(tasks: [task(8, "Einkaufen", area: 1), task(9, "Zahnarzt", area: 1)],
                         events: [event(11, "Termin", "2027-03-30 10:00", "2027-03-30 11:00")])

        XCTAssertEqual(hits(world, "uni").total, 0)
        XCTAssertEqual(hits(world, "study").total, 0)
        XCTAssertEqual(hits(world, "zahnarzt").total, 1)
    }




    func test_everyWordMustMatchAndTheirOrderDoesNot() {
        let world = snap(tasks: [task(3, "Prüfung Mathe vorbereiten"), task(4, "Mathe Übung")])

        XCTAssertEqual(hits(world, "mathe prüfung").hits.map(\.title), ["Prüfung Mathe vorbereiten"])
        XCTAssertEqual(hits(world, "prufung mathe").hits.map(\.title), ["Prüfung Mathe vorbereiten"])
        XCTAssertEqual(hits(world, "mathe").total, 2)
        XCTAssertEqual(hits(world, "mathe physik").total, 0)
    }

    func test_twoWordsMayMatchInTwoDifferentFields() {
        let world = snap(tasks: [task(3, "Prüfung Mathe vorbereiten", note: "Formelsammlung mitnehmen")])

        let result = hits(world, "prüfung formelsammlung")

        XCTAssertEqual(result.hits.map(\.matched), [[.title, .note]])
        XCTAssertEqual(result.total, 1)
    }



    func test_aQueryWithNoWordsAnswersNothing() {
        let world = snap(tasks: [task(3, "Prüfung Mathe vorbereiten"), task(4, "Prüfung Physik")])

        XCTAssertEqual(hits(world, "prüfung").total, 2)
        XCTAssertEqual(["", "   ", "\t\n", "\u{00A0}"].map { hits(world, $0).total }, [0, 0, 0, 0])
        XCTAssertEqual(["", "   ", "\t\n", "\u{00A0}"].map { hits(world, $0).hits.count }, [0, 0, 0, 0])
    }











    func test_theFoldTableIsPinnedOnEveryCaseThatWasMeasured() {
        let inputs = ["Büro", "Straße", "Café", "Łódź", "İstanbul", "ÅNGSTRÖM", "Đorđe",
                      "Istanbul", "STRASSE", "naïve", ""]

        XCTAssertEqual(inputs.map(Search.fold),
                       ["buro", "strasse", "cafe", "łodz", "istanbul", "angstrom", "đorđe",
                        "istanbul", "strasse", "naive", ""])
    }

    func test_aSearchFindsTheFoldedFormInBothDirections() {
        let world = snap(tasks: [task(12, "Büro aufräumen"), task(13, "Straße kehren"),
                                 task(14, "Prüfung Mathe"), task(15, "Łódź buchen")])

        XCTAssertEqual(hits(world, "buro").hits.map(\.title), ["Büro aufräumen"])
        XCTAssertEqual(hits(world, "strasse").hits.map(\.title), ["Straße kehren"])
        XCTAssertEqual(hits(world, "BÜRO").hits.map(\.title), ["Büro aufräumen"])

        XCTAssertEqual(hits(world, "pruefung").total, 0)
        XCTAssertEqual(hits(world, "lodz").total, 0)
    }





    func test_A15_1_doneIsFoundDroppedAndDeletedAreNot() {
        let world = snap(tasks: [task(20, "Bericht inbox", status: .inbox),
                                 task(21, "Bericht offen", status: .open),
                                 task(22, "Bericht geplant", status: .planned),
                                 task(23, "Bericht fertig", status: .done),
                                 task(24, "Bericht verworfen", status: .dropped),
                                 task(25, "Bericht geloescht", deleted: true)])

        let result = hits(world, "bericht")

        XCTAssertEqual(result.hits.map(\.title),
                       ["Bericht fertig", "Bericht geplant", "Bericht inbox", "Bericht offen"])
        XCTAssertEqual(result.hits.map(\.item),
                       [.task(id: Fx.id(23), status: .done), .task(id: Fx.id(22), status: .planned),
                        .task(id: Fx.id(20), status: .inbox), .task(id: Fx.id(21), status: .open)])
        XCTAssertEqual(result.total, 4)
    }

    func test_anEmptiedSnapshotAnswersNothingWhereTheFullOneAnswered() {
        let full = snap(tasks: [task(3, "Prüfung Mathe vorbereiten")])
        let empty = snap()

        XCTAssertEqual(hits(full, "prüfung").total, 1)
        XCTAssertEqual(hits(empty, "prüfung").total, 0)
        XCTAssertEqual(hits(empty, "prüfung").hits.count, 0)
    }





    func test_oneHitPerTaskWithTheEarliestActiveSlotAsItsTime() {
        let world = snap(tasks: [task(30, "Lernen Analysis"), task(31, "Analysis lesen")],
                         slots: [slot(100, task: 30, "2027-03-29 08:00", "2027-03-29 09:00", state: .moved),
                                 slot(101, task: 30, "2027-03-29 09:00", "2027-03-29 09:30", state: .done),
                                 slot(102, task: 30, "2027-03-29 10:00", "2027-03-29 11:00"),
                                 slot(103, task: 30, "2027-03-29 11:00", "2027-03-29 12:00"),
                                 slot(104, task: 30, "2027-03-29 07:00", "2027-03-29 07:30", deleted: true),
                                 slot(105, task: 30, "2027-03-29 10:30", "2027-03-29 11:00", state: .running),


                                 slot(106, task: 31, "2027-03-29 09:00", "2027-03-29 09:30", state: .running)])

        let result = hits(world, "analysis")

        XCTAssertEqual(result.hits.count, 2)
        XCTAssertEqual(result.hits.map(\.title), ["Lernen Analysis", "Analysis lesen"])
        XCTAssertEqual(result.hits.map(\.time),
                       [Fx.at("2027-03-29 10:00"), Fx.at("2027-03-29 09:00")])
        XCTAssertEqual(result.total, 2)
    }



    func test_theTimeFallsBackFromSlotToPinnedStartToDeadlineToNothing() {
        let world = snap(tasks: [task(40, "Aufgabe slot"),


                                 task(41, "Aufgabe pin", deadline: "2027-03-31 18:00",
                                      pinned: "2027-03-30 10:00"),
                                 task(42, "Aufgabe frist", deadline: "2027-03-30 11:00"),
                                 task(43, "Aufgabe nichts"),
                                 task(44, "Aufgabe alle", deadline: "2027-03-27 05:00",
                                      pinned: "2027-03-28 06:00")],
                         slots: [slot(110, task: 40, "2027-03-30 09:00", "2027-03-30 10:00"),
                                 slot(111, task: 44, "2027-03-30 11:30", "2027-03-30 12:30")])

        let result = hits(world, "aufgabe")

        XCTAssertEqual(result.hits.map(\.title),
                       ["Aufgabe slot", "Aufgabe pin", "Aufgabe frist", "Aufgabe alle", "Aufgabe nichts"])
        XCTAssertEqual(result.hits.map(\.time),
                       [Fx.at("2027-03-30 09:00"), Fx.at("2027-03-30 10:00"),
                        Fx.at("2027-03-30 11:00"), Fx.at("2027-03-30 11:30"), nil])
    }





    func test_aTitleMatchComesBeforeAMatchInAnotherField() {
        let world = snap(tasks: [task(50, "Steuer sortieren"),
                                 task(51, "Belege", note: "steuer heften"),
                                 task(52, "Alte Belege", steps: ["steuer suchen"])])

        let result = hits(world, "steuer")

        XCTAssertEqual(result.hits.map(\.title), ["Steuer sortieren", "Alte Belege", "Belege"])
        XCTAssertEqual(result.total, 3)
    }




    func test_A15_1_futureComesFirstSoonestThenThePastMostRecentThenTheTimeless() {
        let world = snap(tasks: [task(60, "Termin a", deadline: "2027-03-29 13:00"),
                                 task(61, "Termin b", deadline: "2027-03-30 09:00"),
                                 task(62, "Termin c", deadline: "2027-03-29 11:00"),
                                 task(63, "Termin d", deadline: "2027-03-28 09:00"),
                                 task(64, "Termin e"),
                                 task(65, "Termin f", deadline: "2027-03-29 12:00")])

        let result = hits(world, "termin")

        XCTAssertEqual(result.hits.map(\.title),
                       ["Termin f", "Termin a", "Termin b", "Termin c", "Termin d", "Termin e"])
        XCTAssertEqual(result.total, 6)
    }






    func test_aTimelessHitComesAfterThePastEvenWhenItsTitleSortsFirst() {
        let world = snap(tasks: [task(66, "Termin a"),
                                 task(67, "Termin b", deadline: "2027-03-28 09:00"),
                                 task(68, "Termin c", deadline: "2027-03-30 09:00")])

        let result = hits(world, "termin")

        XCTAssertEqual(result.hits.map(\.title), ["Termin c", "Termin b", "Termin a"])
        XCTAssertEqual(result.hits.map(\.time),
                       [Fx.at("2027-03-30 09:00"), Fx.at("2027-03-28 09:00"), nil],
                       "the premise: one of the three sits nowhere, and its title sorts first")
    }



    func test_twoHitsThatAgreeOnRankAndTimeAreOrderedByTheirFoldedTitle() {
        let world = snap(tasks: [task(70, "Birnen kaufen"), task(71, "Äpfel kaufen"),
                                 task(72, "Apfelsaft kaufen")])

        let result = hits(world, "kaufen")

        XCTAssertEqual(result.hits.map(\.title), ["Äpfel kaufen", "Apfelsaft kaufen", "Birnen kaufen"])
    }



    func test_aTaskComesBeforeAnEventWhenRankTimeAndTitleAllAgree() {



        var twin = event(90, "Vorlesung", "2027-03-30 08:00", "2027-03-30 09:30")
        twin.ekEventId = "00"
        let world = snap(tasks: [task(80, "Vorlesung", pinned: "2027-03-30 08:00")],
                         events: [twin])

        let result = hits(world, "vorlesung")

        XCTAssertEqual(result.hits.map(\.item),
                       [.task(id: Fx.id(80), status: .open),
                        .event(ekEventId: "00", isBlocker: false)])
    }





    func test_twoEventsThatShareAnIdentifierAreStillOrderedByTheirCalendar() {
        var uni = event(96, "Zettel termin", "2027-03-30 10:00", "2027-03-30 11:00")
        var privat = uni
        privat.calendarId = "cal-privat"
        uni.ekEventId = "ek-96"
        privat.ekEventId = "ek-96"
        let world = snap(events: [uni, privat])

        let result = hits(world, "zettel")

        XCTAssertEqual(result.hits.count, 2)
        XCTAssertEqual(result.hits.map(\.areaId), [Fx.id(51), Fx.id(1)])
    }






    func test_theFirstAreaThatNamesACalendarOwnsItsEvents() {
        var first = Fx.area(1, name: "Uni")
        first.sourceCalendarIds = ["cal-uni"]
        var second = Fx.area(51, name: "Privat")
        second.sourceCalendarIds = ["cal-uni", "cal-privat"]
        let world = snap(events: [event(98, "Zettel termin", "2027-03-30 10:00", "2027-03-30 11:00")],
                         areas: [first, second])

        let result = hits(world, "zettel")

        XCTAssertTrue(first.sourceCalendarIds.contains("cal-uni")
                      && second.sourceCalendarIds.contains("cal-uni"),
                      "the premise: both areas name the event's calendar")
        XCTAssertEqual(result.hits.map(\.areaId), [Fx.id(1)], "the first area, not the last")
    }





    func test_everyWordMustBeInTheEventsTitle() {
        let world = snap(events: [event(99, "Vorlesung Analysis", "2027-03-30 08:00",
                                        "2027-03-30 09:30")])

        XCTAssertEqual(hits(world, "vorlesung analysis").hits.map(\.title), ["Vorlesung Analysis"],
                       "both words stand in the title")
        let halfMatch = hits(world, "vorlesung statistik")
        XCTAssertEqual(halfMatch.hits.count, 0, "the second word is in no field an event has")
        XCTAssertEqual(halfMatch.total, 0)
    }





    func test_theLimitCutsAfterTheOrderAndTheTotalCountsEveryHit() {
        let world = snap(tasks: [task(91, "Liste 1"), task(92, "Liste 2"), task(93, "Liste 3"),
                                 task(94, "Liste 4"), task(95, "Liste 5")])

        let limits: [Int?] = [nil, 99, 2, 1, 0, -3]
        XCTAssertEqual(limits.map { hits(world, "liste", limit: $0).hits.count }, [5, 5, 2, 1, 0, 0])
        XCTAssertEqual(limits.map { hits(world, "liste", limit: $0).total }, [5, 5, 5, 5, 5, 5])
        XCTAssertEqual(hits(world, "liste", limit: 2).hits.map(\.title), ["Liste 1", "Liste 2"])
    }






    func test_A15_1_aTickedOffAreaHidesItsWorkAndADeletedAreaDoesNot() {
        let world = snap(tasks: [task(81, "Zettel uni", area: 1),
                                 task(82, "Zettel privat", area: 51),
                                 task(83, "Zettel weg", area: 61)],
                         events: [event(96, "Zettel termin uni", "2027-03-30 10:00", "2027-03-30 11:00"),
                                  event(97, "Zettel termin privat", "2027-03-30 12:00",
                                        "2027-03-30 13:00", cal: "cal-privat")])
        let ticked = AreaFilter(choices: [Fx.id(51): false])

        let filtered = hits(world, "zettel", filter: ticked)

        XCTAssertEqual(filtered.hits.map(\.title), ["Zettel termin uni", "Zettel uni", "Zettel weg"])
        XCTAssertEqual(filtered.total, 3)
        XCTAssertEqual(hits(world, "zettel").total, 5)
    }
}
