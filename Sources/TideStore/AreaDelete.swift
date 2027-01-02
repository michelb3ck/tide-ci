import Foundation
import TideCore
















public enum AreaDelete {













    @discardableResult
    public static func delete(_ areaId: UUID, in store: LocalStore) throws -> [UUID] {
        try store.write { tx in
            var cleared: [UUID] = []
            for record in try tx.records("kind") {
                let kind = try record.decode(Kind.self)
                guard kind.defaultAreaId == areaId else { continue }
                try tx.put("kind", kind.meta.id, ["defaultAreaId": .null])
                cleared.append(kind.meta.id)
            }
            try tx.delete("area", areaId)
            return cleared
        }
    }
}
