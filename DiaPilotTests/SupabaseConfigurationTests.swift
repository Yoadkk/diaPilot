import XCTest
@testable import DiaPilot

final class SupabaseConfigurationTests: XCTestCase {
    func testPublicConfigurationLoadsWithExpectedDeepLinks() throws {
        let configuration = try XCTUnwrap(
            SupabaseConfiguration.load(
                environment: [
                    "SUPABASE_URL": "https://example.supabase.co",
                    "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_public_test_value"
                ]
            )
        )

        XCTAssertEqual(configuration.projectURL.absoluteString, "https://example.supabase.co")
        XCTAssertEqual(configuration.callbackURL.absoluteString, "diapilot://auth/callback")
        XCTAssertEqual(configuration.passwordResetURL.absoluteString, "diapilot://auth/reset-password")
    }

    func testPlaceholderAndSecretKeysAreRejected() {
        let baseEnvironment = ["SUPABASE_URL": "https://example.supabase.co"]
        for key in ["sb_publishable_REPLACE_ME", "sb_secret_do_not_ship", "service_role"] {
            var environment = baseEnvironment
            environment["SUPABASE_PUBLISHABLE_KEY"] = key
            XCTAssertNil(SupabaseConfiguration.load(environment: environment))
        }
    }

    func testServiceRoleJWTIsRejected() throws {
        let header = base64URL(#"{"alg":"HS256","typ":"JWT"}"#)
        let payload = base64URL(#"{"role":"service_role"}"#)
        let token = "\(header).\(payload).signature"

        XCTAssertNil(
            SupabaseConfiguration.load(
                environment: [
                    "SUPABASE_URL": "https://example.supabase.co",
                    "SUPABASE_PUBLISHABLE_KEY": token
                ]
            )
        )
    }

    private func base64URL(_ value: String) -> String {
        Data(value.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
