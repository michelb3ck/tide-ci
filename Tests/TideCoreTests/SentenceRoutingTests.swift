import XCTest
@testable import TideCore


















final class SentenceRoutingTests: XCTestCase {

    private let writer = Writer.device("test-device")
    private let now = Date(timeIntervalSince1970: 1_800_000_000)   


    private let marker = "<<question>>"

    private func reading(_ sentenceClass: SentenceClass, title: String = "Kino mit Lisa",
                         start: Date? = nil, hasClockTime: Bool = false, deadline: Date? = nil,
                         alternative: SentenceClass? = nil) -> SentenceReading {
        SentenceReading(sentenceClass: sentenceClass, title: title, start: start,
                        hasClockTime: hasClockTime, deadline: deadline, alternative: alternative,
                        signals: [])
    }


    private func sureEvent(title: String = "Kino mit Lisa", at start: Date? = nil,
                           deadline: Date? = nil) -> SentenceReading {
        reading(.event, title: title, start: start ?? now.addingTimeInterval(10 * 3600),
                hasClockTime: true, deadline: deadline)
    }

    private func route(_ reading: SentenceReading, eventMinutes: Int = 45) -> SentenceRouted {
        SentenceRouting.route(reading, now: now, by: writer, eventMinutes: eventMinutes,
                              question: { _ in self.marker })
    }


    private func route(_ reading: SentenceReading, eventMinutes: Int = 45,
                       asking question: @escaping (SentenceReading) -> String) -> SentenceRouted {
        SentenceRouting.route(reading, now: now, by: writer, eventMinutes: eventMinutes,
                              question: question)
    }




    private func equalButForId(_ a: TideTask, _ b: TideTask) -> Bool {
        var other = b
        other.meta.id = a.meta.id
        return a == other
    }



    func test_aSureEventWithAClockTimeBecomesAnEventDraft() throws {
        let at19 = now.addingTimeInterval(10 * 3600)
        let draft = try XCTUnwrap(route(sureEvent(at: at19)).asEvent,
                                  "a sure event with a clock time did not become an event draft")
        XCTAssertEqual(draft.title, "Kino mit Lisa", "the draft does not carry the reading's title")
        XCTAssertEqual(draft.start, at19, "the draft does not start at the time the sentence fixed")
    }



    func test_theDraftEndsTheHandedInMinutesAfterItsStart() throws {
        let at19 = now.addingTimeInterval(10 * 3600)
        let short = try XCTUnwrap(route(sureEvent(at: at19), eventMinutes: 45).asEvent,
                                  "the 45-minute event did not become a draft")
        XCTAssertEqual(short.end, at19.addingTimeInterval(45 * 60),
                       "the draft does not end 45 minutes after its start")
        let long = try XCTUnwrap(route(sureEvent(at: at19), eventMinutes: 90).asEvent,
                                 "the 90-minute event did not become a draft")
        XCTAssertEqual(long.end, at19.addingTimeInterval(90 * 60),
                       "the draft's length is not the one handed in")
    }



    func test_theDraftNamesNoCalendarAndNoPlaceAndIsNotAllDay() throws {
        let draft = try XCTUnwrap(route(sureEvent()).asEvent, "the sure event did not become a draft")
        XCTAssertNil(draft.calendarId, "this half chose a calendar, which is the EventKit half's")
        XCTAssertEqual(draft.place, "", "this half invented a place")
        XCTAssertFalse(draft.isAllDay, "a sentence with a clock time became an all-day event")
    }


    func test_theEventPathNeverAsksTheQuestion() throws {
        let routed = route(sureEvent(), asking: { _ in
            XCTFail("the event path asked the inbox question")
            return ""
        })
        XCTAssertNotNil(routed.asEvent, "the sure event did not take the event path")
    }



    func test_anEventsDeadlineIsDropped() throws {
        let at19 = now.addingTimeInterval(10 * 3600)
        let friday = now.addingTimeInterval(3 * 24 * 3600)
        let draft = try XCTUnwrap(route(sureEvent(at: at19, deadline: friday), eventMinutes: 45).asEvent,
                                  "the event with a deadline did not become a draft")
        XCTAssertEqual(draft.end, at19.addingTimeInterval(45 * 60),
                       "the reading's deadline was written as the event's end")
    }





