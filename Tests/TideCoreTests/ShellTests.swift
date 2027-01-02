import XCTest
@testable import TideCore





final class ShellTests: XCTestCase {


    private final class FakeDefaults: ShellDefaults {
        var values: [String: String] = [:]
        func string(forKey key: String) -> String? { values[key] }
        func set(_ value: String?, forKey key: String) {
            if let value { values[key] = value } else { values.removeValue(forKey: key) }
        }
    }




    func test_A4_7_appearanceHasThreeValuesAndSurvivesARestart() {
        XCTAssertEqual(Appearance.allCases, [.system, .light, .dark], "the order the settings show")
        XCTAssertEqual(Appearance.default, .system, "the app follows the device until it is told otherwise")

        let d = FakeDefaults()
        var state = ShellState(defaults: d)
        XCTAssertEqual(state.appearance, .system, "a device that was never asked follows the system")

        state.setAppearance(.dark, in: d)
        XCTAssertEqual(state.appearance, .dark)
        XCTAssertEqual(d.values[ShellState.appearanceKey], "dark", "written to the device's own store")


        let afterRestart = ShellState(defaults: d)
        XCTAssertEqual(afterRestart.appearance, .dark, "the choice survives a restart")
    }


    func test_A4_7_everyAppearanceRoundTripsThroughTheDeviceStore() {
        for appearance in Appearance.allCases {
            let d = FakeDefaults()
            var state = ShellState(defaults: d)
            state.setAppearance(appearance, in: d)
            XCTAssertEqual(ShellState(defaults: d).appearance, appearance, "\(appearance) came back wrong")
        }
    }



    func test_A4_7_anUnknownStoredAppearanceFallsBackToTheSystem() {
        let d = FakeDefaults()
        d.values[ShellState.appearanceKey] = "mitternacht"
        XCTAssertEqual(ShellState(defaults: d).appearance, .system)
        XCTAssertEqual(Appearance.stored(in: d), .system)
    }








    func test_theKeyTheLookIsStoredUnderIsPartOfTheContractWithTheDevice() {
        XCTAssertEqual(ShellState.appearanceKey, "shell.appearance",
                       "a device that stored its look under this key has to find it again")

        let d = FakeDefaults()
        var state = ShellState(defaults: d)
        state.setAppearance(.dark, in: d)

        XCTAssertEqual(d.values["shell.appearance"], "dark",
                       "written under the key itself, not only under whatever the constant says")
    }




    func test_A4_8_everyTabHasADistinctSpokenLabel() {
        let labels = ShellTab.allCases.map(\.accessibilityLabel)
        XCTAssertEqual(labels.count, 5)
        XCTAssertEqual(Set(labels).count, 5, "two entries read the same: \(labels)")
        for tab in ShellTab.allCases {
            let label = tab.accessibilityLabel
            XCTAssertFalse(label.isEmpty, "\(tab) has no spoken label")
            XCTAssertTrue(label.first?.isLetter == true,
                          "\(tab) is read as \"\(label)\": a sign is no label, VoiceOver needs a word")
        }
        XCTAssertNotEqual(ShellTab.add.accessibilityLabel, ShellTab.add.title,
                          "the + entry needs a label of its own, its title is only the icon")

        XCTAssertEqual(ShellTab.calendar.accessibilityLabel, "Kalender")
        XCTAssertEqual(ShellTab.tasks.accessibilityLabel, "Aufgaben")
        XCTAssertEqual(ShellTab.add.accessibilityLabel, "Neues anlegen",
                       "the + says what it does, not what it looks like")
        XCTAssertEqual(ShellTab.knowledge.accessibilityLabel, "Wissen")
        XCTAssertEqual(ShellTab.more.accessibilityLabel, "Mehr")
    }




