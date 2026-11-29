import Foundation

protocol AccountRepository: Sendable {
    func restoreSession() async throws -> UserProfile?
    func authStateChanges() async -> AsyncStream<AccountEvent>
    func signIn(email: String, password: String) async throws -> UserProfile
    func signInWithApple(idToken: String, nonce: String, displayName: String?) async throws -> UserProfile
    func signInWithGoogle() async throws -> UserProfile
    func signUp(
        email: String,
        password: String,
        displayName: String?
    ) async throws -> AccountSignUpResult
    func signOut() async throws
    func deleteAccount(appleAuthorizationCode: String?) async throws
    func requestPasswordReset(email: String) async throws
    func updateDisplayName(_ displayName: String) async throws -> UserProfile
    func updatePassword(_ password: String) async throws
    func handleIncomingURL(_ url: URL)
}
