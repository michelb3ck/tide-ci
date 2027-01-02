import Foundation
import XCTest
import TideCore
@testable import TideStore


final class SyncTests: XCTestCase {
    let clock = TestClock()
    let server = FakeServer()

    func device(_ name: String, path: String? = nil) throws -> LocalStore {
        try path.map { try LocalStore(path: $0, deviceId: name, now: clock.fn) } ?? LocalStore.inMemory(deviceId: name, now: clock.fn)
    }
    @discardableResult
    func sync(_ s: LocalStore, _ t: FakeTransport? = nil) async throws -> SyncReport {
        try await SyncEngine(store: s, transport: t ?? server.transport(s.deviceId)).sync()
    }
    func assertConverged(_ stores: LocalStore..., file: StaticString = #filePath, line: UInt = #line) throws {
        let srv = contents(server)
        for s in stores {
            XCTAssertEqual(try contents(s), srv, "device \(s.deviceId) differs from server", file: file, line: line)
            XCTAssertEqual(try s.pending().count, 0, file: file, line: line)
        }
    }

    func test_A19_1_twoDevicesEditOfflineThenConverge() async throws {
        let a = try device("iphone"), b = try device("mac")
        _ = try a.put("task", idA, ["title": .string("Essay"), "durationMin": .int(60)])
        try await sync(a); try await sync(b)

        clock.advance(10)
        _ = try a.put("task", idA, ["title": .string("Essay v2")])
        _ = try a.put("task", idB, ["title": .string("From iPhone")])
        clock.advance(10)
        _ = try b.put("task", idA, ["durationMin": .int(90)])
        _ = try b.put("task", idC, ["title": .string("From Mac")])
        try await sync(a); try await sync(b); try await sync(a)
        try assertConverged(a, b)
        let t = try XCTUnwrap(try a.record("task", idA))
        XCTAssertEqual(t.fields["title"], .string("Essay v2"))
        XCTAssertEqual(t.fields["durationMin"], .int(90))
        XCTAssertEqual(try a.records("task").count, 3)
        XCTAssertGreaterThan(t.meta.version, 0)
    }

    func test_A19_1_sameFieldNewerEditWinsOnBothDevices() async throws {
        let a = try device("iphone"), b = try device("mac")
        _ = try a.put("task", idA, ["title": .string("x")])
        try await sync(a); try await sync(b)
        clock.advance(10); _ = try b.put("task", idA, ["title": .string("newer from mac")])
        try await sync(b)

        clock.set(clock.now.addingTimeInterval(-5)); _ = try a.put("task", idA, ["title": .string("older from iphone")])

        try await sync(a); try await sync(b)
        try assertConverged(a, b)
        XCTAssertEqual(try a.record("task", idA)?.fields["title"], .string("newer from mac"))
    }

    func test_A19_1_deleteLosesAgainstNewerEdit() async throws {
        let a = try device("iphone"), b = try device("mac")
        _ = try a.put("task", idA, ["title": .string("x")])
        try await sync(a); try await sync(b)
        clock.advance(10); try a.delete("task", idA)
        clock.advance(10); _ = try b.put("task", idA, ["title": .string("still needed")])
        try await sync(a); try await sync(b); try await sync(a)
        try assertConverged(a, b)
        XCTAssertEqual(try a.record("task", idA)?.meta.deleted, false)
        XCTAssertEqual(try a.record("task", idA)?.fields["title"], .string("still needed"))
    }

    func test_A19_1_newerDeleteWins() async throws {
        let a = try device("iphone"), b = try device("mac")
        _ = try a.put("task", idA, ["title": .string("x")])
        try await sync(a); try await sync(b)
        clock.advance(10); _ = try b.put("task", idA, ["title": .string("edit")])
        clock.advance(10); try a.delete("task", idA)
        try await sync(b); try await sync(a); try await sync(b)
        try assertConverged(a, b)
        XCTAssertEqual(try b.record("task", idA)?.meta.deleted, true)
        XCTAssertEqual(try b.records("task").count, 0)
    }

