import Foundation


public struct SlotMovedOutside: Hashable, Sendable {
    public var slotId: UUID
    public var taskId: UUID
    public var eventId: String
    public var newStart: Date
    public var newEnd: Date

    public init(slotId: UUID, taskId: UUID, eventId: String, newStart: Date, newEnd: Date) {
        self.slotId = slotId
        self.taskId = taskId
        self.eventId = eventId
        self.newStart = newStart
        self.newEnd = newEnd
    }
}


public struct SlotLostOutside: Hashable, Sendable {
    public var slotId: UUID
    public var taskId: UUID
    public var eventId: String

    public init(slotId: UUID, taskId: UUID, eventId: String) {
        self.slotId = slotId
        self.taskId = taskId
        self.eventId = eventId
    }
}


public struct CalendarReadBack: Hashable, Sendable {
    public var moved: [SlotMovedOutside]
    public var lost: [SlotLostOutside]


    public var unchanged: [UUID]

    public var withoutEvent: [UUID]




    public var withoutBaseline: [UUID]

    public init(moved: [SlotMovedOutside], lost: [SlotLostOutside], unchanged: [UUID],
                withoutEvent: [UUID], withoutBaseline: [UUID] = []) {
        self.moved = moved
        self.lost = lost
        self.unchanged = unchanged
        self.withoutEvent = withoutEvent
        self.withoutBaseline = withoutBaseline
    }
}







public enum CalendarSync {
















    public static func readBack(slots: [Slot], existing: [RawCalendarEvent],
                                lastWritten: [UUID: TimeWindow]) -> CalendarReadBack {
        var existingById: [String: RawCalendarEvent] = [:]
        existingById.reserveCapacity(existing.count)
        for row in existing where existingById[row.eventId] == nil {
            existingById[row.eventId] = row
        }

        var moved: [SlotMovedOutside] = []
        var lost: [SlotLostOutside] = []
        var unchanged: [UUID] = []
        var withoutEvent: [UUID] = []
        var withoutBaseline: [UUID] = []

        for slot in slots {
            guard !slot.meta.deleted else { continue }
            guard let eventId = slot.ekEventId else {
                withoutEvent.append(slot.meta.id)
                continue
            }
            guard let current = existingById[eventId] else {
                lost.append(SlotLostOutside(slotId: slot.meta.id, taskId: slot.taskId, eventId: eventId))
                continue
            }

            guard let written = lastWritten[slot.meta.id] else {
                withoutBaseline.append(slot.meta.id)
                continue
            }

            if current.start == written.start && current.end == written.end {
                unchanged.append(slot.meta.id)
            } else {
                moved.append(SlotMovedOutside(
                    slotId: slot.meta.id,
                    taskId: slot.taskId,
                    eventId: eventId,
                    newStart: current.start,
                    newEnd: current.end
                ))
            }
        }

        return CalendarReadBack(
            moved: moved,
            lost: lost,
            unchanged: unchanged,
            withoutEvent: withoutEvent,
            withoutBaseline: withoutBaseline
        )
    }



    public static func applyMove(_ move: SlotMovedOutside, to slot: Slot, task: TideTask,
                                 now: Date, writer: Writer) -> (slot: Slot, task: TideTask) {
        guard slot.meta.id == move.slotId, task.meta.id == move.taskId else {
            return (slot, task)
        }

        var nextSlot = slot
        nextSlot.start = move.newStart
        nextSlot.end = move.newEnd
        nextSlot.movedBy = .nutzer
        nextSlot.meta.updatedAt = now
        nextSlot.meta.updatedBy = writer

        var nextTask = task
        nextTask.pinnedStart = move.newStart
        nextTask.meta.updatedAt = now
        nextTask.meta.updatedBy = writer

        return (nextSlot, nextTask)
    }




    public static func applyLoss(_ loss: SlotLostOutside, to slot: Slot, task: TideTask,
                                 question: String, now: Date, writer: Writer) -> (slot: Slot, task: TideTask) {
        guard slot.meta.id == loss.slotId, task.meta.id == loss.taskId else {
            return (slot, task)
        }

        var nextSlot = slot
        nextSlot.meta.deleted = true
        nextSlot.meta.updatedAt = now
        nextSlot.meta.updatedBy = writer

        var nextTask = task
        nextTask.status = .inbox
        nextTask.inboxQuestion = question
        nextTask.pinnedStart = nil
        nextTask.meta.updatedAt = now
        nextTask.meta.updatedBy = writer

        return (nextSlot, nextTask)
    }
}
