import Foundation


public struct DayLimits: Codable, Hashable, Sendable {
    public var wakeMinute: Int
    public var sleepMinute: Int
    public init(wakeMinute: Int, sleepMinute: Int) { self.wakeMinute = wakeMinute; self.sleepMinute = sleepMinute }
}


public struct Snapshot: Codable, Hashable, Sendable {
    public var timeZoneId: String
    public var dayLimits: DayLimits
    public var areas: [Area]
    public var kinds: [Kind]
    public var tasks: [TideTask]
    public var slots: [Slot]
    public var events: [ExternalEvent]
    public var repeatRules: [RepeatRule]
    public var rules: [Rule]
    public var autonomy: [AutonomyCounter]

    public init(timeZoneId: String, dayLimits: DayLimits, areas: [Area], kinds: [Kind], tasks: [TideTask],
                slots: [Slot], events: [ExternalEvent], repeatRules: [RepeatRule], rules: [Rule], autonomy: [AutonomyCounter]) {
        self.timeZoneId = timeZoneId; self.dayLimits = dayLimits; self.areas = areas; self.kinds = kinds
        self.tasks = tasks; self.slots = slots; self.events = events; self.repeatRules = repeatRules
        self.rules = rules; self.autonomy = autonomy
    }


    public var timeZone: TimeZone? { TimeZone(identifier: timeZoneId) }


    public func validate() -> [String] {
        var p: [String] = []
        if timeZone == nil { p.append("unknown time zone \(timeZoneId)") }
        let kindIds = Set(kinds.map(\.meta.id)), areaIds = Set(areas.map(\.meta.id))
        let taskIds = Set(tasks.map(\.meta.id)), ruleIds = Set(repeatRules.map(\.meta.id))
        for t in tasks {
            if let k = t.kindId, !kindIds.contains(k) { p.append("task \(t.meta.id): unknown kind \(k)") }
            if let a = t.areaId, !areaIds.contains(a) { p.append("task \(t.meta.id): unknown area \(a)") }
            if let r = t.repeatRuleId, !ruleIds.contains(r) { p.append("task \(t.meta.id): unknown repeat rule \(r)") }
            for d in t.dependsOn where !taskIds.contains(d) { p.append("task \(t.meta.id): depends on unknown task \(d)") }
            p += t.validationProblems()
        }
        for s in slots where !taskIds.contains(s.taskId) { p.append("slot \(s.meta.id): unknown task \(s.taskId)") }
        for k in kinds { if let a = k.defaultAreaId, !areaIds.contains(a) { p.append("kind \(k.meta.id): unknown area \(a)") } }
        for c in autonomy where !kindIds.contains(c.moveKind.kindId) {
            p.append("autonomy \(c.meta.id): unknown kind \(c.moveKind.kindId)")
        }

        let grouped = Dictionary(grouping: tasks.filter { $0.groupId != nil }, by: { $0.groupId! })
        for (gid, members) in grouped.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            let totals = Set(members.compactMap(\.groupTotal)), indexes = members.compactMap(\.groupIndex)
            if totals.count > 1 { p.append("group \(gid): different totals \(totals.sorted())") }
            else if Set(indexes).count != indexes.count { p.append("group \(gid): an index appears twice") }
        }
        return p
    }
}
