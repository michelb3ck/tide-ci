import Foundation
import TideCore

public struct SyncReport: Hashable, Sendable {

    public var sent = 0

    public var received = 0
    public var rejected: [Rejection] = []

    public var didReset = false
    public var requests = 0
}




public actor SyncEngine {
    public static let batchLimit = 1000


    public static let maxRequests = 1000
    let store: LocalStore
    let transport: SyncTransport

    public init(store: LocalStore, transport: SyncTransport) { self.store = store; self.transport = transport }

    @discardableResult
    public func sync() async throws -> SyncReport {
        var report = SyncReport()
        var resets = 0
        while true {
            if report.requests >= Self.maxRequests { throw StoreError.syncStuck }
            let (request, sent) = try store.nextRequest(limit: Self.batchLimit)
            let response = try await transport.send(request)
            report.requests += 1
            let a = try store.apply(response, sent: sent)
            report.sent += a.removed
            report.received += a.received
            report.rejected += a.rejected
            if a.reset {
                report.didReset = true
                resets += 1
                if resets > 3 { throw StoreError.syncStuck }        
                continue
            }
            if a.finished { return report }
            if !response.more && !sent.isEmpty && a.removed == 0 { throw StoreError.syncStuck }
        }
    }
}
