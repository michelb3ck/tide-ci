import Foundation



public struct Area: Codable, Hashable, Sendable {
    public var meta: RecordMeta
    public var name: String
    public var color: String
    public var sourceCalendarIds: [String]
    public var visibleByDefault: Bool
    public var allowPlacement: Bool
    public var allowMove: Bool
    public var notifyEvents: Bool
    public var notifyTasks: Bool
    public var notifyLeadMin: Int
    public var startBufferMin: Int
    public var members: [String]

    public init(meta: RecordMeta, name: String, color: String, sourceCalendarIds: [String], visibleByDefault: Bool,
                allowPlacement: Bool, allowMove: Bool, notifyEvents: Bool, notifyTasks: Bool,
                notifyLeadMin: Int, startBufferMin: Int, members: [String]) {
        self.meta = meta; self.name = name; self.color = color; self.sourceCalendarIds = sourceCalendarIds
        self.visibleByDefault = visibleByDefault; self.allowPlacement = allowPlacement; self.allowMove = allowMove
        self.notifyEvents = notifyEvents; self.notifyTasks = notifyTasks; self.notifyLeadMin = notifyLeadMin
        self.startBufferMin = startBufferMin; self.members = members
    }
}

public enum OnTheWayNeed: String, Codable, CaseIterable, Hashable, Sendable { case none, handsfree, phone, reading }

public struct LearnedKindParams: Codable, Hashable, Sendable {
    public var durationMean: Int
    public var durationSpread: Int
    public var bufferBeforeMin: Int
    public var bufferAfterMin: Int
    public var prepMin: Int
    public var maxBlockMin: Int
    public init(durationMean: Int, durationSpread: Int, bufferBeforeMin: Int, bufferAfterMin: Int, prepMin: Int, maxBlockMin: Int) {
        self.durationMean = durationMean; self.durationSpread = durationSpread; self.bufferBeforeMin = bufferBeforeMin
        self.bufferAfterMin = bufferAfterMin; self.prepMin = prepMin; self.maxBlockMin = maxBlockMin
    }
}

public struct Kind: Codable, Hashable, Sendable {
    public var meta: RecordMeta
    public var name: String
    public var defaultAreaId: UUID?
    public var needsTick: Bool
    public var isRoutine: Bool
    public var defaultDurationMin: Int
    public var learned: LearnedKindParams
    public var checklistTemplateId: UUID?
    public var onTheWayNeed: OnTheWayNeed
    public var notifySilent: Bool
    public init(meta: RecordMeta, name: String, defaultAreaId: UUID?, needsTick: Bool, isRoutine: Bool,
                defaultDurationMin: Int, learned: LearnedKindParams, checklistTemplateId: UUID?,
                onTheWayNeed: OnTheWayNeed, notifySilent: Bool) {
        self.meta = meta; self.name = name; self.defaultAreaId = defaultAreaId; self.needsTick = needsTick
        self.isRoutine = isRoutine; self.defaultDurationMin = defaultDurationMin; self.learned = learned
        self.checklistTemplateId = checklistTemplateId; self.onTheWayNeed = onTheWayNeed
        self.notifySilent = notifySilent
    }

    enum CodingKeys: String, CodingKey {
        case meta, name, defaultAreaId, needsTick, isRoutine, defaultDurationMin, learned,
             checklistTemplateId, onTheWayNeed, notifySilent
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        meta = try c.decode(RecordMeta.self, forKey: .meta)
        name = try c.decode(String.self, forKey: .name)
        defaultAreaId = try c.decodeIfPresent(UUID.self, forKey: .defaultAreaId)
        needsTick = try c.decode(Bool.self, forKey: .needsTick)
        isRoutine = try c.decode(Bool.self, forKey: .isRoutine)
        defaultDurationMin = try c.decode(Int.self, forKey: .defaultDurationMin)
        learned = try c.decode(LearnedKindParams.self, forKey: .learned)
        checklistTemplateId = try c.decodeIfPresent(UUID.self, forKey: .checklistTemplateId)
        onTheWayNeed = try c.decode(OnTheWayNeed.self, forKey: .onTheWayNeed)
        notifySilent = try c.decodeIfPresent(Bool.self, forKey: .notifySilent) ?? false
    }
}

public enum TaskStatus: String, Codable, CaseIterable, Hashable, Sendable { case inbox, open, planned, done, dropped }
public enum CreatedVia: String, Codable, CaseIterable, Hashable, Sendable { case app, siri, share, claude, mcp, migration }

public struct SubStep: Codable, Hashable, Sendable {
    public var text: String
    public var done: Bool
    public init(text: String, done: Bool) { self.text = text; self.done = done }
}


