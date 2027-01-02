import XCTest
@testable import TideCore









































final class MovesRandomTests: XCTestCase {





    private static let days = 2000






    private struct Seeded: RandomNumberGenerator {
        private var state: UInt64
        init(seed: UInt64) {

            var z = seed &+ 0x9E3779B97F4A7C15
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            state = (z ^ (z >> 31)) | 1
        }
        mutating func next() -> UInt64 {
            state ^= state >> 12
            state ^= state << 25
            state ^= state >> 27
            return state &* 2685821657736338717
        }
    }


    private struct Day {
        var snapshot: Snapshot
        var now: Date

        var arriving: ExternalEvent

        var running: UUID?
        var newEnd: Date

        var off: TimeWindow
    }





    func test_A2_5_A2_6_A2_7_A2_9_theEngineKeepsItsPromisesOnRandomDays() {
        for seed in 0..<UInt64(Self.days) {
            let broken = Self.check(seed: seed)
            if !broken.isEmpty {
                XCTFail("seed \(seed): " + broken.joined(separator: "; ")
                        + "\nreplay it with test_oneDay(seed: \(seed))")
                return
            }
        }
    }






    func test_oneDay() {
        let seed: UInt64 = 75
        XCTAssertEqual(Self.check(seed: seed), [], "seed \(seed)")
    }



    private static func check(seed: UInt64) -> [String] {
        var rng = Seeded(seed: seed)
        let day = makeDay(&rng)



        let problems = day.snapshot.validate()
        guard problems.isEmpty else { return ["the generated day is not a valid snapshot: \(problems)"] }
        if let overlap = firstOverlap(in: day.snapshot) {
            return ["the generated day already has two blocks over each other: \(overlap)"]
        }
        if let broken = firstBrokenDependency(in: day.snapshot) {
            return ["the generated day already breaks a dependency: \(broken)"]
        }

        var found: [String] = []
        let triggers: [(String, MoveResult)] = [
            ("A2.5 new event", Moves.afterNewEvent(day.arriving, in: day.snapshot, now: day.now)),
            ("A2.9 day off", Moves.afterDayOff(day.off, in: day.snapshot, now: day.now)),
            ("A2.6 overrun", day.running.map {
                Moves.afterOverrun(slotId: $0, newEnd: day.newEnd, in: day.snapshot, now: day.now)
            } ?? .empty)
        ]
        for (name, result) in triggers {
            found += promises(of: result, on: day, trigger: name)
        }



        let questions = Moves.questions(day.snapshot, now: day.now)
        for question in questions {
            guard let slot = day.snapshot.slots.first(where: { $0.meta.id == question.slotId }) else {
                found.append("A2.7: a question names a slot that is not in the day")
                continue
            }
            if slot.start != question.slot.start || slot.end != question.slot.end {
                found.append("A2.7: the question does not name the slot's own time")
            }
        }
        if Set(questions.map(\.slotId)).count != questions.count {
            found.append("A2.7: the same slot is asked about twice")
        }
        return found
    }


