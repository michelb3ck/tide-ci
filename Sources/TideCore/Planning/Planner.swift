import Foundation



public struct Placement: Codable, Hashable, Sendable {
    public var taskId: UUID
    public var start: Date
    public var end: Date

    public var pinned: Bool
    public init(taskId: UUID, start: Date, end: Date, pinned: Bool) {
        self.taskId = taskId; self.start = start; self.end = end; self.pinned = pinned
    }
}



public struct PlanWarning: Codable, Hashable, Sendable {
    public enum Reason: String, Codable, CaseIterable, Hashable, Sendable {

        case deadlineUnreachable

        case noPlaceFound

        case dependencyNotPlaced

        case dependencyCycle


        case pinnedOverlap





        case dependencyLater
    }
    public var reason: Reason
    public var taskId: UUID


    public var moveCandidateSlotIds: [UUID]
    public init(reason: Reason, taskId: UUID, moveCandidateSlotIds: [UUID]) {
        self.reason = reason; self.taskId = taskId; self.moveCandidateSlotIds = moveCandidateSlotIds
    }
}

public struct PlanResult: Codable, Hashable, Sendable {

    public var placements: [Placement]

    public var warnings: [PlanWarning]

    public var changes: [Action]

    public var proposals: [Proposal]
    public init(placements: [Placement] = [], warnings: [PlanWarning] = [],
                changes: [Action] = [], proposals: [Proposal] = []) {
        self.placements = placements; self.warnings = warnings
        self.changes = changes; self.proposals = proposals
    }
    public static let empty = PlanResult()
}



public enum Planner {

    public static let horizonDays = 28











    public static let groupBreakMin = 15

