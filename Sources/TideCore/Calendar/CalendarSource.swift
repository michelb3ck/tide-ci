import Foundation



public struct CalendarDescriptor: Hashable, Sendable {
    public var id: String
    public var title: String

    public var isWritable: Bool


    public var isSubscribed: Bool
    public var sourceName: String

    public init(id: String, title: String, isWritable: Bool, isSubscribed: Bool, sourceName: String) {
        self.id = id; self.title = title; self.isWritable = isWritable
        self.isSubscribed = isSubscribed; self.sourceName = sourceName
    }
}


public enum CalendarAccessState: String, Hashable, Sendable, CaseIterable {
    case notDetermined, denied, writeOnly, full


    public var canRead: Bool { self == .full }





    public var canWrite: Bool { self == .full || self == .writeOnly }
}


public struct RawCalendarEvent: Hashable, Sendable {
    public var eventId: String
    public var calendarId: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool

    public init(eventId: String, calendarId: String, title: String, start: Date, end: Date, isAllDay: Bool) {
        self.eventId = eventId; self.calendarId = calendarId; self.title = title
        self.start = start; self.end = end; self.isAllDay = isAllDay
    }
}


public enum CalendarRead {




    public static let tideCalendarName = "Tyde"














    public static let sourcesInOrder = ["iCloud", "Local"]


    public static func writable(_ calendars: [CalendarDescriptor]) -> [CalendarDescriptor] {
        calendars.filter(\.isWritable)
    }









    public static func tideCalendar(in calendars: [CalendarDescriptor]) -> CalendarDescriptor? {
        let named = writable(calendars).filter { $0.title == tideCalendarName }
        for source in sourcesInOrder {
            if let own = named.first(where: { $0.sourceName == source }) { return own }
        }
        return nil
    }









    private struct Occurrence: Hashable {
        let ekEventId: String
        let start: Date
        let end: Date

        init(_ event: ExternalEvent) {
            self.ekEventId = event.ekEventId
            self.start = event.start
            self.end = event.end
        }
    }


    public static func externalEvents(from rows: [RawCalendarEvent],
                                      calendars: [CalendarDescriptor],
                                      blockerCalendarIds: Set<String>,
                                      tideCalendarId: String?) -> [ExternalEvent] {
        let knownCalendarIds = Set(calendars.map(\.id))
        let candidates = rows.compactMap { row -> ExternalEvent? in
            if let tideCalendarId, row.calendarId == tideCalendarId { return nil }
            guard knownCalendarIds.contains(row.calendarId) else { return nil }
            return ExternalEvent(
                ekEventId: row.eventId,
                calendarId: row.calendarId,
                title: row.title,
                start: row.start,
                end: row.end,
                isAllDay: row.isAllDay,
                isBlocker: blockerCalendarIds.contains(row.calendarId)
            )
        }.sorted {
            ($0.start, $0.end, $0.title, $0.ekEventId) < ($1.start, $1.end, $1.title, $1.ekEventId)
        }
        var seen: Set<Occurrence> = []
        return candidates.filter { seen.insert(Occurrence($0)).inserted }
    }
}