    func test_aDayOnlyEventStillGoesToTheInbox() throws {
        let friday = now.addingTimeInterval(3 * 24 * 3600)
        let task = try XCTUnwrap(route(reading(.event, start: friday, hasClockTime: false)).asTask,
                                 "an event without a clock time became an event draft")
        XCTAssertEqual(task.status, .inbox, "a day-only event no longer asks")
        XCTAssertEqual(task.inboxQuestion, marker, "the inbox item asks nothing")
    }



    func test_anUnsureEventStillGoesToTheInbox() throws {
        let unsure = reading(.event, start: now.addingTimeInterval(10 * 3600),
                             hasClockTime: true, alternative: .task)
        let task = try XCTUnwrap(route(unsure).asTask, "an unsure event became an event draft")
        XCTAssertEqual(task.status, .inbox, "the rules were unsure and nobody is asked")
        XCTAssertEqual(task.inboxQuestion, marker, "the unsure item asks nothing")
    }

    func test_aSureTaskIsStillAnOpenTask() throws {
        let task = try XCTUnwrap(route(reading(.task, title: "Milch kaufen")).asTask,
                                 "a task became an event draft")
        XCTAssertEqual(task.status, .open, "a sure task that is not .open never reaches the list")
        XCTAssertNil(task.inboxQuestion, "a sure task carries no question")
        XCTAssertEqual(task.title, "Milch kaufen", "the record does not carry the reading's title")
    }



    func test_aPinnedTaskKeepsItsPinnedStart() throws {
        let at14 = now.addingTimeInterval(5 * 3600)
        let task = try XCTUnwrap(route(reading(.pinnedTask, title: "Zahnarzt", start: at14,
                                               hasClockTime: true)).asTask,
                                 "a pinned task became an event draft")
        XCTAssertEqual(task.status, .open, "a task with a time the user gave belongs in the list")
        XCTAssertEqual(task.pinnedStart, at14, "the time the sentence fixed is not on the record")
    }

    func test_aNoteStillGoesToTheInbox() throws {
        let task = try XCTUnwrap(route(reading(.note, title: "Idee für die Hausarbeit")).asTask,
                                 "a note became an event draft")
        XCTAssertEqual(task.status, .inbox, "a note has no home in the app either")
        XCTAssertEqual(task.inboxQuestion, marker, "the inbox item asks nothing")
    }



    func test_anEmptyTitleFallsThroughToTheTaskPath() throws {
        let blank = try XCTUnwrap(route(sureEvent(title: "")).asTask,
                                  "an event draft with no title was handed on as an event")
        XCTAssertEqual(blank.status, .inbox, "the fallen-through event no longer asks")
        let spaces = try XCTUnwrap(route(sureEvent(title: " \n\t ")).asTask,
                                   "a whitespace title is an empty title and must fall through")
        XCTAssertEqual(spaces.inboxQuestion, marker, "the fallen-through event asks nothing")
    }



    func test_nonPositiveEventMinutesFallThroughToTheTaskPath() throws {
        let zero = try XCTUnwrap(route(sureEvent(), eventMinutes: 0).asTask,
                                 "an event of zero minutes was handed on as an event")
        XCTAssertEqual(zero.status, .inbox, "the fallen-through event no longer asks")
        XCTAssertNotNil(route(sureEvent(), eventMinutes: -5).asTask,
                        "an event of negative length was handed on as an event")
    }



    func test_anEventWithAClockTimeButNoStartFallsThroughToTheTaskPath() throws {
        let task = try XCTUnwrap(route(reading(.event, start: nil, hasClockTime: true)).asTask,
                                 "an event without a start became an event draft")
        XCTAssertEqual(task.status, .inbox, "the event without a start no longer asks")
    }


