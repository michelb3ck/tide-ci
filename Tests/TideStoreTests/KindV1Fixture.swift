import Foundation
import GRDB









enum KindV1Fixture {
    static let kindId = "00000000-0000-4000-8000-00000000002a"
    static let areaId = "00000000-0000-4000-8000-000000000001"



    static let fieldsJSON = """
    {"name":"Vorlesung","defaultAreaId":"00000000-0000-4000-8000-000000000001","needsTick":false,\
    "isRoutine":true,"defaultDurationMin":90,"learned":{"durationMean":95,"durationSpread":20,\
    "bufferBeforeMin":10,"bufferAfterMin":15,"prepMin":0,"maxBlockMin":120},"onTheWayNeed":"none"}
    """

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
            INSERT INTO record VALUES ('kind', '\(kindId)', '\(fieldsJSON)',
              '{"createdAt":"2027-01-10T08:00:00.000Z","deleted":false,"id":"00000000-0000-4000-8000-00000000002A","updatedAt":"2027-01-10T09:00:00.000Z","updatedBy":"device:iphone","version":3}');
            INSERT INTO syncState VALUES ('cursor', '3'), ('cursorToken', 't3'), ('epoch', 'e1'), ('resetting', '0');
            """)
        }
    }
}
