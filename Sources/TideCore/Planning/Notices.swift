import Foundation


public enum NoticeSubject: Hashable, Sendable, Codable {
    case eventStart(ekEventId: String)
    case slotStart(slotId: UUID)
    case deadlineTight(taskId: UUID)


    public var sortKey: String {
        switch self {
        case let .eventStart(ekEventId):
            return "0:\(ekEventId)"
        case let .slotStart(slotId):
            return "1:\(slotId.uuidString)"
        case let .deadlineTight(taskId):
            return "2:\(taskId.uuidString)"
        }
    }
}


public enum NoticeAction: String, Codable, CaseIterable, Hashable, Sendable {
    case start, later, done
}

public struct Notice: Hashable, Sendable {
    public var subject: NoticeSubject
    public var fireAt: Date

    public var title: String

    public var areaId: UUID?
    public var actions: [NoticeAction]

    public var isReminder: Bool

    public init(subject: NoticeSubject, fireAt: Date, title: String, areaId: UUID?,
                actions: [NoticeAction], isReminder: Bool) {
        self.subject = subject
        self.fireAt = fireAt
        self.title = title
        self.areaId = areaId
        self.actions = actions
        self.isReminder = isReminder
    }
}


public struct NoticeBundle: Hashable, Sendable {
    public var fireAt: Date
    public var notices: [Notice]

    public init(fireAt: Date, notices: [Notice]) {
        self.fireAt = fireAt
        self.notices = notices
    }
}


public struct NoticeReceipt: Codable, Hashable, Sendable {
    public var subject: NoticeSubject
    public var deliveredAt: Date
    public var wasReminder: Bool
    public var reaction: NoticeAction?

    public init(subject: NoticeSubject, deliveredAt: Date, wasReminder: Bool, reaction: NoticeAction?) {
        self.subject = subject
        self.deliveredAt = deliveredAt
        self.wasReminder = wasReminder
        self.reaction = reaction
    }
}



public enum Notices {
    public static let bundleWindowMin = 5
    public static let reminderAfterMin = 10
    public static let defaultEventLeadMin = 10
    public static let horizonDays = 7
    public static let deadlineHorizonDays = 7
    public static let tightSlackMultiple = 2
    public static let maxBundles = 60

    private static let taskActions: [NoticeAction] = [.start, .later, .done]

    private enum ReceiptState {
        case finished
        case pendingReminder(deliveredAt: Date)
    }

    private struct DeadlineCandidate {
        var task: TideTask
        var deadline: Date
        var areaId: UUID?
        var needed: Int
    }