public struct TideTask: Codable, Hashable, Sendable {
    public var meta: RecordMeta
    public var title: String
    public var kindId: UUID?
    public var areaId: UUID?
    public var durationMin: Int
    public var durationIsEstimate: Bool
    public var deadline: Date?
    public var deadlineHard: Bool
    public var important: Bool
    public var pinnedStart: Date?
    public var repeatRuleId: UUID?
    public var dependsOn: [UUID]

    public var groupId: UUID?
    public var groupIndex: Int?
    public var groupTotal: Int?
    public var status: TaskStatus
    public var inboxQuestion: String?
    public var note: String
    public var subSteps: [SubStep]
    public var createdVia: CreatedVia
    public var sourceReminderId: String?
    public init(meta: RecordMeta, title: String, kindId: UUID?, areaId: UUID?, durationMin: Int, durationIsEstimate: Bool,
                deadline: Date?, deadlineHard: Bool, important: Bool, pinnedStart: Date?, repeatRuleId: UUID?,
                dependsOn: [UUID], groupId: UUID?, groupIndex: Int?, groupTotal: Int?, status: TaskStatus, inboxQuestion: String?, note: String,
                subSteps: [SubStep], createdVia: CreatedVia, sourceReminderId: String?) {
        self.meta = meta; self.title = title; self.kindId = kindId; self.areaId = areaId; self.durationMin = durationMin
        self.durationIsEstimate = durationIsEstimate; self.deadline = deadline; self.deadlineHard = deadlineHard
        self.important = important; self.pinnedStart = pinnedStart; self.repeatRuleId = repeatRuleId
        self.dependsOn = dependsOn; self.groupId = groupId; self.groupIndex = groupIndex; self.groupTotal = groupTotal
        self.status = status; self.inboxQuestion = inboxQuestion
        self.note = note; self.subSteps = subSteps; self.createdVia = createdVia; self.sourceReminderId = sourceReminderId
    }


    public func validationProblems() -> [String] {
        var p: [String] = []
        if durationMin <= 0 { p.append("task \(meta.id): duration must be > 0") }
        switch (groupId, groupIndex, groupTotal) {
        case (nil, nil, nil): break
        case let (_?, i?, t?): if t < 1 || i < 1 || i > t { p.append("task \(meta.id): group index \(i)/\(t) out of range") }
        default: p.append("task \(meta.id): groupId, groupIndex and groupTotal must be set together")
        }
        return p
    }
}

public enum SlotState: String, Codable, CaseIterable, Hashable, Sendable { case planned, running, done, missed, moved }
public enum Mover: String, Codable, CaseIterable, Hashable, Sendable { case nutzer, app, claude }

public struct Slot: Codable, Hashable, Sendable {
    public var meta: RecordMeta
    public var taskId: UUID
    public var start: Date
    public var end: Date

    public var ekEventId: String?
    public var state: SlotState
    public var movedBy: Mover?
    public init(meta: RecordMeta, taskId: UUID, start: Date, end: Date, ekEventId: String?, state: SlotState, movedBy: Mover?) {
        self.meta = meta; self.taskId = taskId; self.start = start; self.end = end
        self.ekEventId = ekEventId; self.state = state; self.movedBy = movedBy
    }
}


public struct ExternalEvent: Codable, Hashable, Sendable {
    public var ekEventId: String
    public var calendarId: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool

    public var isBlocker: Bool
    public init(ekEventId: String, calendarId: String, title: String, start: Date, end: Date, isAllDay: Bool, isBlocker: Bool) {
        self.ekEventId = ekEventId; self.calendarId = calendarId; self.title = title
        self.start = start; self.end = end; self.isAllDay = isAllDay; self.isBlocker = isBlocker
    }
}


public enum RepeatType: Hashable, Sendable {

    case fixed(isoWeekday: Int, minuteOfDay: Int)
    case sinceDone(intervalDays: Int)
    case countPerPeriod(count: Int, periodDays: Int)
}


public struct RepeatRule: Codable, Hashable, Sendable {
    public var meta: RecordMeta
    public var type: RepeatType

    public var leadDays: Int
    public init(meta: RecordMeta, type: RepeatType, leadDays: Int) { self.meta = meta; self.type = type; self.leadDays = leadDays }

    enum CodingKeys: String, CodingKey { case meta, type, params, leadDays }
    enum ParamKeys: String, CodingKey { case isoWeekday, minuteOfDay, intervalDays, count, periodDays }


