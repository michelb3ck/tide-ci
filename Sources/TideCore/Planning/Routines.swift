import Foundation




public enum Routines {

    public static let reason = "routine passed"


    public struct Tick: Hashable, Sendable {
        public var slotId: UUID
        public var taskId: UUID

        public var at: Date
        public init(slotId: UUID, taskId: UUID, at: Date) {
            self.slotId = slotId; self.taskId = taskId; self.at = at
        }
    }


    public struct TickRecords: Hashable, Sendable {
        public var changes: Array<Action>
        public var log: Array<LogEntry>
        public init(changes: Array<Action>, log: Array<LogEntry>) {
            self.changes = changes; self.log = log
        }
    }






    public static func passed(_ snapshot: Snapshot, now: Date) -> Array<Tick> {
        let tasksById = Dictionary(snapshot.tasks.map { ($0.meta.id, $0) },
                                   uniquingKeysWith: { first, _ in first })
        let kindsById = Dictionary(snapshot.kinds.map { ($0.meta.id, $0) },
                                   uniquingKeysWith: { first, _ in first })
        return snapshot.slots.filter { slot in
            guard !slot.meta.deleted, slot.state == .planned, slot.end <= now,
                  slot.movedBy == nil,
                  let task = tasksById[slot.taskId], !task.meta.deleted,
                  task.status != .done, task.status != .dropped,
                  let kindId = task.kindId, let kind = kindsById[kindId], kind.isRoutine else {
                return false
            }
            return true
        }
        .sorted {
            $0.end == $1.end ? $0.meta.id.uuidString < $1.meta.id.uuidString : $0.end < $1.end
        }
        .map { Tick(slotId: $0.meta.id, taskId: $0.taskId, at: $0.end) }
    }


    public static func recordsNeeded(for ticks: Array<Tick>) -> Int { ticks.count }















    public static func records(for ticks: Array<Tick>, at time: Date, by writer: Writer,
                               ids: Array<UUID>) -> TickRecords? {
        guard ids.count >= recordsNeeded(for: ticks) else { return nil }
        var records = TickRecords(changes: [], log: [])
        for (index, tick) in ticks.enumerated() {
            let action = Action(op: .complete, target: .record(tick.taskId),
                                data: ["slot": .string(tick.slotId.uuidString),
                                       "at": .string(TideDate.format(tick.at))],
                                reason: reason, explicitFromNutzer: false)
            if var entry = Autonomy.logEntry(
                for: action, id: ids[index], at: time, by: writer,
                before: ["slotState": .string(SlotState.planned.rawValue)],
                after: ["slotState": .string(SlotState.done.rawValue)]) {
                entry.time = tick.at
                records.changes.append(action)
                records.log.append(entry)
            }
        }
        return records
    }
}