    func test_theTabBarIsTheOneTheSpecGives() {
        XCTAssertEqual(ShellTab.allCases, [.calendar, .tasks, .add, .knowledge, .more])
        XCTAssertEqual(ShellTab.calendar.title, "Kalender")
        XCTAssertEqual(ShellTab.tasks.title, "Aufgaben")
        XCTAssertEqual(ShellTab.knowledge.title, "Wissen")
        XCTAssertEqual(ShellTab.more.title, "Mehr")
        XCTAssertTrue(ShellTab.add.title.isEmpty, "the + is an icon, not a word")
        for tab in ShellTab.allCases {
            XCTAssertFalse(tab.symbolName.isEmpty, "\(tab) has no icon")
        }

        XCTAssertEqual(ShellTab.calendar.symbolName, "calendar")
        XCTAssertEqual(ShellTab.tasks.symbolName, "checklist")
        XCTAssertEqual(ShellTab.add.symbolName, "plus.circle.fill")
        XCTAssertEqual(ShellTab.knowledge.symbolName, "book")
        XCTAssertEqual(ShellTab.more.symbolName, "ellipsis.circle")
        XCTAssertEqual(ShellTab.allCases.filter(\.isAction), [.add], "only the + opens something")
    }


    func test_theAppStartsOnTheCalendarTab() {
        let state = ShellState(defaults: FakeDefaults())
        XCTAssertEqual(ShellState.startTab, .calendar)
        XCTAssertEqual(state.selected, .calendar)
        XCTAssertFalse(state.isAddSheetOpen)
    }



    func test_thePlusOpensTheSheetAndKeepsTheTabWhereItWas() {
        var state = ShellState(defaults: FakeDefaults())
        state.select(.tasks)
        XCTAssertEqual(state.selected, .tasks)

        state.select(.add)
        XCTAssertEqual(state.selected, .tasks, "the + is no screen")
        XCTAssertTrue(state.isAddSheetOpen)

        state.closeAddSheet()
        XCTAssertFalse(state.isAddSheetOpen)
        XCTAssertEqual(state.selected, .tasks, "back where the user was")
    }


    func test_everyScreenTabCanBeSelected() {
        var state = ShellState(defaults: FakeDefaults())
        for tab in ShellTab.allCases where !tab.isAction {
            state.select(tab)
            XCTAssertEqual(state.selected, tab)
            XCTAssertFalse(state.isAddSheetOpen, "selecting \(tab) opened the + sheet")
        }
    }


    func test_theEmptyScreensHaveALineAndTheOthersDoNot() {
        XCTAssertEqual(ShellTab.allCases.filter { $0.emptyText != nil }, [.calendar, .tasks, .knowledge])
        for tab in [ShellTab.calendar, .tasks, .knowledge] {
            XCTAssertFalse(tab.emptyText?.isEmpty ?? true, "\(tab) has an empty empty-line")
        }
        XCTAssertNil(ShellTab.add.emptyText)
        XCTAssertNil(ShellTab.more.emptyText)

        XCTAssertEqual(ShellTab.calendar.emptyText, "Hier erscheint dein Kalender.")
        XCTAssertEqual(ShellTab.tasks.emptyText, "Hier erscheinen deine Aufgaben.")
        XCTAssertEqual(ShellTab.knowledge.emptyText, "Hier erscheint dein Wissen.")
    }



    func test_startingTheAppWritesNothingToTheDeviceStore() {
        let d = FakeDefaults()
        d.values[ShellState.appearanceKey] = "mitternacht"
        d.values["someone.elses.key"] = "keep me"
        _ = ShellState(defaults: d)
        XCTAssertEqual(d.values, [ShellState.appearanceKey: "mitternacht",
                                  "someone.elses.key": "keep me"],
                       "init wrote to the store: \(d.values)")

        let empty = FakeDefaults()
        _ = ShellState(defaults: empty)
        XCTAssertTrue(empty.values.isEmpty, "init wrote a default into an untouched store: \(empty.values)")
    }



    func test_selectingAScreenTabLeavesAnOpenSheetOpen() {
        var state = ShellState(defaults: FakeDefaults())
        state.select(.add)
        XCTAssertTrue(state.isAddSheetOpen)

        state.select(.knowledge)
        XCTAssertTrue(state.isAddSheetOpen, "selecting a tab closed the sheet the user opened")
        XCTAssertEqual(state.selected, .knowledge, "the tab under the sheet did change")
    }










