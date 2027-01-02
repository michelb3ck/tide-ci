import Foundation

public struct CalendarItem: Hashable, Sendable {
    public enum Source: Hashable, Sendable { case slot(UUID), event(String) }
    public enum Look: String, Hashable, Sendable { case event, task, routine }
    public var source: Source
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var areaId: UUID?
    public var look: Look
    public var hasBox: Bool
    public var isPinned: Bool
    public var isEstimate: Bool
}




















public struct DayLoad: Hashable, Sendable {
    public var plannedMinutes: Int
    public var availableMinutes: Int
    public var freeMinutes: Int
    public var fraction: Double
}

public struct DayMarks: Hashable, Sendable {
    public var deadlineCount: Int
    public var hasHardDeadline: Bool
    public var hasBirthday: Bool
}





public struct DayDeadline: Hashable, Sendable {
    public var taskId: UUID
    public var title: String
    public var at: Date
    public var isHard: Bool

    public init(taskId: UUID, title: String, at: Date, isHard: Bool) {
        self.taskId = taskId; self.title = title; self.at = at; self.isHard = isHard
    }
}

public struct CalendarDay: Hashable, Sendable {
    public var dayStart: Date


    public var timeZoneId: String
    public var allDay: [CalendarItem]
    public var timed: [CalendarItem]
    public var deadlines: [DayDeadline]
    public var load: DayLoad
    public var marks: DayMarks




    public var weather: WeatherDay?
}

public struct CalendarMonth: Hashable, Sendable {
    public var monthStart: Date
    public var weeks: Array<[CalendarDay]>
}

public struct CalendarWeek: Hashable, Sendable { public var days: [CalendarDay] }

public struct DayLayout: Hashable, Sendable {
    public struct Placed: Hashable, Sendable {
        public var item: CalendarItem
        public var top: Double
        public var height: Double
        public var column: Int
        public var columns: Int
    }
    public var firstHour: Int
    public var lastHour: Int
    public var hourHeight: Double
    public var totalHeight: Double

    public var openFirstHour: Int

    public var openOffset: Double
    public var placed: [Placed]
}

public enum CalendarViews {







