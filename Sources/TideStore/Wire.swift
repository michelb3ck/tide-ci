import Foundation
import TideCore




public enum RecordTypes {
    public static let all: Set<String> = [
        "area", "kind", "task", "slot", "repeatRule", "rule", "autonomyCounter", "proposal",
        "logEntry", "timeEntry", "eventMeta", "travel", "goal", "list", "listItem", "careContact",
        "checklist", "noteRef",
    ]

    public static let appendOnly: Set<String> = ["logEntry", "timeEntry"]

    public static let placement = ["start", "end", "movedBy"]
}


public struct SyncChange: Codable, Hashable, Sendable {
    public var changeId: String
    public var type: String
    public var id: String
    public var updatedAt: String
    public var set: [String: JSONValue]?
    public var delete: Bool?

    public init(changeId: String, type: String, id: String, updatedAt: String,
                set: [String: JSONValue]? = nil, delete: Bool? = nil) {
        self.changeId = changeId; self.type = type; self.id = id; self.updatedAt = updatedAt
        self.set = set; self.delete = delete
    }
}

public struct SyncRequest: Codable, Hashable, Sendable {
    public var cursor: Int64
    public var cursorToken: String?
    public var epoch: String?
    public var changes: [SyncChange]

    public init(cursor: Int64, cursorToken: String?, epoch: String?, changes: [SyncChange]) {
        self.cursor = cursor; self.cursorToken = cursorToken; self.epoch = epoch; self.changes = changes
    }
}

public struct SyncResult: Codable, Hashable, Sendable {
    public var changeId: String?
    public var status: String        
    public var reason: String?

    public init(changeId: String?, status: String, reason: String? = nil) {
        self.changeId = changeId; self.status = status; self.reason = reason
    }
}

public struct SyncRecordEnvelope: Codable, Hashable, Sendable {
    public var type: String

    public var record: [String: JSONValue]

    public init(type: String, record: [String: JSONValue]) { self.type = type; self.record = record }
}

public struct SyncResponse: Codable, Hashable, Sendable {
    public var changes: [SyncRecordEnvelope]
    public var cursor: Int64
    public var cursorToken: String?
    public var epoch: String
    public var reset: Bool
    public var more: Bool
    public var results: [SyncResult]

    public init(changes: [SyncRecordEnvelope], cursor: Int64, cursorToken: String?, epoch: String,
                reset: Bool, more: Bool, results: [SyncResult]) {
        self.changes = changes; self.cursor = cursor; self.cursorToken = cursorToken; self.epoch = epoch
        self.reset = reset; self.more = more; self.results = results
    }
}


public protocol SyncTransport: Sendable {
    func send(_ request: SyncRequest) async throws -> SyncResponse
}


public func wireId(_ id: UUID) -> String { id.uuidString.lowercased() }