    func test_A3_1_theBannerOfASavedSentenceSurvivesTheSheetClosing() {
        let record = sentenceTask("Milch kaufen")
        let saved = record.meta.id
        var state = ShellState(defaults: FakeDefaults())
        XCTAssertNil(state.savedSentenceTaskId, "a shell that saved nothing shows no banner")

        state.select(.add)
        state.sentenceSaved(record)
        XCTAssertEqual(state.savedSentenceTaskId, saved, "the banner names the task that was written")

        state.closeAddSheet()
        XCTAssertFalse(state.isAddSheetOpen)
        XCTAssertEqual(state.savedSentenceTaskId, saved,
                       "the banner went away with the sheet, which is the one thing it may not do")

        state.select(.tasks)
        XCTAssertEqual(state.savedSentenceTaskId, saved,
                       "the banner belongs to the shell, so another tab does not take it away")
    }




    func test_A3_1_theBannerGoesAwayOnUndoOnAendernAndOnTheNextSave() {
        let first = sentenceTask("Milch kaufen"), second = sentenceTask("Brötchen holen")
        var state = ShellState(defaults: FakeDefaults())

        state.sentenceSaved(first)
        state.sentenceUndone()
        XCTAssertNil(state.savedSentenceTaskId, "Rückgängig leaves no banner behind")

        state.sentenceSaved(first)
        state.savedSentenceOpened()
        XCTAssertNil(state.savedSentenceTaskId, "Ändern opened the form, so the banner is done")

        state.sentenceSaved(first)
        state.sentenceSaved(second)
        XCTAssertEqual(state.savedSentenceTaskId, second.meta.id,
                       "the second sentence has its own banner, and only one banner stands")
    }




    func test_A3_2_theBannerIsNotStoredAndARelaunchHasNone() {
        let d = FakeDefaults()
        var state = ShellState(defaults: d)
        state.sentenceSaved(sentenceTask("Müll rausbringen"))
        XCTAssertEqual(d.values, [:], "the banner was written to the device's store: \(d.values)")

        let afterRelaunch = ShellState(defaults: d)
        XCTAssertNil(afterRelaunch.savedSentenceTaskId, "a relaunch starts with no banner")
    }



    func test_A3_2_theBannerGoesWhenItsRecordIsGone() {
        let record = sentenceTask("Milch kaufen")
        var state = ShellState(defaults: FakeDefaults())
        state.sentenceSaved(record)

        XCTAssertEqual(state.bannerTask(in: [record])?.meta.id, record.meta.id,
                       "the banner does not find the record its sentence wrote")
        XCTAssertNil(state.bannerTask(in: []),
                     "the banner still stands over a record that is gone")
    }










    func test_A3_2_theBannerGoesWhenItsRecordWasChangedOrCompleted() {
        let record = sentenceTask("Milch kaufen")
        var state = ShellState(defaults: FakeDefaults())
        state.sentenceSaved(record)

        var done = record
        done.status = .done
        XCTAssertNil(state.bannerTask(in: [done]),
                     "the banner stands over a task the user has completed, so Rückgängig deletes it")

        var renamed = record
        renamed.title = "Hafermilch kaufen"
        XCTAssertNil(state.bannerTask(in: [renamed]),
                     "the banner stands over a task the user has renamed")

        var corrected = record
        corrected.durationMin = 45
        corrected.durationIsEstimate = false
        XCTAssertNil(state.bannerTask(in: [corrected]),
                     "the banner stands over a task whose duration the user has corrected")

        XCTAssertNotNil(state.bannerTask(in: [record, done, renamed]),
                        "the unchanged record is in the list, so the banner belongs there")



        var stranger = sentenceTask("Fahrrad reparieren")
        stranger.meta.id = UUID()
        XCTAssertEqual(state.bannerTask(in: [stranger, record])?.title, "Milch kaufen",
                       "the banner names whatever task is first in the list")
        XCTAssertNil(state.bannerTask(in: [stranger]),
                     "the banner stands although only another task is in the list")
    }













