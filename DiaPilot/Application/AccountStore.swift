import Foundation
import Observation

@MainActor
protocol AuthenticatedUserDataSession: AnyObject {
    func activate(userID: UUID) async throws
    func deactivate()
    func deleteLocalData(userID: UUID) async throws
}

struct AccountNotice: Identifiable, Equatable, Sendable {
    let id = UUID()
    let title: String
    let message: String
}

@MainActor
@Observable
final class AccountStore {
    private let repository: any AccountRepository
    private let userDataSession: (any AuthenticatedUserDataSession)?

    private(set) var state: AuthenticationState = .resolving
    private(set) var isSubmitting = false
    var notice: AccountNotice?
    var isPasswordRecoveryPresented = false

    @ObservationIgnored private var eventTask: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var isExplicitlySigningOut = false

    init(
        repository: any AccountRepository,
        userDataSession: (any AuthenticatedUserDataSession)? = nil
    ) {
        self.repository = repository
        self.userDataSession = userDataSession
    }

    deinit {
        eventTask?.cancel()
    }

    /// Cloud sign-in methods are offered only when the account service is configured.
    var supportsCloudAccounts: Bool { repository.supportsCloudAccounts }

    /// A private profile that keeps all data on this device can be started.
    var supportsDeviceOnlyAccount: Bool { repository.supportsDeviceOnlyAccount }

    @discardableResult
    func continueOnThisDevice() async -> Bool {
        guard beginSubmission() else { return false }
        defer { isSubmitting = false }

        do {
            try await establishAuthenticatedSession(try await repository.continueOnThisDevice())
            notice = nil
            return true
        } catch {
            present(error)
            return false
        }
    }

    func start() async {
        guard !hasStarted else { return }
        hasStarted = true

        // Fail closed while the persisted Supabase session is being resolved.
        // A successful restoration immediately republishes this user's snapshot.
        userDataSession?.deactivate()

        let events = await repository.authStateChanges()
        eventTask = Task { [weak self] in
            for await event in events {
                guard !Task.isCancelled else { return }
                await self?.apply(event)
            }
        }

        do {
            if let profile = try await repository.restoreSession() {
                try await establishAuthenticatedSession(profile)
            } else {
                userDataSession?.deactivate()
                state = .signedOut
            }
        } catch {
            userDataSession?.deactivate()
            state = error is AccountRepositoryError ? .signedOut : .error
            if AccountErrorPresentation.map(error) != .configurationMissing {
                present(error)
            }
        }
    }

    @discardableResult
    func signIn(email: String, password: String) async -> Bool {
        guard beginSubmission() else { return false }
        defer { isSubmitting = false }

        do {
            let normalizedEmail = try AccountInputValidator.normalizedEmail(email)
            try AccountInputValidator.validateSignInPassword(password)
            let profile = try await repository.signIn(email: normalizedEmail, password: password)
            try await establishAuthenticatedSession(profile)
            notice = nil
            return true
        } catch {
            present(error)
            return false
        }
    }

    @discardableResult
    func signInWithApple(idToken: String, nonce: String, displayName: String?) async -> Bool {
        await performSocialSignIn {
            try await repository.signInWithApple(
                idToken: idToken,
                nonce: nonce,
                displayName: displayName
            )
        }
    }

    @discardableResult
    func signInWithGoogle() async -> Bool {
        await performSocialSignIn {
            try await repository.signInWithGoogle()
        }
    }

    func reportAuthenticationFailure() {
        present(AccountRepositoryError.unknown)
    }

    @discardableResult
    func signUp(
        email: String,
        password: String,
        confirmation: String,
        displayName: String?
    ) async -> Bool {
        guard beginSubmission() else { return false }
        defer { isSubmitting = false }

        do {
            let normalizedEmail = try AccountInputValidator.normalizedEmail(email)
            try AccountInputValidator.validateNewPassword(password, confirmation: confirmation)
            let normalizedName = try displayName.flatMap { value -> String? in
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : try AccountInputValidator.normalizedDisplayName(trimmed)
            }
            switch try await repository.signUp(
                email: normalizedEmail,
                password: password,
                displayName: normalizedName
            ) {
            case let .signedIn(profile):
                try await establishAuthenticatedSession(profile)
            case let .emailVerificationRequired(email):
                userDataSession?.deactivate()
                state = .signedOut
                notice = AccountNotice(
                    title: "Check your email",
                    message: "We sent a verification link to \(email). Open it to finish creating your account."
                )
            }
            return true
        } catch {
            present(error)
            return false
        }
    }

