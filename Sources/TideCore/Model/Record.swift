import Foundation


public enum Writer: Codable, Hashable, Sendable {
    case device(String)
    case claude
    case server

    public init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        switch s {
        case "claude": self = .claude
        case "server": self = .server
        default:
            guard s.hasPrefix("device:"), s.count > 7 else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "unknown writer \(s)"))
            }
            self = .device(String(s.dropFirst(7)))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .device(let id):
            guard !id.isEmpty else {
                throw EncodingError.invalidValue(id, .init(codingPath: encoder.codingPath, debugDescription: "empty device id"))
            }
            try c.encode("device:\(id)")
        case .claude: try c.encode("claude")
        case .server: try c.encode("server")
        }
    }
}


public struct RecordMeta: Codable, Hashable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var updatedBy: Writer

    public var version: Int64

    public var deleted: Bool

    public init(id: UUID, createdAt: Date, updatedAt: Date, updatedBy: Writer, version: Int64, deleted: Bool) {
        self.id = id; self.createdAt = createdAt; self.updatedAt = updatedAt
        self.updatedBy = updatedBy; self.version = version; self.deleted = deleted
    }
}
