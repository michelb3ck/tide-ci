import Foundation


public struct DependencyEdge: Codable, Hashable, Sendable {
    public var task: UUID
    public var dependsOn: UUID

    public init(task: UUID, dependsOn: UUID) {
        self.task = task
        self.dependsOn = dependsOn
    }
}


public struct PlanOrderResult: Codable, Hashable, Sendable {

    public var tasks: [TideTask]

    public var ignoredDependencies: [DependencyEdge]

    public init(tasks: [TideTask], ignoredDependencies: [DependencyEdge]) {
        self.tasks = tasks
        self.ignoredDependencies = ignoredDependencies
    }
}


public enum PlanOrder {





    public static func order(_ snapshot: Snapshot) -> PlanOrderResult {
        let moves = moveCounts(in: snapshot)
        let sortedTasks = snapshot.tasks
            .filter { !$0.meta.deleted && ($0.status == .open || $0.status == .planned) }
            .sorted { comesFirst($0, $1, moveCounts: moves) }

        let count = sortedTasks.count
        guard count > 0 else {
            return PlanOrderResult(tasks: [], ignoredDependencies: [])
        }

        var indexById: [UUID: Int] = Dictionary(minimumCapacity: count)
        for (index, task) in sortedTasks.enumerated() {
            indexById[task.meta.id] = index
        }

        var dependencies = Array(repeating: [Int](), count: count)
        var dependents = Array(repeating: [Int](), count: count)
        var unmetCount = Array(repeating: 0, count: count)

        for index in 0..<count {
            var seen = Set<Int>()
            for depId in sortedTasks[index].dependsOn {
                guard let depIndex = indexById[depId], seen.insert(depIndex).inserted else {
                    continue
                }
                dependencies[index].append(depIndex)
                dependents[depIndex].append(index)
            }
            unmetCount[index] = dependencies[index].count
        }

        var ready = MinHeap()
        for index in 0..<count where unmetCount[index] == 0 {
            ready.insert(index)
        }

        var placed = Array(repeating: false, count: count)
        var ordered: [TideTask] = []
        ordered.reserveCapacity(count)
        var ignored: [DependencyEdge] = []
        var nextUnplaced = 0

        for _ in 0..<count {
            let current: Int
            if let nextReady = ready.popMin() {
                current = nextReady
            } else {
                while nextUnplaced < count && placed[nextUnplaced] {
                    nextUnplaced += 1
                }




                current = cycleMember(from: nextUnplaced, dependencies: dependencies, placed: placed)
                let taskId = sortedTasks[current].meta.id
                let unmetDepIds = dependencies[current]
                    .filter { !placed[$0] }
                    .map { sortedTasks[$0].meta.id }
                    .sorted { $0.uuidString < $1.uuidString }
                for depId in unmetDepIds {
                    ignored.append(DependencyEdge(task: taskId, dependsOn: depId))
                }
            }

            placed[current] = true
            ordered.append(sortedTasks[current])

            for dependent in dependents[current] where !placed[dependent] {
                unmetCount[dependent] -= 1
                if unmetCount[dependent] == 0 {
                    ready.insert(dependent)
                }
            }
        }

        return PlanOrderResult(tasks: ordered, ignoredDependencies: ignored)
    }


    public static func comesFirst(_ a: TideTask, _ b: TideTask, in snapshot: Snapshot) -> Bool {
        if let decided = compareWithoutMoves(a, b) {
            return decided
        }
        let aMoves = moveCount(for: a.meta.id, in: snapshot)
        let bMoves = moveCount(for: b.meta.id, in: snapshot)
        if aMoves != bMoves {
            return aMoves > bMoves
        }
        return a.meta.id.uuidString < b.meta.id.uuidString
    }






    static func comesFirst(_ a: TideTask, _ b: TideTask, moveCounts: [UUID: Int]) -> Bool {
        if let decided = compareWithoutMoves(a, b) {
            return decided
        }
        let aMoves = moveCounts[a.meta.id] ?? 0
        let bMoves = moveCounts[b.meta.id] ?? 0
        if aMoves != bMoves {
            return aMoves > bMoves
        }
        return a.meta.id.uuidString < b.meta.id.uuidString
    }

    private static func compareWithoutMoves(_ a: TideTask, _ b: TideTask) -> Bool? {
        if a.important != b.important {
            return a.important
        }

        let aHard = a.deadline != nil && a.deadlineHard
        let bHard = b.deadline != nil && b.deadlineHard
        if aHard != bHard {
            return aHard
        }

        switch (a.deadline, b.deadline) {
        case let (da?, db?):
            if da != db { return da < db }
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        case (nil, nil):
            break
        }

        return nil
    }








    private static func cycleMember(from start: Int, dependencies: [[Int]], placed: [Bool]) -> Int {
        var positionOnPath = Array(repeating: -1, count: dependencies.count)
        var path: [Int] = []
        var node = start
        while positionOnPath[node] < 0 {
            positionOnPath[node] = path.count
            path.append(node)
            guard let next = dependencies[node].filter({ !placed[$0] }).min() else {
                return node   
            }
            node = next
        }
        return path[positionOnPath[node]...].min() ?? node
    }

    private static func moveCount(for taskId: UUID, in snapshot: Snapshot) -> Int {
        var count = 0
        for slot in snapshot.slots where slot.taskId == taskId && !slot.meta.deleted && slot.state == .moved {
            count += 1
        }
        return count
    }


    static func moveCounts(in snapshot: Snapshot) -> [UUID: Int] {
        var counts: [UUID: Int] = [:]
        for slot in snapshot.slots where !slot.meta.deleted && slot.state == .moved {
            counts[slot.taskId, default: 0] += 1
        }
        return counts
    }
}


private struct MinHeap {
    private var storage: [Int] = []

    mutating func insert(_ value: Int) {
        storage.append(value)
        siftUp(from: storage.count - 1)
    }

    mutating func popMin() -> Int? {
        guard !storage.isEmpty else { return nil }
        if storage.count == 1 {
            return storage.removeLast()
        }
        let minValue = storage[0]
        storage[0] = storage.removeLast()
        siftDown(from: 0)
        return minValue
    }

    private mutating func siftUp(from index: Int) {
        var child = index
        while child > 0 {
            let parent = (child - 1) / 2
            guard storage[child] < storage[parent] else { break }
            storage.swapAt(child, parent)
            child = parent
        }
    }

    private mutating func siftDown(from index: Int) {
        var parent = index
        let count = storage.count
        while true {
            let left = 2 * parent + 1
            let right = left + 1
            var smallest = parent
            if left < count && storage[left] < storage[smallest] {
                smallest = left
            }
            if right < count && storage[right] < storage[smallest] {
                smallest = right
            }
            if smallest == parent { break }
            storage.swapAt(parent, smallest)
            parent = smallest
        }
    }
}