    func test_theTaskPathIsTheRecordSentenceRecordMakes() throws {
        for sample in [reading(.task, title: "Milch kaufen"),
                       reading(.note, title: "Idee"),
                       reading(.event, start: now.addingTimeInterval(3600), hasClockTime: false),
                       reading(.pinnedTask, start: now.addingTimeInterval(3600), hasClockTime: true),
                       reading(.task, deadline: now.addingTimeInterval(3 * 24 * 3600))] {
            let routed = try XCTUnwrap(route(sample).asTask,
                                       "a reading of class \(sample.sentenceClass) left the task path")
            let direct = SentenceRecord.task(from: sample, now: now, by: writer,
                                             question: { _ in self.marker })
            XCTAssertTrue(equalButForId(routed, direct),
                          "the task path changed the record of \(sample.sentenceClass): "
                            + "\(routed) is not \(direct)")
        }
    }



    func test_theSameEventReadingAnswersTheSameDraftEveryTime() throws {
        let sample = sureEvent()
        let first = try XCTUnwrap(route(sample, eventMinutes: 45).asEvent, "the first call lost the event")
        let second = try XCTUnwrap(route(sample, eventMinutes: 45).asEvent, "the second call lost the event")
        XCTAssertEqual(first, second, "two calls on the same event reading answered differently")
    }

    func test_theSameTaskReadingAnswersTheSameRecordButForItsId() throws {
        let sample = reading(.task, title: "Milch kaufen")
        let first = try XCTUnwrap(route(sample).asTask, "the first call lost the task")
        let second = try XCTUnwrap(route(sample).asTask, "the second call lost the task")
        XCTAssertTrue(equalButForId(first, second),
                      "two calls on the same task reading answered differently: \(first) / \(second)")
    }



    private func draft(title: String = "Kino mit Lisa", start: Date, end: Date,
                       isAllDay: Bool = false) -> EventDraft {
        EventDraft(title: title, start: start, end: end, isAllDay: isAllDay)
    }


    func test_aDraftWithAnEmptyTitleHasAProblem() {
        let start = now
        XCTAssertEqual(draft(title: "", start: start, end: start.addingTimeInterval(3600)).problem,
                       "title is empty", "an untitled draft was called good")
        XCTAssertEqual(draft(title: " \n\t ", start: start, end: start.addingTimeInterval(3600)).problem,
                       "title is empty", "a whitespace title was called a title")
        XCTAssertEqual(draft(title: "", start: start, end: start).problem, "title is empty",
                       "a draft that is wrong twice does not answer about its title first")
    }


    func test_aDraftWhoseEndIsNotAfterItsStartHasAProblem() {
        let start = now
        XCTAssertEqual(draft(start: start, end: start).problem, "end is not after start",
                       "a draft of no length was called good")
        XCTAssertEqual(draft(start: start, end: start.addingTimeInterval(-60)).problem,
                       "end is not after start", "a draft that ends before it starts was called good")
        XCTAssertEqual(draft(start: start, end: start, isAllDay: true).problem,
                       "end is not after start", "an all-day draft of no length was called good")
    }

    func test_aGoodDraftHasNoProblem() {
        let start = now
        XCTAssertNil(draft(start: start, end: start.addingTimeInterval(45 * 60)).problem,
                     "a draft with a title and a length was called wrong")
        XCTAssertNil(draft(start: start, end: start.addingTimeInterval(24 * 3600), isAllDay: true).problem,
                     "an all-day draft that covers a day was called wrong")
    }





    func test_aReadSentenceTakesThePathTheRulesDescribe() throws {
        let zone = TimeZone(identifier: "Europe/Berlin")!
        let read = SentenceRules.read("Hausarbeit schreiben bis Freitag", now: now, timeZone: zone)
        let task = try XCTUnwrap(route(read).asTask, "a sure task read from a sentence became an event")
        XCTAssertEqual(task.title, read.title, "the record and the reading disagree about the title")
        XCTAssertEqual(task.deadline, read.deadline, "the reading's deadline did not reach the record")
        XCTAssertNotNil(read.deadline, "the fixture is a sentence with a deadline in it")
    }
}

private extension SentenceRouted {
    var asEvent: EventDraft? {
        if case .event(let draft) = self { return draft }
        return nil
    }

    var asTask: TideTask? {
        if case .task(let task) = self { return task }
        return nil
    }
}
