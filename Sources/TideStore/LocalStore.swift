import Foundation
import GRDB
import TideCore

public enum StoreError: Error, Equatable, Sendable {
    case unknownType(String)
    case badFieldName(String)
    case nonFinite(String)
    case tooDeep(String)
    case emptyChange
    case placementIncomplete
    case appendOnly
    case notFound

    case newerDatabase
    case badData(String)

    case syncStuck

    case transactionClosed
}


public struct StoredRecord: Hashable, Sendable {
    public var type: String
    public var meta: RecordMeta

    public var fields: [String: JSONValue]
    public var id: UUID { meta.id }


    public func decode<T: Decodable>(_: T.Type) throws -> T {
        var obj = fields
        obj["meta"] = try Codec.toValue(meta)
        return try TideJSON.decoder.decode(T.self, from: try Codec.data(.object(obj)))
    }
}

public struct Rejection: Hashable, Sendable {
    public var changeId: String
    public var type: String
    public var id: String
    public var reason: String
}

public struct SyncState: Hashable, Sendable {
    public var cursor: Int64
    public var cursorToken: String?
    public var epoch: String?

    public var resetting: Bool
}










public final class LocalStore: Sendable {
    public let deviceId: String
    let db: DatabaseQueue
    let now: @Sendable () -> Date
    var writer: Writer { .device(deviceId) }


    public convenience init(path: String, deviceId: String, now: @escaping @Sendable () -> Date = { Date() }) throws {
        try self.init(queue: try DatabaseQueue(path: path), deviceId: deviceId, now: now)
    }


    public static func inMemory(deviceId: String, now: @escaping @Sendable () -> Date = { Date() }) throws -> LocalStore {
        try LocalStore(queue: try DatabaseQueue(), deviceId: deviceId, now: now)
    }

    private init(queue: DatabaseQueue, deviceId: String, now: @escaping @Sendable () -> Date) throws {
        self.deviceId = deviceId
        self.now = now
        db = queue
        let migrator = Self.migrator
        try db.write { db in
            if try migrator.hasBeenSuperseded(db) { throw StoreError.newerDatabase }
        }
        try migrator.migrate(db)
    }


    static var migrator: DatabaseMigrator {
        var m = DatabaseMigrator()
        m.registerMigration("v1") { db in
            try db.execute(sql: """
            CREATE TABLE record (type TEXT NOT NULL, id TEXT NOT NULL, fields TEXT NOT NULL, meta TEXT NOT NULL,
              PRIMARY KEY (type, id));
            CREATE TABLE pendingChange (seq INTEGER PRIMARY KEY AUTOINCREMENT, changeId TEXT NOT NULL UNIQUE,
              type TEXT NOT NULL, id TEXT NOT NULL, updatedAt TEXT NOT NULL, fields TEXT, isDelete INTEGER NOT NULL);
            CREATE INDEX pendingChange_record ON pendingChange(type, id);
            CREATE TABLE ownWrite (type TEXT NOT NULL, id TEXT NOT NULL, field TEXT NOT NULL, updatedAt TEXT NOT NULL,
              value TEXT NOT NULL, PRIMARY KEY (type, id, field));
            CREATE TABLE syncState (k TEXT PRIMARY KEY, v TEXT NOT NULL);
            CREATE TABLE resetSeen (type TEXT NOT NULL, id TEXT NOT NULL, PRIMARY KEY (type, id));
            CREATE TABLE rejection (changeId TEXT PRIMARY KEY, type TEXT NOT NULL, id TEXT NOT NULL,
              reason TEXT NOT NULL, at TEXT NOT NULL);
            """)
        }
        return m
    }



    public func record(_ type: String, _ id: UUID) throws -> StoredRecord? {
        try db.read { try Self.load($0, type, wireId(id)) }
    }

    public func records(_ type: String, includeDeleted: Bool = false) throws -> [StoredRecord] {
        try db.read { try Self.records($0, type, includeDeleted: includeDeleted) }
    }


