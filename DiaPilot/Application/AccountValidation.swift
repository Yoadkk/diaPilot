import Foundation

enum AccountInputError: Error, Equatable, Sendable {
    case invalidEmail
    case passwordRequired
    case weakPassword
    case passwordMismatch
    case invalidDisplayName
}

enum AccountInputValidator {
    static var passwordRequirement: String {
        String(
            localized: "Use at least 8 characters, including a letter and a number.",
            locale: AppPreferences.localizationLocale
        )
    }

    static func normalizedEmail(_ email: String) throws -> String {
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let pattern = #"^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$"#
        guard normalized.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil else {
            throw AccountInputError.invalidEmail
        }
        return normalized
    }

    static func validateSignInPassword(_ password: String) throws {
        guard !password.isEmpty else { throw AccountInputError.passwordRequired }
    }

    static func validateNewPassword(_ password: String, confirmation: String) throws {
        guard
            password.count >= 8,
            password.rangeOfCharacter(from: .letters) != nil,
            password.rangeOfCharacter(from: .decimalDigits) != nil
        else {
            throw AccountInputError.weakPassword
        }
        guard password == confirmation else { throw AccountInputError.passwordMismatch }
    }

    static func normalizedDisplayName(_ displayName: String) throws -> String {
        let normalized = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...60).contains(normalized.count) else {
            throw AccountInputError.invalidDisplayName
        }
        return normalized
    }
}
