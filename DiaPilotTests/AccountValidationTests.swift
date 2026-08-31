import XCTest
@testable import DiaPilot

final class AccountValidationTests: XCTestCase {
    func testEmailIsTrimmedLowercasedAndValidated() throws {
        XCTAssertEqual(
            try AccountInputValidator.normalizedEmail("  Pilot.User+care@Example.COM \n"),
            "pilot.user+care@example.com"
        )
        XCTAssertThrowsError(try AccountInputValidator.normalizedEmail("not-an-email")) { error in
            XCTAssertEqual(error as? AccountInputError, .invalidEmail)
        }
    }

    func testSignInRequiresANonemptyPassword() {
        XCTAssertThrowsError(try AccountInputValidator.validateSignInPassword("")) { error in
            XCTAssertEqual(error as? AccountInputError, .passwordRequired)
        }
        XCTAssertNoThrow(try AccountInputValidator.validateSignInPassword("any value"))
    }

    func testNewPasswordRequiresLengthLetterAndNumber() {
        for password in ["short1", "abcdefgh", "12345678"] {
            XCTAssertThrowsError(
                try AccountInputValidator.validateNewPassword(password, confirmation: password)
            ) { error in
                XCTAssertEqual(error as? AccountInputError, .weakPassword)
            }
        }
        XCTAssertNoThrow(
            try AccountInputValidator.validateNewPassword("DiaPilot1", confirmation: "DiaPilot1")
        )
    }

    func testNewPasswordConfirmationMustMatch() {
        XCTAssertThrowsError(
            try AccountInputValidator.validateNewPassword("DiaPilot1", confirmation: "DiaPilot2")
        ) { error in
            XCTAssertEqual(error as? AccountInputError, .passwordMismatch)
        }
    }

    func testDisplayNameIsTrimmedAndLengthLimited() throws {
        XCTAssertEqual(try AccountInputValidator.normalizedDisplayName("  Taylor  "), "Taylor")
        XCTAssertThrowsError(try AccountInputValidator.normalizedDisplayName("   "))
        XCTAssertThrowsError(try AccountInputValidator.normalizedDisplayName(String(repeating: "a", count: 61)))
    }
}