    @discardableResult
    func requestPasswordReset(email: String) async -> Bool {
        guard beginSubmission() else { return false }
        defer { isSubmitting = false }

        do {
            let normalizedEmail = try AccountInputValidator.normalizedEmail(email)
            try await repository.requestPasswordReset(email: normalizedEmail)
            notice = AccountNotice(
                title: "Check your email",
                message: "If an account exists for that address, you’ll receive a password reset link."
            )
            return true
        } catch {
            present(error)
            return false
        }
    }

    @discardableResult
    func updateDisplayName(_ displayName: String) async -> Bool {
        guard beginSubmission() else { return false }
        defer { isSubmitting = false }

        do {
            let normalized = try AccountInputValidator.normalizedDisplayName(displayName)
            state = .signedIn(try await repository.updateDisplayName(normalized))
            return true
        } catch {
            present(error)
            return false
        }
    }

    @discardableResult
    func updateRecoveredPassword(_ password: String, confirmation: String) async -> Bool {
        guard beginSubmission() else { return false }
        defer { isSubmitting = false }

        do {
            try AccountInputValidator.validateNewPassword(password, confirmation: confirmation)
            try await repository.updatePassword(password)
            isPasswordRecoveryPresented = false
            notice = AccountNotice(
                title: "Password updated",
                message: "Your new password is ready to use."
            )
            return true
        } catch {
            present(error)
            return false
        }
    }

    @discardableResult
    func signOut() async -> Bool {
        guard beginSubmission() else { return false }
        isExplicitlySigningOut = true
        userDataSession?.deactivate()
        state = .signedOut
        defer {
            isExplicitlySigningOut = false
            isSubmitting = false
        }

        do {
            try await repository.signOut()
            return true
        } catch {
            present(error)
            return false
        }
    }

    @discardableResult
    func deleteAccount(appleAuthorizationCode: String? = nil) async -> Bool {
        guard case let .signedIn(profile) = state, beginSubmission() else { return false }
        defer { isSubmitting = false }

        do {
            try await repository.deleteAccount(appleAuthorizationCode: appleAuthorizationCode)
        } catch {
            present(error)
            return false
        }

        do {
            try await userDataSession?.deleteLocalData(userID: profile.id)
            userDataSession?.deactivate()
            state = .signedOut
            notice = nil
            return true
        } catch {
            // The cloud identity is already gone. Fail closed even if device cleanup
            // encounters a storage error so protected data cannot remain visible.
            userDataSession?.deactivate()
            state = .signedOut
            notice = AccountNotice(
                title: String(localized: "Account deleted", locale: AppPreferences.localizationLocale),
                message: String(
                    localized: "Your account was deleted, but some data could not be removed from this device. Delete and reinstall diaPilot before another person uses this device.",
                    locale: AppPreferences.localizationLocale
                )
            )
            return false
        }
    }

    func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "diapilot" else { return }
        repository.handleIncomingURL(url)
    }

    func dismissNotice() {
        notice = nil
    }

    func retrySessionPreparation() async {
        guard beginSubmission() else { return }
        state = .resolving
        defer { isSubmitting = false }

        do {
            if let profile = try await repository.restoreSession() {
                try await establishAuthenticatedSession(profile)
            } else {
                userDataSession?.deactivate()
                state = .signedOut
            }
        } catch {
            userDataSession?.deactivate()
            state = error is AccountRepositoryError ? .signedOut : .error
            present(error)
        }
    }

    private func beginSubmission() -> Bool {
        guard !isSubmitting else { return false }
        isSubmitting = true
        notice = nil
        return true
    }

    private func performSocialSignIn(
        _ operation: () async throws -> UserProfile
    ) async -> Bool {
        guard beginSubmission() else { return false }
        defer { isSubmitting = false }

        do {
            try await establishAuthenticatedSession(try await operation())
            notice = nil
            return true
        } catch AccountRepositoryError.cancelled {
            notice = nil
            return false
        } catch {
            present(error)
            return false
        }
    }

    private func apply(_ event: AccountEvent) async {
        switch event {
        case let .signedIn(profile):
            do {
                try await establishAuthenticatedSession(profile)
            } catch {
                present(error)
            }
        case let .profileUpdated(profile):
            if case let .signedIn(currentProfile) = state, currentProfile.id == profile.id {
                state = .signedIn(profile)
            } else {
                do {
                    try await establishAuthenticatedSession(profile)
                } catch {
                    present(error)
                }
            }
        case .signedOut:
            let wasSignedIn = if case .signedIn = state { true } else { false }
            userDataSession?.deactivate()
            state = .signedOut
            if wasSignedIn && !isExplicitlySigningOut {
                present(AccountRepositoryError.sessionExpired)
            }
        case .sessionExpired:
            userDataSession?.deactivate()
            state = .signedOut
            if !isExplicitlySigningOut { present(AccountRepositoryError.sessionExpired) }
        case let .passwordRecovery(profile):
            do {
                try await establishAuthenticatedSession(profile)
                isPasswordRecoveryPresented = true
            } catch {
                present(error)
            }
        case .profileResolutionFailed:
            userDataSession?.deactivate()
            state = .error
            present(AccountRepositoryError.serverFailure)
        }
    }

    private func establishAuthenticatedSession(_ profile: UserProfile) async throws {
        state = .resolving
        do {
            try await userDataSession?.activate(userID: profile.id)
            state = .signedIn(profile)
        } catch {
            userDataSession?.deactivate()
            state = .error
            throw error
        }
    }

    private func present(_ error: any Error) {
        let presentation = AccountErrorPresentation.map(error)
        notice = AccountNotice(title: presentation.title, message: presentation.message)
    }
}

