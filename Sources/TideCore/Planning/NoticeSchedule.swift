import Foundation


public struct NoticeRequest: Hashable, Sendable {

    public var id: String
    public var fireAt: Date
    public var notices: [Notice]


    public var needsActions: Bool

    public init(id: String, fireAt: Date, notices: [Notice], needsActions: Bool) {
        self.id = id
        self.fireAt = fireAt
        self.notices = notices
        self.needsActions = needsActions
    }
}


public struct NoticeDiff: Hashable, Sendable {
    public var toCancel: [String]
    public var toSchedule: [NoticeRequest]
    public var unchanged: [String]

    public init(toCancel: [String], toSchedule: [NoticeRequest], unchanged: [String]) {
        self.toCancel = toCancel
        self.toSchedule = toSchedule
        self.unchanged = unchanged
    }
}

public enum NoticeSchedule {
    private static let idPrefix = "tyde.notice."
    private static let fnvOffsetBasis: UInt64 = 14_695_981_039_346_656_037
    private static let fnvPrime: UInt64 = 1_099_511_628_211


    public static func requests(for bundles: [NoticeBundle]) -> [NoticeRequest] {
        bundles.map { bundle in
            NoticeRequest(
                id: identifier(for: bundle),
                fireAt: bundle.fireAt,
                notices: bundle.notices,
                needsActions: bundle.notices.contains { !$0.actions.isEmpty }
            )
        }
    }



    public static func reconcile(planned: [NoticeBundle], pending: [String]) -> NoticeDiff {
        let plannedRequests = requests(for: planned)
        let pendingSet = Set(pending)
        let plannedIds = Set(plannedRequests.map(\.id))

        var toSchedule: [NoticeRequest] = []
        var unchanged: [String] = []
        var seenUnchanged: Set<String> = []
        for request in plannedRequests {
            if pendingSet.contains(request.id) {
                if seenUnchanged.insert(request.id).inserted {
                    unchanged.append(request.id)
                }
            } else {
                toSchedule.append(request)
            }
        }

        let toCancel = pendingSet.subtracting(plannedIds).sorted()
        return NoticeDiff(toCancel: toCancel, toSchedule: toSchedule, unchanged: unchanged)
    }




    private static func field(_ text: String) -> String { "\(text.utf8.count):\(text)" }





    private static func identifier(for bundle: NoticeBundle) -> String {
        var canonical = "\(Int(bundle.fireAt.timeIntervalSince1970.rounded()))\n"
        for notice in bundle.notices {
            let area = notice.areaId?.uuidString ?? "-"
            let actions = notice.actions.map(\.rawValue).joined(separator: ",")
            let reminder = notice.isReminder ? "r" : "-"
            let at = Int(notice.fireAt.timeIntervalSince1970.rounded())
            canonical += "\(at)\t\(field(notice.subject.sortKey))\t\(field(notice.title))"
            canonical += "\t\(area)\t\(actions)\t\(reminder)\n"
        }

        var hash = fnvOffsetBasis
        for byte in canonical.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* fnvPrime
        }

        let hex = String(hash, radix: 16, uppercase: false)
        let padded = String(repeating: "0", count: max(0, 16 - hex.count)) + hex
        return idPrefix + padded
    }
}