    public static func day(_ snapshot: Snapshot, on date: Date, filter: AreaFilter?,
                           weather: WeatherForecast? = nil) -> CalendarDay {
        let calendar = TideCalendar.make(timeZone: snapshot.timeZone ?? TimeZone(secondsFromGMT: 0)!)
        let start = calendar.startOfDay(for: date)
        let next = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: start) ?? start)

        let all: (tasks: [TideTask], slots: [Slot], events: [ExternalEvent]) =
            (snapshot.tasks, snapshot.slots, snapshot.events)
        let visible: (tasks: [TideTask], slots: [Slot], events: [ExternalEvent])
        if let filter {
            let filtered = filter.visible(tasks: snapshot.tasks, slots: snapshot.slots, areas: snapshot.areas)
            visible = (filtered.tasks, filtered.slots, filter.visibleEvents(snapshot.events, areas: snapshot.areas))
        } else {
            visible = all
        }





        let ownEventIds = Set(snapshot.slots
            .filter { !$0.meta.deleted && $0.state != .moved && $0.start < $0.end && $0.start < next && start < $0.end }
            .compactMap(\.ekEventId))

        let allItems = items(of: all, in: snapshot, from: start, to: next, ownEventIds: ownEventIds)
        let shown = filter == nil ? allItems
                                  : items(of: visible, in: snapshot, from: start, to: next, ownEventIds: ownEventIds)

        let allDay = shown.filter(\.isAllDay).sorted(by: itemOrder)
        let timed = shown.filter { !$0.isAllDay }.sorted(by: itemOrder)


        let plannedWindows = merged(clip(allItems.filter { !$0.isAllDay }, from: start, to: next))
        let plannedMinutes = plannedWindows.reduce(0) { $0 + $1.minutes }
        let free = subtracting(plannedWindows,
                               from: Availability.freeWindows(snapshot, from: start, to: next))
            .reduce(0) { $0 + $1.minutes }
        let available = plannedMinutes + free

        let deadlineTasks = visible.tasks.filter { task in
            guard !task.meta.deleted, let deadline = task.deadline,
                  task.status != .done, task.status != .dropped else { return false }
            return calendar.startOfDay(for: deadline) == start
        }.sorted { lhs, rhs in
            let left = lhs.deadline ?? start, right = rhs.deadline ?? start
            if left != right { return left < right }
            if lhs.title != rhs.title { return lhs.title < rhs.title }
            return lhs.meta.id.uuidString < rhs.meta.id.uuidString
        }
        let deadlines = deadlineTasks.map {
            DayDeadline(taskId: $0.meta.id, title: $0.title, at: $0.deadline ?? start, isHard: $0.deadlineHard)
        }

        return CalendarDay(dayStart: start, timeZoneId: snapshot.timeZoneId, allDay: allDay, timed: timed,
                           deadlines: deadlines,
                           load: DayLoad(plannedMinutes: plannedMinutes, availableMinutes: available,
                                         freeMinutes: free,
                                         fraction: available == 0 ? 0 : min(1, Double(plannedMinutes) / Double(available))),
                           marks: DayMarks(deadlineCount: deadlines.count,
                                           hasHardDeadline: deadlines.contains(where: \.isHard),
                                           hasBirthday: false),
                           weather: weather?.day(for: start, in: snapshot.timeZoneId))
    }

    public static func week(_ snapshot: Snapshot, containing date: Date, filter: AreaFilter?,
                            weather: WeatherForecast? = nil) -> CalendarWeek {
        let calendar = TideCalendar.make(timeZone: snapshot.timeZone ?? TimeZone(secondsFromGMT: 0)!)
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        return CalendarWeek(days: (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            return self.day(snapshot, on: day, filter: filter, weather: weather)
        })
    }

    public static func month(_ snapshot: Snapshot, containing date: Date, filter: AreaFilter?,
                             weather: WeatherForecast? = nil) -> CalendarMonth {
        let calendar = TideCalendar.make(timeZone: snapshot.timeZone ?? TimeZone(secondsFromGMT: 0)!)
        let monthStart = calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
        let first = calendar.dateInterval(of: .weekOfYear, for: monthStart)?.start ?? monthStart
        guard let monthEnd = calendar.date(byAdding: .month, value: 1, to: monthStart) else {
            return CalendarMonth(monthStart: monthStart, weeks: [])
        }
        var weeks: [[CalendarDay]] = []
        var cursor = first



        while cursor < monthEnd {
            let row = (0..<7).compactMap { offset -> CalendarDay? in
                guard let date = calendar.date(byAdding: .day, value: offset, to: cursor) else { return nil }
                return day(snapshot, on: date, filter: filter, weather: weather)
            }
            weeks.append(row)
            guard let next = calendar.date(byAdding: .day, value: 7, to: cursor), next > cursor else { break }
            cursor = next
        }
        return CalendarMonth(monthStart: monthStart, weeks: weeks)
    }














    public static func layout(_ day: CalendarDay, height: Double, minItemHeight: Double = 22) -> DayLayout {
        let calendar = TideCalendar.make(timeZone: TimeZone(identifier: day.timeZoneId)
                                         ?? TimeZone(secondsFromGMT: 0)!)
        let next = calendar.date(byAdding: .day, value: 1, to: day.dayStart) ?? day.dayStart
        func minuteOfDay(_ date: Date) -> Double {
            if date <= day.dayStart { return 0 }
            if date >= next { return 1440 }
            let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
            return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0)) + Double(parts.second ?? 0) / 60
        }



        let firstHour = 0, lastHour = 24, openFirstHour = 7
        let hourHeight = height / Double(lastHour - openFirstHour)
        let totalHeight = Double(lastHour - firstHour) * hourHeight
        let openOffset = Double(openFirstHour) * hourHeight




        let rects: [(top: Double, height: Double)] = day.timed.map { item in
            let from = max(minuteOfDay(item.start), Double(firstHour * 60))
            let to = min(minuteOfDay(item.end), Double(lastHour * 60))
            let drawn = max(minItemHeight, max(0, to - from) / 60 * hourHeight)
            let raw = (minuteOfDay(item.start) - Double(firstHour * 60)) / 60 * hourHeight


            return (min(max(0, totalHeight - drawn), max(0, raw)), drawn)
        }
        func collide(_ lhs: Int, _ rhs: Int) -> Bool {
            rects[lhs].top < rects[rhs].top + rects[rhs].height
                && rects[rhs].top < rects[lhs].top + rects[lhs].height
        }

        var components: [[Int]] = []
        var remaining = Set(day.timed.indices)
        while let seed = remaining.min() {
            remaining.remove(seed)
            var component = [seed]
            var changed = true
            while changed {
                changed = false
                for candidate in remaining.sorted() where component.contains(where: { collide($0, candidate) }) {
                    component.append(candidate); remaining.remove(candidate); changed = true
                }
            }
            components.append(component.sorted())
        }

        var groupInfo: [Int: (column: Int, count: Int)] = [:]
        for group in components {
            var columnOf: [Int: Int] = [:]
            for index in group {
                var column = 0
                while group.contains(where: { columnOf[$0] == column && collide($0, index) }) { column += 1 }
                columnOf[index] = column
            }
            let count = (columnOf.values.max() ?? 0) + 1
            for index in group { groupInfo[index] = (columnOf[index] ?? 0, count) }
        }

        let placed = day.timed.enumerated().map { index, item -> DayLayout.Placed in
            let info = groupInfo[index] ?? (0, 1)
            return DayLayout.Placed(item: item, top: rects[index].top, height: rects[index].height,
                                    column: info.column, columns: info.count)
        }
        return DayLayout(firstHour: firstHour, lastHour: lastHour, hourHeight: hourHeight,
                         totalHeight: totalHeight, openFirstHour: openFirstHour,
                         openOffset: openOffset, placed: placed)
    }



    private static func items(of source: (tasks: [TideTask], slots: [Slot], events: [ExternalEvent]),
                              in snapshot: Snapshot, from start: Date, to next: Date,
                              ownEventIds: Set<String>) -> [CalendarItem] {
        let tasksById = Dictionary(snapshot.tasks.map { ($0.meta.id, $0) }, uniquingKeysWith: { first, _ in first })
        let kindsById = Dictionary(snapshot.kinds.map { ($0.meta.id, $0) }, uniquingKeysWith: { first, _ in first })
        var items: [CalendarItem] = []
        for slot in source.slots where !slot.meta.deleted && slot.state != .moved
            && slot.start < slot.end && slot.start < next && start < slot.end {
            guard let task = tasksById[slot.taskId], !task.meta.deleted, task.status != .dropped else { continue }
            let kind = task.kindId.flatMap { kindsById[$0] }
            items.append(CalendarItem(source: .slot(slot.meta.id), title: task.title, start: slot.start, end: slot.end,
                                      isAllDay: false, areaId: task.areaId, look: kind?.isRoutine == true ? .routine : .task,
                                      hasBox: kind?.needsTick ?? true, isPinned: task.pinnedStart != nil,
                                      isEstimate: task.durationIsEstimate))
        }
        for event in source.events where event.start < event.end && event.start < next && start < event.end {
            if ownEventIds.contains(event.ekEventId) { continue }
            let area = snapshot.areas.first { !$0.meta.deleted && $0.sourceCalendarIds.contains(event.calendarId) }
            items.append(CalendarItem(source: .event(event.ekEventId), title: event.title, start: event.start, end: event.end,
                                      isAllDay: event.isAllDay, areaId: area?.meta.id, look: .event, hasBox: false,
                                      isPinned: false, isEstimate: false))
        }
        return items
    }



    private static func clip(_ items: [CalendarItem], from start: Date, to next: Date) -> [TimeWindow] {
        items.compactMap { item in
            let from = max(start, item.start), to = min(next, item.end)
            return from < to ? TimeWindow(start: from, end: to) : nil
        }
    }


    private static func merged(_ windows: [TimeWindow]) -> [TimeWindow] {
        var out: [TimeWindow] = []
        for window in windows.sorted(by: { $0.start < $1.start }) {
            if let last = out.last, window.start <= last.end {
                out[out.count - 1] = TimeWindow(start: last.start, end: max(last.end, window.end))
            } else {
                out.append(window)
            }
        }
        return out
    }


    private static func subtracting(_ cut: [TimeWindow], from windows: [TimeWindow]) -> [TimeWindow] {
        var out: [TimeWindow] = []
        for window in windows {
            var cursor = window.start
            for block in cut where block.end > window.start && block.start < window.end {
                if block.start > cursor { out.append(TimeWindow(start: cursor, end: min(block.start, window.end))) }
                cursor = max(cursor, min(block.end, window.end))
            }
            if cursor < window.end { out.append(TimeWindow(start: cursor, end: window.end)) }
        }
        return out
    }

    private static func itemOrder(_ lhs: CalendarItem, _ rhs: CalendarItem) -> Bool {
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        if lhs.end != rhs.end { return lhs.end < rhs.end }
        if lhs.title != rhs.title { return lhs.title < rhs.title }
        return sourceKey(lhs.source) < sourceKey(rhs.source)
    }

    private static func sourceKey(_ source: CalendarItem.Source) -> String {
        switch source { case .slot(let id): "slot:\(id.uuidString)"; case .event(let id): "event:\(id)" }
    }
}
