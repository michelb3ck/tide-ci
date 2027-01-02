import XCTest
@testable import TideCore







final class AreaFilterTests: XCTestCase {


    private final class FakeDefaults: ShellDefaults {
        var values: [String: String] = [:]
        func string(forKey key: String) -> String? { values[key] }
        func set(_ value: String?, forKey key: String) {
            if let value { values[key] = value } else { values.removeValue(forKey: key) }
        }
    }


    private func area(_ n: Int, visibleByDefault: Bool = true, calendars: [String] = [],
                      deleted: Bool = false) -> Area {
        var a = Fx.area(n, name: "Bereich \(n)")
        a.visibleByDefault = visibleByDefault
        a.sourceCalendarIds = calendars
        a.meta.deleted = deleted
        return a
    }

    private func task(_ n: Int, area: Int?) -> TideTask {
        var t = Fx.task(n, title: "Aufgabe \(n)")
        t.areaId = area.map(Fx.id)
        return t
    }

    private func slot(_ n: Int, task: Int) -> Slot {
        Slot(meta: Fx.meta(n), taskId: Fx.id(task), start: Fx.at("2027-03-29 10:00"),
             end: Fx.at("2027-03-29 11:00"), ekEventId: nil, state: .planned, movedBy: nil)
    }

    private func event(_ n: Int, calendar: String) -> ExternalEvent {
        var e = Fx.event(n, start: "2027-03-29 10:00", end: "2027-03-29 11:00")
        e.calendarId = calendar
        return e
    }




    func test_A4_5_anAreaWithoutAChoiceFollowsItsOwnDefault() {
        let d = FakeDefaults()
        let filter = AreaFilter(defaults: d)
        XCTAssertTrue(filter.choices.isEmpty, "a device that was never asked has no choice stored")
        XCTAssertTrue(filter.isVisible(area(1, visibleByDefault: true)))
        XCTAssertFalse(filter.isVisible(area(2, visibleByDefault: false)))
        XCTAssertNil(d.values[AreaFilter.choiceKey], "reading stores nothing")
    }


    func test_A4_5_aChoiceBeatsTheDefaultAndSurvivesARestart() {
        let d = FakeDefaults()
        let shown = area(1, visibleByDefault: true), hiddenByDefault = area(2, visibleByDefault: false)
        var filter = AreaFilter(defaults: d)

        filter.setVisible(false, for: shown.meta.id, in: d)
        filter.setVisible(true, for: hiddenByDefault.meta.id, in: d)
        XCTAssertFalse(filter.isVisible(shown), "the user unticked it")
        XCTAssertTrue(filter.isVisible(hiddenByDefault), "the user ticked it on")
        XCTAssertNotNil(d.values[AreaFilter.choiceKey], "written to the device's own store, in that call")


        let afterRestart = AreaFilter(defaults: d)
        XCTAssertFalse(afterRestart.isVisible(shown), "the choice survives a restart")
        XCTAssertTrue(afterRestart.isVisible(hiddenByDefault), "the choice survives a restart")
        XCTAssertEqual(afterRestart.choices, filter.choices)
    }


    func test_A4_5_clearingAChoiceGoesBackToTheDefault() {
        let d = FakeDefaults()
        let a = area(1, visibleByDefault: false)
        var filter = AreaFilter(defaults: d)

        filter.setVisible(true, for: a.meta.id, in: d)
        XCTAssertTrue(filter.isVisible(a))

        filter.clearChoice(for: a.meta.id, in: d)
        XCTAssertFalse(filter.isVisible(a), "back to visibleByDefault")
        XCTAssertTrue(filter.choices.isEmpty)
        XCTAssertTrue(AreaFilter(defaults: d).choices.isEmpty, "and the store knows it too")
    }









    func test_A4_5_theStoredFormIsStableAndSorted() {
        let d = FakeDefaults()
        var filter = AreaFilter(defaults: d)
        let ids = ["F0000000-0000-4000-8000-00000000000A", "10000000-0000-4000-8000-00000000000B",
                   "A0000000-0000-4000-8000-00000000000C", "30000000-0000-4000-8000-00000000000D",
                   "E0000000-0000-4000-8000-00000000000E", "20000000-0000-4000-8000-00000000000F",
                   "C0000000-0000-4000-8000-000000000001", "40000000-0000-4000-8000-000000000002"]
            .map { UUID(uuidString: $0)! }
        for (i, id) in ids.enumerated() {
            filter.setVisible(i.isMultiple(of: 2), for: id, in: d)
        }

        let expected = ids.enumerated()
            .map { (text: "\($0.element.uuidString.lowercased()):\($0.offset.isMultiple(of: 2) ? "1" : "0")",
                    key: $0.element.uuidString.lowercased()) }
            .sorted { $0.key < $1.key }
            .map(\.text)
            .joined(separator: ",")
        XCTAssertEqual(d.values[AreaFilter.choiceKey], expected, "sorted by the lowercase id, not by when it was ticked")
        XCTAssertEqual(filter.storedValue, d.values[AreaFilter.choiceKey])
        XCTAssertFalse(filter.storedValue.contains(where: { $0.isUppercase }), "the stored ids are lowercase")


        let upper = FakeDefaults()
        upper.values[AreaFilter.choiceKey] = "F0000000-0000-4000-8000-00000000000A:0"
        XCTAssertEqual(AreaFilter(defaults: upper).choices, [ids[0]: false], "ids are read case-insensitively")
    }


