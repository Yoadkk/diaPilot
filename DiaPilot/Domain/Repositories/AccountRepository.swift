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

    /// Whether cloud sign-in methods (Apple, Google, email/password) can be offered.
    var supportsCloudAccounts: Bool { get }
    /// Whether the user can start a private, device-only profile without a cloud account.
    var supportsDeviceOnlyAccount: Bool { get }
    /// Starts (or resumes) the device-only profile on this device.
    func continueOnThisDevice() async throws -> UserProfile
}

extension AccountRepository {
    var supportsCloudAccounts: Bool { true }
    var supportsDeviceOnlyAccount: Bool { false }

    func continueOnThisDevice() async throws -> UserProfile {
        throw AccountRepositoryError.providerUnavailable
    }
}
