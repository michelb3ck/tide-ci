import Foundation
import TideCore
@testable import TideStore



final class FakeServer: @unchecked Sendable {
    struct Clock: Comparable, Hashable {
        var at: String; var writer: String; var arrival: Int
        static func < (l: Clock, r: Clock) -> Bool { (l.at, l.writer, l.arrival) < (r.at, r.writer, r.arrival) }
    }
    struct Rec {
        var body: [String: JSONValue]; var clocks: [String: Clock]; var tomb: Clock?
        var createdAt: String; var version: Int64
    }
    struct State {
        var records: [String: (type: String, id: String, rec: Rec)] = [:]
        var applied: Set<String> = []
        var seq: Int64 = 0
        var arrivals = 0
        var versionLog: [Int64: String] = [:]
        var epoch = UUID().uuidString
    }

    private let lock = NSLock()
    private(set) var state = State()
    var pageSize = 5000

    private(set) var requests: [SyncRequest] = []

    func transport(_ device: String, role: String = "device") -> FakeTransport {
        FakeTransport(server: self, writer: "device:\(device)", role: role)
    }


    func snapshot() -> State { lock.withLock { state } }

    func restore(_ s: State) { lock.withLock { state = s; state.epoch = UUID().uuidString } }


    func allRecords() -> [String: [String: JSONValue]] {
        lock.withLock {
            var out: [String: [String: JSONValue]] = [:]
            for (k, v) in state.records { out[k] = Self.record(v.id, v.rec) }
            return out
        }
    }

    func sync(writer: String, role: String, _ req: SyncRequest) -> SyncResponse {
        lock.withLock {
            requests.append(req)
            var stale = req.epoch != nil && req.epoch != state.epoch
            if let token = req.cursorToken, req.cursor > 0 {
                stale = stale || state.versionLog[req.cursor] != token
            }
            var results: [SyncResult] = []
            var touched: [(String, String)] = []
            for ch in req.changes {
                let (res, key) = apply(writer: writer, role: role, ch)
                results.append(res)
                if let key { touched.append(key) }
            }
            var out = since(req.cursor, forceReset: stale)
            var sent = Set(out.changes.map { "\($0.type)|\(Self.idOf($0.record))" })
            for (t, i) in touched where !sent.contains("\(t)|\(i)") {
                if let r = state.records["\(t)|\(i)"] {
                    out.changes.append(SyncRecordEnvelope(type: t, record: Self.record(i, r.rec)))
                    sent.insert("\(t)|\(i)")
                }
            }
            out.results = results
            out.epoch = state.epoch
            out.cursorToken = state.versionLog[out.cursor]
            return out
        }
    }

    private static func idOf(_ rec: [String: JSONValue]) -> String {
        if case .object(let m)? = rec["meta"], case .string(let s)? = m["id"] { return s }
        return ""
    }

    private func nextVersion() -> Int64 {
        state.seq += 1
        state.versionLog[state.seq] = UUID().uuidString
        return state.seq
    }

    private static func finite(_ v: JSONValue) -> Bool {
        switch v {
        case .number(let d): return d.isFinite
        case .array(let a): return a.allSatisfy(finite)
        case .object(let o): return o.values.allSatisfy(finite)
        default: return true
        }
    }