    public func pending() throws -> [SyncChange] {
        try db.read { try Self.pending($0, limit: nil).map(\.change) }
    }

    public func rejections() throws -> [Rejection] {
        try db.read { db in
            try Row.fetchAll(db, sql: "SELECT changeId, type, id, reason FROM rejection ORDER BY at, changeId").map {
                Rejection(changeId: $0["changeId"], type: $0["type"], id: $0["id"], reason: $0["reason"])
            }
        }
    }

    public func syncState() throws -> SyncState { try db.read { try Self.state($0) } }














    public final class Transaction {
        private let store: LocalStore
        private var handle: Database?

        fileprivate init(store: LocalStore, db: Database) {
            self.store = store
            self.handle = db
        }


        fileprivate func close() { handle = nil }

        private func database() throws -> Database {
            guard let handle else { throw StoreError.transactionClosed }
            return handle
        }

        public func record(_ type: String, _ id: UUID) throws -> StoredRecord? {
            try LocalStore.load(database(), type, wireId(id))
        }

        public func records(_ type: String, includeDeleted: Bool = false) throws -> [StoredRecord] {
            try LocalStore.records(database(), type, includeDeleted: includeDeleted)
        }

        @discardableResult
        public func put(_ type: String, _ id: UUID, _ fields: [String: JSONValue]) throws -> StoredRecord {
            let db = try database()
            return try Self.allOrNothing(db) { try self.store.putIn(db, type, id, fields) }
        }

        @discardableResult
        public func save<T: Codable>(_ value: T, as type: String) throws -> StoredRecord {
            let db = try database()
            return try Self.allOrNothing(db) { try self.store.saveIn(db, value, as: type) }
        }

        public func delete(_ type: String, _ id: UUID) throws {
            let db = try database()
            try Self.allOrNothing(db) { try self.store.deleteIn(db, type, id) }
        }




        private static func allOrNothing<T>(_ db: Database, _ body: () throws -> T) throws -> T {
            var result: T?
            try db.inSavepoint {
                result = try body()
                return .commit
            }
            guard let result else { throw StoreError.badData("savepoint returned no result") }
            return result
        }
    }








    @discardableResult
    public func write<T>(_ body: (Transaction) throws -> T) throws -> T {
        try db.write { db in
            let tx = Transaction(store: self, db: db)
            defer { tx.close() }                         
            return try body(tx)
        }
    }



    @discardableResult
    public func put(_ type: String, _ id: UUID, _ fields: [String: JSONValue]) throws -> StoredRecord {
        try db.write { try self.putIn($0, type, id, fields) }
    }


    @discardableResult
    public func save<T: Codable>(_ value: T, as type: String) throws -> StoredRecord {
        try db.write { try self.saveIn($0, value, as: type) }
    }


    public func delete(_ type: String, _ id: UUID) throws {
        try db.write { try self.deleteIn($0, type, id) }
    }

    private func putIn(_ db: Database, _ type: String, _ id: UUID, _ fields: [String: JSONValue]) throws -> StoredRecord {
        try Self.checkType(type)
        for (k, v) in fields {
            guard !k.isEmpty, k != "meta", !k.hasPrefix("_") else { throw StoreError.badFieldName(k) }
            guard Self.isFinite(v) else { throw StoreError.nonFinite(k) }
            guard Self.depth(v) <= Self.maxDepth - 1 else { throw StoreError.tooDeep(k) }
        }
        let rid = wireId(id)
        let current = try Self.load(db, type, rid)
        if current != nil && RecordTypes.appendOnly.contains(type) { throw StoreError.appendOnly }

        var changed = current?.meta.deleted == true ? fields
            : fields.filter { k, v in !Self.same(current?.fields[k] ?? .null, v) }
        if type == "slot", RecordTypes.placement.contains(where: { changed[$0] != nil }) {
            for p in RecordTypes.placement where changed[p] == nil {

                guard let v = fields[p] ?? current?.fields[p] ?? (p == "movedBy" ? .null : nil) else {
                    throw StoreError.placementIncomplete
                }
                changed[p] = v
            }
        }
        if current == nil && changed.isEmpty { throw StoreError.emptyChange }
        if let current, changed.isEmpty { return current }
        let at = self.clock(after: current)
        var rec = current ?? StoredRecord(type: type, meta: RecordMeta(id: id, createdAt: at, updatedAt: at,
                                          updatedBy: self.writer, version: 0, deleted: false), fields: [:])
        Self.merge(&rec.fields, changed)
        rec.meta.updatedAt = at; rec.meta.updatedBy = self.writer; rec.meta.deleted = false
        try Self.store(db, rec)
        let atText = TideDate.format(at)
        try Self.enqueue(db, SyncChange(changeId: wireId(UUID()), type: type, id: rid, updatedAt: atText, set: changed))
        for (k, v) in changed { try Self.recordOwnWrite(db, type, rid, k, atText, v) }
        try db.execute(sql: "DELETE FROM ownWrite WHERE type = ? AND id = ? AND field = '_delete'", arguments: [type, rid])
        return rec
    }