    public static func plan(_ snapshot: Snapshot, now: Date) -> PlanResult {
        let ordered = PlanOrder.order(snapshot)
        guard !ordered.tasks.isEmpty else { return .empty }
        let droppedEdges = Set(ordered.ignoredDependencies)
        let zone = snapshot.timeZone ?? TimeZone(secondsFromGMT: 0)!
        let cal = TideCalendar.make(timeZone: zone)
        let horizonEnd = cal.date(byAdding: .day, value: horizonDays, to: now)
            ?? now.addingTimeInterval(Double(horizonDays) * 86_400)





        var cache = AvailabilityCache(snapshot, from: now, to: horizonEnd)

        let kinds = Dictionary(snapshot.kinds.map { ($0.meta.id, $0) }, uniquingKeysWith: { a, _ in a })
        let areas = Dictionary(snapshot.areas.map { ($0.meta.id, $0) }, uniquingKeysWith: { a, _ in a })
        let tasksById = Dictionary(snapshot.tasks.map { ($0.meta.id, $0) }, uniquingKeysWith: { a, _ in a })


        let moveCounts = PlanOrder.moveCounts(in: snapshot)


        var endByTask: [UUID: Date] = [:]

        var hasSlot = Set<UUID>()
        for s in snapshot.slots where !s.meta.deleted {
            guard s.state == .planned || s.state == .running || s.state == .done else { continue }
            hasSlot.insert(s.taskId)


            guard s.state != .done else { continue }
            endByTask[s.taskId] = max(endByTask[s.taskId] ?? s.end, s.end)
        }

        var plannedSlotsByTask: [UUID: [Slot]] = [:]
        for s in snapshot.slots where !s.meta.deleted && s.state == .planned {
            plannedSlotsByTask[s.taskId, default: []].append(s)
        }

        var runningOrDone = Set<UUID>()
        for s in snapshot.slots where !s.meta.deleted && (s.state == .running || s.state == .done) {
            runningOrDone.insert(s.taskId)
        }

        var placements: [Placement] = []
        var warnings: [PlanWarning] = []

        var unplaced = Set<UUID>()

















        var windowsByGroup: [UUID: [TimeWindow]] = [:]
        for s in snapshot.slots where !s.meta.deleted {
            guard s.state == .planned || s.state == .running || s.state == .done else { continue }
            guard let group = tasksById[s.taskId]?.groupId else { continue }
            let end = s.state == .done ? min(s.end, now) : s.end
            guard end > s.start else { continue }
            windowsByGroup[group, default: []].append(TimeWindow(start: s.start, end: end))
        }


        func allowsPlacement(_ t: TideTask) -> Bool {
            guard let a = t.areaId ?? t.kindId.flatMap({ kinds[$0]?.defaultAreaId }) else { return true }
            return areas[a]?.allowPlacement ?? true
        }



        func take(_ t: TideTask, from start: Date, to end: Date, pinned: Bool) {
            placements.append(Placement(taskId: t.meta.id, start: start, end: end, pinned: pinned))
            endByTask[t.meta.id] = max(endByTask[t.meta.id] ?? end, end)
            if let group = t.groupId {
                windowsByGroup[group, default: []].append(TimeWindow(start: start, end: end))
            }
            let learned = t.kindId.flatMap { kinds[$0] }?.learned
            cache.add(TimeWindow(start: start, end: end),
                      bufferBefore: max(0, learned?.bufferBeforeMin ?? 0),
                      bufferAfter: max(0, learned?.bufferAfterMin ?? 0))
        }


        for t in ordered.tasks where t.pinnedStart != nil {
            let start = t.pinnedStart!



            if runningOrDone.contains(t.meta.id) { continue }
            if plannedSlotsByTask[t.meta.id]?.contains(where: { $0.start == start }) == true { continue }
            let end = start.addingTimeInterval(Double(t.durationMin) * 60)

            guard end > now, t.durationMin > 0 else { unplaced.insert(t.meta.id); continue }

            let covered = snapshot.slots.filter { s in
                !s.meta.deleted && (s.state == .planned || s.state == .running)
                    && s.taskId != t.meta.id && s.start < end && start < s.end
            }
            let pinnedClash = placements.contains { $0.pinned && $0.start < end && start < $0.end }
            if !covered.isEmpty || pinnedClash {
                warnings.append(PlanWarning(reason: .pinnedOverlap, taskId: t.meta.id,
                                            moveCandidateSlotIds: covered
                                                .sorted { $0.start == $1.start
                                                    ? $0.meta.id.uuidString < $1.meta.id.uuidString
                                                    : $0.start < $1.start }
                                                .map(\.meta.id)))
            }
            take(t, from: start, to: end, pinned: true)
        }


        for t in ordered.tasks where t.pinnedStart == nil {
            if hasSlot.contains(t.meta.id) { continue }


            guard allowsPlacement(t) else { unplaced.insert(t.meta.id); continue }
            guard t.durationMin > 0 else {
                warnings.append(PlanWarning(reason: .noPlaceFound, taskId: t.meta.id, moveCandidateSlotIds: []))
                unplaced.insert(t.meta.id)
                continue
            }

            var earliest = now
            var blocked = false
            for d in t.dependsOn.sorted(by: { $0.uuidString < $1.uuidString }) {


                if droppedEdges.contains(DependencyEdge(task: t.meta.id, dependsOn: d)) { continue }
                if unplaced.contains(d) { blocked = true; break }
                if let e = endByTask[d] { earliest = max(earliest, e) }
            }
            if blocked {
                warnings.append(PlanWarning(reason: .dependencyNotPlaced, taskId: t.meta.id, moveCandidateSlotIds: []))
                unplaced.insert(t.meta.id)
                continue
            }

            let kind = t.kindId.flatMap { kinds[$0] }
            let deadlineLimits = t.deadline.map { $0 <= horizonEnd } ?? false
            let limit = deadlineLimits ? t.deadline! : horizonEnd








            func fitClearOfSiblings(from: Date, to: Date) -> TimeWindow? {
                var searchFrom = from
                while let fit = Availability.earliestFit(snapshot, kind: kind, minutes: t.durationMin,
                                                         from: searchFrom, to: to, cache: cache) {
                    guard let group = t.groupId, let siblings = windowsByGroup[group] else { return fit }
                    let gap = Double(groupBreakMin) * 60
                    var pushTo: Date? = nil
                    for w in siblings
                    where fit.start < w.end.addingTimeInterval(gap)
                        && w.start.addingTimeInterval(-gap) < fit.end {
                        let after = w.end.addingTimeInterval(gap)
                        pushTo = max(pushTo ?? after, after)
                    }


                    guard let pushTo, pushTo > searchFrom else { return fit }
                    searchFrom = pushTo
                }
                return nil
            }

            if let fit = fitClearOfSiblings(from: earliest, to: limit) {
                take(t, from: fit.start, to: fit.end, pinned: false)
                continue
            }

            let late = deadlineLimits ? fitClearOfSiblings(from: earliest, to: horizonEnd) : nil
            if let late {
                warnings.append(PlanWarning(reason: .deadlineUnreachable, taskId: t.meta.id,
                                            moveCandidateSlotIds: moveCandidates(snapshot, for: t, kind: kind,
                                                                                 from: earliest, to: t.deadline!,
                                                                                 now: now,
                                                                                 tasksById: tasksById,
                                                                                 kindsById: kinds,
                                                                                 moveCounts: moveCounts)))
                take(t, from: late.start, to: late.end, pinned: false)
            } else {


                let candidates = t.deadline.map {
                    moveCandidates(snapshot, for: t, kind: kind, from: earliest, to: min($0, horizonEnd),
                                   now: now, tasksById: tasksById, kindsById: kinds, moveCounts: moveCounts)
                } ?? []
                warnings.append(PlanWarning(reason: .noPlaceFound, taskId: t.meta.id,
                                            moveCandidateSlotIds: candidates))
                unplaced.insert(t.meta.id)
            }
        }


        var cycleSeen = Set<UUID>()
        for e in ordered.ignoredDependencies where cycleSeen.insert(e.task).inserted {
            warnings.append(PlanWarning(reason: .dependencyCycle, taskId: e.task, moveCandidateSlotIds: []))
        }

        placements.sort { $0.start == $1.start ? $0.taskId.uuidString < $1.taskId.uuidString : $0.start < $1.start }
        warnings.sort { $0.taskId == $1.taskId ? $0.reason.rawValue < $1.reason.rawValue
                                               : $0.taskId.uuidString < $1.taskId.uuidString }
        return PlanResult(placements: placements, warnings: warnings)
    }








