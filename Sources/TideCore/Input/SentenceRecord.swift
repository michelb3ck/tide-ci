import Foundation













public enum SentenceRecord {





















    public static func task(from reading: SentenceReading, now: Date, by writer: Writer,
                            question: (SentenceReading) -> String) -> TideTask {
        var task = TaskDraft.empty(now: now, by: writer)
        task.title = reading.title
        task.deadline = reading.deadline
        task.pinnedStart = reading.hasClockTime ? reading.start : nil
        task.createdVia = .app
        if isUnsettled(reading) {
            task.status = .inbox
            task.inboxQuestion = question(reading)
        } else {
            task.status = .open
        }
        return task
    }


    public static func isUnsettled(_ reading: SentenceReading) -> Bool {
        reading.alternative != nil
            || reading.sentenceClass == .event
            || reading.sentenceClass == .note
    }
}