    func test_A4_5_aStoredValueFromAnotherVersionIsIgnoredEntryByEntry() {
        let good = Fx.id(1).uuidString.lowercased()
        let cases: [String: [UUID: Bool]] = [
            "": [:],
            "nonsense": [:],
            "\(good)": [:],                                   
            "\(good):": [:],                                  
            "\(good):yes": [:],                               
            "\(good):2": [:],                                 
            "not-a-uuid:1": [:],                              
            "\(good):1,broken,:0,x:9": [Fx.id(1): true],      
            ",,\(good):0,,": [Fx.id(1): false],               
            "\(Fx.id(1).uuidString.uppercased()):1": [Fx.id(1): true],   
            "\(good):0,\(good):1": [Fx.id(1): true],          
            "\(good):1:x": [:],                               
            "\(good)::1": [:],                                
        ]
        for (stored, expected) in cases {
            let d = FakeDefaults()
            d.values[AreaFilter.choiceKey] = stored
            XCTAssertEqual(AreaFilter(defaults: d).choices, expected, "stored: \(stored.isEmpty ? "<empty>" : stored)")
        }
    }


    func test_A4_5_aDeletedAreaIsNeverVisible() {
        let d = FakeDefaults()
        let gone = area(1, visibleByDefault: true, deleted: true)
        var filter = AreaFilter(defaults: d)
        XCTAssertFalse(filter.isVisible(gone), "a deleted area is gone, not hidden")

        filter.setVisible(true, for: gone.meta.id, in: d)
        XCTAssertFalse(filter.isVisible(gone), "even when something says it is shown")
        XCTAssertEqual(filter.hiddenIds(in: [gone]), [gone.meta.id])
    }


    func test_A4_5_aChoiceForAnUnknownAreaIsKept() {
        let d = FakeDefaults()
        var filter = AreaFilter(defaults: d)
        filter.setVisible(false, for: Fx.id(99), in: d)

        XCTAssertEqual(filter.visibleAreas([area(1)]).map(\.meta.id), [Fx.id(1)], "it filters nothing away")
        XCTAssertEqual(AreaFilter(defaults: d).choices, [Fx.id(99): false], "and it is still there after a restart")
    }




    func test_A4_5_hiddenAreasVanishFromTheAreaList() {
        let d = FakeDefaults()
        let areas = [area(1, visibleByDefault: true), area(2, visibleByDefault: false),
                     area(3, visibleByDefault: true), area(4, visibleByDefault: true, deleted: true)]
        var filter = AreaFilter(defaults: d)
        filter.setVisible(false, for: Fx.id(3), in: d)

        XCTAssertEqual(filter.visibleAreas(areas).map(\.meta.id), [Fx.id(1)], "kept in the given order")
        XCTAssertEqual(filter.hiddenIds(in: areas), [Fx.id(2), Fx.id(3), Fx.id(4)])
    }


    func test_A4_5_hiddenAreasVanishFromTasks() {
        let d = FakeDefaults()
        let areas = [area(1), area(2)]
        var filter = AreaFilter(defaults: d)
        filter.setVisible(false, for: Fx.id(2), in: d)

        let tasks = [task(10, area: 1), task(11, area: 2), task(12, area: nil), task(13, area: 99)]
        XCTAssertEqual(filter.visibleTasks(tasks, areas: areas).map(\.meta.id),
                       [Fx.id(10), Fx.id(12), Fx.id(13)],
                       "hidden area gone; no area and an unknown area stay")
    }


    func test_A4_5_hiddenAreasVanishFromSlotsThroughTheirTask() {
        let d = FakeDefaults()
        let areas = [area(1), area(2)]
        var filter = AreaFilter(defaults: d)
        filter.setVisible(false, for: Fx.id(2), in: d)

        let tasks = [task(10, area: 1), task(11, area: 2)]
        let slots = [slot(20, task: 10), slot(21, task: 11), slot(22, task: 77)]
        XCTAssertEqual(filter.visibleSlots(slots, allTasks: tasks, areas: areas).map(\.meta.id),
                       [Fx.id(20), Fx.id(22)],
                       "the slot of a hidden task is gone; a slot whose task is unknown stays")
    }



    func test_A4_5_anEventVanishesOnlyWhenEveryAreaThatClaimsItsCalendarIsHidden() {
        let d = FakeDefaults()
        let uni = area(1, calendars: ["cal-uni", "cal-shared"])
        let arbeit = area(2, calendars: ["cal-arbeit", "cal-shared"])
        let areas = [uni, arbeit]
        var filter = AreaFilter(defaults: d)
        filter.setVisible(false, for: arbeit.meta.id, in: d)

        let events = [event(30, calendar: "cal-uni"), event(31, calendar: "cal-arbeit"),
                      event(32, calendar: "cal-shared"), event(33, calendar: "cal-private")]
        XCTAssertEqual(filter.visibleEvents(events, areas: areas).map(\.ekEventId),
                       ["ek-30", "ek-32", "ek-33"],
                       "the shared calendar stays because Uni still claims it; a calendar no area claims stays")

        filter.setVisible(false, for: uni.meta.id, in: d)
        XCTAssertEqual(filter.visibleEvents(events, areas: areas).map(\.ekEventId), ["ek-33"],
                       "now every area that claims cal-uni and cal-shared is hidden")
    }








