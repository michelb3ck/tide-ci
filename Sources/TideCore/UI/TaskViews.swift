import Foundation





public struct TaskCard: Hashable, Sendable {
    public var taskId: UUID
    public var title: String


    public var areaId: UUID?

    public var kindName: String?
    public var durationMin: Int
    public var durationIsEstimate: Bool
    public var deadline: Date?
    public var deadlineHard: Bool
    public var isImportant: Bool

    public var isPinned: Bool

    public var isRepeating: Bool

    public var blockIndex: Int?

    public var blockTotal: Int?



    public var plannedStart: Date?

    public init(taskId: UUID, title: String, areaId: UUID?, kindName: String?, durationMin: Int,
                durationIsEstimate: Bool, deadline: Date?, deadlineHard: Bool, isImportant: Bool,
                isPinned: Bool, isRepeating: Bool, blockIndex: Int?, blockTotal: Int?,
                plannedStart: Date?) {
        self.taskId = taskId
        self.title = title
        self.areaId = areaId
        self.kindName = kindName
        self.durationMin = durationMin
        self.durationIsEstimate = durationIsEstimate
        self.deadline = deadline
        self.deadlineHard = deadlineHard
        self.isImportant = isImportant
        self.isPinned = isPinned
        self.isRepeating = isRepeating
        self.blockIndex = blockIndex
        self.blockTotal = blockTotal
        self.plannedStart = plannedStart
    }
}





public struct TaskColumn: Hashable, Sendable {
    public var areaId: UUID?
    public var name: String
    public var color: String
    public var cards: [TaskCard]

    public init(areaId: UUID?, name: String, color: String, cards: [TaskCard]) {
        self.areaId = areaId
        self.name = name
        self.color = color
        self.cards = cards
    }
}


public struct TaskBoard: Hashable, Sendable {
    public var columns: [TaskColumn]


    public var cardCount: Int

    public init(columns: [TaskColumn], cardCount: Int) {
        self.columns = columns
        self.cardCount = cardCount
    }
}


public struct TaskWeekDay: Hashable, Sendable {
    public var dayStart: Date
    public var cards: [TaskCard]


    public var events: [CalendarItem]

    public init(dayStart: Date, cards: [TaskCard], events: [CalendarItem]) {
        self.dayStart = dayStart
        self.cards = cards
        self.events = events
    }
}


public struct TaskWeek: Hashable, Sendable {

    public var weekStart: Date

    public var days: [TaskWeekDay]


    public var someday: [TaskCard]

    public init(weekStart: Date, days: [TaskWeekDay], someday: [TaskCard]) {
        self.weekStart = weekStart
        self.days = days
        self.someday = someday
    }
}


public enum TaskViews {
















    public static func board(_ snapshot: Snapshot, filter: AreaFilter?) -> TaskBoard {
        let visibleAreas = visibleAreas(in: snapshot, filter: filter)
        let visibleAreaIds = Set(visibleAreas.map(\.meta.id))

        let orderedTasks = visiblePlannableTasks(in: snapshot, filter: filter)
        let kindsById = liveKindsById(in: snapshot)
        let plannedStarts = earliestActiveSlotStartByTask(in: snapshot)

        var cardsByArea: [UUID: [TaskCard]] = [:]
        var noAreaCards: [TaskCard] = []
        for task in orderedTasks {
            let card = makeCard(from: task, kindsById: kindsById, plannedStarts: plannedStarts,
                                visibleAreaIds: visibleAreaIds)
            if let areaId = card.areaId {
                cardsByArea[areaId, default: []].append(card)
            } else {
                noAreaCards.append(card)
            }
        }

        var columns = visibleAreas.map { area in
            TaskColumn(areaId: area.meta.id,
                       name: area.name,
                       color: area.color,
                       cards: cardsByArea[area.meta.id] ?? [])
        }
        if !noAreaCards.isEmpty {
            columns.append(TaskColumn(areaId: nil,
                                      name: KindDraft.noAreaWord,
                                      color: "",
                                      cards: noAreaCards))
        }

        let cardCount = columns.reduce(0) { $0 + $1.cards.count }
        return TaskBoard(columns: columns, cardCount: cardCount)
    }
