    static func problem(_ type: RepeatType, leadDays: Int) -> String? {
        if leadDays < 0 { return "leadDays < 0" }
        switch type {
        case let .fixed(w, m): return (1...7).contains(w) && (0..<1440).contains(m) ? nil : "fixed: isoWeekday 1...7, minuteOfDay 0...1439"
        case let .sinceDone(d): return d > 0 ? nil : "sinceDone: intervalDays > 0"
        case let .countPerPeriod(n, d): return n > 0 && d > 0 ? nil : "countPerPeriod: count and periodDays > 0"
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        meta = try c.decode(RecordMeta.self, forKey: .meta)
        leadDays = try c.decode(Int.self, forKey: .leadDays)
        let p = try c.nestedContainer(keyedBy: ParamKeys.self, forKey: .params)
        switch try c.decode(String.self, forKey: .type) {
        case "fixed": type = .fixed(isoWeekday: try p.decode(Int.self, forKey: .isoWeekday), minuteOfDay: try p.decode(Int.self, forKey: .minuteOfDay))
        case "sinceDone": type = .sinceDone(intervalDays: try p.decode(Int.self, forKey: .intervalDays))
        case "countPerPeriod": type = .countPerPeriod(count: try p.decode(Int.self, forKey: .count), periodDays: try p.decode(Int.self, forKey: .periodDays))
        case let other: throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "unknown repeat type \(other)")
        }
        if let why = Self.problem(type, leadDays: leadDays) {
            throw DecodingError.dataCorruptedError(forKey: .params, in: c, debugDescription: why)
        }
    }

    public func encode(to encoder: Encoder) throws {
        if let why = Self.problem(type, leadDays: leadDays) {
            throw EncodingError.invalidValue(self, .init(codingPath: encoder.codingPath, debugDescription: why))
        }
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(meta, forKey: .meta)
        try c.encode(leadDays, forKey: .leadDays)
        var p = c.nestedContainer(keyedBy: ParamKeys.self, forKey: .params)
        switch type {
        case let .fixed(w, m):
            try c.encode("fixed", forKey: .type); try p.encode(w, forKey: .isoWeekday); try p.encode(m, forKey: .minuteOfDay)
        case let .sinceDone(d):
            try c.encode("sinceDone", forKey: .type); try p.encode(d, forKey: .intervalDays)
        case let .countPerPeriod(n, d):
            try c.encode("countPerPeriod", forKey: .type); try p.encode(n, forKey: .count); try p.encode(d, forKey: .periodDays)
        }
    }
}

public enum RuleSource: String, Codable, CaseIterable, Hashable, Sendable { case claude, nutzer }


public struct Rule: Codable, Hashable, Sendable {
    public var meta: RecordMeta
    public var text: String
    public var form: JSONValue
    public var source: RuleSource
    public var active: Bool
    public init(meta: RecordMeta, text: String, form: JSONValue, source: RuleSource, active: Bool) {
        self.meta = meta; self.text = text; self.form = form; self.source = source; self.active = active
    }
}


public struct MoveKind: Codable, Hashable, Sendable {
    public var kindId: UUID
    public var reason: String
    public init(kindId: UUID, reason: String) { self.kindId = kindId; self.reason = reason }
}


public struct AutonomyCounter: Codable, Hashable, Sendable {
    public var meta: RecordMeta
    public var moveKind: MoveKind
    public var streak: Int
    public var automatic: Bool
    public init(meta: RecordMeta, moveKind: MoveKind, streak: Int, automatic: Bool) {
        self.meta = meta; self.moveKind = moveKind; self.streak = streak; self.automatic = automatic
    }
}


public enum LogActor: String, Codable, CaseIterable, Hashable, Sendable { case nutzer, app, claude, mcp }


public enum LogReaction: String, Codable, CaseIterable, Hashable, Sendable {
    case start, later, done, ignored, moved, accepted, declined
}


public struct LogEntry: Codable, Hashable, Sendable {
    public var meta: RecordMeta
    public var time: Date
    public var actor: LogActor
    public var action: ActionOp
    public var itemRef: ActionTarget

    public var before: [String: JSONValue]
    public var after: [String: JSONValue]
    public var reason: String

    public var reaction: LogReaction?
    public init(meta: RecordMeta, time: Date, actor: LogActor, action: ActionOp, itemRef: ActionTarget,
                before: [String: JSONValue], after: [String: JSONValue], reason: String,
                reaction: LogReaction?) {
        self.meta = meta; self.time = time; self.actor = actor; self.action = action; self.itemRef = itemRef
        self.before = before; self.after = after; self.reason = reason; self.reaction = reaction
    }
}
