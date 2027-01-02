import Foundation


public struct EventDraft: Hashable, Sendable {
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool

    public var calendarId: String?

    public var place: String

    public init(title: String, start: Date, end: Date, isAllDay: Bool = false,
                calendarId: String? = nil, place: String = "") {
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.calendarId = calendarId
        self.place = place
    }


    public var problem: String? {
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "title is empty"
        }
        if end <= start {
            return "end is not after start"
        }
        return nil
    }
}