private enum AccountErrorPresentation: Equatable {
    case configurationMissing
    case providerUnavailable
    case invalidEmail
    case passwordRequired
    case weakPassword
    case passwordMismatch
    case invalidDisplayName
    case invalidCredentials
    case emailNotConfirmed
    case accountExists
    case offline
    case timeout
    case rateLimited
    case sessionExpired
    case serverFailure
    case unknown

    static func map(_ error: any Error) -> Self {
        if let input = error as? AccountInputError {
            return switch input {
            case .invalidEmail: .invalidEmail
            case .passwordRequired: .passwordRequired
            case .weakPassword: .weakPassword
            case .passwordMismatch: .passwordMismatch
            case .invalidDisplayName: .invalidDisplayName
            }
        }
        guard let repository = error as? AccountRepositoryError else { return .unknown }
        return switch repository {
        case .cancelled: .unknown
        case .configurationMissing: .configurationMissing
        case .providerUnavailable: .providerUnavailable
        case .invalidCredentials: .invalidCredentials
        case .emailNotConfirmed: .emailNotConfirmed
        case .weakPassword: .weakPassword
        case .accountExists: .accountExists
        case .offline: .offline
        case .timeout: .timeout
        case .rateLimited: .rateLimited
        case .sessionExpired: .sessionExpired
        case .serverFailure: .serverFailure
        case .unknown: .unknown
        }
    }

    var title: String {
        switch self {
        case .configurationMissing: localized("Account service unavailable")
        case .providerUnavailable: localized("Sign-in method unavailable")
        case .invalidEmail: localized("Check your email")
        case .passwordRequired: localized("Enter your password")
        case .weakPassword: localized("Choose a stronger password")
        case .passwordMismatch: localized("Passwords don’t match")
        case .invalidDisplayName: localized("Check your display name")
        case .invalidCredentials: localized("Unable to sign in")
        case .emailNotConfirmed: localized("Verify your email")
        case .accountExists: localized("Account may already exist")
        case .offline: localized("You appear to be offline")
        case .timeout: localized("Request timed out")
        case .rateLimited: localized("Please wait a moment")
        case .sessionExpired: localized("Session expired")
        case .serverFailure, .unknown: localized("Account request failed")
        }
    }

    var message: String {
        switch self {
        case .configurationMissing:
            localized("Account access hasn’t been configured in this build. Add the public Supabase configuration to sign in.")
        case .providerUnavailable:
            localized("This provider is not fully configured. Choose another sign-in method or ask the app administrator to finish provider setup.")
        case .invalidEmail:
            localized("Enter a valid email address.")
        case .passwordRequired:
            localized("Enter the password for your account.")
        case .weakPassword:
            AccountInputValidator.passwordRequirement
        case .passwordMismatch:
            localized("Enter the same password in both fields.")
        case .invalidDisplayName:
            localized("Display name must be between 1 and 60 characters.")
        case .invalidCredentials:
            localized("The email or password is incorrect. Try again or reset your password.")
        case .emailNotConfirmed:
            localized("Open the verification link in your email before signing in.")
        case .accountExists:
            localized("Try signing in with this email or use Forgot Password to recover access.")
        case .offline:
            localized("Check your internet connection. Your local medication data is safe and still available.")
        case .timeout:
            localized("The account service didn’t respond in time. Please try again.")
        case .rateLimited:
            localized("Too many requests were made. Wait briefly, then try again.")
        case .sessionExpired:
            localized("Sign in again to continue using diaPilot. Your local medication data was not changed.")
        case .serverFailure, .unknown:
            localized("The account service couldn’t complete the request. Please try again.")
        }
    }

    private func localized(_ value: String.LocalizationValue) -> String {
        String(localized: value, locale: AppPreferences.localizationLocale)
    }
}
