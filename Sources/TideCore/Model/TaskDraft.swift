import Foundation





public enum TaskDraft {


    public static let startDurationMin = 30







    public static func empty(id: UUID = UUID(), of kind: Kind? = nil, now: Date, by writer: Writer) -> TideTask {
        let estimate = kind?.learned.durationMean ?? startDurationMin
        return TideTask(meta: RecordMeta(id: id, createdAt: now, updatedAt: now, updatedBy: writer,
                                         version: 0, deleted: false),
                        title: "", kindId: kind?.meta.id, areaId: kind?.defaultAreaId,
                        durationMin: estimate > 0 ? estimate : startDurationMin,
                        durationIsEstimate: true, deadline: nil, deadlineHard: false, important: false,
                        pinnedStart: nil, repeatRuleId: nil, dependsOn: [], groupId: nil,
                        groupIndex: nil, groupTotal: nil, status: .open, inboxQuestion: nil,
                        note: "", subSteps: [], createdVia: .app, sourceReminderId: nil)
    }


    public struct Correction: Hashable, Sendable {
        public var task: TideTask
        public var kind: Kind?
    }







    public static func correct(_ task: TideTask, to minutes: Int, of kind: Kind?) -> Correction {
        guard minutes > 0 else { return Correction(task: task, kind: nil) }
        var corrected = task
        corrected.durationMin = minutes
        corrected.durationIsEstimate = false











        guard task.durationIsEstimate, var taughtKind = kind,
              taughtKind.meta.id == task.kindId,
              taughtKind.learned.isUnmeasured,
              minutes != task.durationMin,
              minutes != taughtKind.learned.durationMean else {
            return Correction(task: corrected, kind: nil)
        }
        taughtKind.defaultDurationMin = minutes
        taughtKind.learned = .start(forDurationMin: minutes)
        return Correction(task: corrected, kind: taughtKind)
    }






    public static func withKind(_ kind: Kind?, _ task: TideTask, previous: Kind?) -> TideTask {
        var out = task
        out.kindId = kind?.meta.id
        if task.durationIsEstimate {
            let estimate = kind?.learned.durationMean ?? startDurationMin
            out.durationMin = estimate > 0 ? estimate : startDurationMin
        }
        if task.areaId == nil || task.areaId == previous?.defaultAreaId {
            out.areaId = kind?.defaultAreaId
        }
        return out
    }







    public static func prepared(_ task: TideTask) -> TideTask {
        var out = task
        out.title = out.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return out
    }










    public static func problems(_ task: TideTask) -> [String] {
        var result = task.validationProblems()
        if task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            result.append("task \(task.meta.id): title must not be empty")
        }
        return result
    }









    public static let unknownGroupWord = "Teil unbekannt"





    public static func groupWord(for task: TideTask) -> String? {





        switch (task.groupId, task.groupIndex, task.groupTotal) {
        case (nil, nil, nil): return nil
        case let (_?, index?, total?) where index >= 1 && index <= total: return "Teil \(index) von \(total)"
        default: return unknownGroupWord
        }
    }



    public static func spokenGroupWord(for task: TideTask) -> String? {
        groupWord(for: task)
    }
}