    private func saveIn<T: Codable>(_ db: Database, _ value: T, as type: String) throws -> StoredRecord {
        guard case .object(var obj) = try Codec.toValue(value),
              case .object(let meta)? = obj["meta"], case .string(let idText)? = meta["id"],
              let id = UUID(uuidString: idText) else { throw StoreError.badData("entity without meta.id") }
        obj["meta"] = nil
        if let current = try Self.load(db, type, wireId(id)) {


            let known: Set<String>
            if let back = try? current.decode(T.self), case .object(let o)? = try? Codec.toValue(back) {
                known = Set(o.keys)
            } else { known = [] }                                       
            for k in current.fields.keys where obj[k] == nil && known.contains(k) { obj[k] = .null }
        }
        return try putIn(db, type, id, obj)
    }

    private func deleteIn(_ db: Database, _ type: String, _ id: UUID) throws {
        try Self.checkType(type)
        if RecordTypes.appendOnly.contains(type) { throw StoreError.appendOnly }
        let rid = wireId(id)
        guard var rec = try Self.load(db, type, rid) else { throw StoreError.notFound }
        if rec.meta.deleted { return }
        let at = self.clock(after: rec)
        rec.meta.updatedAt = at; rec.meta.updatedBy = self.writer; rec.meta.deleted = true
        try Self.store(db, rec)
        let atText = TideDate.format(at)
        try Self.enqueue(db, SyncChange(changeId: wireId(UUID()), type: type, id: rid, updatedAt: atText, delete: true))
        try Self.recordOwnWrite(db, type, rid, "_delete", atText, .bool(true))
    }



    private func clock(after rec: StoredRecord?) -> Date {
        let t = TideDate.normalize(now())
        guard let seen = rec?.meta.updatedAt, t <= seen else { return t }
        return TideDate.normalize(seen.addingTimeInterval(0.001))
    }



    struct Queued { var seq: Int64; var change: SyncChange }


    func nextRequest(limit: Int) throws -> (SyncRequest, [Queued]) {
        try db.read { db in
            let st = try Self.state(db)
            let q = try Self.pending(db, limit: limit)
            return (SyncRequest(cursor: st.cursor, cursorToken: st.cursorToken, epoch: st.epoch, changes: q.map(\.change)), q)
        }
    }

    struct Applied { var removed = 0; var received = 0; var rejected: [Rejection] = []; var reset = false; var finished = false }


