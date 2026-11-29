import Foundation

/// An account adapter used when no Supabase configuration is present in the build.
///
/// It keeps a private profile identifier on this device so medication data can be
/// partitioned exactly like a cloud account, without any network access. Signing out
/// keeps the identifier so the same history returns on the next "Continue on This Device";
/// deleting the profile discards the identifier so a new, empty profile is created next time.
struct DeviceAccountRepository: AccountRepository {
    private let suiteName: String?
    private let keyPrefix: String

    init(suiteName: String? = nil, keyPrefix: String = "diaPilot.deviceAccount.") {
        self.suiteName = suiteName
        self.keyPrefix = keyPrefix
    }

    var supportsCloudAccounts: Bool { false }
    var supportsDeviceOnlyAccount: Bool { true }

    func restoreSession() async throws -> UserProfile? {
        guard defaults.bool(forKey: signedInKey) else { return nil }
        return storedProfile()
    }

    func authStateChanges() async -> AsyncStream<AccountEvent> {
        AsyncStream { $0.finish() }
    }

    func continueOnThisDevice() async throws -> UserProfile {
        let profile = storedProfile() ?? createProfile()
        defaults.set(true, forKey: signedInKey)
        return profile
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
        defaults.set(false, forKey: signedInKey)
    }

    func deleteAccount(appleAuthorizationCode: String?) async throws {
        defaults.removeObject(forKey: identifierKey)
        defaults.removeObject(forKey: displayNameKey)
        defaults.set(false, forKey: signedInKey)
    }

    func requestPasswordReset(email: String) async throws {
        throw AccountRepositoryError.configurationMissing
    }

    func updateDisplayName(_ displayName: String) async throws -> UserProfile {
        guard storedProfile() != nil else { throw AccountRepositoryError.sessionExpired }
        defaults.set(displayName, forKey: displayNameKey)
        guard let updated = storedProfile() else { throw AccountRepositoryError.sessionExpired }
        return updated
    }

    func updatePassword(_ password: String) async throws {
        throw AccountRepositoryError.configurationMissing
    }

    func handleIncomingURL(_ url: URL) { }

    // MARK: - Storage

    private var defaults: UserDefaults {
        suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    private var identifierKey: String { keyPrefix + "id" }
    private var displayNameKey: String { keyPrefix + "displayName" }
    private var signedInKey: String { keyPrefix + "isSignedIn" }

    private func storedProfile() -> UserProfile? {
        guard
            let rawID = defaults.string(forKey: identifierKey),
            let id = UUID(uuidString: rawID)
        else { return nil }
        return UserProfile(
            id: id,
            email: "",
            displayName: defaults.string(forKey: displayNameKey),
            isEmailVerified: false,
            authenticationProvider: .device
        )
    }

    private func createProfile() -> UserProfile {
        let id = UUID()
        defaults.set(id.uuidString, forKey: identifierKey)
        defaults.removeObject(forKey: displayNameKey)
        return UserProfile(
            id: id,
            email: "",
            displayName: nil,
            isEmailVerified: false,
            authenticationProvider: .device
        )
    }
}
