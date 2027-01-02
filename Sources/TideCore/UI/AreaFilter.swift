import Foundation


public struct AreaFilter: Hashable, Sendable {

    public static let choiceKey = "shell.areaFilter"



    public private(set) var choices: [UUID: Bool]


    public init(defaults: ShellDefaults) {
        self.choices = Self.parse(defaults.string(forKey: Self.choiceKey))
    }






    public init(choices: [UUID: Bool]) {
        self.choices = choices
    }



    public var storedValue: String {
        choices
            .map { (id: $0.key.uuidString.lowercased(), visible: $0.value) }
            .sorted { $0.id < $1.id }
            .map { "\($0.id):\($0.visible ? "1" : "0")" }
            .joined(separator: ",")
    }


    public func isVisible(_ area: Area) -> Bool {
        if area.meta.deleted {
            return false
        }
        if let choice = choices[area.meta.id] {
            return choice
        }
        return area.visibleByDefault
    }







    public mutating func setVisible(_ visible: Bool, for areaId: UUID, in defaults: ShellDefaults) {
        choices = Self.parse(defaults.string(forKey: Self.choiceKey))
        choices[areaId] = visible
        persist(in: defaults)
    }




    public mutating func clearChoice(for areaId: UUID, in defaults: ShellDefaults) {
        choices = Self.parse(defaults.string(forKey: Self.choiceKey))
        choices.removeValue(forKey: areaId)
        persist(in: defaults)
    }


    public func visibleAreas(_ areas: [Area]) -> [Area] {
        areas.filter { isVisible($0) }
    }





    public func hiddenIds(in areas: [Area]) -> Set<UUID> {
        var hidden: Set<UUID> = []
        for area in areas where !isVisible(area) {
            hidden.insert(area.meta.id)
        }
        return hidden
    }








    private func tickedOffIds(in areas: [Area]) -> Set<UUID> {
        var ticked: Set<UUID> = []
        for area in areas where !area.meta.deleted && !isVisible(area) {
            ticked.insert(area.meta.id)
        }
        return ticked
    }


    public func visibleTasks(_ tasks: [TideTask], areas: [Area]) -> [TideTask] {
        let hidden = tickedOffIds(in: areas)
        return tasks.filter { task in
            guard let areaId = task.areaId else { return true }
            return !hidden.contains(areaId)
        }
    }







    public func visibleSlots(_ slots: [Slot], allTasks: [TideTask], areas: [Area]) -> [Slot] {
        let tasks = allTasks
        let hiddenAreas = tickedOffIds(in: areas)
        var hiddenTasks: Set<UUID> = []
        for task in tasks {
            if let areaId = task.areaId, hiddenAreas.contains(areaId) {
                hiddenTasks.insert(task.meta.id)
            }
        }
        return slots.filter { !hiddenTasks.contains($0.taskId) }
    }





    public func visible(tasks: [TideTask], slots: [Slot],
                        areas: [Area]) -> (tasks: [TideTask], slots: [Slot]) {
        (visibleTasks(tasks, areas: areas), visibleSlots(slots, allTasks: tasks, areas: areas))
    }


    public func visibleEvents(_ events: [ExternalEvent], areas: [Area]) -> [ExternalEvent] {
        var claimedCalendars: Set<String> = []
        var visibleCalendars: Set<String> = []

        for area in areas where !area.meta.deleted {
            let visible = isVisible(area)
            for calendarId in area.sourceCalendarIds {
                claimedCalendars.insert(calendarId)
                if visible {
                    visibleCalendars.insert(calendarId)
                }
            }
        }
        return events.filter { event in
            !claimedCalendars.contains(event.calendarId) || visibleCalendars.contains(event.calendarId)
        }
    }

    private func persist(in defaults: ShellDefaults) {
        let value = storedValue
        defaults.set(value.isEmpty ? nil : value, forKey: Self.choiceKey)
    }

    private static func parse(_ raw: String?) -> [UUID: Bool] {
        guard let raw, !raw.isEmpty else { return [:] }
        var result: [UUID: Bool] = [:]
        for entry in raw.split(separator: ",", omittingEmptySubsequences: true) {
            let parts = entry.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2,
                  let id = UUID(uuidString: String(parts[0])) else {
                continue
            }
            switch parts[1] {
            case "1":
                result[id] = true
            case "0":
                result[id] = false
            default:
                continue
            }
        }
        return result
    }
}
