import Foundation
import TideCore





public enum LibrarySeed {















    @discardableResult
    public static func seedIfEmpty(_ store: LocalStore, at now: Date) throws -> Bool {
        try store.write { tx in
            guard try tx.records("area", includeDeleted: true).isEmpty,
                  try tx.records("kind", includeDeleted: true).isEmpty else { return false }

            let writer = Writer.device(store.deviceId)
            for area in StartData.areas(at: now, by: writer) {
                try tx.save(area, as: "area")
            }
            for kind in StartData.kinds(at: now, by: writer) {
                try tx.save(kind, as: "kind")
            }
            return true
        }
    }
}