    func test_A4_5_aDeletedAreaDoesNotTakeItsContentWithIt() {
        let d = FakeDefaults()
        let gone = area(1, calendars: ["cal-gone"], deleted: true)
        let filter = AreaFilter(defaults: d)

        XCTAssertFalse(filter.isVisible(gone), "the area itself is gone")
        XCTAssertTrue(filter.visibleAreas([gone]).isEmpty, "and it is in no list")

        let tasks = [task(10, area: 1)]
        let slots = [slot(20, task: 10)]
        let events = [event(30, calendar: "cal-gone")]
        XCTAssertEqual(filter.visibleTasks(tasks, areas: [gone]).map(\.meta.id), [Fx.id(10)],
                       "the task of a deleted area stays: there is no tick that could bring it back")
        XCTAssertEqual(filter.visibleSlots(slots, allTasks: tasks, areas: [gone]).map(\.meta.id), [Fx.id(20)],
                       "and so does its slot")
        XCTAssertEqual(filter.visibleEvents(events, areas: [gone]).map(\.ekEventId), ["ek-30"],
                       "a calendar whose only area is deleted is claimed by nobody")
    }







    func test_A4_5_tasksAndSlotsCanBeAskedForTogether() {
        let d = FakeDefaults()
        let areas = [area(1), area(2)]
        var filter = AreaFilter(defaults: d)
        filter.setVisible(false, for: Fx.id(2), in: d)

        let tasks = [task(10, area: 1), task(11, area: 2)]
        let slots = [slot(20, task: 10), slot(21, task: 11)]
        let shown = filter.visible(tasks: tasks, slots: slots, areas: areas)

        XCTAssertEqual(shown.tasks.map(\.meta.id), [Fx.id(10)])
        XCTAssertEqual(shown.slots.map(\.meta.id), [Fx.id(20)], "the hidden task's slot is gone with it")
        XCTAssertEqual(shown.tasks, filter.visibleTasks(tasks, areas: areas))
        XCTAssertEqual(shown.slots, filter.visibleSlots(slots, allTasks: tasks, areas: areas))
    }







    func test_A4_5_aSecondFilterDoesNotOverwriteTheFirstsChoice() {
        let d = FakeDefaults()
        var one = AreaFilter(defaults: d)
        var two = AreaFilter(defaults: d)

        one.setVisible(false, for: Fx.id(1), in: d)
        two.setVisible(false, for: Fx.id(2), in: d)

        XCTAssertEqual(AreaFilter(defaults: d).choices, [Fx.id(1): false, Fx.id(2): false],
                       "both ticks are in the store")
        XCTAssertEqual(two.choices, [Fx.id(1): false, Fx.id(2): false],
                       "and the writer knows what it really wrote")


        two.clearChoice(for: Fx.id(2), in: d)
        XCTAssertEqual(AreaFilter(defaults: d).choices, [Fx.id(1): false])
    }








    func test_A4_5_aClearDoesNotDropAChoiceTheHolderNeverSaw() {
        let d = FakeDefaults()
        var one = AreaFilter(defaults: d)      
        var two = AreaFilter(defaults: d)

        two.setVisible(false, for: Fx.id(2), in: d)
        XCTAssertEqual(one.choices, [:], "the premise: this holder has not seen that tick")

        one.clearChoice(for: Fx.id(1), in: d)  

        XCTAssertEqual(AreaFilter(defaults: d).choices, [Fx.id(2): false],
                       "the other holder's tick is still in the store")
        XCTAssertEqual(one.choices, [Fx.id(2): false],
                       "and the writer knows what it really wrote")
    }







    func test_A4_5_clearingTheLastChoiceRemovesTheKeyFromTheStore() {
        let d = FakeDefaults()
        var filter = AreaFilter(defaults: d)

        filter.setVisible(false, for: Fx.id(1), in: d)
        XCTAssertEqual(d.values[AreaFilter.choiceKey], "\(Fx.id(1).uuidString.lowercased()):0")

        filter.clearChoice(for: Fx.id(1), in: d)
        XCTAssertNil(d.values[AreaFilter.choiceKey], "no key, not an empty value")
        XCTAssertEqual(filter.storedValue, "")
    }



    func test_A4_5_everyAreaMayBeHidden() {
        let d = FakeDefaults()
        let areas = [area(1), area(2)]
        var filter = AreaFilter(defaults: d)
        for a in areas { filter.setVisible(false, for: a.meta.id, in: d) }

        XCTAssertTrue(filter.visibleAreas(areas).isEmpty, "no floor")
        XCTAssertTrue(filter.visibleTasks([task(10, area: 1)], areas: areas).isEmpty)
    }
}
