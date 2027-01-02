import Foundation
import GRDB




enum V1Fixture {
    static let changeId = "11111111-1111-4111-8111-111111111111"

    static func write(to path: String) throws {
        let q = try DatabaseQueue(path: path)
        try q.write { db in
            try db.execute(sql: """
            CREATE TABLE grdb_migrations (identifier TEXT NOT NULL PRIMARY KEY);
            INSERT INTO grdb_migrations VALUES ('v1');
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
            INSERT INTO record VALUES ('task', '00000000-0000-4000-8000-00000000000a', '{"title":"From v1"}',
              '{"createdAt":"2027-01-10T08:00:00.000Z","deleted":false,"id":"00000000-0000-4000-8000-00000000000A","updatedAt":"2027-01-10T09:00:00.000Z","updatedBy":"device:iphone","version":7}');
            INSERT INTO pendingChange (changeId, type, id, updatedAt, fields, isDelete) VALUES
              ('\(changeId)', 'task', '00000000-0000-4000-8000-00000000000a', '2027-01-10T09:00:00.000Z', '{"title":"From v1"}', 0);
            INSERT INTO ownWrite VALUES ('task', '00000000-0000-4000-8000-00000000000a', 'title', '2027-01-10T09:00:00.000Z', '"From v1"');
            INSERT INTO syncState VALUES ('cursor', '7'), ('cursorToken', 't7'), ('epoch', 'e1'), ('resetting', '0');
            """)
        }
    }

    static func markFutureMigration(_ path: String) throws {
        try DatabaseQueue(path: path).write { try $0.execute(sql: "INSERT INTO grdb_migrations VALUES ('v999-future')") }
    }

    static func unmarkFutureMigration(_ path: String) throws {
        try DatabaseQueue(path: path).write { try $0.execute(sql: "DELETE FROM grdb_migrations WHERE identifier = 'v999-future'") }
    }
}
