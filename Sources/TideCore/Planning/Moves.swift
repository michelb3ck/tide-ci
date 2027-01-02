import Foundation







public typealias MoveGate = @Sendable (MoveKind, TideTask?, Snapshot) -> Bool





public enum MoveReason {

    public static let newEvent = "new event"

    public static let overrun = "overrun"

    public static let dayOff = "day off"
}



public struct SlotMove: Codable, Hashable, Sendable {
    public var slotId: UUID
    public var taskId: UUID
    public var from: TimeWindow
    public var to: TimeWindow


    public var moveKind: MoveKind?




    public var reason: String







    public var alsoRemoves: [UUID]
    public init(slotId: UUID, taskId: UUID, from: TimeWindow, to: TimeWindow, moveKind: MoveKind?,
                reason: String, alsoRemoves: [UUID] = []) {
        self.slotId = slotId; self.taskId = taskId; self.from = from; self.to = to
        self.moveKind = moveKind; self.reason = reason; self.alsoRemoves = alsoRemoves
    }
}



public struct SlotQuestion: Codable, Hashable, Sendable {
    public var slotId: UUID
    public var taskId: UUID

    public var slot: TimeWindow
    public init(slotId: UUID, taskId: UUID, slot: TimeWindow) {
        self.slotId = slotId; self.taskId = taskId; self.slot = slot
    }
}



public struct TightDeadline: Codable, Hashable, Sendable {
    public var taskId: UUID
    public var deadline: Date

    public var newEnd: Date?

    public var oldEnd: Date?
    public init(taskId: UUID, deadline: Date, newEnd: Date?, oldEnd: Date?) {
        self.taskId = taskId; self.deadline = deadline; self.newEnd = newEnd; self.oldEnd = oldEnd
    }
}


public struct MoveResult: Codable, Hashable, Sendable {

    public var automatic: [SlotMove]

    public var proposed: [SlotMove]

    public var questions: [SlotQuestion]

    public var tight: [TightDeadline]








    public var removed: [UUID]




    public var warnings: [PlanWarning]



    public var reason: String
    public init(automatic: [SlotMove] = [], proposed: [SlotMove] = [], questions: [SlotQuestion] = [],
                tight: [TightDeadline] = [], removed: [UUID] = [], warnings: [PlanWarning] = [],
                reason: String = "") {
        self.automatic = automatic; self.proposed = proposed; self.questions = questions
        self.tight = tight; self.removed = removed; self.warnings = warnings; self.reason = reason
    }
    public static let empty = MoveResult()
}








public enum Moves {



    public static let alwaysAsk: MoveGate = { _, _, _ in false }




    public static let gate: MoveGate = { kind, task, snapshot in
        Autonomy.decide(moveKind: kind, task: task, in: snapshot) == .automatic
    }







    public static func afterNewEvent(_ event: ExternalEvent, in snapshot: Snapshot, now: Date,
                                     gate: @escaping MoveGate = Moves.gate) -> MoveResult {



        guard event.start < event.end, !(event.isAllDay && !event.isBlocker) else { return .empty }
        let covered = snapshot.slots.filter { s in
            !s.meta.deleted && s.state == .planned && s.end > now
                && s.start < event.end && event.start < s.end
        }






        let known = snapshot.events.contains {
            $0.ekEventId == event.ekEventId && $0.start == event.start && $0.end == event.end
                && $0.isAllDay == event.isAllDay && $0.isBlocker == event.isBlocker
        }

        return giveWay(covered, mustLeave: Set(covered.map(\.meta.id)), reason: MoveReason.newEvent,
                       extraBusy: known ? [] : [event], in: snapshot, now: now, gate: gate,
                       reportsTight: false)
    }