    func test_A19_1_nutzerMoveBeatsNewerAppMove() async throws {
        let a = try device("iphone"), b = try device("mac")
        let slot: [String: JSONValue] = ["taskId": .string(wireId(idB)), "start": .string("2027-01-15T09:00:00.000Z"),
                                         "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("app")]
        _ = try a.put("slot", idA, slot)
        try await sync(a); try await sync(b)
        clock.advance(10)
        _ = try a.put("slot", idA, ["start": .string("2027-01-15T14:00:00.000Z"), "end": .string("2027-01-15T15:00:00.000Z"),
                                   "movedBy": .string("nutzer")])
        clock.advance(10)
        _ = try b.put("slot", idA, ["start": .string("2027-01-15T11:00:00.000Z"), "end": .string("2027-01-15T12:00:00.000Z"),
                                   "movedBy": .string("app")])
        try await sync(b); try await sync(a); try await sync(b)
        try assertConverged(a, b)
        XCTAssertEqual(try b.record("slot", idA)?.fields["start"], .string("2027-01-15T14:00:00.000Z"))
        XCTAssertEqual(try b.record("slot", idA)?.fields["movedBy"], .string("nutzer"))
    }

    func test_A19_1_acknowledgedChangesLeaveTheQueue() async throws {
        let a = try device("iphone")
        _ = try a.put("task", idA, ["title": .string("x")])
        _ = try a.put("task", idB, ["title": .string("y")])
        let r = try await sync(a)
        XCTAssertEqual(r.sent, 2)
        XCTAssertEqual(try a.pending().count, 0)
        XCTAssertEqual(try a.syncState().cursor, server.snapshot().seq)
        XCTAssertNotNil(try a.syncState().cursorToken)
        XCTAssertEqual(try a.syncState().epoch, server.snapshot().epoch)
    }

    func test_A19_1_lostAnswerIsResentWithoutDoubleEffect() async throws {
        let a = try device("iphone")
        _ = try a.put("task", idA, ["title": .string("x")])
        var lossy = server.transport("iphone"); lossy.loseAnswer = true
        do { try await sync(a, lossy); XCTFail("expected an error") } catch {}
        XCTAssertEqual(try a.pending().count, 1)                     
        let versionAfterFirst = server.snapshot().seq
        try await sync(a)
        XCTAssertEqual(server.snapshot().seq, versionAfterFirst)    
        try assertConverged(a)
    }

    func test_A19_1_rejectedChangeIsDroppedAndRecordCorrected() async throws {
        let a = try device("iphone")
        _ = try a.put("slot", idA, ["taskId": .string(wireId(idB)), "start": .string("2027-01-15T09:00:00.000Z"),
                                   "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("app")])
        try await sync(a)
        clock.advance(10)
        let claudeJob = try device("claude-jobs")
        try await sync(claudeJob, server.transport("claude-jobs", role: "claude"))
        _ = try claudeJob.put("slot", idA, ["start": .string("2027-01-15T16:00:00.000Z"), "end": .string("2027-01-15T17:00:00.000Z"),
                                           "movedBy": .string("nutzer")])
        let r = try await sync(claudeJob, server.transport("claude-jobs", role: "claude"))
        XCTAssertEqual(r.rejected.count, 1)
        XCTAssertEqual(try claudeJob.rejections().first?.id, wireId(idA))
        XCTAssertEqual(try claudeJob.pending().count, 0)
        XCTAssertEqual(try claudeJob.record("slot", idA)?.fields["start"], .string("2027-01-15T09:00:00.000Z"))
        XCTAssertEqual(try claudeJob.record("slot", idA)?.fields["movedBy"], .string("app"))
    }

    func test_A19_1_editMadeDuringASyncIsKept() async throws {
        let a = try device("iphone")
        _ = try a.put("task", idA, ["title": .string("x"), "note": .string("n")])
        var t = server.transport("iphone")
        let clock = self.clock
        t.beforeReturn = { clock.advance(1); _ = try a.put("task", idA, ["title": .string("typed while syncing")]) }

        t.onSend = { req in
            if req.changes.contains(where: { $0.set?["title"] == .string("typed while syncing") }) {
                XCTAssertEqual(try a.record("task", idA)?.fields["title"], .string("typed while syncing"))
            }
        }
        try await sync(a, t)                                              
        try assertConverged(a)
        XCTAssertEqual(try a.record("task", idA)?.fields["title"], .string("typed while syncing"))
    }

    func test_A19_1_pagedAnswersFetchEverything() async throws {
        server.pageSize = 3
        let a = try device("iphone"), b = try device("mac")
        for i in 0..<10 { _ = try a.put("task", UUID(), ["title": .string("t\(i)")]) }
        try await sync(a)
        let r = try await sync(b)
        XCTAssertEqual(r.received, 10)
        try assertConverged(a, b)
    }

    func test_A19_1_largeQueueIsSentInBatchesOf1000() async throws {
        let a = try device("iphone")
        for i in 0..<1500 { _ = try a.put("task", UUID(), ["title": .string("t\(i)")]) }
        try await sync(a)
        XCTAssertTrue(server.requests.allSatisfy { $0.changes.count <= 1000 })
        XCTAssertEqual(server.requests.map(\.changes.count).reduce(0, +), 1500)
        try assertConverged(a)
    }

    func test_A19_1_restoreResendsLocalWritesNothingLost() async throws {
        let a = try device("iphone"), b = try device("mac")
        _ = try a.put("task", idA, ["title": .string("before backup")])
        try await sync(a); try await sync(b)
        let backup = server.snapshot()
        clock.advance(10)
        _ = try a.put("task", idA, ["title": .string("after backup")])
        _ = try a.put("task", idB, ["title": .string("new after backup")])
        clock.advance(10)
        _ = try b.put("task", idC, ["title": .string("mac after backup")])
        try await sync(a); try await sync(b); try await sync(a)
        server.restore(backup)                                            
        let r = try await sync(a)
        XCTAssertTrue(r.didReset)
        try await sync(b); try await sync(a)
        try assertConverged(a, b)
        XCTAssertEqual(try b.record("task", idA)?.fields["title"], .string("after backup"))
        XCTAssertEqual(try b.record("task", idB)?.fields["title"], .string("new after backup"))
        XCTAssertEqual(try a.record("task", idC)?.fields["title"], .string("mac after backup"))
        XCTAssertEqual(try a.syncState().resetting, false)
    }





    func test_A19_1_restoreSendsAPartlyOverwrittenPlacementAtTheLowerBound() async throws {
        let a = try device("iphone"), b = try device("mac")
        _ = try a.put("slot", idA, ["taskId": .string(wireId(idB)), "start": .string("2027-01-15T09:00:00.000Z"),
                                    "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("app"),
                                    "state": .string("planned")])
        let createdAt = TideDate.format(try XCTUnwrap(try a.record("slot", idA)).meta.createdAt)
        try await sync(a); try await sync(b)
        clock.advance(5)

        _ = try a.put("slot", idA, ["start": .string("2027-01-15T09:30:00.000Z"), "state": .string("done")])
        let ownAt = TideDate.format(try XCTUnwrap(try a.record("slot", idA)).meta.updatedAt)
        XCTAssertNotEqual(ownAt, createdAt)
        try await sync(a); try await sync(b)
        let backup = server.snapshot()
        clock.advance(5)

        _ = try b.put("slot", idA, ["end": .string("2027-01-15T11:00:00.000Z")])
        try await sync(b); try await sync(a)
        XCTAssertEqual(try a.record("slot", idA)?.fields["end"], .string("2027-01-15T11:00:00.000Z"))
        server.restore(backup)

        let flaky = FlakyTransport(inner: server.transport("iphone"), counter: Counter(limit: 1))
        do { try await SyncEngine(store: a, transport: flaky).sync(); XCTFail("expected an error") } catch {}
        let q = try a.pending()
        XCTAssertEqual(q.count, 2)
        let atLowerBound = q.filter { $0.updatedAt == createdAt }.compactMap(\.set).flatMap(\.keys)
        let atOwnClock = q.filter { $0.updatedAt == ownAt }.compactMap(\.set).flatMap(\.keys)
        XCTAssertEqual(Set(atLowerBound), ["taskId", "start", "end", "movedBy"])
        XCTAssertEqual(Set(atOwnClock), ["state"])
    }


    func test_A19_1_restoreDoesNotOverwriteNewerEditsOfOthers() async throws {
        let a = try device("iphone"), b = try device("mac")
        _ = try a.put("task", idA, ["title": .string("t0")])
        try await sync(a); try await sync(b)
        clock.advance(5)
        _ = try b.put("task", idA, ["note": .string("n0 by mac")])
        try await sync(b); try await sync(a)                               
        clock.advance(5)
        _ = try b.put("task", idA, ["note": .string("n1 by mac")])       
        try await sync(b)
        let backup = server.snapshot()                                    
        clock.advance(10)
        _ = try a.put("task", idA, ["title": .string("t1 by iphone")])   
        server.restore(backup)                                            
        let r = try await sync(a)
        XCTAssertTrue(r.didReset)
        try await sync(b); try await sync(a)
        try assertConverged(a, b)
        XCTAssertEqual(try a.record("task", idA)?.fields["note"], .string("n1 by mac"))
        XCTAssertEqual(try a.record("task", idA)?.fields["title"], .string("t1 by iphone"))
    }

    func test_A19_1_restoreDoesNotBringBackDeletedRecords() async throws {
        let a = try device("iphone"), b = try device("mac")
        _ = try a.put("task", idA, ["title": .string("x")])
        try await sync(a); try await sync(b)
        let backup = server.snapshot()
        clock.advance(10); try b.delete("task", idA)
        try await sync(b); try await sync(a)
        XCTAssertEqual(try a.record("task", idA)?.meta.deleted, true)
        server.restore(backup)                                            
        try await sync(a); try await sync(b); try await sync(a)
        try assertConverged(a, b)
        XCTAssertEqual(try a.record("task", idA)?.meta.deleted, true)
    }







    func test_A19_1_restoreResendsAForeignTombstoneAtItsOwnTime() async throws {
        let a = try device("iphone"), b = try device("mac")
        _ = try a.put("task", idA, ["title": .string("x")])
        try await sync(a); try await sync(b)
        let createdAt = TideDate.format(try XCTUnwrap(try a.record("task", idA)).meta.createdAt)
        clock.advance(10)
        _ = try b.put("task", idA, ["title": .string("edited by mac")])    
        try await sync(b); try await sync(a)
        let backup = server.snapshot()                                     
        clock.advance(10)
        try b.delete("task", idA)                                          
        try await sync(b); try await sync(a)
        let tombstone = TideDate.format(try XCTUnwrap(try a.record("task", idA)).meta.updatedAt)
        XCTAssertNotEqual(tombstone, createdAt)
        server.restore(backup)                                             

        let flaky = FlakyTransport(inner: server.transport("iphone"), counter: Counter(limit: 1))
        do { try await SyncEngine(store: a, transport: flaky).sync(); XCTFail("expected an error") } catch {}
        let queued = try a.pending()
        XCTAssertEqual(queued.count, 1)
        XCTAssertEqual(queued.first?.delete, true)
        XCTAssertEqual(queued.first?.updatedAt, tombstone)

        try await sync(a); try await sync(a)
        XCTAssertEqual(try a.record("task", idA)?.meta.deleted, true)
    }

    func test_A19_1_resetSurvivesInterruptionAndReopen() async throws {
        let dir = tempDir()
        let path = dir.appendingPathComponent("a.sqlite").path
        var a: LocalStore? = try device("iphone", path: path)
        _ = try a!.put("task", idA, ["title": .string("x")])
        try await sync(a!)
        let backup = server.snapshot()
        clock.advance(10)
        for i in 0..<1200 { _ = try a!.put("task", UUID(), ["title": .string("after \(i)")]) }
        try await sync(a!)
        server.restore(backup)

        let failAfter = Counter(limit: 2)
        let t = server.transport("iphone")
        let flaky = FlakyTransport(inner: t, counter: failAfter)
        do { try await SyncEngine(store: a!, transport: flaky).sync(); XCTFail("expected an error") } catch {}
        XCTAssertEqual(try a!.syncState().resetting, true)
        a = nil
        let again = try device("iphone", path: path)                      
        try await sync(again)
        XCTAssertEqual(try again.syncState().resetting, false)
        try assertConverged(again)
        XCTAssertEqual(try again.records("task").count, 1201)
    }



    func test_A19_1_restoreKeepsOwnEditsOfARecordDeletedHere() async throws {
        let a = try device("iphone"), b = try device("mac")
        _ = try a.put("task", idA, ["title": .string("v0"), "note": .string("n0")])
        try await sync(a); try await sync(b)
        clock.advance(5); _ = try a.put("task", idA, ["title": .string("before backup")])
        try await sync(a); try await sync(b)
        let backup = server.snapshot()
        clock.advance(5); _ = try a.put("task", idA, ["title": .string("after backup")])
        try await sync(a); try await sync(b)
        clock.advance(10); try a.delete("task", idA)
        clock.advance(10); _ = try b.put("task", idA, ["note": .string("still needed")])
        server.restore(backup)
        try await sync(a); try await sync(b); try await sync(a)
        try assertConverged(a, b)
        let r = try XCTUnwrap(try a.record("task", idA))
        XCTAssertFalse(r.meta.deleted)
        XCTAssertEqual(r.fields["note"], .string("still needed"))
        XCTAssertEqual(r.fields["title"], .string("after backup"))
    }


    func test_A19_1_changeRejectedInResetAnswerIsNotResent() async throws {
        let job = try device("claude-jobs")
        let jobT = server.transport("claude-jobs", role: "claude")
        _ = try job.put("task", idB, ["title": .string("x")])
        try await sync(job, jobT)
        server.restore(server.snapshot())                                  
        _ = try job.put("slot", idA, ["taskId": .string(wireId(idB)), "start": .string("2027-01-15T09:00:00.000Z"),
                                     "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("nutzer")])
        let r = try await sync(job, jobT)
        XCTAssertTrue(r.didReset)
        XCTAssertEqual(r.rejected.count, 1)
        XCTAssertEqual(try job.rejections().count, 1)
        XCTAssertNil(try job.record("slot", idA))
        try assertConverged(job)
    }







    func test_A19_1_aRecordPutBackClearsItsOwnDeleteMark() async throws {
        let a = try device("iphone"), b = try device("mac")
        _ = try a.put("task", idA, ["title": .string("Essay")])
        try await sync(a); try await sync(b)
        clock.advance(10); try a.delete("task", idA)               
        try await sync(a)




        clock.advance(10); _ = try a.put("task", idA, ["title": .string("Essay again")])
        clock.advance(10); try b.delete("task", idA)               
        try await sync(b)
        let tomb = TideDate.format(clock.now)
        try await sync(a)
        XCTAssertEqual(try a.record("task", idA)?.meta.deleted, true)
        server.restore(server.snapshot())                          
        let before = server.requests.count
        let r = try await sync(a)
        XCTAssertTrue(r.didReset)
        let deletes = server.requests[before...].flatMap(\.changes).filter { $0.delete == true }
        XCTAssertEqual(deletes.map(\.updatedAt), [tomb],
                       "the re-sent delete carries the tombstone's own time, not this device's old one")
    }





    func test_A19_1_anOwnValueAlreadyLostIsNotResurrectedByARestore() async throws {
        let a = try device("iphone"), job = try device("claude-jobs")
        let jobT = server.transport("claude-jobs", role: "claude")

        _ = try job.put("slot", idA, ["taskId": .string(wireId(idB)), "start": .string("2027-01-15T09:00:00.000Z"),
                                     "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("app"),
                                     "state": .string("planned")])
        try await sync(job, jobT)

        clock.advance(10)
        _ = try a.put("slot", idA, ["state": .string("running")])
        try await sync(a)

        try await sync(job, jobT)
        XCTAssertEqual(try job.record("slot", idA)?.fields["state"], .string("running"))

        server.restore(server.snapshot())
        clock.advance(10)
        _ = try job.put("slot", idA, ["start": .string("2027-01-15T16:00:00.000Z"),
                                      "end": .string("2027-01-15T17:00:00.000Z"),
                                      "movedBy": .string("nutzer")])
        let before = server.requests.count
        let r = try await sync(job, jobT)
        XCTAssertTrue(r.didReset)
        XCTAssertEqual(r.rejected.count, 1)

        let resentState = server.requests[before...].flatMap(\.changes).compactMap { $0.set?["state"] }
        XCTAssertEqual(resentState, [.string("running")],
                       "the re-send carries the state the server has, not the one this device lost")
    }

    func test_A19_1_rejectedMoveOfExistingRecordInResetAnswer() async throws {
        let a = try device("iphone"), job = try device("claude-jobs")
        let jobT = server.transport("claude-jobs", role: "claude")
        _ = try a.put("slot", idA, ["taskId": .string(wireId(idB)), "start": .string("2027-01-15T09:00:00.000Z"),
                                   "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("app")])
        try await sync(a); try await sync(job, jobT)
        server.restore(server.snapshot())                                  
        clock.advance(10)
        _ = try job.put("slot", idA, ["start": .string("2027-01-15T16:00:00.000Z"), "end": .string("2027-01-15T17:00:00.000Z"),
                                     "movedBy": .string("nutzer")])
        let before = server.requests.count
        let r = try await sync(job, jobT)
        XCTAssertTrue(r.didReset)
        XCTAssertEqual(r.rejected.count, 1)
        let resent = server.requests[before...].flatMap(\.changes).filter { $0.set?["movedBy"] == .string("nutzer") }
        XCTAssertEqual(resent.count, 1, "the rejected move was sent again")
        try assertConverged(job)
        XCTAssertEqual(try job.record("slot", idA)?.fields["start"], .string("2027-01-15T09:00:00.000Z"))
        XCTAssertEqual(contents(server)["slot|\(wireId(idA))"]?["movedBy"], .string("app"))
    }


    func test_A19_1_rejectedMoveInResetAnswerKeepsOtherOwnEdits() async throws {
        let a = try device("iphone"), job = try device("claude-jobs")
        let jobT = server.transport("claude-jobs", role: "claude")
        _ = try a.put("slot", idA, ["taskId": .string(wireId(idB)), "start": .string("2027-01-15T09:00:00.000Z"),
                                   "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("app"), "state": .string("planned")])
        try await sync(a); try await sync(job, jobT)
        let backup = server.snapshot()
        clock.advance(5); _ = try job.put("slot", idA, ["state": .string("done")])
        try await sync(job, jobT)
        server.restore(backup)                                            
        clock.advance(5)
        _ = try job.put("slot", idA, ["start": .string("2027-01-15T16:00:00.000Z"), "end": .string("2027-01-15T17:00:00.000Z"),
                                     "movedBy": .string("nutzer")])
        try await sync(job, jobT); try await sync(a)
        try assertConverged(job, a)
        XCTAssertEqual(try a.record("slot", idA)?.fields["state"], .string("done"))
        XCTAssertEqual(try a.record("slot", idA)?.fields["movedBy"], .string("app"))
    }



    func test_A19_1_afterResetDeviceTakesTheServersCopy() async throws {
        let a = try device("iphone"), job = try device("claude-jobs")
        let jobT = server.transport("claude-jobs", role: "claude")
        _ = try a.put("task", idA, ["title": .string("x")])
        try await sync(a); try await sync(job, jobT)
        let backup = server.snapshot()
        clock.advance(10)
        _ = try a.put("slot", idB, ["taskId": .string(wireId(idA)), "start": .string("2027-01-15T09:00:00.000Z"),
                                   "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("nutzer")])
        try await sync(a); try await sync(job, jobT)
        XCTAssertNotNil(try job.record("slot", idB))
        server.restore(backup)
        let r = try await sync(job, jobT)
        XCTAssertTrue(r.didReset)
        XCTAssertEqual(r.rejected.count, 1)
        XCTAssertNil(try job.record("slot", idB))
        XCTAssertEqual(try job.syncState().resetting, false)
        try await sync(a); try await sync(job, jobT)
        XCTAssertEqual(try job.record("slot", idB)?.fields["movedBy"], .string("nutzer"))
    }







    func test_A19_1_rejectedChangeOnARecordTheBackupDoesNotHaveKeepsIt() async throws {
        let job = try device("claude-jobs")
        let jobT = server.transport("claude-jobs", role: "claude")
        _ = try job.put("task", idB, ["title": .string("x")])
        try await sync(job, jobT)
        let backup = server.snapshot()                                     
        clock.advance(5)
        _ = try job.put("slot", idA, ["taskId": .string(wireId(idB)), "start": .string("2027-01-15T09:00:00.000Z"),
                                      "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("app")])
        try await sync(job, jobT)
        let before = try XCTUnwrap(try job.record("slot", idA))
        XCTAssertGreaterThan(before.meta.version, 0, "the premise: the slot did reach the server once")
        clock.advance(5)

        _ = try job.put("slot", idA, ["start": .string("2027-01-15T16:00:00.000Z"),
                                      "end": .string("2027-01-15T17:00:00.000Z"), "movedBy": .string("nutzer")])
        server.restore(backup)
        XCTAssertNil(contents(server)["slot|\(wireId(idA))"], "the premise: the backup has no slot")

        let flaky = FlakyTransport(inner: jobT, counter: Counter(limit: 1))
        do { try await SyncEngine(store: job, transport: flaky).sync(); XCTFail("expected an error") } catch {}
        XCTAssertEqual(try job.syncState().resetting, true)
        XCTAssertNotNil(try job.record("slot", idA), "the slot the backup does not have was deleted here")
        XCTAssertNotNil(try job.record("task", idB), "the task the backup does have was deleted here")
    }




    func test_A19_1_repairedRecordKeepsTheNewerClock() async throws {
        let job = try device("claude-jobs")
        let jobT = server.transport("claude-jobs", role: "claude")
        _ = try job.put("task", idB, ["title": .string("x")])
        _ = try job.put("slot", idA, ["taskId": .string(wireId(idB)), "start": .string("2027-01-15T09:00:00.000Z"),
                                      "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("app")])
        try await sync(job, jobT)
        let backup = server.snapshot()                                     
        let serverClock = try XCTUnwrap(try job.record("slot", idA)).meta.updatedAt   
        clock.advance(5)
        _ = try job.put("slot", idA, ["state": .string("done")])           
        try await sync(job, jobT)
        clock.advance(5)
        _ = try job.put("slot", idA, ["start": .string("2027-01-15T16:00:00.000Z"),
                                      "end": .string("2027-01-15T17:00:00.000Z"), "movedBy": .string("nutzer")])
        let localClock = try XCTUnwrap(try job.record("slot", idA)).meta.updatedAt
        XCTAssertGreaterThan(localClock, serverClock, "the premise: the local clock is the newer one")
        server.restore(backup)
        let flaky = FlakyTransport(inner: jobT, counter: Counter(limit: 1))
        do { try await SyncEngine(store: job, transport: flaky).sync(); XCTFail("expected an error") } catch {}
        let after = try XCTUnwrap(try job.record("slot", idA))
        XCTAssertEqual(after.meta.updatedAt, localClock)
        XCTAssertEqual(after.fields["state"], .string("done"), "the own edit the server lost is still here")
        XCTAssertEqual(after.fields["movedBy"], .string("app"), "the rejected move is gone")
    }

    func test_A19_1_rejectedNewRecordDoesNotStayLocalOnly() async throws {
        let job = try device("claude-jobs")
        _ = try job.put("slot", idA, ["taskId": .string(wireId(idB)), "start": .string("2027-01-15T09:00:00.000Z"),
                                     "end": .string("2027-01-15T10:00:00.000Z"), "movedBy": .string("nutzer")])
        let r = try await sync(job, server.transport("claude-jobs", role: "claude"))
        XCTAssertEqual(r.rejected.count, 1)
        XCTAssertNil(try job.record("slot", idA))
        XCTAssertEqual(try job.rejections().count, 1)                     
    }

    func test_A19_1_fakeServerRejectsTooDeepValues() async throws {
        var v: JSONValue = .int(1)
        for _ in 0..<64 { v = .array([v]) }
        let resp = server.sync(writer: "device:iphone", role: "device", SyncRequest(cursor: 0, cursorToken: nil, epoch: nil, changes: [
            SyncChange(changeId: wireId(UUID()), type: "task", id: wireId(idA), updatedAt: "2027-01-15T08:00:00.000Z", set: ["x": v])]))
        XCTAssertEqual(resp.results.first?.status, "rejected")
    }


    func test_A19_2_endlessAnswersStopWithAnError() async throws {
        let a = try device("iphone")
        let calls = Counter(limit: 0)
        struct Endless: SyncTransport {
            let calls: Counter
            func send(_ request: SyncRequest) async throws -> SyncResponse {
                if calls.next() > 20_000 { throw Offline() }               
                return SyncResponse(changes: [], cursor: 1, cursorToken: "t", epoch: "e", reset: false, more: true, results: [])
            }
        }
        do { try await SyncEngine(store: a, transport: Endless(calls: calls)).sync(); XCTFail("expected an error") }
        catch { XCTAssertEqual(error as? StoreError, .syncStuck) }
    }



    func test_A19_2_offlineDeviceKeepsWorkingAndCatchesUp() async throws {
        let a = try device("iphone"), b = try device("mac")
        _ = try a.put("task", idA, ["title": .string("x")])
        try await sync(a)
        var down = server.transport("iphone"); down.offline = true
        for hour in 0..<24 {                                              
            clock.advance(3600)
            _ = try a.put("task", UUID(), ["title": .string("hour \(hour)")])
            do { try await sync(a, down); XCTFail("expected an error") } catch {}
        }
        XCTAssertEqual(try a.records("task").count, 25)
        XCTAssertEqual(try a.pending().count, 24)
        try await sync(a); try await sync(b)
        try assertConverged(a, b)
        XCTAssertEqual(try b.records("task").count, 25)
    }





    func test_A19_2_theRequestCapIsTheLastRequestNotTheOneAfterIt() async throws {
        let a = try device("iphone")
        let calls = Counter(limit: 0)
        struct Endless: SyncTransport {
            let calls: Counter
            func send(_ request: SyncRequest) async throws -> SyncResponse {
                if calls.next() > 20_000 { throw Offline() }               
                return SyncResponse(changes: [], cursor: 1, cursorToken: "t", epoch: "e", reset: false, more: true, results: [])
            }
        }
        do { try await SyncEngine(store: a, transport: Endless(calls: calls)).sync(); XCTFail("expected an error") }
        catch { XCTAssertEqual(error as? StoreError, .syncStuck) }
        XCTAssertGreaterThan(SyncEngine.maxRequests, 1)                    
        XCTAssertEqual(calls.count, SyncEngine.maxRequests)
    }



    func test_A19_2_aServerThatKeepsResettingIsGivenUpOnAfterThreeResets() async throws {
        let a = try device("iphone")
        let calls = Counter(limit: 0)
        struct AlwaysResets: SyncTransport {
            let calls: Counter
            func send(_ request: SyncRequest) async throws -> SyncResponse {
                let n = calls.next()
                if n > 50 { throw Offline() }                              
                return SyncResponse(changes: [], cursor: 0, cursorToken: nil, epoch: "e\(n)",
                                    reset: true, more: false, results: [])
            }
        }
        do { try await SyncEngine(store: a, transport: AlwaysResets(calls: calls)).sync(); XCTFail("expected an error") }
        catch { XCTAssertEqual(error as? StoreError, .syncStuck) }
        XCTAssertEqual(calls.count, 4)                                     
        XCTAssertEqual(try a.syncState().resetting, true)                  
    }




    func test_A19_1_sentCountsTheConfirmedChangesNotTheOnesPutOnTheWire() async throws {
        let a = try device("iphone")
        _ = try a.put("task", idA, ["title": .string("one")])
        _ = try a.put("task", idB, ["title": .string("two")])
        XCTAssertEqual(try a.pending().count, 2)                           
        let t = DropsOneResultOnce(inner: server.transport("iphone"), calls: Counter(limit: 0))
        let r = try await SyncEngine(store: a, transport: t).sync()
        XCTAssertEqual(r.requests, 2)                                      
        XCTAssertEqual(r.sent, 2)
        try assertConverged(a)
    }



    func test_A19_1_aPagingServerThatConfirmsNothingYetIsNotStuck() async throws {
        let a = try device("iphone")
        _ = try a.put("task", idA, ["title": .string("one")])
        let t = ConfirmsNothingOnTheFirstPage(inner: server.transport("iphone"), calls: Counter(limit: 0))
        let r = try await SyncEngine(store: a, transport: t).sync()
        XCTAssertEqual(r.requests, 2)                                      
        XCTAssertEqual(r.sent, 1)
        try assertConverged(a)
    }



    func test_A19_1_anEditDuringAnEmptyRequestIsSentAndNotCalledStuck() async throws {
        let a = try device("iphone")
        XCTAssertEqual(try a.pending().count, 0)                           
        let t = EditsDuringTheFirstRequest(inner: server.transport("iphone"), store: a,
                                           calls: Counter(limit: 0), id: idA)
        let r = try await SyncEngine(store: a, transport: t).sync()
        XCTAssertEqual(r.requests, 2)
        XCTAssertEqual(r.sent, 1)
        XCTAssertEqual(try a.pending().count, 0)
        try assertConverged(a)
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock(); private var n = 0; let limit: Int
    init(limit: Int) { self.limit = limit }
    func next() -> Int { lock.withLock { n += 1; return n } }
    var count: Int { lock.withLock { n } }
}


struct FlakyTransport: SyncTransport {
    let inner: FakeTransport
    let counter: Counter
    func send(_ request: SyncRequest) async throws -> SyncResponse {
        if counter.next() > counter.limit { throw Offline() }
        return try await inner.send(request)
    }
}



struct DropsOneResultOnce: SyncTransport {
    let inner: FakeTransport
    let calls: Counter
    func send(_ request: SyncRequest) async throws -> SyncResponse {
        var r = try await inner.send(request)
        if calls.next() == 1 { r.results = Array(r.results.prefix(1)) }
        return r
    }
}



struct ConfirmsNothingOnTheFirstPage: SyncTransport {
    let inner: FakeTransport
    let calls: Counter
    func send(_ request: SyncRequest) async throws -> SyncResponse {
        var r = try await inner.send(request)
        if calls.next() == 1 { r.results = []; r.more = true }
        return r
    }
}



struct EditsDuringTheFirstRequest: SyncTransport {
    let inner: FakeTransport
    let store: LocalStore
    let calls: Counter
    let id: UUID
    func send(_ request: SyncRequest) async throws -> SyncResponse {
        let r = try await inner.send(request)
        if calls.next() == 1 { _ = try store.put("task", id, ["title": .string("typed while the request was out")]) }
        return r
    }
}
