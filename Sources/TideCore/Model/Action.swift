import Foundation


public enum ActionOp: String, Codable, CaseIterable, Hashable, Sendable {
    case create_task, create_event, move, update, complete, delete, add_note, set_rule
}




public enum ActionTarget: Codable, Hashable, Sendable {
    case record(UUID)
    case event(ekEventId: String, occurrenceStart: Date?)

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer(); let s = try c.decode(String.self)
        if s.hasPrefix("event:") {
            var id = String(s.dropFirst(6)); var occ: Date? = nil
            if let at = id.lastIndex(of: "@"), let d = TideDate.parse(String(id[id.index(after: at)...])) {
                occ = d; id = String(id[..<at])
            }
            guard !id.isEmpty else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "empty event id") }
            self = .event(ekEventId: id, occurrenceStart: occ)
        } else if let u = UUID(uuidString: s) { self = .record(u) }
        else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "target is neither UUID nor event:<id>: \(s)") }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .record(let u): try c.encode(u.uuidString)
        case let .event(id, occ):
            guard !id.isEmpty else { throw EncodingError.invalidValue(id, .init(codingPath: encoder.codingPath, debugDescription: "empty event id")) }
            try c.encode("event:\(id)" + (occ.map { "@" + TideDate.format($0) } ?? ""))
        }
    }
}

public struct Action: Codable, Hashable, Sendable {
    public var op: ActionOp
    public var target: ActionTarget?

    public var data: [String: JSONValue]
    public var reason: String
    public var explicitFromNutzer: Bool

    public init(op: ActionOp, target: ActionTarget?, data: [String: JSONValue], reason: String, explicitFromNutzer: Bool) {
        self.op = op; self.target = target; self.data = data; self.reason = reason; self.explicitFromNutzer = explicitFromNutzer
    }

    enum CodingKeys: String, CodingKey { case op, target, data, reason, explicitFromNutzer }


    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(op, forKey: .op)
        try c.encode(target, forKey: .target)
        try c.encode(data, forKey: .data)
        try c.encode(reason, forKey: .reason)
        try c.encode(explicitFromNutzer, forKey: .explicitFromNutzer)
    }
}

public enum ProposalStatus: String, Codable, CaseIterable, Hashable, Sendable { case open, accepted, declined, expired }
public enum ProposalAuthor: String, Codable, CaseIterable, Hashable, Sendable { case app, claude }

public struct Proposal: Codable, Hashable, Sendable {
    public var meta: RecordMeta
    public var createdBy: ProposalAuthor
    public var actions: [Action]
    public var reason: String
    public var moveKind: MoveKind?
    public var status: ProposalStatus
    public init(meta: RecordMeta, createdBy: ProposalAuthor, actions: [Action], reason: String, moveKind: MoveKind?, status: ProposalStatus) {
        self.meta = meta; self.createdBy = createdBy; self.actions = actions; self.reason = reason
        self.moveKind = moveKind; self.status = status
    }
}