    public static func questions(_ snapshot: Snapshot, now: Date,
                                 alreadyAsked: Set<UUID> = []) -> [SlotQuestion] {
        let tasksById = Dictionary(snapshot.tasks.map { ($0.meta.id, $0) }, uniquingKeysWith: { a, _ in a })
        let kinds = Dictionary(snapshot.kinds.map { ($0.meta.id, $0) }, uniquingKeysWith: { a, _ in a })
        return snapshot.slots
            .filter { s in
                guard !s.meta.deleted, !alreadyAsked.contains(s.meta.id) else { return false }
                guard let task = tasksById[s.taskId], !task.meta.deleted,
                      task.status != .done, task.status != .dropped else { return false }
                if task.kindId.flatMap({ kinds[$0] })?.isRoutine == true, s.movedBy == nil { return false }
                switch s.state {
                case .missed: return true
                case .planned: return s.end <= now
                case .running, .done, .moved: return false
                }
            }
            .sorted { $0.start == $1.start ? $0.meta.id.uuidString < $1.meta.id.uuidString : $0.start < $1.start }
            .map { SlotQuestion(slotId: $0.meta.id, taskId: $0.taskId,
                                slot: TimeWindow(start: $0.start, end: $0.end)) }
    }













    public static func afterOverrun(slotId: UUID, newEnd: Date, in snapshot: Snapshot, now: Date,
                                    gate: @escaping MoveGate = Moves.gate) -> MoveResult {
        guard let running = snapshot.slots.first(where: { $0.meta.id == slotId && !$0.meta.deleted }),
              running.state == .running, newEnd > running.end else { return .empty }
        let tasksById = Dictionary(snapshot.tasks.map { ($0.meta.id, $0) }, uniquingKeysWith: { a, _ in a })
        let kinds = Dictionary(snapshot.kinds.map { ($0.meta.id, $0) }, uniquingKeysWith: { a, _ in a })

        let group = tasksById[running.taskId]?.groupId
        let atRisk = snapshot.slots.filter { s in
            guard !s.meta.deleted, s.state == .planned, s.end > now,
                  s.meta.id != running.meta.id, s.start >= running.end else { return false }
            let other = tasksById[s.taskId]
            let buffer = max(0, other?.kindId.flatMap { kinds[$0] }?.learned.bufferBeforeMin ?? 0)





            let sibling = group != nil && other?.groupId == group
            let lead = sibling ? max(buffer, Planner.groupBreakMin) : buffer
            return newEnd > s.start.addingTimeInterval(-Double(lead) * 60)
        }
        guard !atRisk.isEmpty else { return .empty }

        var longer = snapshot
        longer.slots = snapshot.slots.map { s in
            guard s.meta.id == running.meta.id else { return s }
            var stretched = s
            stretched.end = newEnd
            return stretched
        }



        let mustLeave = Set(atRisk.filter { newEnd > $0.start }.map(\.meta.id))
        return giveWay(atRisk, mustLeave: mustLeave, reason: MoveReason.overrun, extraBusy: [],
                       in: longer, now: now, gate: gate, reportsTight: false)
    }












    public static func afterDayOff(_ span: TimeWindow, in snapshot: Snapshot, now: Date) -> MoveResult {
        guard span.start < span.end else { return .empty }
        let tasksById = Dictionary(snapshot.tasks.map { ($0.meta.id, $0) }, uniquingKeysWith: { a, _ in a })
        let inside = snapshot.slots.filter { s in
            guard !s.meta.deleted, s.state == .planned, s.end > now,
                  s.start < span.end, span.start < s.end else { return false }
            guard let task = tasksById[s.taskId] else { return true }





            let closed = task.meta.deleted || task.status == .done || task.status == .dropped
            return closed || task.pinnedStart == nil
        }


        let blocker = ExternalEvent(ekEventId: "tide-day-off", calendarId: "tide", title: "frei",
                                    start: span.start, end: span.end, isAllDay: false, isBlocker: true)

        return giveWay(inside, mustLeave: Set(inside.map(\.meta.id)), reason: MoveReason.dayOff,
                       extraBusy: [blocker], in: snapshot, now: now, gate: nil, reportsTight: true)
    }













