import Foundation

enum SyncReason: Sendable {
    case signIn
    case appBecameActive
    case manualRefresh
    case localMutation
}

protocol Synchronizing: Sendable {
    func synchronize(ownerID: UUID, reason: SyncReason) async throws
}