    func apply(_ resp: SyncResponse, sent: [Queued]) throws -> Applied {
        try db.write { db in
            var out = Applied()
            let sentById = Dictionary(sent.map { ($0.change.changeId.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
            for r in resp.results {
                guard let cid = r.changeId?.lowercased(), let q = sentById[cid] else { continue }
                try db.execute(sql: "DELETE FROM pendingChange WHERE seq = ?", arguments: [q.seq])
                out.removed += db.changesCount
                if r.status == "rejected" {
                    let rej = Rejection(changeId: cid, type: q.change.type, id: q.change.id, reason: r.reason ?? "")
                    try db.execute(sql: "INSERT OR REPLACE INTO rejection VALUES (?, ?, ?, ?, ?)",
                                   arguments: [cid, rej.type, rej.id, rej.reason, TideDate.format(now())])
                    out.rejected.append(rej)
                }
            }
            var st = try Self.state(db)
            if resp.reset {



                for rej in out.rejected {
                    guard let q = sentById[rej.changeId] else { continue }
                    for f in (q.change.set.map { Array($0.keys) } ?? ["_delete"]) {
                        try db.execute(sql: "DELETE FROM ownWrite WHERE type = ? AND id = ? AND field = ? AND updatedAt = ?",
                                       arguments: [rej.type, rej.id, f, q.change.updatedAt])
                    }
                    guard let rec = try Self.load(db, rej.type, rej.id),
                          try Self.pending(db, type: rej.type, id: rej.id).isEmpty else { continue }
                    let serverCopy = try resp.changes.first { env in
                        env.type == rej.type && (try? Self.serverMeta(env.record)).map { wireId($0.id) } == rej.id
                    }
                    if let serverCopy {


                        let own = try Row.fetchAll(db, sql: "SELECT field, value FROM ownWrite WHERE type = ? AND id = ? AND field != '_delete'",
                                                   arguments: [rej.type, rej.id])
                        var fresh = StoredRecord(type: rej.type, meta: try Self.serverMeta(serverCopy.record),
                                                 fields: serverCopy.record.filter { $0.key != "meta" && $0.value != .null })
                        for row in own { Self.merge(&fresh.fields, [row["field"] as String: try Codec.value(row["value"] as String)]) }
                        fresh.meta.updatedAt = max(fresh.meta.updatedAt, rec.meta.updatedAt)
                        try Self.store(db, fresh)
                    } else if rec.meta.version == 0 {
                        try db.execute(sql: "DELETE FROM record WHERE type = ? AND id = ?", arguments: [rej.type, rej.id])
                        try db.execute(sql: "DELETE FROM ownWrite WHERE type = ? AND id = ?", arguments: [rej.type, rej.id])
                    }
                }
                try self.queueResend(db)
                st = SyncState(cursor: 0, cursorToken: nil, epoch: resp.epoch, resetting: true)
                try db.execute(sql: "DELETE FROM resetSeen")
                try Self.saveState(db, st)
                out.reset = true
                return out
            }
            for env in resp.changes {
                guard RecordTypes.all.contains(env.type) else { continue }   
                try self.receive(db, env)
                if st.resetting {
                    let id = try Self.serverMeta(env.record).id
                    try db.execute(sql: "INSERT OR IGNORE INTO resetSeen VALUES (?, ?)", arguments: [env.type, wireId(id)])
                }
                out.received += 1
            }



            let returned = Set(resp.changes.compactMap { env in (try? Self.serverMeta(env.record)).map { "\(env.type)|\(wireId($0.id))" } })
            for rej in out.rejected where !returned.contains("\(rej.type)|\(rej.id)") {
                guard let rec = try Self.load(db, rej.type, rej.id), rec.meta.version == 0,
                      try Self.pending(db, type: rej.type, id: rej.id).isEmpty else { continue }
                try db.execute(sql: "DELETE FROM record WHERE type = ? AND id = ?", arguments: [rej.type, rej.id])
                try db.execute(sql: "DELETE FROM ownWrite WHERE type = ? AND id = ?", arguments: [rej.type, rej.id])
            }
            st.cursor = resp.cursor; st.cursorToken = resp.cursorToken; st.epoch = resp.epoch
            let queueEmpty = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM pendingChange") == 0
            if !resp.more && queueEmpty {
                if st.resetting {

                    try db.execute(sql: """
                        DELETE FROM ownWrite WHERE NOT EXISTS (SELECT 1 FROM resetSeen s WHERE s.type = ownWrite.type AND s.id = ownWrite.id);
                        DELETE FROM record WHERE NOT EXISTS (SELECT 1 FROM resetSeen s WHERE s.type = record.type AND s.id = record.id);
                        DELETE FROM resetSeen;
                        """)
                    st.resetting = false
                }
                out.finished = true
            }
            try Self.saveState(db, st)
            return out
        }
    }


    private func receive(_ db: Database, _ env: SyncRecordEnvelope) throws {
        let meta = try Self.serverMeta(env.record)
        var fields = env.record
        fields["meta"] = nil
        fields = fields.filter { $0.value != .null }
        var rec = StoredRecord(type: env.type, meta: meta, fields: fields)
        let rid = wireId(meta.id)
        for q in try Self.pending(db, type: env.type, id: rid) {
            guard let at = TideDate.parse(q.change.updatedAt) else { continue }
            if q.change.delete == true {
                if at > rec.meta.updatedAt { rec.meta.deleted = true; rec.meta.updatedAt = at; rec.meta.updatedBy = writer }
            } else if let set = q.change.set {
                Self.merge(&rec.fields, set)
                if at > rec.meta.updatedAt {
                    rec.meta.deleted = false; rec.meta.updatedAt = at; rec.meta.updatedBy = writer
                }
            }
        }
        try Self.store(db, rec)

        for row in try Row.fetchAll(db, sql: "SELECT field, value FROM ownWrite WHERE type = ? AND id = ?", arguments: [env.type, rid]) {
            let field: String = row["field"]
            let value = try Codec.value(row["value"] as String)
            let current: JSONValue = field == "_delete" ? .bool(rec.meta.deleted) : (rec.fields[field] ?? .null)
            if !Self.same(current, value) {
                try db.execute(sql: "DELETE FROM ownWrite WHERE type = ? AND id = ? AND field = ?", arguments: [env.type, rid, field])
            }
        }
    }


    private func queueResend(_ db: Database) throws {
        try db.execute(sql: "DELETE FROM pendingChange")
        let all = try Row.fetchAll(db, sql: "SELECT type, fields, meta FROM record ORDER BY type, id").map(Self.decodeRow)
        for rec in all {
            let rid = wireId(rec.id)
            var own: [String: (at: String, value: JSONValue)] = [:]
            for row in try Row.fetchAll(db, sql: "SELECT field, updatedAt, value FROM ownWrite WHERE type = ? AND id = ?",
                                        arguments: [rec.type, rid]) {
                let field: String = row["field"], at: String = row["updatedAt"]
                own[field] = (at, try Codec.value(row["value"] as String))
            }
            if rec.meta.deleted {



                var ownGroups: [String: [String: JSONValue]] = [:]
                for (f, w) in own where f != "_delete" && Self.same(w.value, rec.fields[f] ?? .null) {
                    ownGroups[w.at, default: [:]][f] = w.value
                }
                if rec.type == "slot" { Self.completePlacement(&ownGroups, rec) }
                for (at, set) in ownGroups.sorted(by: { $0.key < $1.key }) where !set.isEmpty {
                    try Self.enqueue(db, SyncChange(changeId: wireId(UUID()), type: rec.type, id: rid, updatedAt: at, set: set))
                }
                let at = own["_delete"]?.at ?? TideDate.format(rec.meta.updatedAt)
                try Self.enqueue(db, SyncChange(changeId: wireId(UUID()), type: rec.type, id: rid, updatedAt: at, delete: true))
                continue
            }
            let lowerBound = TideDate.format(rec.meta.createdAt)
            var groups: [String: [String: JSONValue]] = [:]
            let names = Set(rec.fields.keys).union(own.keys.filter { $0 != "_delete" })
            for f in names {
                let value = rec.fields[f] ?? .null
                let at = own[f].flatMap { Self.same($0.value, value) ? $0.at : nil } ?? lowerBound
                if value == .null && at == lowerBound { continue }      
                groups[at, default: [:]][f] = value
            }
            if rec.type == "slot" {

                let ats = RecordTypes.placement.map { p in groups.first(where: { $0.value[p] != nil })?.key }
                let unitAt = Set(ats).count == 1 ? (ats[0] ?? lowerBound) : lowerBound
                var unit: [String: JSONValue] = [:]
                for p in RecordTypes.placement {
                    unit[p] = rec.fields[p] ?? .null
                    for k in groups.keys { groups[k]?[p] = nil }
                }
                if unit.values.contains(where: { $0 != .null }) { groups[unitAt, default: [:]].merge(unit) { $1 } }
            }
            for (at, set) in groups.sorted(by: { $0.key < $1.key }) where !set.isEmpty {
                try Self.enqueue(db, SyncChange(changeId: wireId(UUID()), type: rec.type, id: rid, updatedAt: at, set: set))
            }
        }
    }





    private static func completePlacement(_ groups: inout [String: [String: JSONValue]], _ rec: StoredRecord) {
        let withPlacement = groups.filter { g in RecordTypes.placement.contains { g.value[$0] != nil } }.map(\.key)
        guard let at = withPlacement.max() else { return }
        for k in withPlacement { for p in RecordTypes.placement { groups[k]?[p] = nil } }
        for p in RecordTypes.placement { groups[at, default: [:]][p] = rec.fields[p] ?? .null }
    }

    private static func checkType(_ type: String) throws {
        guard RecordTypes.all.contains(type) else { throw StoreError.unknownType(type) }
    }


    static let maxDepth = 64


    static func depth(_ v: JSONValue) -> Int {
        var stack: [(JSONValue, Int)] = [(v, 1)], deepest = 0
        while let (x, d) = stack.popLast() {
            deepest = max(deepest, d)
            switch x {
            case .array(let a): stack += a.map { ($0, d + 1) }
            case .object(let o): stack += o.values.map { ($0, d + 1) }
            default: break
            }
        }
        return deepest
    }

    static func isFinite(_ v: JSONValue) -> Bool {
        switch v {
        case .number(let d): return d.isFinite
        case .array(let a): return a.allSatisfy(isFinite)
        case .object(let o): return o.values.allSatisfy(isFinite)
        default: return true
        }
    }


    static func same(_ a: JSONValue, _ b: JSONValue) -> Bool {
        if a == b { return true }
        switch (a, b) {
        case let (.string(x), .string(y)):
            guard let ux = UUID(uuidString: x), let uy = UUID(uuidString: y) else { return false }
            return ux == uy
        case let (.array(x), .array(y)):
            return x.count == y.count && zip(x, y).allSatisfy { same($0, $1) }
        case let (.object(x), .object(y)):
            return x.count == y.count && x.allSatisfy { k, v in y[k].map { same(v, $0) } ?? false }
        default: return false
        }
    }

    private static func merge(_ fields: inout [String: JSONValue], _ set: [String: JSONValue]) {
        for (k, v) in set { fields[k] = v == .null ? nil : v }
    }

    private static func load(_ db: Database, _ type: String, _ rid: String) throws -> StoredRecord? {
        try Row.fetchOne(db, sql: "SELECT type, fields, meta FROM record WHERE type = ? AND id = ?", arguments: [type, rid])
            .map(decodeRow)
    }

    private static func records(_ db: Database, _ type: String, includeDeleted: Bool = false) throws -> [StoredRecord] {
        try Row.fetchAll(db, sql: "SELECT type, fields, meta FROM record WHERE type = ? ORDER BY id", arguments: [type])
            .map(decodeRow)
            .filter { includeDeleted || !$0.meta.deleted }
    }

    private static func decodeRow(_ row: Row) throws -> StoredRecord {
        guard case .object(let fields) = try Codec.value(row["fields"] as String) else { throw StoreError.badData("fields") }
        let meta = try TideJSON.decoder.decode(RecordMeta.self, from: Data((row["meta"] as String).utf8))
        return StoredRecord(type: row["type"], meta: meta, fields: fields)
    }

    private static func store(_ db: Database, _ rec: StoredRecord) throws {
        try db.execute(sql: "INSERT OR REPLACE INTO record VALUES (?, ?, ?, ?)", arguments: [
            rec.type, wireId(rec.id), try Codec.text(.object(rec.fields)),
            String(decoding: try TideJSON.encoder.encode(rec.meta), as: UTF8.self)])
    }

    private static func enqueue(_ db: Database, _ c: SyncChange) throws {
        try db.execute(sql: "INSERT INTO pendingChange (changeId, type, id, updatedAt, fields, isDelete) VALUES (?, ?, ?, ?, ?, ?)",
                       arguments: [c.changeId, c.type, c.id, c.updatedAt, try c.set.map { try Codec.text(.object($0)) },
                                   c.delete == true ? 1 : 0])
    }

    private static func recordOwnWrite(_ db: Database, _ type: String, _ rid: String, _ field: String, _ at: String, _ v: JSONValue) throws {
        try db.execute(sql: "INSERT OR REPLACE INTO ownWrite VALUES (?, ?, ?, ?, ?)", arguments: [type, rid, field, at, try Codec.text(v)])
    }

    private static func pending(_ db: Database, limit: Int?) throws -> [Queued] {
        try Row.fetchAll(db, sql: "SELECT * FROM pendingChange ORDER BY seq" + (limit.map { " LIMIT \($0)" } ?? "")).map(queued)
    }

    private static func pending(_ db: Database, type: String, id: String) throws -> [Queued] {
        try Row.fetchAll(db, sql: "SELECT * FROM pendingChange WHERE type = ? AND id = ? ORDER BY seq", arguments: [type, id]).map(queued)
    }

    private static func queued(_ row: Row) throws -> Queued {
        var set: [String: JSONValue]? = nil
        if let text = row["fields"] as String? {
            guard case .object(let o) = try Codec.value(text) else { throw StoreError.badData("queued fields") }
            set = o
        }
        let isDelete: Int = row["isDelete"]
        return Queued(seq: row["seq"], change: SyncChange(changeId: row["changeId"], type: row["type"], id: row["id"],
                                                          updatedAt: row["updatedAt"], set: set, delete: isDelete == 1 ? true : nil))
    }

    private static func state(_ db: Database) throws -> SyncState {
        var kv: [String: String] = [:]
        for row in try Row.fetchAll(db, sql: "SELECT k, v FROM syncState") { let k: String = row["k"]; kv[k] = row["v"] }
        return SyncState(cursor: Int64(kv["cursor"] ?? "0") ?? 0, cursorToken: kv["cursorToken"], epoch: kv["epoch"],
                         resetting: kv["resetting"] == "1")
    }

    private static func saveState(_ db: Database, _ s: SyncState) throws {
        try db.execute(sql: "DELETE FROM syncState")
        try db.execute(sql: "INSERT INTO syncState VALUES ('cursor', ?), ('resetting', ?)",
                       arguments: [String(s.cursor), s.resetting ? "1" : "0"])
        if let t = s.cursorToken { try db.execute(sql: "INSERT INTO syncState VALUES ('cursorToken', ?)", arguments: [t]) }
        if let e = s.epoch { try db.execute(sql: "INSERT INTO syncState VALUES ('epoch', ?)", arguments: [e]) }
    }

    static func serverMeta(_ record: [String: JSONValue]) throws -> RecordMeta {
        guard case .object(let m)? = record["meta"] else { throw StoreError.badData("record without meta") }
        return try TideJSON.decoder.decode(RecordMeta.self, from: try Codec.data(.object(m)))
    }
}


enum Codec {
    static func data(_ v: JSONValue) throws -> Data { try TideJSON.encoder.encode(v) }
    static func text(_ v: JSONValue) throws -> String { String(decoding: try data(v), as: UTF8.self) }
    static func value(_ text: String) throws -> JSONValue { try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)) }
    static func toValue<T: Encodable>(_ v: T) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: try TideJSON.encoder.encode(v))
    }
}
