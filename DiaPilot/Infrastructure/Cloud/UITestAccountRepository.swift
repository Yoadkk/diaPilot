#if DEBUG
import Foundation

final class UITestAccountRepository: AccountRepository, @unchecked Sendable {
    private let defaults: UserDefaults
    private let profileKey = "DiaPilotUITestAccountProfile"

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        defaults = .standard
        if arguments.contains("-reset-ui-test-auth-session") {
            defaults.removeObject(forKey: profileKey)
        }
    }

    func restoreSession() async throws -> UserProfile? {
        loadProfile()
    }

    func authStateChanges() async -> AsyncStream<AccountEvent> {
        AsyncStream { $0.finish() }
    }

    func signIn(email: String, password: String) async throws -> UserProfile {
        guard password == "DiaPilot1" else { throw AccountRepositoryError.invalidCredentials }
        let profile = loadProfile() ?? UserProfile(
            id: UUID(),
            email: email,
            displayName: nil,
            isEmailVerified: true
        )
        save(profile)
        return profile
    }

    func signUp(
        email: String,
        password: String,
        displayName: String?
    ) async throws -> AccountSignUpResult {
        let profile = UserProfile(
            id: UUID(),
            email: email,
            displayName: displayName,
            isEmailVerified: true
        )
        save(profile)
        return .signedIn(profile)
    }

    func signOut() async throws {
        defaults.removeObject(forKey: profileKey)
    }

    func requestPasswordReset(email: String) async throws { }

    func updateDisplayName(_ displayName: String) async throws -> UserProfile {
        guard var profile = loadProfile() else { throw AccountRepositoryError.sessionExpired }
        profile.displayName = displayName
        save(profile)
        return profile
    }

    func updatePassword(_ password: String) async throws { }

    func handleIncomingURL(_ url: URL) { }

    private func loadProfile() -> UserProfile? {
        guard
            let dictionary = defaults.dictionary(forKey: profileKey),
            let idValue = dictionary["id"] as? String,
            let id = UUID(uuidString: idValue),
            let email = dictionary["email"] as? String
        else {
            return nil
        }
        return UserProfile(
            id: id,
            email: email,
            displayName: dictionary["displayName"] as? String,
            isEmailVerified: true
        )
    }

    private func save(_ profile: UserProfile) {
        var dictionary: [String: String] = [
            "id": profile.id.uuidString,
            "email": profile.email
        ]
        dictionary["displayName"] = profile.displayName
        defaults.set(dictionary, forKey: profileKey)
    }
}
#endif
