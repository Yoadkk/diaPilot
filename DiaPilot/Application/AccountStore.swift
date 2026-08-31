import Foundation
import Observation

struct AccountNotice: Identifiable, Equatable, Sendable {
    let id = UUID()
    let title: String
    let message: String
}

@MainActor
@Observable
final class AccountStore {
    private let repository: any AccountRepository

    private(set) var state: AuthenticationState = .resolving
    private(set) var isSubmitting = false
    var notice: AccountNotice?
    var isPasswordRecoveryPresented = false

    @ObservationIgnored private var eventTask: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var isExplicitlySigningOut = false

    init(repository: any AccountRepository) {
        self.repository = repository
    }

    deinit {
        eventTask?.cancel()
    }

    func start() async {
        guard !hasStarted else { return }
        hasStarted = true

        do {
            if let profile = try await repository.restoreSession() {
                state = .signedIn(profile)
            } else {
                state = .signedOut
            }
        } catch {
            state = .signedOut
            if AccountErrorPresentation.map(error) != .configurationMissing {
                present(error)
            }
        }

        let events = await repository.authStateChanges()
        eventTask = Task { [weak self] in
            for await event in events {
                guard !Task.isCancelled else { return }
                self?.apply(event)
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
            state = .signedIn(try await repository.signIn(email: normalizedEmail, password: password))
            notice = nil
            return true
        } catch {
            present(error)
            return false
        }
    }

    @discardableResult
    func signInWithApple(idToken: String, nonce: String) async -> Bool {
        await performSocialSignIn {
            try await repository.signInWithApple(idToken: idToken, nonce: nonce)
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
                state = .signedIn(profile)
            case let .emailVerificationRequired(email):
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
        defer {
            isExplicitlySigningOut = false
            isSubmitting = false
        }

        do {
            try await repository.signOut()
            state = .signedOut
            return true
        } catch {
            present(error)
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
            state = .signedIn(try await operation())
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

    private func apply(_ event: AccountEvent) {
        switch event {
        case let .signedIn(profile), let .profileUpdated(profile):
            state = .signedIn(profile)
        case .signedOut:
            let wasSignedIn = if case .signedIn = state { true } else { false }
            state = .signedOut
            if wasSignedIn && !isExplicitlySigningOut {
                present(AccountRepositoryError.sessionExpired)
            }
        case .sessionExpired:
            state = .signedOut
            if !isExplicitlySigningOut { present(AccountRepositoryError.sessionExpired) }
        case let .passwordRecovery(profile):
            state = .signedIn(profile)
            isPasswordRecoveryPresented = true
        }
    }

    private func present(_ error: any Error) {
        let presentation = AccountErrorPresentation.map(error)
        notice = AccountNotice(title: presentation.title, message: presentation.message)
    }
}

private enum AccountErrorPresentation: Equatable {
    case configurationMissing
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
        case .configurationMissing: "Account service unavailable"
        case .invalidEmail: "Check your email"
        case .passwordRequired: "Enter your password"
        case .weakPassword: "Choose a stronger password"
        case .passwordMismatch: "Passwords don’t match"
        case .invalidDisplayName: "Check your display name"
        case .invalidCredentials: "Unable to sign in"
        case .emailNotConfirmed: "Verify your email"
        case .accountExists: "Account may already exist"
        case .offline: "You appear to be offline"
        case .timeout: "Request timed out"
        case .rateLimited: "Please wait a moment"
        case .sessionExpired: "Session expired"
        case .serverFailure, .unknown: "Account request failed"
        }
    }

    var message: String {
        switch self {
        case .configurationMissing:
            "Account access hasn’t been configured in this build. Add the public Supabase configuration to sign in."
        case .invalidEmail:
            "Enter a valid email address."
        case .passwordRequired:
            "Enter the password for your account."
        case .weakPassword:
            AccountInputValidator.passwordRequirement
        case .passwordMismatch:
            "Enter the same password in both fields."
        case .invalidDisplayName:
            "Display name must be between 1 and 60 characters."
        case .invalidCredentials:
            "The email or password is incorrect. Try again or reset your password."
        case .emailNotConfirmed:
            "Open the verification link in your email before signing in."
        case .accountExists:
            "Try signing in with this email or use Forgot Password to recover access."
        case .offline:
            "Check your internet connection. Your local medication data is safe and still available."
        case .timeout:
            "The account service didn’t respond in time. Please try again."
        case .rateLimited:
            "Too many requests were made. Wait briefly, then try again."
        case .sessionExpired:
            "Sign in again to continue using DiaPilot. Your local medication data was not changed."
        case .serverFailure, .unknown:
            "The account service couldn’t complete the request. Please try again."
        }
    }
}
