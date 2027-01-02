import Foundation


public enum BigTasks {



    public static func isBig(_ task: TideTask, of kind: Kind?) -> Bool {


        guard !task.meta.deleted, task.status != .done, task.status != .dropped,
              task.groupId == nil, let maximum = kind?.learned.maxBlockMin, maximum > 0 else {
            return false
        }
        return task.durationMin > maximum
    }



    public static func blocksNeeded(_ task: TideTask, of kind: Kind?) -> Int {
        guard isBig(task, of: kind), let maximum = kind?.learned.maxBlockMin else { return 0 }
        return (task.durationMin - 1) / maximum + 1
    }


    public static func idsNeeded(_ task: TideTask, of kind: Kind?) -> Int {
        let count = blocksNeeded(task, of: kind)
        return count == 0 ? 0 : count - 1
    }












    public static func successorUpdates(for blocks: Array<TideTask>,
                                        in snapshot: Snapshot) -> Array<TideTask> {
        guard let first = blocks.first, let last = blocks.last, blocks.count > 1 else { return [] }
        let blockIds = Set(blocks.map(\.meta.id))
        return snapshot.tasks.compactMap { task in
            guard !blockIds.contains(task.meta.id), !task.meta.deleted,
                  task.dependsOn.contains(first.meta.id) else { return nil }
            var updated = task
            updated.dependsOn = task.dependsOn.map { $0 == first.meta.id ? last.meta.id : $0 }
            return updated
        }
    }

    public static func split(_ task: TideTask, of kind: Kind?, ids: Array<UUID>) -> Array<TideTask>? {
        let count = blocksNeeded(task, of: kind)
        guard count > 0, ids.count >= count - 1 else { return nil }

        let base = task.durationMin / count
        let extra = task.durationMin % count
        let groupId = task.meta.id
        return (0..<count).map { offset in
            var meta = task.meta
            if offset > 0 {



                meta.id = ids[offset - 1]
                meta.version = 0
                meta.deleted = false
            }
            return TideTask(
                meta: meta,
                title: task.title,
                kindId: task.kindId,
                areaId: task.areaId,
                durationMin: base + (offset < extra ? 1 : 0),
                durationIsEstimate: task.durationIsEstimate,
                deadline: task.deadline,
                deadlineHard: task.deadlineHard,
                important: task.important,
                pinnedStart: offset == 0 ? task.pinnedStart : nil,
                repeatRuleId: offset == 0 ? task.repeatRuleId : nil,
                dependsOn: offset == 0 ? task.dependsOn : [previousId(offset: offset, firstId: groupId, ids: ids)],
                groupId: groupId,
                groupIndex: offset + 1,
                groupTotal: count,
                status: .open,
                inboxQuestion: offset == 0 ? task.inboxQuestion : nil,
                note: offset == 0 ? task.note : "",
                subSteps: offset == 0 ? task.subSteps : [],
                createdVia: task.createdVia,
                sourceReminderId: offset == 0 ? task.sourceReminderId : nil
            )
        }
    }


    private static func previousId(offset: Int, firstId: UUID, ids: Array<UUID>) -> UUID {
        offset == 1 ? firstId : ids[offset - 2]
    }


    public static func openBlocks(groupId: UUID, in snapshot: Snapshot) -> Array<TideTask> {
        snapshot.tasks
            .filter {
                $0.groupId == groupId && !$0.meta.deleted && $0.status != .done && $0.status != .dropped
            }
            .sorted {
                let left = $0.groupIndex ?? 0
                let right = $1.groupIndex ?? 0
                return left == right
                    ? $0.meta.id.uuidString < $1.meta.id.uuidString
                    : left < right
            }
    }



    public static func remainingMinutes(groupId: UUID, in snapshot: Snapshot) -> Int {
        openBlocks(groupId: groupId, in: snapshot).reduce(0) { $0 + $1.durationMin }
    }
}
