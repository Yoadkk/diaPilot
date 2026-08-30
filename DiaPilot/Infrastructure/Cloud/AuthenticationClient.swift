import Foundation

struct AuthenticatedUser: Equatable, Sendable {
    let id: UUID
    let email: String?
}

protocol AuthenticationClient: Sendable {
    func currentUser() async throws -> AuthenticatedUser?
    func signOut() async throws
}
