import Foundation
import XCTest
import TideCore
import TideStore



final class LiveServerTests: XCTestCase {
    let env = ProcessInfo.processInfo.environment

    func phase(_ p: String) throws {
        try XCTSkipUnless(env["TIDE_LIVE_PHASE"] == p, "only in scripts/sync-e2e.sh phase \(p)")
    }
    func dev(_ name: String) throws -> LocalStore {
        try LocalStore(path: "\(env["TIDE_LIVE_DIR"]!)/\(name).sqlite", deviceId: name)
    }
    func transport(_ letter: String) -> HTTPSyncTransport {
        HTTPSyncTransport(baseURL: URL(string: env["TIDE_LIVE_URL"]!)!, token: env["TIDE_LIVE_TOKEN_\(letter)"]!)
    }
    @discardableResult
    func sync(_ s: LocalStore, _ letter: String) async throws -> SyncReport {
        try await SyncEngine(store: s, transport: transport(letter)).sync()
    }
    func view(_ s: LocalStore) throws -> [String: [String: JSONValue]] {
        var out: [String: [String: JSONValue]] = [:]
        for t in ["task", "slot", "logEntry"] {
            for r in try s.records(t, includeDeleted: true) {
                var f = r.fields; f["_deleted"] = .bool(r.meta.deleted); out["\(t)|\(r.id.uuidString.lowercased())"] = f
            }
        }
        return out
    }
    func done(_ p: String) { _ = FileManager.default.createFile(atPath: "\(env["TIDE_LIVE_DIR"]!)/phase\(p).ok", contents: nil) }
    let t1 = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
    let t2 = UUID(uuidString: "10000000-0000-4000-8000-000000000002")!
    let t3 = UUID(uuidString: "10000000-0000-4000-8000-000000000003")!
    let s1 = UUID(uuidString: "20000000-0000-4000-8000-000000000001")!
    let gone = UUID(uuidString: "30000000-0000-4000-8000-000000000001")!

    func test_A19_live_phase1() async throws {
        try phase("1")
        let a = try dev("iphone"), b = try dev("mac")
        _ = try a.put("task", t1, ["title": .string("Essay"), "durationMin": .int(60)])
        _ = try a.put("task", gone, ["title": .string("to delete")])
        try await sync(a, "A"); try await sync(b, "B")

        _ = try a.put("task", t1, ["title": .string("Essay v2")])
        _ = try b.put("task", t1, ["durationMin": .int(90)])
        _ = try b.put("slot", s1, ["taskId": .string(t1.uuidString), "start": .string("2027-01-15T09:00:00.000Z"),
                                  "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("app")])
        _ = try a.put("slot", UUID(uuidString: "20000000-0000-4000-8000-000000000002")!, ["taskId": .string(t1.uuidString),
            "start": .string("2027-01-16T09:00:00.000Z"), "end": .string("2027-01-16T10:00:00.000Z")])   
        _ = try a.put("logEntry", UUID(), ["action": .string("created"), "actor": .string("nutzer")])
        try a.delete("task", gone)
        try await sync(a, "A"); try await sync(b, "B"); try await sync(a, "A")
        XCTAssertEqual(try view(a), try view(b))
        XCTAssertEqual(try a.record("task", t1)?.fields["title"], .string("Essay v2"))
        XCTAssertEqual(try a.record("task", t1)?.fields["durationMin"], .int(90))
        XCTAssertEqual(try b.record("task", gone)?.meta.deleted, true)
        XCTAssertEqual(try a.pending().count + b.pending().count, 0)
        if testRun?.failureCount == 0 { done("1") }
    }

    func test_A19_live_phase2() async throws {
        try phase("2")                                     
        let a = try dev("iphone"), b = try dev("mac")
        _ = try a.put("task", t2, ["title": .string("after snapshot (iphone)")])
        _ = try a.put("task", t1, ["note": .string("note after snapshot")])
        _ = try b.put("task", t3, ["title": .string("after snapshot (mac)")])
        _ = try b.put("slot", s1, ["start": .string("2027-01-15T14:00:00.000Z"), "end": .string("2027-01-15T15:00:00.000Z"),
                                  "movedBy": .string("nutzer")])
        try await sync(a, "A"); try await sync(b, "B"); try await sync(a, "A")
        XCTAssertEqual(try view(a), try view(b))
        if testRun?.failureCount == 0 { done("2") }
    }

    func test_A19_live_phase2b() async throws {
        try phase("2b")                                    
        let a = try dev("iphone"), b = try dev("mac")
        _ = try a.put("task", t2, ["durationMin": .int(25)])
        let r = try await sync(a, "A")
        XCTAssertFalse(r.didReset)
        try await sync(b, "B")
        XCTAssertEqual(try b.record("task", t2)?.fields["durationMin"], .int(25))
        XCTAssertEqual(try view(a), try view(b))
        if testRun?.failureCount == 0 { done("2b") }
    }

    func test_A19_live_phase3() async throws {
        try phase("3")                                     
        let a = try dev("iphone"), b = try dev("mac")
        let before = try view(a)
        let ra = try await sync(a, "A")
        XCTAssertTrue(ra.didReset)
        let rb = try await sync(b, "B")
        XCTAssertTrue(rb.didReset)
        try await sync(a, "A")
        XCTAssertEqual(try view(a), try view(b))
        XCTAssertEqual(try view(a), before)                

        let c = try dev("ipad")
        try await sync(c, "C")
        XCTAssertEqual(try view(c), before)
        XCTAssertEqual(try c.record("task", t2)?.fields["durationMin"], .int(25))
        XCTAssertEqual(try c.record("slot", s1)?.fields["movedBy"], .string("nutzer"))
        XCTAssertEqual(try c.record("task", gone)?.meta.deleted, true)
        if testRun?.failureCount == 0 { done("3") }
    }
}
