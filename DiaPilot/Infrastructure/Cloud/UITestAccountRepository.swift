#if DEBUG
import Foundation

final class UITestAccountRepository: AccountRepository, @unchecked Sendable {
    private let defaults: UserDefaults
    private let profileKey = "DiaPilotUITestAccountProfile"
    private let arguments: [String]

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        self.arguments = arguments
        defaults = .standard
        if arguments.contains("-reset-ui-test-auth-session") {
            defaults.removeObject(forKey: profileKey)
        } else if arguments.contains("-ui-test-signed-in"), loadProfile() == nil {
            save(Self.defaultProfile)
        }
    }

    func restoreSession() async throws -> UserProfile? {
        if arguments.contains("-ui-test-auth-resolution-delay") {
            try? await Task.sleep(for: .seconds(1))
        }
        return loadProfile()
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

    func signInWithApple(idToken: String, nonce: String) async throws -> UserProfile {
        let profile = Self.defaultProfile
        save(profile)
        return profile
    }

    func signInWithGoogle() async throws -> UserProfile {
        let profile = Self.defaultProfile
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

    private static let defaultProfile = UserProfile(
        id: UUID(uuidString: "A11CE000-0000-0000-0000-000000000001")!,
        email: "pilot@example.com",
        displayName: "Pilot Person",
        isEmailVerified: true
    )
}
#endif
