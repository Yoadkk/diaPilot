import Foundation

struct SupabaseConfiguration: Equatable, Sendable {
    let projectURL: URL
    let publishableKey: String
    let callbackURL: URL
    let passwordResetURL: URL

    static func load(
        bundle: Bundle = .main,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> SupabaseConfiguration? {
        let urlValue = configuredValue(
            environment["SUPABASE_URL"]
                ?? bundle.object(forInfoDictionaryKey: "DiaPilotSupabaseURL") as? String
        )
        let keyValue = configuredValue(
            environment["SUPABASE_PUBLISHABLE_KEY"]
                ?? bundle.object(forInfoDictionaryKey: "DiaPilotSupabasePublishableKey") as? String
        )
        guard
            let urlValue,
            let projectURL = URL(string: urlValue),
            let scheme = projectURL.scheme?.lowercased(),
            ["https", "http"].contains(scheme),
            projectURL.host != nil,
            let keyValue,
            !keyValue.lowercased().contains("replace_me"),
            isPermittedPublicClientKey(keyValue),
            let callbackURL = URL(string: "diapilot://auth/callback"),
            let passwordResetURL = URL(string: "diapilot://auth/reset-password")
        else {
            return nil
        }
        return SupabaseConfiguration(
            projectURL: projectURL,
            publishableKey: keyValue,
            callbackURL: callbackURL,
            passwordResetURL: passwordResetURL
        )
    }

    private static func configuredValue(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty, !trimmed.hasPrefix("$(") else { return nil }
        return trimmed
    }

    private static func isPermittedPublicClientKey(_ key: String) -> Bool {
        let lowercased = key.lowercased()
        guard !lowercased.hasPrefix("sb_secret_"), !lowercased.contains("service_role") else {
            return false
        }

        let jwtParts = key.split(separator: ".")
        guard jwtParts.count == 3 else { return true }
        var payload = String(jwtParts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard
            let data = Data(base64Encoded: payload),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let role = object["role"] as? String
        else {
            return true
        }
        return role != "service_role"
    }
}
