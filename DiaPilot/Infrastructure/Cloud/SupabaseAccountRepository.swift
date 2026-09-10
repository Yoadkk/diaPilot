import Foundation
import AuthenticationServices
import OSLog
import Supabase

final class SupabaseAccountRepository: AccountRepository, Sendable {
    private let client: SupabaseClient
    private let configuration: SupabaseConfiguration
    private let logger = Logger(subsystem: "com.diapilot.app", category: "Account")

    init(configuration: SupabaseConfiguration) {
        self.configuration = configuration
        client = SupabaseClient(
            supabaseURL: configuration.projectURL,
            supabaseKey: configuration.publishableKey,
            options: SupabaseClientOptions(
                auth: .init(
                    redirectToURL: configuration.callbackURL,
                    flowType: .pkce,
                    autoRefreshToken: true,
                    emitLocalSessionAsInitialSession: false
                )
            )
        )
    }

    func restoreSession() async throws -> UserProfile? {
        do {
            return try await resolveProfile(for: client.auth.session.user)
        } catch let error as AuthError where error.errorCode == .sessionNotFound {
            return nil
        } catch {
            throw map(error)
        }
    }

    func authStateChanges() async -> AsyncStream<AccountEvent> {
        let changes = client.auth.authStateChanges
        return AsyncStream { continuation in
            let task = Task {
                for await change in changes {
                    guard !Task.isCancelled else { return }
                    do {
                        switch (change.event, change.session) {
                        case (.signedIn, let session?):
                            continuation.yield(.signedIn(try await self.resolveProfile(for: session.user)))
                        case (.tokenRefreshed, let session?), (.userUpdated, let session?):
                            continuation.yield(.profileUpdated(try await self.resolveProfile(for: session.user)))
                        case (.passwordRecovery, let session?):
                            continuation.yield(.passwordRecovery(try await self.resolveProfile(for: session.user)))
                        case (.signedOut, _), (.userDeleted, _):
                            continuation.yield(.signedOut)
                        case (.initialSession, _), (.mfaChallengeVerified, _), (_, nil):
                            break
                        }
                    } catch {
                        continuation.yield(.profileResolutionFailed)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func signIn(email: String, password: String) async throws -> UserProfile {
        do {
            let session = try await client.auth.signIn(email: email, password: password)
            return try await resolveProfile(for: session.user)
        } catch {
            throw map(error)
        }
    }

    func signInWithApple(
        idToken: String,
        nonce: String,
        displayName: String?
    ) async throws -> UserProfile {
        do {
            let session = try await client.auth.signInWithIdToken(
                credentials: OpenIDConnectCredentials(
                    provider: .apple,
                    idToken: idToken,
                    nonce: nonce
                )
            )
            var user = session.user
            if let displayName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines),
               !displayName.isEmpty,
               let updatedUser = try? await client.auth.update(
                   user: UserAttributes(data: ["display_name": AnyJSON.string(displayName)])
               ) {
                user = updatedUser
            }
            return try await resolveProfile(for: user)
        } catch {
            throw map(error)
        }
    }

    func signInWithGoogle() async throws -> UserProfile {
        do {
            let session = try await client.auth.signInWithOAuth(
                provider: .google,
                redirectTo: configuration.callbackURL
            )
            return try await resolveProfile(for: session.user)
        } catch {
            throw map(error)
        }
    }

    func signUp(
        email: String,
        password: String,
        displayName: String?
    ) async throws -> AccountSignUpResult {
        do {
            let metadata = displayName.map { ["display_name": AnyJSON.string($0)] }
            let response = try await client.auth.signUp(
                email: email,
                password: password,
                data: metadata,
                redirectTo: configuration.callbackURL
            )
            if let session = response.session {
                return .signedIn(try await resolveProfile(for: session.user))
            }
            return .emailVerificationRequired(email: response.user.email ?? email)
        } catch {
            throw map(error)
        }
    }

    func signOut() async throws {
        do {
            try await client.auth.signOut(scope: .local)
        } catch {
            throw map(error)
        }
    }

    func deleteAccount(appleAuthorizationCode: String?) async throws {
        do {
            struct DeletionRequest: Encodable {
                let appleAuthorizationCode: String?
            }
            try await client.functions.invoke(
                "delete-account",
                options: FunctionInvokeOptions(
                    method: .delete,
                    body: DeletionRequest(appleAuthorizationCode: appleAuthorizationCode)
                )
            )
            // The server removes refresh tokens with the Auth user. Clear the
            // local persisted session even if the follow-up sign-out cannot reach it.
            try? await client.auth.signOut(scope: .local)
        } catch {
            throw map(error)
        }
    }

    func requestPasswordReset(email: String) async throws {
        do {
            try await client.auth.resetPasswordForEmail(
                email,
                redirectTo: configuration.passwordResetURL
            )
        } catch {
            throw map(error)
        }
    }

    func updateDisplayName(_ displayName: String) async throws -> UserProfile {
        do {
            let user = try await client.auth.session.user
            let row: ProfileRow = try await client
                .from("profiles")
                .update(ProfileUpdate(displayName: displayName, updatedAt: .now))
                .eq("id", value: user.id)
                .select("id, display_name")
                .single()
                .execute()
                .value
            return profile(from: user, databaseProfile: row)
        } catch {
            throw map(error)
        }
    }

    func updatePassword(_ password: String) async throws {
        do {
            try await client.auth.update(user: UserAttributes(password: password))
        } catch {
            throw map(error)
        }
    }

    func handleIncomingURL(_ url: URL) {
        client.handle(url)
    }

    private func resolveProfile(for user: User) async throws -> UserProfile {
        try await client
            .from("profiles")
            .upsert(
                NewProfile(
                    id: user.id,
                    displayName: user.userMetadata["display_name"]?.stringValue
                ),
                onConflict: "id",
                returning: .minimal,
                ignoreDuplicates: true
            )
            .execute()

        let row: ProfileRow = try await client
            .from("profiles")
            .select("id, display_name")
            .eq("id", value: user.id)
            .single()
            .execute()
            .value
        guard row.id == user.id else {
            throw AccountRepositoryError.unknown
        }
        return profile(from: user, databaseProfile: row)
    }

    private func profile(from user: User, databaseProfile: ProfileRow) -> UserProfile {
        UserProfile(
            id: user.id,
            email: user.email ?? "",
            displayName: databaseProfile.displayName,
            isEmailVerified: user.emailConfirmedAt != nil,
            authenticationProvider: authenticationProvider(from: user)
        )
    }

    private func authenticationProvider(from user: User) -> AccountAuthenticationProvider {
        switch user.appMetadata["provider"]?.stringValue?.lowercased() {
        case "apple": .apple
        case "google": .google
        case "email": .email
        case .some: .other
        case .none: .email
        }
    }

    private func map(_ error: any Error) -> AccountRepositoryError {
        let mapped: AccountRepositoryError
        if let webAuthenticationError = error as? ASWebAuthenticationSessionError,
           webAuthenticationError.code == .canceledLogin {
            mapped = .cancelled
        } else if let authError = error as? AuthError {
            mapped = switch authError.errorCode {
            case .invalidCredentials: .invalidCredentials
            case .emailNotConfirmed: .emailNotConfirmed
            case .weakPassword: .weakPassword
            case .userAlreadyExists: .accountExists
            case .overRequestRateLimit, .overEmailSendRateLimit: .rateLimited
            case .requestTimeout: .timeout
            case .sessionNotFound, .invalidJWT: .sessionExpired
            case .providerDisabled, .oauthProviderNotSupported, .badOAuthCallback, .badOAuthState:
                .providerUnavailable
            default:
                if case let .api(_, _, _, response) = authError, response.statusCode >= 500 {
                    .serverFailure
                } else {
                    .unknown
                }
            }
        } else if let urlError = error as? URLError {
            mapped = switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost:
                .offline
            case .timedOut: .timeout
            default: .unknown
            }
        } else {
            mapped = .unknown
        }

        logger.error("Account request failed with category: \(String(describing: mapped), privacy: .public)")
        return mapped
    }
}

private struct ProfileRow: Decodable, Sendable {
    let id: UUID
    let displayName: String?

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
    }
}

private struct NewProfile: Encodable, Sendable {
    let id: UUID
    let displayName: String?

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
    }
}

private struct ProfileUpdate: Encodable, Sendable {
    let displayName: String
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case updatedAt = "updated_at"
    }
}
