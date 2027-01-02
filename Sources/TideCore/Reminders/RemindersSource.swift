import Foundation



public struct RawReminder: Hashable, Sendable {

    public var reminderId: String

    public var listId: String
    public var title: String

    public var notes: String
    public var isCompleted: Bool

    public var due: Date?

    public var dueHasTime: Bool

    public var priority: Int

    public init(reminderId: String, listId: String, title: String, notes: String,
                isCompleted: Bool, due: Date?, dueHasTime: Bool, priority: Int) {
        self.reminderId = reminderId
        self.listId = listId
        self.title = title
        self.notes = notes
        self.isCompleted = isCompleted
        self.due = due
        self.dueHasTime = dueHasTime
        self.priority = priority
    }
}


public struct ReminderImport: Hashable, Sendable {

    public var toCreate: [TideTask]

    public var toDeleteInReminders: [String]

    public var leftAlone: [String]

    public init(toCreate: [TideTask], toDeleteInReminders: [String], leftAlone: [String]) {
        self.toCreate = toCreate
        self.toDeleteInReminders = toDeleteInReminders
        self.leftAlone = leftAlone
    }
}






public enum RemindersRead {










    public static func storedReminderIds(in tasks: [TideTask]) -> Set<String> {
        Set(tasks.compactMap(\.sourceReminderId))
    }
















    public static func plan(_ rows: [RawReminder],
                            inboxListId: String,
                            storedReminderIds: Set<String>,
                            now: Date,
                            by writer: Writer,
                            idFor: (String) -> UUID) -> ReminderImport {
        var seen: Set<String> = []
        let inboxRows = rows
            .filter { $0.listId == inboxListId && seen.insert($0.reminderId).inserted }
            .sorted { $0.reminderId < $1.reminderId }

        var toCreate: [TideTask] = []
        var toDeleteInReminders: [String] = []
        var leftAlone: [String] = []

        for row in inboxRows {
            if storedReminderIds.contains(row.reminderId) {
                toDeleteInReminders.append(row.reminderId)
                continue
            }
            if row.isCompleted {
                leftAlone.append(row.reminderId)
                continue
            }
            let trimmedTitle = row.title.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedTitle.isEmpty {
                leftAlone.append(row.reminderId)
                continue
            }



            var task = TaskDraft.empty(id: idFor(row.reminderId), now: now, by: writer)
            task.title = trimmedTitle
            task.note = row.notes
            task.status = .inbox
            task.inboxQuestion = nil
            task.createdVia = .siri
            task.sourceReminderId = row.reminderId
            task.important = (1...4).contains(row.priority)
            if let due = row.due {
                if row.dueHasTime {
                    task.pinnedStart = due
                } else {
                    task.deadline = due
                    task.deadlineHard = false
                }
            }
            toCreate.append(task)
        }

        return ReminderImport(
            toCreate: toCreate,
            toDeleteInReminders: toDeleteInReminders,
            leftAlone: leftAlone
        )
    }
}