    public static func plan(_ snapshot: Snapshot, now: Date, receipts: [NoticeReceipt]) -> [NoticeBundle] {
        let zone = snapshot.timeZone ?? TimeZone(secondsFromGMT: 0)!
        let cal = TideCalendar.make(timeZone: zone)
        let horizonEnd = cal.date(byAdding: .day, value: horizonDays, to: now)
            ?? now.addingTimeInterval(Double(horizonDays) * 86_400)
        let deadlineHorizonEnd = cal.date(byAdding: .day, value: deadlineHorizonDays, to: now)
            ?? now.addingTimeInterval(Double(deadlineHorizonDays) * 86_400)

        let areasById = Dictionary(snapshot.areas.map { ($0.meta.id, $0) }, uniquingKeysWith: { first, _ in first })


        var areaByCalendarId: [String: Area] = [:]
        for area in snapshot.areas where !area.meta.deleted {
            for calendarId in area.sourceCalendarIds where areaByCalendarId[calendarId] == nil {
                areaByCalendarId[calendarId] = area
            }
        }
        for area in snapshot.areas where area.meta.deleted {
            for calendarId in area.sourceCalendarIds where areaByCalendarId[calendarId] == nil {
                areaByCalendarId[calendarId] = area
            }
        }

        let tasksById = Dictionary(snapshot.tasks.map { ($0.meta.id, $0) }, uniquingKeysWith: { first, _ in first })
        let kindsById = Dictionary(snapshot.kinds.map { ($0.meta.id, $0) }, uniquingKeysWith: { first, _ in first })

        var receiptStateBySubject: [NoticeSubject: ReceiptState] = [:]
        for receipt in receipts {
            if receipt.wasReminder || receipt.reaction != nil {
                receiptStateBySubject[receipt.subject] = .finished
            } else {
                switch receiptStateBySubject[receipt.subject] {
                case .finished:
                    break
                case let .pendingReminder(existing):
                    if receipt.deliveredAt < existing {
                        receiptStateBySubject[receipt.subject] = .pendingReminder(deliveredAt: receipt.deliveredAt)
                    }
                case nil:
                    receiptStateBySubject[receipt.subject] = .pendingReminder(deliveredAt: receipt.deliveredAt)
                }
            }
        }





        func kindAllows(_ task: TideTask) -> Bool {
            guard let id = task.kindId, let kind = kindsById[id], !kind.meta.deleted else { return true }
            return !kind.notifySilent
        }

        func taskArea(_ task: TideTask) -> (allowed: Bool, areaId: UUID?) {
            guard let id = task.areaId, let area = areasById[id] else {
                return (true, nil)
            }
            guard !area.meta.deleted, area.notifyTasks else {
                return (false, nil)
            }
            return (true, area.meta.id)
        }

        func resolveNotice(subject: NoticeSubject, initialFireAt: Date, title: String, areaId: UUID?,
                           actions: [NoticeAction]) -> Notice? {
            switch receiptStateBySubject[subject] {
            case .finished:
                return nil
            case let .pendingReminder(deliveredAt):
                guard !actions.isEmpty else { return nil }


                let fireAt = max(deliveredAt.addingTimeInterval(Double(reminderAfterMin) * 60), now)
                return Notice(subject: subject, fireAt: fireAt, title: title, areaId: areaId,
                              actions: actions, isReminder: true)
            case nil:
                guard initialFireAt >= now else { return nil }
                return Notice(subject: subject, fireAt: initialFireAt, title: title, areaId: areaId,
                              actions: actions, isReminder: false)
            }
        }

        var noticesBySubject: [NoticeSubject: Notice] = [:]


        for event in snapshot.events {
            guard !event.isAllDay else { continue }
            guard event.start >= now, event.start < horizonEnd else { continue }

            let leadMin: Int
            let areaId: UUID?
            if let area = areaByCalendarId[event.calendarId] {
                guard !area.meta.deleted, area.notifyEvents else { continue }
                leadMin = max(0, area.notifyLeadMin)
                areaId = area.meta.id
            } else {
                leadMin = defaultEventLeadMin
                areaId = nil
            }

            let subject = NoticeSubject.eventStart(ekEventId: event.ekEventId)
            let fireAt = event.start.addingTimeInterval(-Double(leadMin) * 60)
            guard let notice = resolveNotice(subject: subject, initialFireAt: fireAt, title: event.title,
                                             areaId: areaId, actions: []) else { continue }
            if let existing = noticesBySubject[subject] {
                if notice.fireAt < existing.fireAt
                    || (notice.fireAt == existing.fireAt && notice.title < existing.title) {
                    noticesBySubject[subject] = notice
                }
            } else {
                noticesBySubject[subject] = notice
            }
        }


        var doneMinutesByTask: [UUID: Int] = [:]
        var activeSlotsByTask: [UUID: [Slot]] = [:]

        for slot in snapshot.slots where !slot.meta.deleted {
            switch slot.state {
            case .done:
                doneMinutesByTask[slot.taskId, default: 0] += TimeWindow(start: slot.start, end: slot.end).minutes
            case .planned, .running:
                activeSlotsByTask[slot.taskId, default: []].append(slot)
                guard slot.start < horizonEnd else { continue }
                guard let task = tasksById[slot.taskId], !task.meta.deleted,
                      task.status == .open || task.status == .planned else { continue }
                guard kindAllows(task) else { continue }
                let resolved = taskArea(task)
                guard resolved.allowed else { continue }

                let subject = NoticeSubject.slotStart(slotId: slot.meta.id)
                guard let notice = resolveNotice(subject: subject, initialFireAt: slot.start, title: task.title,
                                                 areaId: resolved.areaId, actions: taskActions) else { continue }
                if noticesBySubject[subject] == nil {
                    noticesBySubject[subject] = notice
                }
            case .missed, .moved:
                break
            }
        }


        var deadlineCandidates: [DeadlineCandidate] = []
        var maxDeadline: Date?
        for task in snapshot.tasks {
            guard !task.meta.deleted, task.status == .open || task.status == .planned else { continue }
            guard let deadline = task.deadline, deadline >= now, deadline < deadlineHorizonEnd else { continue }
            guard kindAllows(task) else { continue }
            let resolved = taskArea(task)
            guard resolved.allowed else { continue }

            let subject = NoticeSubject.deadlineTight(taskId: task.meta.id)
            if case .finished = receiptStateBySubject[subject] { continue }

            let doneMin = doneMinutesByTask[task.meta.id] ?? 0
            let needed = max(0, task.durationMin - doneMin)
            guard needed > 0 else { continue }

            deadlineCandidates.append(DeadlineCandidate(task: task, deadline: deadline,
                                                        areaId: resolved.areaId, needed: needed))
            if let currentMax = maxDeadline {
                if deadline > currentMax { maxDeadline = deadline }
            } else {
                maxDeadline = deadline
            }
        }

        if !deadlineCandidates.isEmpty {


            let freeWindows: [TimeWindow]
            if let upper = maxDeadline, upper > now {
                let cache = AvailabilityCache(snapshot, from: now, to: upper)
                freeWindows = Availability.freeWindows(snapshot, from: now, to: upper, cache: cache)
            } else {
                freeWindows = []
            }

            var freePrefix = Array(repeating: 0, count: freeWindows.count + 1)
            for index in freeWindows.indices {
                freePrefix[index + 1] = freePrefix[index] + freeWindows[index].minutes
            }

            func freeMinutesBefore(_ deadline: Date) -> Int {
                guard deadline > now, !freeWindows.isEmpty else { return 0 }

                var low = 0
                var high = freeWindows.count
                while low < high {
                    let mid = low + (high - low) / 2
                    if freeWindows[mid].end <= deadline {
                        low = mid + 1
                    } else {
                        high = mid
                    }
                }
                var total = freePrefix[low]
                if low < freeWindows.count, freeWindows[low].start < deadline {
                    total += TimeWindow(start: freeWindows[low].start, end: deadline).minutes
                }
                return total
            }

            func plannedMinutesBefore(_ deadline: Date, for taskId: UUID) -> Int {
                guard deadline > now, let slots = activeSlotsByTask[taskId], !slots.isEmpty else { return 0 }
                var clipped: [TimeWindow] = []
                clipped.reserveCapacity(slots.count)
                for slot in slots {
                    let start = max(slot.start, now)
                    let end = min(slot.end, deadline)
                    if start < end {
                        clipped.append(TimeWindow(start: start, end: end))
                    }
                }
                guard !clipped.isEmpty else { return 0 }
                if clipped.count == 1 {
                    return clipped[0].minutes
                }
                clipped.sort { lhs, rhs in
                    if lhs.start != rhs.start { return lhs.start < rhs.start }
                    return lhs.end < rhs.end
                }
                var merged: [TimeWindow] = []
                merged.reserveCapacity(clipped.count)
                for window in clipped {
                    if let last = merged.last, window.start <= last.end {
                        if window.end > last.end {
                            merged[merged.count - 1].end = window.end
                        }
                    } else {
                        merged.append(window)
                    }
                }
                return merged.reduce(0) { $0 + $1.minutes }
            }

            for candidate in deadlineCandidates {
                let threshold = candidate.needed * tightSlackMultiple
                let plannedBefore = plannedMinutesBefore(candidate.deadline, for: candidate.task.meta.id)
                guard plannedBefore < threshold else { continue }
                let freeBefore = freeMinutesBefore(candidate.deadline)
                guard plannedBefore + freeBefore < threshold else { continue }

                let subject = NoticeSubject.deadlineTight(taskId: candidate.task.meta.id)
                guard let notice = resolveNotice(subject: subject, initialFireAt: now,
                                                 title: candidate.task.title, areaId: candidate.areaId,
                                                 actions: taskActions) else { continue }
                if noticesBySubject[subject] == nil {
                    noticesBySubject[subject] = notice
                }
            }
        }


        var notices = Array(noticesBySubject.values)
        notices.sort { lhs, rhs in
            if lhs.fireAt != rhs.fireAt { return lhs.fireAt < rhs.fireAt }
            return lhs.subject.sortKey < rhs.subject.sortKey
        }

        let bundleWindowSeconds = Double(bundleWindowMin) * 60
        var bundles: [NoticeBundle] = []
        for notice in notices {
            if let lastIndex = bundles.indices.last,
               notice.fireAt.timeIntervalSince(bundles[lastIndex].fireAt) <= bundleWindowSeconds {
                bundles[lastIndex].notices.append(notice)
            } else {
                if bundles.count >= maxBundles { break }
                bundles.append(NoticeBundle(fireAt: notice.fireAt, notices: [notice]))
            }
        }
        return bundles
    }
}