    public static func week(_ snapshot: Snapshot, containing date: Date, filter: AreaFilter?) -> TaskWeek {
        let calendar = TideCalendar.make(timeZone: snapshot.timeZone ?? TimeZone(secondsFromGMT: 0)!)
        let rawWeekStart = calendar.dateInterval(of: .weekOfYear, for: date)?.start
            ?? calendar.startOfDay(for: date)
        let weekStart = calendar.startOfDay(for: rawWeekStart)

        let dayStarts: [Date] = (0..<7).map { offset in
            let candidate = calendar.date(byAdding: .day, value: offset, to: weekStart) ?? weekStart
            return calendar.startOfDay(for: candidate)
        }
        var dayIndexByStart: [Date: Int] = Dictionary(minimumCapacity: 7)
        for (index, start) in dayStarts.enumerated() {
            dayIndexByStart[start] = index
        }

        let orderedTasks = visiblePlannableTasks(in: snapshot, filter: filter)
        let kindsById = liveKindsById(in: snapshot)
        let plannedStarts = earliestActiveSlotStartByTask(in: snapshot)
        let visibleAreaIds = Set(visibleAreas(in: snapshot, filter: filter).map(\.meta.id))

        var cardsByDay = Array(repeating: [TaskCard](), count: 7)
        var someday: [TaskCard] = []

        for task in orderedTasks {
            let card = makeCard(from: task, kindsById: kindsById, plannedStarts: plannedStarts,
                                visibleAreaIds: visibleAreaIds)
            if let scheduledDate = plannedStarts[task.meta.id] ?? task.pinnedStart {
                let taskDay = calendar.startOfDay(for: scheduledDate)
                if let index = dayIndexByStart[taskDay] {
                    cardsByDay[index].append(card)
                }
            } else {
                someday.append(card)
            }
        }

        let days: [TaskWeekDay] = (0..<7).map { index in
            let dayStart = dayStarts[index]
            let calendarDay = CalendarViews.day(snapshot, on: dayStart, filter: filter)
            let events = (calendarDay.allDay + calendarDay.timed).filter { $0.look == .event }
            return TaskWeekDay(dayStart: dayStart, cards: cardsByDay[index], events: events)
        }

        return TaskWeek(weekStart: weekStart, days: days, someday: someday)
    }



    private static func visiblePlannableTasks(in snapshot: Snapshot, filter: AreaFilter?) -> [TideTask] {
        let filtered = filter?.visibleTasks(snapshot.tasks, areas: snapshot.areas) ?? snapshot.tasks
        let moves = PlanOrder.moveCounts(in: snapshot)
        return filtered
            .filter { !$0.meta.deleted && ($0.status == .open || $0.status == .planned) }
            .sorted { PlanOrder.comesFirst($0, $1, moveCounts: moves) }
    }


    private static func visibleAreas(in snapshot: Snapshot, filter: AreaFilter?) -> [Area] {
        (filter?.visibleAreas(snapshot.areas) ?? snapshot.areas.filter { !$0.meta.deleted })
            .sorted(by: areaOrder)
    }

    private static func liveKindsById(in snapshot: Snapshot) -> [UUID: Kind] {
        Dictionary(snapshot.kinds.filter { !$0.meta.deleted }.map { ($0.meta.id, $0) },
                   uniquingKeysWith: { first, _ in first })
    }




    private static func earliestActiveSlotStartByTask(in snapshot: Snapshot) -> [UUID: Date] {
        var earliest: [UUID: Date] = [:]
        for slot in snapshot.slots where !slot.meta.deleted && (slot.state == .planned || slot.state == .running) {
            if let existing = earliest[slot.taskId] {
                if slot.start < existing {
                    earliest[slot.taskId] = slot.start
                }
            } else {
                earliest[slot.taskId] = slot.start
            }
        }
        return earliest
    }






    private static func makeCard(from task: TideTask, kindsById: [UUID: Kind],
                                 plannedStarts: [UUID: Date],
                                 visibleAreaIds: Set<UUID>) -> TaskCard {
        TaskCard(taskId: task.meta.id,
                 title: task.title,
                 areaId: task.areaId.flatMap { visibleAreaIds.contains($0) ? $0 : nil },
                 kindName: task.kindId.flatMap { kindsById[$0]?.name },
                 durationMin: task.durationMin,
                 durationIsEstimate: task.durationIsEstimate,
                 deadline: task.deadline,
                 deadlineHard: task.deadlineHard,
                 isImportant: task.important,
                 isPinned: task.pinnedStart != nil,
                 isRepeating: task.repeatRuleId != nil,
                 blockIndex: task.groupIndex,
                 blockTotal: task.groupTotal,
                 plannedStart: plannedStarts[task.meta.id])
    }

    private static func areaOrder(_ lhs: Area, _ rhs: Area) -> Bool {
        let comparison = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
        if comparison != .orderedSame {
            return comparison == .orderedAscending
        }
        return lhs.meta.id.uuidString < rhs.meta.id.uuidString
    }
}
