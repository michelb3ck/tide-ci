import Foundation


public enum CalendarTarget: Hashable, Sendable {

    case existing(calendarId: String)

    case create(sourceName: String)

    case impossible
}


public struct SlotEventDraft: Hashable, Sendable {
    public var slotId: UUID
    public var title: String
    public var start: Date
    public var end: Date

    public var url: String

    public init(slotId: UUID, title: String, start: Date, end: Date, url: String) {
        self.slotId = slotId
        self.title = title
        self.start = start
        self.end = end
        self.url = url
    }
}


public struct SlotEventChange: Hashable, Sendable {
    public var eventId: String
    public var draft: SlotEventDraft

    public init(eventId: String, draft: SlotEventDraft) {
        self.eventId = eventId
        self.draft = draft
    }
}


public struct CalendarChanges: Hashable, Sendable {
    public var toCreate: [SlotEventDraft]
    public var toUpdate: [SlotEventChange]
    public var toDelete: [String]
    public var unchanged: [String]


    public var vanished: [UUID]

    public init(toCreate: [SlotEventDraft], toUpdate: [SlotEventChange], toDelete: [String],
                unchanged: [String], vanished: [UUID]) {
        self.toCreate = toCreate
        self.toUpdate = toUpdate
        self.toDelete = toDelete
        self.unchanged = unchanged
        self.vanished = vanished
    }
}



public enum CalendarWrite {




    private static let taskURLPrefix = "tyde://task/"






    public static func target(in calendars: [CalendarDescriptor]) -> CalendarTarget {
        if let existing = CalendarRead.tideCalendar(in: calendars) {
            return .existing(calendarId: existing.id)
        }
        let sources = CalendarRead.writable(calendars)
            .filter { !$0.isSubscribed }
            .map(\.sourceName)
        for name in CalendarRead.sourcesInOrder where sources.contains(name) {
            return .create(sourceName: name)
        }
        return .impossible
    }


    public static func draft(for slot: Slot, title: String) -> SlotEventDraft {
        SlotEventDraft(
            slotId: slot.meta.id,
            title: title,
            start: slot.start,
            end: slot.end,
            url: taskURLPrefix + slot.taskId.uuidString.lowercased()
        )
    }














    public static func changes(for slots: [Slot], titles: [UUID: String],
                               existing: [RawCalendarEvent], ours: Set<String>) -> CalendarChanges {
        var existingById: [String: RawCalendarEvent] = [:]
        existingById.reserveCapacity(existing.count)
        for row in existing where existingById[row.eventId] == nil {
            existingById[row.eventId] = row
        }

        var toCreate: [SlotEventDraft] = []
        var toUpdate: [SlotEventChange] = []
        var unchanged: [String] = []
        var vanished: [UUID] = []
        var claimed: Set<String> = []

        for slot in slots {
            guard let title = titles[slot.taskId] else { continue }
            let wanted = draft(for: slot, title: title)

            guard let eventId = slot.ekEventId else {
                toCreate.append(wanted)
                continue
            }

            guard claimed.insert(eventId).inserted else {



                toCreate.append(wanted)
                continue
            }
            guard let current = existingById[eventId] else {
                vanished.append(slot.meta.id)
                continue
            }

            if current.title == wanted.title && current.start == wanted.start && current.end == wanted.end {
                unchanged.append(eventId)
            } else {
                toUpdate.append(SlotEventChange(eventId: eventId, draft: wanted))
            }
        }

        let toDelete = Set(existingById.keys)
            .intersection(ours)
            .subtracting(claimed)
            .sorted()

        return CalendarChanges(
            toCreate: toCreate,
            toUpdate: toUpdate,
            toDelete: toDelete,
            unchanged: unchanged,
            vanished: vanished
        )
    }
}
