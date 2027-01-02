import Foundation


public enum SentenceRouted: Hashable, Sendable {
    case task(TideTask)
    case event(EventDraft)
}





public enum SentenceRouting {





    public static func route(_ reading: SentenceReading, now: Date, by writer: Writer,
                             eventMinutes: Int,
                             question: (SentenceReading) -> String) -> SentenceRouted {
        if reading.sentenceClass == .event,
           reading.alternative == nil,
           reading.hasClockTime,
           let start = reading.start {
            let draft = EventDraft(
                title: reading.title,
                start: start,
                end: start.addingTimeInterval(Double(eventMinutes) * 60),
                isAllDay: false,
                calendarId: nil,
                place: ""
            )
            if draft.problem == nil {
                return .event(draft)
            }
        }
        return .task(SentenceRecord.task(from: reading, now: now, by: writer, question: question))
    }
}