    func test_A3_2_theBannerSurvivesASyncConfirmationOfItsOwnRecord() {
        let record = sentenceTask("Milch kaufen")
        var state = ShellState(defaults: FakeDefaults())
        state.sentenceSaved(record)

        var confirmed = record
        confirmed.meta.version = 1
        XCTAssertNotNil(state.bannerTask(in: [confirmed]),
                        "the banner went away because the server counted the write")



        confirmed.meta.updatedBy = .device("iphone")
        XCTAssertNotNil(state.bannerTask(in: [confirmed]),
                        "the banner went away because the server named the writer its own way")


        confirmed.title = "Hafermilch kaufen"
        XCTAssertNil(state.bannerTask(in: [confirmed]),
                     "the banner stands over a record the user has renamed")


        var tombstoned = record
        tombstoned.meta.deleted = true
        XCTAssertNil(state.bannerTask(in: [tombstoned]),
                     "the banner stands over a record that is deleted")
    }









    func test_A3_2_theBannerSurvivesTheAppPlanningTheRecordItself() {
        let record = sentenceTask("Milch kaufen")
        var state = ShellState(defaults: FakeDefaults())
        state.sentenceSaved(record)





        var planned = record
        planned.status = .planned
        planned.meta.updatedAt = record.meta.updatedAt.addingTimeInterval(0.001)
        XCTAssertNotNil(state.bannerTask(in: [planned]),
                        "the banner went away because the app gave the task a place")
        state.savedSentenceChecked(in: [planned])
        XCTAssertNotNil(state.bannerTask(in: [planned]),
                        "the check that keeps the saved copy in step ended the offer instead")
        XCTAssertEqual(state.savedSentence?.status, .planned,
                       "the saved copy did not follow the record the app wrote")


        var replanned = planned
        replanned.meta.updatedAt = planned.meta.updatedAt.addingTimeInterval(60)
        state.savedSentenceChecked(in: [replanned])
        XCTAssertNotNil(state.bannerTask(in: [replanned]),
                        "the second planning pass took the banner away")

        for gone in [TaskStatus.done, .dropped, .inbox] {
            var answered = record
            answered.status = gone
            XCTAssertNil(state.bannerTask(in: [answered]),
                         "the banner stands over a task the user has put into \(gone)")
        }


        var asked = sentenceTask("Kino mit Lisa")
        asked.status = .inbox
        var answeredState = ShellState(defaults: FakeDefaults())
        answeredState.sentenceSaved(asked)
        var nowOpen = asked
        nowOpen.status = .open
        XCTAssertNil(answeredState.bannerTask(in: [nowOpen]),
                     "the banner stands although the user has answered the inbox question")
    }









    func test_A3_2_aBannerThatWentAwayDoesNotComeBackWhenAnEditIsTakenBack() {
        let record = sentenceTask("Milch kaufen")
        var state = ShellState(defaults: FakeDefaults())
        state.sentenceSaved(record)

        var edited = record
        edited.important = true
        edited.meta.updatedAt = record.meta.updatedAt.addingTimeInterval(60)
        XCTAssertNil(state.bannerTask(in: [edited]),
                     "the banner stands over a task the user has just marked important")
        state.savedSentenceChecked(in: [edited])
        XCTAssertNil(state.savedSentence,
                     "the offer is still there although the user has changed the record")

        var takenBack = edited
        takenBack.important = false
        takenBack.meta.updatedAt = record.meta.updatedAt.addingTimeInterval(120)
        state.savedSentenceChecked(in: [takenBack])
        XCTAssertNil(state.bannerTask(in: [takenBack]),
                     "the banner came back when the edit was taken back, and \"Rückgängig\" would "
                     + "now throw away two edits of the user's own")







        var afresh = ShellState(defaults: FakeDefaults())
        afresh.sentenceSaved(record)
        afresh.savedSentenceChecked(in: [])
        XCTAssertNil(afresh.savedSentence,
                     "the offer outlived the record it names")
        var revived = record
        revived.meta.updatedAt = record.meta.updatedAt.addingTimeInterval(300)
        afresh.savedSentenceChecked(in: [revived])
        XCTAssertNil(afresh.bannerTask(in: [revived]),
                     "the banner came back with the record, over a delete the user asked for")
    }



    private func sentenceTask(_ title: String) -> TideTask {
        var task = TaskDraft.empty(now: Date(timeIntervalSince1970: 1_800_000_000),
                                   by: .device("test-device"))
        task.title = title
        return task
    }
}