    private static func promises(of result: MoveResult, on day: Day, trigger: String) -> [String] {
        var found: [String] = []
        let before = day.snapshot
        let reported = Set(result.warnings.map(\.taskId))
        let tasksById = Dictionary(before.tasks.map { ($0.meta.id, $0) }, uniquingKeysWith: { a, _ in a })



        for move in result.automatic where tasksById[move.taskId]?.pinnedStart != nil {
            found.append("\(trigger): a pinned task was moved without asking")
        }
        if trigger.hasPrefix("A2.9") {
            for move in result.automatic + result.proposed {
                let task = tasksById[move.taskId]
                let closed = task.map { $0.meta.deleted || $0.status == .done || $0.status == .dropped } ?? false
                if task?.pinnedStart != nil && !closed {
                    found.append("\(trigger): the day off moved a time the user gave himself")
                }
            }
        }

        for move in result.automatic + result.proposed {
            guard let slot = before.slots.first(where: { $0.meta.id == move.slotId }) else {
                found.append("\(trigger): a move names a slot that is not in the day")
                continue
            }
            if move.from.start != slot.start || move.from.end != slot.end {
                found.append("\(trigger): a move does not come from where its slot is")
            }
            if move.to.start >= move.to.end {
                found.append("\(trigger): a move goes to an empty window")
            }
        }


        let waiting = applying(result, to: before, accepted: false)
        for move in result.proposed {
            guard let slot = waiting.slots.first(where: { $0.meta.id == move.slotId }) else {
                found.append("\(trigger): a slot was taken away although its move is still waiting")
                continue
            }
            if slot.start != move.from.start || slot.end != move.from.end {
                found.append("\(trigger): a slot moved although its move is still waiting")
            }
        }





        for move in result.proposed {
            for block in before.slots where live(block) && block.taskId == move.taskId {
                guard let still = waiting.slots.first(where: { $0.meta.id == block.meta.id }) else {
                    found.append("\(trigger): a block of work whose move is still waiting is gone")
                    continue
                }
                if still.start != block.start || still.end != block.end {
                    found.append("\(trigger): a block of work whose move is still waiting has moved")
                }
            }
        }

        for (world, what) in [(waiting, "while the proposals wait"),
                              (applying(result, to: before, accepted: true), "after every proposal is accepted")] {

            if let overlap = firstOverlap(in: world), !reported.contains(overlap.0), !reported.contains(overlap.1) {
                found.append("\(trigger), \(what): two blocks lie over each other and nothing says so "
                             + "(\(overlap.0), \(overlap.1))")
            }

            if let broken = firstBrokenDependency(in: world), !reported.contains(broken.0),
               !reported.contains(broken.1) {
                found.append("\(trigger), \(what): work lies before the work it depends on and nothing "
                             + "says so (\(broken.0) before \(broken.1))")
            }

            for task in before.tasks where isOpen(task) {
                let had = before.slots.contains { live($0) && $0.taskId == task.meta.id }
                let has = world.slots.contains { live($0) && $0.taskId == task.meta.id }
                if had && !has && !reported.contains(task.meta.id) {
                    found.append("\(trigger), \(what): \(task.meta.id) lost its place and nothing says so")
                }
            }
        }






        let liveNow = Set(waiting.slots.filter(live).map(\.meta.id))
        for warning in result.warnings {
            for candidate in warning.moveCandidateSlotIds where !liveNow.contains(candidate) {
                guard before.slots.contains(where: { $0.meta.id == candidate }) else { continue }
                found.append("\(trigger): A2.8 offers \(candidate) as something to move, and this "
                             + "result has already taken it away (\(warning.reason), "
                             + "task \(warning.taskId))")
            }
        }
        return found
    }




    private static func live(_ slot: Slot) -> Bool {
        !slot.meta.deleted && (slot.state == .planned || slot.state == .running)
    }

    private static func isOpen(_ task: TideTask) -> Bool {
        !task.meta.deleted && task.status != .done && task.status != .dropped
    }





    private static func applying(_ result: MoveResult, to snapshot: Snapshot,
                                 accepted: Bool) -> Snapshot {
        var out = snapshot
        let waiting = Set(result.proposed.flatMap { $0.alsoRemoves } + result.proposed.map(\.slotId))
        let moves = accepted ? result.automatic + result.proposed : result.automatic
        let byId = Dictionary(moves.map { ($0.slotId, $0) }, uniquingKeysWith: { a, _ in a })
        let gone = Set(result.removed.filter { accepted || !waiting.contains($0) })
        out.slots = snapshot.slots.compactMap { slot in
            if gone.contains(slot.meta.id) { return nil }
            guard let move = byId[slot.meta.id] else { return slot }
            var moved = slot
            moved.start = move.to.start
            moved.end = move.to.end
            moved.movedBy = .app
            return moved
        }
        return out
    }


    private static func firstOverlap(in snapshot: Snapshot) -> (UUID, UUID)? {
        let blocks = snapshot.slots.filter(live).sorted { $0.start < $1.start }
        for i in blocks.indices {
            for j in blocks.index(after: i)..<blocks.endIndex {
                guard blocks[j].start < blocks[i].end else { break }
                if blocks[i].taskId != blocks[j].taskId {
                    return (blocks[i].taskId, blocks[j].taskId)
                }
            }
        }
        return nil
    }