    private static func giveWay(_ giving: [Slot], mustLeave: Set<UUID>, reason: String,
                                extraBusy: [ExternalEvent], in snapshot: Snapshot, now: Date,
                                gate: MoveGate?, reportsTight: Bool) -> MoveResult {
        guard !giving.isEmpty else { return .empty }
        let tasksById = Dictionary(snapshot.tasks.map { ($0.meta.id, $0) }, uniquingKeysWith: { a, _ in a })
        let kinds = Dictionary(snapshot.kinds.map { ($0.meta.id, $0) }, uniquingKeysWith: { a, _ in a })
        func earlier(_ a: Slot, _ b: Slot) -> Bool {
            a.start == b.start ? a.meta.id.uuidString < b.meta.id.uuidString : a.start < b.start
        }

        var result = MoveResult()


        func finish(_ r: MoveResult) -> MoveResult {
            var out = r














            let onAQuestion = Set(out.proposed.flatMap { [$0.slotId] + $0.alsoRemoves })
            let goneForCertain = Set(out.removed).subtracting(onAQuestion)
            if !goneForCertain.isEmpty {
                out.warnings = out.warnings.map { warning in
                    var w = warning
                    w.moveCandidateSlotIds = w.moveCandidateSlotIds.filter { !goneForCertain.contains($0) }
                    return w
                }
            }
            let changed = !out.automatic.isEmpty || !out.proposed.isEmpty || !out.removed.isEmpty
                || !out.warnings.isEmpty || !out.tight.isEmpty
            out.reason = changed ? reason : ""
            return out
        }

        var decided: [(taskId: UUID, move: SlotMove, alone: Bool)] = []
        var moving: [Slot] = []

        var closedGone = Set<UUID>()
        for s in giving.sorted(by: earlier) {
            guard let task = tasksById[s.taskId] else { continue }






            if task.meta.deleted || task.status == .done || task.status == .dropped {






                if mustLeave.contains(s.meta.id) {
                    result.removed.append(s.meta.id)
                    closedGone.insert(s.meta.id)
                }
            } else if task.pinnedStart != nil {



                if mustLeave.contains(s.meta.id) {
                    result.warnings.append(PlanWarning(reason: .pinnedOverlap, taskId: task.meta.id,
                                                       moveCandidateSlotIds: [s.meta.id]))
                }
            } else {
                moving.append(s)
            }
        }
        guard !moving.isEmpty else { return finish(result) }


        var plannedAhead: [UUID: [Slot]] = [:]
        for s in snapshot.slots where !s.meta.deleted && s.state == .planned && s.end > now {
            plannedAhead[s.taskId, default: []].append(s)
        }



        var affected = Set(moving.map(\.taskId))
        var grew = true
        while grew {
            grew = false
            for task in snapshot.tasks where !affected.contains(task.meta.id) {
                guard !task.meta.deleted, task.pinnedStart == nil, plannedAhead[task.meta.id] != nil,
                      task.status != .done, task.status != .dropped,
                      task.dependsOn.contains(where: { affected.contains($0) }) else { continue }
                affected.insert(task.meta.id)
                grew = true
            }
        }



        var releasedByTask: [UUID: [Slot]] = [:]
        for id in affected where !(plannedAhead[id] ?? []).isEmpty {
            releasedByTask[id] = plannedAhead[id]!.sorted(by: earlier)
        }




        func tasksHolding(_ busy: Set<UUID>) -> Set<UUID> {
            var held = Set<UUID>()
            for (taskId, blocks) in releasedByTask
            where blocks.contains(where: { busy.contains($0.meta.id) }) {
                held.insert(taskId)
            }
            return held
        }







        func tasksStuck(_ busy: Set<UUID>) -> Set<UUID> {
            tasksHolding(busy).filter { taskId in
                (releasedByTask[taskId] ?? []).allSatisfy { busy.contains($0.meta.id) }
            }
        }

















        func planOnce(busy: Set<UUID>, releasingHeldFor releasedTaskId: UUID? = nil) -> PlanResult {















            let stuck = tasksStuck(busy)
            var free = snapshot
            free.events.append(contentsOf: extraBusy)





            var released = closedGone
            for (_, blocks) in releasedByTask {
                for b in blocks where !busy.contains(b.meta.id) || b.taskId == releasedTaskId {
                    released.insert(b.meta.id)
                }
            }













            var standIns: [TideTask] = []
            free.slots = snapshot.slots.map { s in
                if released.contains(s.meta.id) {








                    var gone = s
                    gone.meta.deleted = true
                    return gone
                }








                guard !s.meta.deleted, releasedByTask[s.taskId] != nil,
                      !stuck.contains(s.taskId),
                      s.state == .planned || s.state == .running || s.state == .done,
                      let real = tasksById[s.taskId] else { return s }
                var standIn = real
                standIn.meta.id = s.meta.id
                standIn.status = .dropped









                standIn.pinnedStart = s.start
                standIn.dependsOn = []
                standIns.append(standIn)
                var booked = s
                booked.taskId = standIn.meta.id
                return booked
            }

            var holdsWork = Set<UUID>()
            for s in free.slots where !s.meta.deleted
                && (s.state == .planned || s.state == .running || s.state == .done) {
                holdsWork.insert(s.taskId)
            }
            free.tasks = snapshot.tasks.map { task in
                if affected.contains(task.meta.id) && !stuck.contains(task.meta.id) {
                    var open = task
                    open.status = .open
                    return open
                }




                guard task.pinnedStart == nil, task.status == .open || task.status == .planned,
                      !holdsWork.contains(task.meta.id) else { return task }
                var frozen = task
                frozen.status = .dropped
                return frozen
            }
            free.tasks.append(contentsOf: standIns)
            return Planner.plan(free, now: now)
        }




























        func retryHeldTasks(in primary: PlanResult, busy: Set<UUID>) -> PlanResult {
            let stuck = tasksStuck(busy)
            var heldPartial = tasksHolding(busy).subtracting(stuck)
            heldPartial = Set(heldPartial.filter { taskId in
                primary.warnings.contains { $0.taskId == taskId && $0.reason == .noPlaceFound }
            })
            var combined = primary
            for taskId in retryOrder(heldPartial) {
                let retry = planOnce(busy: busy, releasingHeldFor: taskId)
                guard retry.placements.contains(where: { $0.taskId == taskId }) else { continue }
                guard agreesAboutEveryOtherTask(combined, retry, except: taskId) else { continue }
                combined = retry
            }
            return combined
        }








        func retryOrder(_ taskIds: Set<UUID>) -> [UUID] {
            var rank: [UUID: Int] = [:]
            for (i, task) in PlanOrder.order(snapshot).tasks.enumerated() { rank[task.meta.id] = i }
            return taskIds.sorted {
                let a = rank[$0] ?? Int.max, b = rank[$1] ?? Int.max
                return a == b ? $0.uuidString < $1.uuidString : a < b
            }
        }










        func agreesAboutEveryOtherTask(_ a: PlanResult, _ b: PlanResult, except taskId: UUID) -> Bool {
            guard Set(a.placements.filter { $0.taskId != taskId })
                    == Set(b.placements.filter { $0.taskId != taskId }) else { return false }
            return keptByTask(a, except: taskId) == keptByTask(b, except: taskId)
        }



        func keptByTask(_ plan: PlanResult, except taskId: UUID) -> [UUID: Set<UUID>] {
            let byTask = Dictionary(plan.placements.map { ($0.taskId, $0) },
                                    uniquingKeysWith: { a, _ in a })
            var out: [UUID: Set<UUID>] = [:]
            for (id, blocks) in keptBlocks(byTask) where id != taskId {
                out[id] = Set(blocks.map(\.meta.id))
            }
            return out
        }



















        func gapWanted(_ taskId: UUID, after other: UUID) -> TimeInterval {
            let mine = tasksById[taskId]?.kindId.flatMap { kinds[$0] }?.learned
            let its = tasksById[other]?.kindId.flatMap { kinds[$0] }?.learned
            let group = tasksById[taskId]?.groupId
            let sibling = group != nil && tasksById[other]?.groupId == group
            let floor = sibling ? Planner.groupBreakMin : 0
            return Double(max(0, max(mine?.bufferBeforeMin ?? 0, its?.bufferAfterMin ?? 0, floor))) * 60
        }


        func endBeforePlan(_ taskId: UUID) -> Date? { (plannedAhead[taskId] ?? []).map(\.end).max() }






        func requiredGap(_ taskId: UUID, after dep: UUID, newEnd: Date) -> TimeInterval {
            guard endBeforePlan(dep).map({ newEnd > $0 }) ?? true else { return 0 }
            return gapWanted(taskId, after: dep)
        }






        func keptBlocks(_ placements: [UUID: Placement]) -> [UUID: [Slot]] {
            var kept: [UUID: [Slot]] = [:]
            for (taskId, blocks) in releasedByTask where placements[taskId] == nil {
                kept[taskId] = blocks.filter { !mustLeave.contains($0.meta.id) }
            }



            func endOf(_ taskId: UUID) -> Date? {
                if let p = placements[taskId] { return p.end }
                if let own = kept[taskId] { return own.map(\.end).max() }
                return (plannedAhead[taskId] ?? []).filter { !mustLeave.contains($0.meta.id) }
                    .map(\.end).max()
            }
            var shrank = true
            while shrank {
                shrank = false
                for (taskId, blocks) in kept {
                    guard let task = tasksById[taskId], !task.dependsOn.isEmpty else { continue }
                    let stays = blocks.filter { b in
                        task.dependsOn.allSatisfy { dep in
                            endOf(dep).map {
                                b.start >= $0.addingTimeInterval(requiredGap(taskId, after: dep, newEnd: $0))
                            } ?? true
                        }
                    }
                    if stays.count != blocks.count { kept[taskId] = stays; shrank = true }
                }
            }
            return kept
        }

        var busy = Set<UUID>()
        var plan = retryHeldTasks(in: planOnce(busy: busy), busy: busy)
        var placementByTask = Dictionary(plan.placements.map { ($0.taskId, $0) },
                                         uniquingKeysWith: { a, _ in a })
        var kept = keptBlocks(placementByTask)





        var warningsBeforeStuck: [UUID: [PlanWarning]] = [:]




















        var seen: Set<Set<UUID>> = [busy]





        let passLimit = 8 * max(1, plannedAhead.values.joined().count) + 16
        var passes = 0













        var holdFast = false
        while true {







            let want = Set(kept.values.joined().map(\.meta.id))
            let newly = want.subtracting(busy)
            var stale = holdFast ? Set<UUID>() : busy.subtracting(want)



            if !holdFast,
               seen.contains(busy.union(newly).subtracting(stale)) || passes >= passLimit {
                holdFast = true
                stale = []
            }
            guard !newly.isEmpty || !stale.isEmpty else { break }
            let next = busy.union(newly).subtracting(stale)
            seen.insert(next)
            passes += 1
            let heldBefore = tasksStuck(busy)
            busy = next
            let heldAfter = tasksStuck(busy)
            for taskId in heldAfter.subtracting(heldBefore) {
                let own = plan.warnings.filter { $0.taskId == taskId }
                if !own.isEmpty { warningsBeforeStuck[taskId] = own }
            }



            for taskId in heldBefore.subtracting(heldAfter) { warningsBeforeStuck[taskId] = nil }
            plan = retryHeldTasks(in: planOnce(busy: busy), busy: busy)
            placementByTask = Dictionary(plan.placements.map { ($0.taskId, $0) },
                                         uniquingKeysWith: { a, _ in a })
            kept = keptBlocks(placementByTask)
        }





        func endAfterPlan(_ taskId: UUID) -> Date? {
            if let p = placementByTask[taskId] { return p.end }
            if let own = kept[taskId] { return own.map(\.end).max() }
            return (plannedAhead[taskId] ?? []).filter { !mustLeave.contains($0.meta.id) }
                .map(\.end).max()
        }




        let givingTaskIds = Set(moving.map(\.taskId))


        var forcedByMove: [UUID: [UUID]] = [:]
        for (taskId, blocks) in releasedByTask.sorted(by: { earlier($0.value[0], $1.value[0]) }) {
            guard let task = tasksById[taskId], let first = blocks.first else { continue }
            let followsOnly = !givingTaskIds.contains(taskId)
            let hard = task.deadlineHard ? task.deadline : nil



            let oldEnd = blocks.map(\.end).max()


            let fromPlan = plan.warnings.filter { $0.taskId == taskId }
            let own = fromPlan.isEmpty ? (warningsBeforeStuck[taskId] ?? []) : fromPlan
            let carried = own.filter { !(reportsTight && $0.reason == .deadlineUnreachable) }
            guard let place = placementByTask[taskId] else {









                let mayStay = Set((kept[taskId] ?? []).map(\.meta.id))
                let afterItsDependencies = mayStay.count == blocks.count






                let lostDependencies = task.dependsOn.contains { dep in
                    releasedByTask[dep] != nil && endAfterPlan(dep) == nil
                }
                if followsOnly, afterItsDependencies {

















                    result.warnings.append(contentsOf: carried.filter {
                        $0.reason != .noPlaceFound && $0.reason != .dependencyNotPlaced
                    })
                    if lostDependencies {
                        result.warnings.append(PlanWarning(reason: .dependencyNotPlaced,
                                                           taskId: taskId, moveCandidateSlotIds: []))
                    }
                    continue
                }
                result.warnings.append(contentsOf: carried.isEmpty
                    ? [PlanWarning(reason: .noPlaceFound, taskId: taskId, moveCandidateSlotIds: [])]
                    : carried)
                if reportsTight, let hard {
                    result.tight.append(TightDeadline(taskId: taskId, deadline: hard,
                                                      newEnd: nil, oldEnd: oldEnd))
                }






                let goes = blocks.filter { !mayStay.contains($0.meta.id) }
                result.removed.append(contentsOf: goes.map(\.meta.id))





                for b in goes where !mustLeave.contains(b.meta.id) {




                    forcedByMove[b.meta.id] = task.dependsOn
                        .sorted(by: { $0.uuidString < $1.uuidString })
                        .filter { dep in
                            guard releasedByTask[dep] != nil, let end = endAfterPlan(dep) else {
                                return false
                            }





                            let gap = requiredGap(taskId, after: dep, newEnd: end)
                            return b.start < end.addingTimeInterval(gap)
                        }
                }
                continue
            }





            if blocks.count == 1, place.start == first.start, place.end == first.end {
                result.warnings.append(contentsOf: carried)
                continue
            }
            let kind = task.kindId.flatMap { kinds[$0] }
            let moveKind = kind.map { MoveKind(kindId: $0.meta.id, reason: reason) }
            let move = SlotMove(slotId: first.meta.id, taskId: taskId,
                                from: TimeWindow(start: first.start, end: first.end),
                                to: TimeWindow(start: place.start, end: place.end),
                                moveKind: moveKind, reason: reason,
                                alsoRemoves: blocks.dropFirst().map(\.meta.id))



            let alone = gate == nil || (moveKind.map { gate!($0, task, snapshot) } ?? false)
            decided.append((taskId: taskId, move: move, alone: alone))
            result.removed.append(contentsOf: blocks.dropFirst().map(\.meta.id))
            result.warnings.append(contentsOf: carried)
            if reportsTight, let hard, place.end > hard {
                result.tight.append(TightDeadline(taskId: taskId, deadline: hard,
                                                  newEnd: place.end, oldEnd: oldEnd))
            }
        }










        func lateBlocks(of dep: UUID, before start: Date) -> [UUID] {
            if let place = placementByTask[dep] {
                guard place.end > start, let first = releasedByTask[dep]?.first else { return [] }
                return [first.meta.id]
            }
            return (kept[dep] ?? []).filter { $0.end > start }.map(\.meta.id)
        }
        for task in snapshot.tasks.sorted(by: { $0.meta.id.uuidString < $1.meta.id.uuidString })
        where !task.meta.deleted && task.status != .done && task.status != .dropped
            && !task.dependsOn.isEmpty && releasedByTask[task.meta.id] == nil {

            let own = snapshot.slots.filter {
                !$0.meta.deleted && ($0.state == .planned || $0.state == .running)
                    && $0.taskId == task.meta.id
            }
            guard let start = own.map(\.start).min() else { continue }
            var late: [UUID] = []
            var lost = false
            for dep in task.dependsOn.sorted(by: { $0.uuidString < $1.uuidString }) {



                guard releasedByTask[dep] != nil, let other = tasksById[dep], !other.meta.deleted,
                      other.status != .done, other.status != .dropped else { continue }




                guard let end = endAfterPlan(dep) else {
                    lost = true
                    continue
                }
                guard start < end else { continue }
                late.append(contentsOf: lateBlocks(of: dep, before: start))
            }
            if lost {
                result.warnings.append(PlanWarning(reason: .dependencyNotPlaced,
                                                   taskId: task.meta.id, moveCandidateSlotIds: []))
            }
            guard !late.isEmpty else { continue }
            result.warnings.append(PlanWarning(reason: .dependencyLater, taskId: task.meta.id,
                                               moveCandidateSlotIds: late))
        }















        func learnedOf(_ taskId: UUID) -> LearnedKindParams? {
            tasksById[taskId]?.kindId.flatMap { kinds[$0] }?.learned
        }
        func minutes(_ m: Int) -> TimeInterval { Double(max(0, m)) * 60 }


        let slotsById = Dictionary(snapshot.slots.map { ($0.meta.id, $0) },
                                   uniquingKeysWith: { a, _ in a })
        var dependentsOf: [UUID: [UUID]] = [:]
        for task in snapshot.tasks where !task.meta.deleted {
            for dep in task.dependsOn { dependentsOf[dep, default: []].append(task.meta.id) }
        }




        func stillHeld() -> [Slot] {
            forcedByMove.sorted(by: { $0.key.uuidString < $1.key.uuidString }).compactMap {
                slotId, causes in
                let moves = causes.compactMap { c in decided.first(where: { $0.taskId == c }) }
                guard !moves.isEmpty, moves.allSatisfy({ !$0.alone }) else { return nil }
                return slotsById[slotId]
            }
        }
        var asked = Set(decided.filter { !$0.alone }.map(\.taskId))
        var spread = !asked.isEmpty
        while spread {
            spread = false


            let held = decided.filter { !$0.alone }
                .flatMap { releasedByTask[$0.taskId] ?? [] } + stillHeld()
            for i in decided.indices where decided[i].alone {
                let to = decided[i].move.to
                let waitsForAsked = tasksById[decided[i].taskId]?
                    .dependsOn.contains(where: { asked.contains($0) }) ?? false






                let somethingWaitsForIt = dependentsOf[decided[i].taskId]?
                    .contains(where: { asked.contains($0) }) ?? false




                let mine = learnedOf(decided[i].taskId)
                let myGroup = tasksById[decided[i].taskId]?.groupId
                let landsOnHeld = held.contains { b in
                    let its = learnedOf(b.taskId)






                    let sibling = myGroup != nil && tasksById[b.taskId]?.groupId == myGroup
                    let floor = sibling ? Planner.groupBreakMin : 0
                    let gapAfterMove = minutes(max(mine?.bufferAfterMin ?? 0, its?.bufferBeforeMin ?? 0, floor))
                    let gapBeforeMove = minutes(max(mine?.bufferBeforeMin ?? 0, its?.bufferAfterMin ?? 0, floor))
                    return b.start.addingTimeInterval(-gapAfterMove) < to.end
                        && to.start < b.end.addingTimeInterval(gapBeforeMove)
                }
                guard waitsForAsked || somethingWaitsForIt || landsOnHeld else { continue }
                decided[i].alone = false
                asked.insert(decided[i].taskId)
                spread = true
            }
        }








        for (slotId, causes) in forcedByMove.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            let found = causes.compactMap { c in decided.firstIndex(where: { $0.taskId == c }) }
            guard let i = found.first(where: { decided[$0].alone }) ?? found.first,
                  !decided[i].move.alsoRemoves.contains(slotId) else { continue }
            decided[i].move.alsoRemoves.append(slotId)
        }
        for d in decided {
            if d.alone { result.automatic.append(d.move) } else { result.proposed.append(d.move) }
        }