    private func apply(writer: String, role: String, _ ch: SyncChange) -> (SyncResult, (String, String)?) {
        guard let cidU = UUID(uuidString: ch.changeId) else { return (SyncResult(changeId: nil, status: "rejected", reason: "changeId"), nil) }
        let cid = wireId(cidU)
        guard RecordTypes.all.contains(ch.type) else { return (SyncResult(changeId: cid, status: "rejected", reason: "unknown type"), nil) }
        guard let idU = UUID(uuidString: ch.id) else { return (SyncResult(changeId: cid, status: "rejected", reason: "id"), nil) }
        let rid = wireId(idU), key = (ch.type, rid)
        func reject(_ r: String) -> (SyncResult, (String, String)?) { (SyncResult(changeId: cid, status: "rejected", reason: r), key) }
        guard let date = TideDate.parse(ch.updatedAt) else { return reject("updatedAt") }
        let at = TideDate.format(date)
        let fields = ch.set ?? [:]
        let delete = ch.delete == true
        if fields.isEmpty && !delete { return reject("change needs set or delete") }
        if !fields.isEmpty && delete { return reject("not both") }
        for k in fields.keys where k.isEmpty || k == "meta" || k.hasPrefix("_") { return reject("field name") }
        guard fields.values.allSatisfy(Self.finite) else { return reject("numbers must be finite") }
        if LocalStore.depth(.object(fields)) > 64 { return reject("value nested deeper than 64") }
        if ch.type == "slot" {
            let placed = RecordTypes.placement.filter { fields[$0] != nil }
            if !placed.isEmpty && placed.count != 3 { return reject("slot placement needs start, end and movedBy together") }
            if fields["movedBy"] == .string("nutzer") && role != "device" { return reject("role \(role) may not move as nutzer") }
        }
        if state.applied.contains(cid) { return (SyncResult(changeId: cid, status: "duplicate"), key) }
        state.arrivals += 1
        let clock = Clock(at: at, writer: writer, arrival: state.arrivals)
        let k = "\(ch.type)|\(rid)"
        let row = state.records[k]
        var status = "applied"
        if row != nil && RecordTypes.appendOnly.contains(ch.type) { status = "ignored" }
        else if delete && RecordTypes.appendOnly.contains(ch.type) { status = "ignored" }
        else {
            var rec = row?.rec ?? Rec(body: [:], clocks: [:], tomb: nil, createdAt: at, version: 0)
            if let row { rec.createdAt = min(row.rec.createdAt, at) }
            var changed = row == nil
            if delete && (rec.tomb == nil || clock > rec.tomb!) { rec.tomb = clock; changed = true }
            var unit: [String: JSONValue] = [:]
            if ch.type == "slot" { for p in RecordTypes.placement { if let v = fields[p] { unit[p] = v } } }
            if !unit.isEmpty {
                let curClock = RecordTypes.placement.compactMap { rec.clocks[$0] }.max()
                let curNutzer = rec.body["movedBy"] == .string("nutzer")
                let newNutzer = unit["movedBy"] == .string("nutzer")
                let newer: Bool
                if newNutzer != curNutzer { newer = newNutzer }
                else if let curClock { newer = clock > curClock }
                else { newer = true }
                if newer {
                    for (p, v) in unit { rec.body[p] = v }
                    for p in RecordTypes.placement { rec.clocks[p] = clock }
                    changed = true
                }
            }
            for (f, v) in fields where unit[f] == nil {
                if rec.clocks[f] == nil || clock > rec.clocks[f]! { rec.body[f] = v; rec.clocks[f] = clock; changed = true }
            }
            if changed {
                rec.version = nextVersion()
                state.records[k] = (ch.type, rid, rec)
            }
        }
        state.applied.insert(cid)
        return (SyncResult(changeId: cid, status: status), key)
    }

    private func since(_ cursor: Int64, forceReset: Bool) -> SyncResponse {
        let reset = forceReset || cursor > state.seq
        let start = reset ? 0 : cursor
        let rows = state.records.values.filter { $0.rec.version > start }.sorted { $0.rec.version < $1.rec.version }
        let more = rows.count > pageSize
        let page = Array(rows.prefix(pageSize))
        return SyncResponse(changes: page.map { SyncRecordEnvelope(type: $0.type, record: Self.record($0.id, $0.rec)) },
                            cursor: page.last?.rec.version ?? state.seq, cursorToken: nil, epoch: state.epoch,
                            reset: reset, more: more, results: [])
    }

    static func record(_ id: String, _ r: Rec) -> [String: JSONValue] {
        let all = Array(r.clocks.values) + (r.tomb.map { [$0] } ?? [])
        let newest = all.max()!
        let newestField = r.clocks.values.max()
        let deleted = r.tomb != nil && (newestField == nil || r.tomb! > newestField!)
        var out = r.body
        out["meta"] = .object(["id": .string(id), "createdAt": .string(r.createdAt), "updatedAt": .string(newest.at),
                               "updatedBy": .string(newest.writer), "version": .int(r.version), "deleted": .bool(deleted)])
        return out
    }
}

struct Offline: Error {}

struct FakeTransport: SyncTransport {
    let server: FakeServer
    let writer: String
    let role: String
    var offline = false

    var beforeReturn: (@Sendable () throws -> Void)? = nil

    var loseAnswer = false


    var onSend: (@Sendable (SyncRequest) throws -> Void)? = nil



    var mapResponse: (@Sendable (SyncResponse) -> SyncResponse)? = nil

    func send(_ request: SyncRequest) async throws -> SyncResponse {
        try onSend?(request)
        if offline { throw Offline() }
        let data = try JSONEncoder().encode(request)                     
        let req = try JSONDecoder().decode(SyncRequest.self, from: data)
        let resp = server.sync(writer: writer, role: role, req)
        if loseAnswer { throw Offline() }
        try beforeReturn?()
        let back = try JSONDecoder().decode(SyncResponse.self, from: try JSONEncoder().encode(resp))
        return mapResponse.map { $0(back) } ?? back
    }
}