    private static func firstBrokenDependency(in snapshot: Snapshot) -> (UUID, UUID)? {
        let tasksById = Dictionary(snapshot.tasks.map { ($0.meta.id, $0) }, uniquingKeysWith: { a, _ in a })
        var first: [UUID: Date] = [:], last: [UUID: Date] = [:]
        for slot in snapshot.slots where live(slot) {
            first[slot.taskId] = min(first[slot.taskId] ?? slot.start, slot.start)
            last[slot.taskId] = max(last[slot.taskId] ?? slot.end, slot.end)
        }
        for task in snapshot.tasks.sorted(by: { $0.meta.id.uuidString < $1.meta.id.uuidString })
        where isOpen(task) {
            guard let start = first[task.meta.id] else { continue }
            for dependency in task.dependsOn.sorted(by: { $0.uuidString < $1.uuidString }) {
                guard let other = tasksById[dependency], isOpen(other), let end = last[dependency] else { continue }
                if start < end { return (task.meta.id, other.meta.id) }
            }
        }
        return nil
    }



    private static func makeDay(_ rng: inout Seeded) -> Day {
        let base = Fx.at("2027-03-29 07:00")
        let now = base.addingTimeInterval(Double(Int.random(in: 2...5, using: &rng)) * 3600)


        var areas: [Area] = []
        for n in 1...3 {
            var area = Fx.area(n, name: "a\(n)")
            area.allowPlacement = !(n == 3 && Bool.random(using: &rng))
            areas.append(area)
        }

        var kinds: [Kind] = []
        for n in 10...13 {
            var kind = Fx.kind(n, name: "k\(n)")
            kind.defaultAreaId = areas[Int.random(in: 0..<areas.count, using: &rng)].meta.id
            kind.isRoutine = Int.random(in: 0..<5, using: &rng) == 0
            kind.needsTick = !kind.isRoutine
            let before = [0, 5, 10, 15][Int.random(in: 0..<4, using: &rng)]
            let after = [0, 5, 10][Int.random(in: 0..<3, using: &rng)]
            kind.learned = LearnedKindParams(durationMean: 60, durationSpread: 0,
                                             bufferBeforeMin: before, bufferAfterMin: after,
                                             prepMin: 0, maxBlockMin: 240)
            kinds.append(kind)
        }

        var autonomy: [AutonomyCounter] = []
        var counter = 900
        for kind in kinds {
            for reason in [MoveReason.newEvent, MoveReason.overrun, MoveReason.dayOff]
            where Int.random(in: 0..<3, using: &rng) == 0 {
                autonomy.append(AutonomyCounter(meta: Fx.meta(counter),
                                                moveKind: MoveKind(kindId: kind.meta.id, reason: reason),
                                                streak: 10, automatic: true))
                counter += 1
            }
        }



        let count = Int.random(in: 4...9, using: &rng)
        var tasks: [TideTask] = []
        var slots: [Slot] = []
        var cursor = base.addingTimeInterval(3600)               
        var running: UUID?
        for i in 0..<count {
            let kind = kinds[Int.random(in: 0..<kinds.count, using: &rng)]
            var task = Fx.task(100 + i, title: "t\(i)")
            task.meta = Fx.meta(100 + i)
            task.kindId = kind.meta.id
            task.areaId = areas[Int.random(in: 0..<areas.count, using: &rng)].meta.id
            task.durationMin = [30, 45, 60, 90][Int.random(in: 0..<4, using: &rng)]
            task.important = Bool.random(using: &rng)
            task.status = [.planned, .planned, .planned, .open, .done, .dropped][Int.random(in: 0..<6, using: &rng)]
            if Int.random(in: 0..<3, using: &rng) == 0 {
                task.deadline = base.addingTimeInterval(Double(Int.random(in: 6...16, using: &rng)) * 3600)
                task.deadlineHard = Bool.random(using: &rng)
            }

            if i > 0, Int.random(in: 0..<4, using: &rng) == 0 {
                task.dependsOn = [tasks[Int.random(in: 0..<i, using: &rng)].meta.id]
            }
            tasks.append(task)

            guard task.status != .open else { continue }        
            let start = cursor
            let end = start.addingTimeInterval(Double(task.durationMin) * 60)
            guard end < base.addingTimeInterval(15 * 3600) else { continue }   
            cursor = end.addingTimeInterval(Double([15, 30, 45][Int.random(in: 0..<3, using: &rng)]) * 60)

            var state: SlotState = .planned
            if task.status == .done { state = .done }
            if task.status == .dropped { state = .moved }
            if state == .planned, start <= now, now < end, running == nil { state = .running }
            if Int.random(in: 0..<2, using: &rng) == 0, task.status == .planned,
               task.pinnedStart == nil, state == .planned {
                task.pinnedStart = start                        
                tasks[i] = task
            }
            var slot = Slot(meta: Fx.meta(500 + i), taskId: task.meta.id, start: start, end: end,
                            ekEventId: nil, state: state, movedBy: nil)
            if state == .running { running = slot.meta.id }
            if Int.random(in: 0..<6, using: &rng) == 0 { slot.movedBy = .app }
            slots.append(slot)







            guard state == .planned, task.pinnedStart == nil,
                  Int.random(in: 0..<4, using: &rng) == 0 else { continue }
            let secondStart = cursor
            let secondEnd = secondStart.addingTimeInterval(Double(task.durationMin) * 60)
            guard secondEnd < base.addingTimeInterval(15 * 3600) else { continue }
            cursor = secondEnd.addingTimeInterval(Double([15, 30, 45][Int.random(in: 0..<3, using: &rng)]) * 60)
            slots.append(Slot(meta: Fx.meta(700 + i), taskId: task.meta.id, start: secondStart,
                              end: secondEnd, ekEventId: nil, state: .planned, movedBy: nil))
        }


        var events: [ExternalEvent] = []
        for n in 0..<Int.random(in: 0...3, using: &rng) {
            let start = base.addingTimeInterval(Double(Int.random(in: 1...13, using: &rng)) * 3600)
            let allDay = Int.random(in: 0..<8, using: &rng) == 0
            events.append(ExternalEvent(ekEventId: "ek-\(n)", calendarId: "cal", title: "e\(n)",
                                        start: start,
                                        end: start.addingTimeInterval(Double([30, 60, 120][Int.random(in: 0..<3, using: &rng)]) * 60),
                                        isAllDay: allDay, isBlocker: allDay ? false : Bool.random(using: &rng)))
        }

        let snapshot = Snapshot(timeZoneId: "Europe/Berlin",
                                dayLimits: DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60),
                                areas: areas, kinds: kinds, tasks: tasks, slots: slots,
                                events: events, repeatRules: [], rules: [], autonomy: autonomy)


        let overASlot = slots.first { $0.state == .planned && $0.end > now }
        let arrivalStart = overASlot.map { $0.start.addingTimeInterval(Double(Int.random(in: 0...30, using: &rng)) * 60) }
            ?? now.addingTimeInterval(3600)
        let arriving = ExternalEvent(ekEventId: "ek-new", calendarId: "cal", title: "neu",
                                     start: arrivalStart,
                                     end: arrivalStart.addingTimeInterval(Double([30, 60, 90][Int.random(in: 0..<3, using: &rng)]) * 60),
                                     isAllDay: false, isBlocker: true)

        let runningSlot = slots.first { $0.meta.id == running }
        let newEnd = (runningSlot?.end ?? now)
            .addingTimeInterval(Double([10, 30, 60, 120][Int.random(in: 0..<4, using: &rng)]) * 60)

        let offStart = base.addingTimeInterval(Double(Int.random(in: 1...10, using: &rng)) * 3600)
        let off = TimeWindow(start: offStart,
                             end: offStart.addingTimeInterval(Double(Int.random(in: 1...6, using: &rng)) * 3600))

        return Day(snapshot: snapshot, now: now, arriving: arriving, running: running,
                   newEnd: newEnd, off: off)
    }
}