        result.warnings.sort {
            $0.taskId == $1.taskId ? $0.reason.rawValue < $1.reason.rawValue
                                   : $0.taskId.uuidString < $1.taskId.uuidString
        }
        return finish(result)
    }












    public struct MoveRecords: Hashable, Sendable {

        public var changes: [Action]


        public var log: [LogEntry]

        public var proposals: [Proposal]
        public init(changes: [Action] = [], log: [LogEntry] = [], proposals: [Proposal] = []) {
            self.changes = changes; self.log = log; self.proposals = proposals
        }
    }














    public static func records(for result: MoveResult, at time: Date, by writer: Writer,
                               ids: [UUID]) -> MoveRecords? {
        guard ids.count >= recordsNeeded(for: result) else { return nil }
        var records = MoveRecords()
        var next = 0
        func take() -> UUID { defer { next += 1 }; return ids[next] }

        func carryOut(_ action: Action, before: [String: JSONValue], after: [String: JSONValue]) {
            guard let entry = Autonomy.logEntry(for: action, id: take(), at: time, by: writer,
                                                before: before, after: after) else { return }
            records.changes.append(action)
            records.log.append(entry)
        }




        for slotId in freedWithoutAsking(result) {
            carryOut(Action(op: .delete, target: .record(slotId), data: [:], reason: result.reason,
                            explicitFromNutzer: false),
                     before: [:], after: [:])
        }
        for move in result.automatic {
            for slotId in move.alsoRemoves {
                carryOut(Action(op: .delete, target: .record(slotId), data: [:],
                                reason: move.reason, explicitFromNutzer: false),
                         before: [:], after: [:])
            }
            carryOut(moveAction(move), before: window(move.from), after: window(move.to))
        }
        for move in result.proposed {
            let meta = RecordMeta(id: take(), createdAt: time, updatedAt: time, updatedBy: writer,
                                  version: 0, deleted: false)


            let actions = [moveAction(move)] + move.alsoRemoves.map {
                Action(op: .delete, target: .record($0), data: [:], reason: move.reason,
                       explicitFromNutzer: false)
            }
            records.proposals.append(Proposal(meta: meta, createdBy: .app, actions: actions,
                                              reason: move.reason, moveKind: move.moveKind,
                                              status: .open))
        }
        return records
    }



    public static func recordsNeeded(for result: MoveResult) -> Int {
        let alone = result.automatic.reduce(result.automatic.count) { $0 + $1.alsoRemoves.count }
        return freedWithoutAsking(result).count + alone + result.proposed.count
    }




    private static func freedWithoutAsking(_ result: MoveResult) -> [UUID] {
        let withAMove = Set((result.automatic + result.proposed).flatMap(\.alsoRemoves))
        return result.removed.filter { !withAMove.contains($0) }
    }




    private static func moveAction(_ move: SlotMove) -> Action {
        Action(op: .move, target: .record(move.slotId), data: window(move.to), reason: move.reason,
               explicitFromNutzer: false)
    }


    private static func window(_ w: TimeWindow) -> [String: JSONValue] {
        ["start": .string(TideDate.format(w.start)), "end": .string(TideDate.format(w.end))]
    }
}
