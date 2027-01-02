import Foundation
import TideCore















public enum TaskDelete {













    @discardableResult
    public static func delete(_ taskId: UUID, in store: LocalStore) throws -> [UUID] {
        try store.write { tx in
            var cleared: [UUID] = []
            for record in try tx.records("slot") {
                let slot = try record.decode(Slot.self)
                guard slot.taskId == taskId else { continue }
                try tx.delete("slot", slot.meta.id)
                cleared.append(slot.meta.id)
            }
            try tx.delete("task", taskId)
            return cleared
        }
    }
}
