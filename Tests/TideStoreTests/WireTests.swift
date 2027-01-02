import Foundation
import XCTest
import TideCore
@testable import TideStore


final class WireTests: XCTestCase {
    let clock = TestClock()

    final class Capture: SyncTransport, @unchecked Sendable {
        var body: Data?
        let answer: Data
        init(answer: String) { self.answer = Data(answer.utf8) }
        func send(_ request: SyncRequest) async throws -> SyncResponse {
            body = try JSONEncoder().encode(request)
            return try JSONDecoder().decode(SyncResponse.self, from: answer)
        }
    }

    func test_A19_1_requestMatchesServerContract() async throws {
        let s = try LocalStore.inMemory(deviceId: "iphone", now: clock.fn)
        _ = try s.put("task", idA, ["title": .string("x")])
        clock.advance(1)
        try s.delete("task", idA)
        let cid = try s.pending().map(\.changeId)
        let cap = Capture(answer: """
        {"changes":[],"cursor":2,"cursorToken":"tok2","epoch":"e1","reset":false,"more":false,
         "results":[{"changeId":"\(cid[0].lowercased())","status":"applied"},{"changeId":"\(cid[1].lowercased())","status":"applied"}]}
        """)
        try await SyncEngine(store: s, transport: cap).sync()
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: try XCTUnwrap(cap.body)) as? [String: Any])
        XCTAssertEqual(json["cursor"] as? Int, 0)
        XCTAssertNil(json["cursorToken"])                                  
        XCTAssertNil(json["epoch"])
        let changes = try XCTUnwrap(json["changes"] as? [[String: Any]])
        XCTAssertEqual(changes.count, 2)
        XCTAssertEqual(changes[0]["id"] as? String, "00000000-0000-4000-8000-00000000000a")
        XCTAssertEqual(changes[0]["changeId"] as? String, (changes[0]["changeId"] as? String)?.lowercased())
        XCTAssertEqual(changes[0]["updatedAt"] as? String, TideDate.format(clock.now.addingTimeInterval(-1)))
        XCTAssertNotNil(changes[0]["set"]); XCTAssertNil(changes[0]["delete"])
        XCTAssertNil(changes[1]["set"]); XCTAssertEqual(changes[1]["delete"] as? Bool, true)

        XCTAssertEqual(try s.pending().count, 0)
        XCTAssertEqual(try s.syncState().cursor, 2)
        XCTAssertEqual(try s.syncState().cursorToken, "tok2")
        XCTAssertEqual(try s.syncState().epoch, "e1")
    }

    func test_A19_1_serverRecordsAreRead() async throws {
        let s = try LocalStore.inMemory(deviceId: "iphone", now: clock.fn)

        let cap = Capture(answer: """
        {"changes":[{"type":"task","record":{"title":"from server","deadline":null,"durationMin":30,
          "meta":{"id":"00000000-0000-4000-8000-00000000000a","createdAt":"2027-01-15T08:00:00.000Z",
                  "updatedAt":"2027-01-15T08:30:00.250Z","updatedBy":"device:mac","version":5,"deleted":false}}}],
         "cursor":5,"cursorToken":"t5","epoch":"e1","reset":false,"more":false,"results":[]}
        """)
        let r = try await SyncEngine(store: s, transport: cap).sync()
        XCTAssertEqual(r.received, 1)
        let rec = try XCTUnwrap(try s.record("task", idA))
        XCTAssertEqual(rec.fields, ["title": .string("from server"), "durationMin": .int(30)])
        XCTAssertEqual(rec.meta.version, 5)
        XCTAssertEqual(rec.meta.updatedBy, .device("mac"))
        XCTAssertEqual(rec.meta.updatedAt, TideDate.parse("2027-01-15T08:30:00.250Z"))
        XCTAssertEqual(try s.pending().count, 0)                           
    }

    func test_A19_1_unknownRecordTypeFromServerIsKeptNotFatal() async throws {
        let s = try LocalStore.inMemory(deviceId: "iphone", now: clock.fn)
        let cap = Capture(answer: """
        {"changes":[{"type":"futureThing","record":{"x":1,"meta":{"id":"00000000-0000-4000-8000-00000000000b",
          "createdAt":"2027-01-15T08:00:00.000Z","updatedAt":"2027-01-15T08:00:00.000Z","updatedBy":"server","version":1,"deleted":false}}},
          {"type":"task","record":{"title":"ok","meta":{"id":"00000000-0000-4000-8000-00000000000a",
          "createdAt":"2027-01-15T08:00:00.000Z","updatedAt":"2027-01-15T08:00:00.000Z","updatedBy":"device:mac","version":2,"deleted":false}}}],
         "cursor":2,"cursorToken":"t2","epoch":"e1","reset":false,"more":false,"results":[]}
        """)
        try await SyncEngine(store: s, transport: cap).sync()
        XCTAssertEqual(try s.record("task", idA)?.fields["title"], .string("ok"))
        XCTAssertEqual(try s.syncState().cursor, 2)
    }
}
