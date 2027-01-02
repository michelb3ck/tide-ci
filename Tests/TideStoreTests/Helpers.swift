import Foundation
import XCTest
import TideCore
@testable import TideStore


final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var t = Date(timeIntervalSince1970: 1_800_000_000)
    var now: Date { lock.withLock { t } }
    func advance(_ s: TimeInterval) { lock.withLock { t = t.addingTimeInterval(s) } }
    func set(_ d: Date) { lock.withLock { t = d } }
    var fn: @Sendable () -> Date { { [self] in self.now } }
}

func tempDir() -> URL {
    let u = FileManager.default.temporaryDirectory.appendingPathComponent("tidestore-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return u
}


func contents(_ s: LocalStore, _ types: [String] = Array(RecordTypes.all)) throws -> [String: [String: JSONValue]] {
    var out: [String: [String: JSONValue]] = [:]
    for t in types {
        for r in try s.records(t, includeDeleted: true) {
            var f = r.fields
            f["_deleted"] = .bool(r.meta.deleted)
            out["\(t)|\(wireId(r.id))"] = f
        }
    }
    return out
}


func contents(_ server: FakeServer) -> [String: [String: JSONValue]] {
    var out: [String: [String: JSONValue]] = [:]
    for (k, var r) in server.allRecords() {
        guard case .object(let m)? = r["meta"], case .bool(let d)? = m["deleted"] else { continue }
        r["meta"] = nil
        r = r.filter { $0.value != .null }
        r["_deleted"] = .bool(d)
        out[k] = r
    }
    return out
}

let idA = UUID(uuidString: "00000000-0000-4000-8000-00000000000A")!
let idB = UUID(uuidString: "00000000-0000-4000-8000-00000000000B")!
let idC = UUID(uuidString: "00000000-0000-4000-8000-00000000000C")!
