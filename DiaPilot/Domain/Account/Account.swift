import Foundation

enum AccountAuthenticationProvider: String, Equatable, Sendable {
    case email
    case apple
    case google
    /// A private profile that exists only on this device and never contacts a server.
    case device
    case other
}

struct UserProfile: Equatable, Sendable {
    let id: UUID
    let email: String
    var displayName: String?
    let isEmailVerified: Bool
    let authenticationProvider: AccountAuthenticationProvider

    init(
        id: UUID,
        email: String,
        displayName: String?,
        isEmailVerified: Bool,
        authenticationProvider: AccountAuthenticationProvider = .email
    ) {
        self.id = id
        self.email = email
        self.displayName = displayName
        self.isEmailVerified = isEmailVerified
        self.authenticationProvider = authenticationProvider
    }

    var isDeviceOnly: Bool { authenticationProvider == .device }

    var preferredName: String {
        displayName?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? email.split(separator: "@").first.map(String.init)
            ?? "diaPilot user"
    }
}

enum AuthenticationState: Equatable, Sendable {
    case resolving
    case signedOut
    case signedIn(UserProfile)
    case error
}

enum AccountSignUpResult: Equatable, Sendable {
    case signedIn(UserProfile)
    case emailVerificationRequired(email: String)
}

enum AccountEvent: Equatable, Sendable {
    case signedIn(UserProfile)
    case signedOut
    case sessionExpired
    case profileUpdated(UserProfile)
    case passwordRecovery(UserProfile)
    case profileResolutionFailed
}

enum AccountRepositoryError: Error, Equatable, Sendable {
    case cancelled
    case configurationMissing
    case providerUnavailable
    case invalidCredentials
    case emailNotConfirmed
    case weakPassword
    case accountExists
    case offline
    case timeout
    case rateLimited
    case sessionExpired
    case serverFailure
    case unknown
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
