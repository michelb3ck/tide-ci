import XCTest
@testable import TideCore














final class SentenceRecordTests: XCTestCase {

    private let writer = Writer.device("test-device")
    private let now = Date(timeIntervalSince1970: 1_800_000_000)   


    private let marker = "<<question>>"

    private func reading(_ sentenceClass: SentenceClass, title: String = "Milch kaufen",
                         start: Date? = nil, hasClockTime: Bool = false, deadline: Date? = nil,
                         alternative: SentenceClass? = nil) -> SentenceReading {
        SentenceReading(sentenceClass: sentenceClass, title: title, start: start,
                        hasClockTime: hasClockTime, deadline: deadline, alternative: alternative,
                        signals: [])
    }

    private func record(_ reading: SentenceReading) -> TideTask {
        SentenceRecord.task(from: reading, now: now, by: writer, question: { _ in self.marker })
    }




    func test_A3_1_aSureTaskIsOpenAndAsksNothing() {
        let task = record(reading(.task))
        XCTAssertEqual(task.status, .open, "a sure task that is not .open never reaches the list")
        XCTAssertNil(task.inboxQuestion, "a sure task carries no question")
        XCTAssertEqual(task.title, "Milch kaufen", "the record does not carry the reading's title")
        XCTAssertEqual(task.createdVia, .app, "the record does not say where it came from")
        XCTAssertEqual(task.meta.updatedBy, writer, "the record does not say who wrote it")
    }


    func test_A3_1_aPinnedTaskIsOpenToo() {
        let task = record(reading(.pinnedTask, start: now, hasClockTime: true))
        XCTAssertEqual(task.status, .open, "a task with a time the user gave belongs in the list")
    }











    func test_A3_1_anEventLandsInTheInboxWithItsQuestion() {
        let task = record(reading(.event, title: "Kino mit Lisa"))
        XCTAssertEqual(task.status, .inbox, "an event has no home in the app, so it has to ask")
        XCTAssertEqual(task.inboxQuestion, marker, "the inbox item asks nothing")
    }

    func test_A3_1_aNoteLandsInTheInboxWithItsQuestion() {
        let task = record(reading(.note, title: "Idee für die Hausarbeit"))
        XCTAssertEqual(task.status, .inbox, "a note has no home in the app either")
        XCTAssertEqual(task.inboxQuestion, marker, "the inbox item asks nothing")
    }



    func test_A3_1_anUnsureReadingLandsInTheInboxWithItsQuestion() {
        let task = record(reading(.task, alternative: .note))
        XCTAssertEqual(task.status, .inbox, "the rules were unsure and nobody is asked")
        XCTAssertEqual(task.inboxQuestion, marker, "the unsure item asks nothing")
    }




    func test_A3_1_aClockTimeBecomesThePinnedStart() {
        let at14 = now.addingTimeInterval(5 * 3600)
        let task = record(reading(.pinnedTask, start: at14, hasClockTime: true))
        XCTAssertEqual(task.pinnedStart, at14, "the time the sentence fixed is not on the record")
    }




    func test_A3_1_aDayWithoutAClockTimeIsNotPinned() {
        let tomorrow = now.addingTimeInterval(24 * 3600)
        let task = record(reading(.task, start: tomorrow, hasClockTime: false))
        XCTAssertNil(task.pinnedStart, "a day the user named was pinned as if it were a time")
    }


    func test_A3_1_aDeadlineIsCarriedAsADeadline() {
        let friday = now.addingTimeInterval(3 * 24 * 3600)
        let task = record(reading(.task, title: "Hausarbeit schreiben", deadline: friday))
        XCTAssertEqual(task.deadline, friday, "the deadline the sentence named is not on the record")
        XCTAssertNil(task.pinnedStart, "a deadline was written as a start")
        XCTAssertFalse(task.deadlineHard, "nothing in the sentence said the deadline is hard")
    }


    func test_A3_1_anInboxItemKeepsTheTimeItsSentenceNamed() {
        let at20 = now.addingTimeInterval(10 * 3600)
        let task = record(reading(.event, title: "Kino mit Lisa", start: at20, hasClockTime: true))
        XCTAssertEqual(task.status, .inbox, "an event still has to ask")
        XCTAssertEqual(task.pinnedStart, at20, "the inbox item lost the time its sentence named")
    }






    func test_A3_1_aReadSentenceBecomesTheRecordTheRulesDescribe() {
        let zone = TimeZone(identifier: "Europe/Berlin")!
        let read = SentenceRules.read("Hausarbeit schreiben bis Freitag", now: now, timeZone: zone)
        let task = record(read)
        XCTAssertEqual(task.title, read.title, "the record and the reading disagree about the title")
        XCTAssertEqual(task.deadline, read.deadline, "the reading's deadline did not reach the record")
        XCTAssertNotNil(task.deadline, "the fixture is a sentence with a deadline in it")
        XCTAssertEqual(task.status, SentenceRecord.isUnsettled(read) ? .inbox : .open,
                       "the status does not follow the reading")
    }
}
