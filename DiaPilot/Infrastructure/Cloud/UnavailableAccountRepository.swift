import Foundation

struct UnavailableAccountRepository: AccountRepository {
    func restoreSession() async throws -> UserProfile? { nil }

    func authStateChanges() async -> AsyncStream<AccountEvent> {
        AsyncStream { $0.finish() }
    }

    func signIn(email: String, password: String) async throws -> UserProfile {
        throw AccountRepositoryError.configurationMissing
    }

    func signInWithApple(idToken: String, nonce: String, displayName: String?) async throws -> UserProfile {
        throw AccountRepositoryError.configurationMissing
    }

    func signInWithGoogle() async throws -> UserProfile {
        throw AccountRepositoryError.configurationMissing
    }

    func signUp(
        email: String,
        password: String,
        displayName: String?
    ) async throws -> AccountSignUpResult {
        throw AccountRepositoryError.configurationMissing
    }

    func signOut() async throws {
        throw AccountRepositoryError.configurationMissing
    }

    func deleteAccount(appleAuthorizationCode: String?) async throws {
        throw AccountRepositoryError.configurationMissing
    }

    func requestPasswordReset(email: String) async throws {
        throw AccountRepositoryError.configurationMissing
    }

    func updateDisplayName(_ displayName: String) async throws -> UserProfile {
        throw AccountRepositoryError.configurationMissing
    }

    func updatePassword(_ password: String) async throws {
        throw AccountRepositoryError.configurationMissing
    }

    func handleIncomingURL(_ url: URL) { }
}
