import Foundation
import Observation
import TideCore
import TideStore












@Observable
@MainActor
final class Library {
    @ObservationIgnored private let store: LocalStore


    private(set) var areas: [Area] = []


    private(set) var kinds: [Kind] = []



    private(set) var tasks: [TideTask] = []








    private(set) var repeatRules: [RepeatRule] = []






    private(set) var slots: [Slot] = []


    var deviceId: String { store.deviceId }

    init(store: LocalStore) throws {
        self.store = store
        try reload()
    }






    static func onThisDevice(defaults: ShellDefaults = DeviceDefaults(),
                             fileManager: FileManager = .default) throws -> Library {
        let folder = try fileManager
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Tide", isDirectory: true)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let deviceId = DeviceIdentity.stored(in: defaults) { UUID().uuidString }
        let store = try LocalStore(path: folder.appendingPathComponent("tide.sqlite").path,
                                   deviceId: deviceId)

        try LibrarySeed.seedIfEmpty(store, at: Date())
        return try Library(store: store)
    }


    func reload() throws {
        areas = try store.records("area").map { try $0.decode(Area.self) }
        kinds = try store.records("kind").map { try $0.decode(Kind.self) }
        tasks = try store.records("task").map { try $0.decode(TideTask.self) }
        repeatRules = try store.records("repeatRule").map { try $0.decode(RepeatRule.self) }
        slots = try store.records("slot").map { try $0.decode(Slot.self) }
    }


    func save(_ area: Area) throws {
        try store.save(area, as: "area")
        try reload()
    }


    func save(_ kind: Kind) throws {
        try store.save(kind, as: "kind")
        try reload()
    }










    func delete(_ area: Area) throws {
        try AreaDelete.delete(area.meta.id, in: store)
        try reload()
    }


    func delete(_ kind: Kind) throws {
        try store.delete("kind", kind.meta.id)
        try reload()
    }


    func save(_ task: TideTask) throws {
        try store.save(task, as: "task")
        try reload()
    }











    func save(_ task: TideTask, teaching kind: Kind?) throws {
        guard let kind else { return try save(task) }
        try store.write { tx in
            _ = try tx.save(task, as: "task")
            _ = try tx.save(kind, as: "kind")
        }
        try reload()
    }














    func save(_ task: TideTask, rule: RepeatRule?, teaching kind: Kind?) throws {
        guard rule != nil || kind != nil else { return try save(task) }
        try store.write { tx in
            if let rule { _ = try tx.save(rule, as: "repeatRule") }
            _ = try tx.save(task, as: "task")
            if let kind { _ = try tx.save(kind, as: "kind") }
        }
        try reload()
    }









    func delete(_ task: TideTask) throws {
        try TaskDelete.delete(task.meta.id, in: store)
        try reload()
    }















    @discardableResult
    func saveSentence(_ text: String, now: Date = Date(), timeZone: TimeZone = .current) throws -> UUID {
        let reading = SentenceRules.read(text, now: now, timeZone: timeZone)
        let record = SentenceRecord.task(from: reading, now: now, by: .device(deviceId),
                                         question: SentenceWords.inboxQuestion(for:))
        let task = TaskDraft.prepared(record)
        let problems = TaskDraft.problems(task)
        guard problems.isEmpty else { throw SentenceSaveError.unsavable(problems) }
        try save(task)
        return task.meta.id
    }








    func undoSentence(taskId: UUID) throws {
        guard let task = tasks.first(where: { $0.meta.id == taskId }) else { return }
        try delete(task)
    }


































    func snapshot(now: Date = Date()) -> Snapshot {
        let taskIds = Set(tasks.map(\.meta.id))
        return Snapshot(timeZoneId: TimeZone.current.identifier,
                        dayLimits: Self.startLimits,
                        areas: areas, kinds: kinds, tasks: tasks,
                        slots: slots.filter { taskIds.contains($0.taskId) }, events: [],
                        repeatRules: repeatRules, rules: [], autonomy: [])
    }



    static let startLimits = DayLimits(wakeMinute: 7 * 60, sleepMinute: 23 * 60)
}




enum SentenceSaveError: LocalizedError {
    case unsavable([String])

    var errorDescription: String? {
        switch self {
        case .unsavable(let problems):
            "Der Satz ergibt keine Aufgabe: \(problems.joined(separator: ", "))"
        }
    }
}
