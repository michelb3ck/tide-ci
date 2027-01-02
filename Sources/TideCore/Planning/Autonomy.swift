import Foundation


public enum AutonomyDecision: String, Codable, CaseIterable, Hashable, Sendable { case automatic, ask }



public enum Autonomy {

    public static let streakForAutomatic = 10







    public static func counters(for moveKind: MoveKind, in snapshot: Snapshot) -> [AutonomyCounter] {
        snapshot.autonomy
            .filter { !$0.meta.deleted && $0.moveKind == moveKind }
            .sorted { $0.meta.id.uuidString < $1.meta.id.uuidString }
    }



    public static func counter(for moveKind: MoveKind, in snapshot: Snapshot) -> AutonomyCounter? {
        counters(for: moveKind, in: snapshot).first
    }



    public static func decide(moveKind: MoveKind, task: TideTask?, in snapshot: Snapshot) -> AutonomyDecision {
        guard let task, task.pinnedStart == nil else {
            return .ask
        }




        let all = counters(for: moveKind, in: snapshot)
        return !all.isEmpty && all.allSatisfy(\.automatic) ? .automatic : .ask
    }




    public static func afterAnswer(accepted: Bool, moveKind: MoveKind, in snapshot: Snapshot,
                                   now: Date, by writer: Writer, newId: UUID) -> AutonomyCounter {
        if var existing = counter(for: moveKind, in: snapshot) {
            existing.meta.updatedAt = now
            existing.meta.updatedBy = writer
            if accepted {
                existing.streak += 1
                existing.automatic = existing.automatic || existing.streak >= streakForAutomatic
            } else {
                existing.streak = 0
                existing.automatic = false
            }
            return existing
        }

        let streak = accepted ? 1 : 0
        let automatic = accepted && streak >= streakForAutomatic
        let meta = RecordMeta(id: newId, createdAt: now, updatedAt: now, updatedBy: writer,
                              version: 0, deleted: false)
        return AutonomyCounter(meta: meta, moveKind: moveKind, streak: streak, automatic: automatic)
    }



    public static func switchedOff(moveKind: MoveKind, in snapshot: Snapshot,
                                   now: Date, by writer: Writer, newId: UUID) -> AutonomyCounter {
        if var existing = counter(for: moveKind, in: snapshot) {
            existing.meta.updatedAt = now
            existing.meta.updatedBy = writer
            existing.streak = 0
            existing.automatic = false
            return existing
        }

        let meta = RecordMeta(id: newId, createdAt: now, updatedAt: now, updatedBy: writer,
                              version: 0, deleted: false)
        return AutonomyCounter(meta: meta, moveKind: moveKind, streak: 0, automatic: false)
    }







    public static func logEntry(for action: Action, id: UUID, at time: Date, by writer: Writer,
                                before: [String: JSONValue], after: [String: JSONValue]) -> LogEntry? {
        guard let target = action.target else { return nil }
        let meta = RecordMeta(id: id, createdAt: time, updatedAt: time, updatedBy: writer,
                              version: 0, deleted: false)
        return LogEntry(meta: meta, time: time, actor: .app, action: action.op,
                        itemRef: target, before: before, after: after,
                        reason: action.reason, reaction: nil)
    }
}