    static func moveCandidates(_ snapshot: Snapshot, for task: TideTask, kind: Kind?, from: Date, to: Date,
                               now: Date, tasksById: [UUID: TideTask], kindsById: [UUID: Kind],
                               moveCounts: [UUID: Int]) -> [UUID] {
        guard from < to else { return [] }
        let before = max(0, kind?.learned.bufferBeforeMin ?? 0)
        let after = max(0, kind?.learned.bufferAfterMin ?? 0)
        return snapshot.slots
            .filter { s in








                guard !s.meta.deleted, s.state == .planned, s.end > now else { return false }
                guard let other = tasksById[s.taskId], other.meta.id != task.meta.id,
                      other.pinnedStart == nil else { return false }




                let sibling = task.groupId != nil && other.groupId == task.groupId
                let floor = sibling ? groupBreakMin : 0






                let its = other.kindId.flatMap { kindsById[$0] }?.learned
                let lead = Double(max(before, max(0, its?.bufferAfterMin ?? 0), floor)) * 60
                let trail = Double(max(after, max(0, its?.bufferBeforeMin ?? 0), floor)) * 60
                let reachFrom = from.addingTimeInterval(-lead)
                let reachTo = to.addingTimeInterval(trail)
                guard s.start < reachTo, reachFrom < s.end else { return false }
                return PlanOrder.comesFirst(task, other, moveCounts: moveCounts)
            }
            .sorted { $0.start == $1.start ? $0.meta.id.uuidString < $1.meta.id.uuidString : $0.start < $1.start }
            .map(\.meta.id)
    }
}
