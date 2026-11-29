import SwiftData
import XCTest
@testable import DiaPilot

@MainActor
final class AccountStoreTests: XCTestCase {
    private let profile = UserProfile(
        id: UUID(uuidString: "A11CE000-0000-0000-0000-000000000001")!,
        email: "pilot@example.com",
        displayName: "Pilot",
        isEmailVerified: true
    )

    func testSessionRestorationResolvesSignedInAndSignedOutStates() async {
        let signedInRepository = FakeAccountRepository()
        signedInRepository.restoredProfile = profile
        let signedInStore = AccountStore(repository: signedInRepository)
        XCTAssertEqual(signedInStore.state, .resolving)
        await signedInStore.start()
        XCTAssertEqual(signedInStore.state, .signedIn(profile))

        let signedOutStore = AccountStore(repository: FakeAccountRepository())
        await signedOutStore.start()
        XCTAssertEqual(signedOutStore.state, .signedOut)
    }

    func testSessionRestorationFailureResolvesSignedOutWithSafeError() async {
        let repository = FakeAccountRepository()
        repository.restoreError = .sessionExpired
        let store = AccountStore(repository: repository)

        await store.start()

        XCTAssertEqual(store.state, .signedOut)
        XCTAssertEqual(store.notice?.title, "Session expired")
        XCTAssertFalse(store.notice?.message.contains("token") ?? true)
    }

    func testSignInNormalizesEmailAndTransitionsToSignedIn() async {
        let repository = FakeAccountRepository()
        repository.signInProfile = profile
        let store = AccountStore(repository: repository)
        await store.start()

        let didSignIn = await store.signIn(email: " PILOT@EXAMPLE.COM ", password: "secret")
        XCTAssertTrue(didSignIn)

        XCTAssertEqual(repository.lastSignInEmail, "pilot@example.com")
        XCTAssertEqual(store.state, .signedIn(profile))
        XCTAssertNil(store.notice)
    }

    func testAppleAndGoogleAuthenticationEnterTheProtectedState() async {
        let repository = FakeAccountRepository()
        repository.socialSignInProfile = profile
        let store = AccountStore(repository: repository)
        await store.start()

        let didSignInWithApple = await store.signInWithApple(
            idToken: "apple-token",
            nonce: "raw-nonce",
            displayName: "Pilot Person"
        )
        XCTAssertTrue(didSignInWithApple)
        XCTAssertEqual(store.state, .signedIn(profile))
        XCTAssertEqual(repository.lastAppleIDToken, "apple-token")
        XCTAssertEqual(repository.lastAppleNonce, "raw-nonce")
        XCTAssertEqual(repository.lastAppleDisplayName, "Pilot Person")

        repository.send(.signedOut)
        await allowEventDelivery()
        store.dismissNotice()
        let didSignInWithGoogle = await store.signInWithGoogle()
        XCTAssertTrue(didSignInWithGoogle)
        XCTAssertEqual(store.state, .signedIn(profile))
        XCTAssertEqual(repository.googleSignInCallCount, 1)
    }

    func testSocialAuthenticationCancellationAndFailureStaySignedOut() async {
        let cancelledRepository = FakeAccountRepository()
        cancelledRepository.socialSignInError = .cancelled
        let cancelledStore = AccountStore(repository: cancelledRepository)
        await cancelledStore.start()

        let didCancelGoogle = await cancelledStore.signInWithGoogle()
        XCTAssertFalse(didCancelGoogle)
        XCTAssertEqual(cancelledStore.state, .signedOut)
        XCTAssertNil(cancelledStore.notice)

        let failedRepository = FakeAccountRepository()
        failedRepository.socialSignInError = .offline
        let failedStore = AccountStore(repository: failedRepository)
        await failedStore.start()

        let didFailApple = await failedStore.signInWithApple(
            idToken: "token",
            nonce: "nonce",
            displayName: nil
        )
        XCTAssertFalse(didFailApple)
        XCTAssertEqual(failedStore.state, .signedOut)
        XCTAssertEqual(failedStore.notice?.title, "You appear to be offline")
    }

    func testDuplicateSubmissionIsRejectedWhileRequestIsInFlight() async {
        let repository = FakeAccountRepository()
        repository.signInProfile = profile
        repository.signInDelay = .milliseconds(80)
        let store = AccountStore(repository: repository)
        await store.start()

        let firstRequest = Task {
            await store.signIn(email: "pilot@example.com", password: "secret")
        }
        while !store.isSubmitting { await Task.yield() }
        let duplicateResult = await store.signIn(email: "pilot@example.com", password: "secret")
        let firstResult = await firstRequest.value

        XCTAssertFalse(duplicateResult)
        XCTAssertTrue(firstResult)
        XCTAssertEqual(repository.signInCallCount, 1)
    }

    func testSignInFailureMapsExpectedErrorsToFriendlyMessages() async {
        let expectations: [(AccountRepositoryError, String)] = [
            (.invalidCredentials, "Unable to sign in"),
            (.providerUnavailable, "Sign-in method unavailable"),
            (.emailNotConfirmed, "Verify your email"),
            (.offline, "You appear to be offline"),
            (.timeout, "Request timed out"),
            (.rateLimited, "Please wait a moment"),
            (.sessionExpired, "Session expired"),
            (.serverFailure, "Account request failed"),
            (.unknown, "Account request failed")
        ]

        for (error, title) in expectations {
            let repository = FakeAccountRepository()
            repository.signInError = error
            let store = AccountStore(repository: repository)
            await store.start()

            let didSignIn = await store.signIn(email: "pilot@example.com", password: "secret")
            XCTAssertFalse(didSignIn)
            XCTAssertEqual(store.notice?.title, title)
            XCTAssertFalse(store.notice?.message.contains("Supabase") ?? true)
        }
    }

    func testSignUpValidatesConfirmationBeforeCallingRepository() async {
        let repository = FakeAccountRepository()
        let store = AccountStore(repository: repository)
        await store.start()

        let didSignUp = await store.signUp(
            email: "pilot@example.com",
            password: "DiaPilot1",
            confirmation: "DiaPilot2",
            displayName: "Pilot"
        )
        XCTAssertFalse(didSignUp)

        XCTAssertEqual(store.notice?.title, "Passwords don’t match")
        XCTAssertEqual(repository.signUpCallCount, 0)
    }

    func testSignUpHandlesImmediateSessionAndEmailVerification() async {
        let immediateRepository = FakeAccountRepository()
        immediateRepository.signUpResult = .signedIn(profile)
        let immediateStore = AccountStore(repository: immediateRepository)
        await immediateStore.start()
        let didSignUpImmediately = await immediateStore.signUp(
            email: "pilot@example.com",
            password: "DiaPilot1",
            confirmation: "DiaPilot1",
            displayName: " Pilot "
        )
        XCTAssertTrue(didSignUpImmediately)
        XCTAssertEqual(immediateStore.state, .signedIn(profile))
        XCTAssertEqual(immediateRepository.lastDisplayName, "Pilot")

        let verificationRepository = FakeAccountRepository()
        verificationRepository.signUpResult = .emailVerificationRequired(email: "pilot@example.com")
        let verificationStore = AccountStore(repository: verificationRepository)
        await verificationStore.start()
        let didRequestVerification = await verificationStore.signUp(
            email: "pilot@example.com",
            password: "DiaPilot1",
            confirmation: "DiaPilot1",
            displayName: nil
        )
        XCTAssertTrue(didRequestVerification)
        XCTAssertEqual(verificationStore.state, .signedOut)
        XCTAssertEqual(verificationStore.notice?.title, "Check your email")
    }

    func testPasswordResetUsesAccountEnumerationSafeSuccessMessage() async {
        let repository = FakeAccountRepository()
        let store = AccountStore(repository: repository)
        await store.start()

        let didRequestReset = await store.requestPasswordReset(email: "pilot@example.com")
        XCTAssertTrue(didRequestReset)

        XCTAssertEqual(repository.lastPasswordResetEmail, "pilot@example.com")
        XCTAssertEqual(
            store.notice?.message,
            "If an account exists for that address, you’ll receive a password reset link."
        )
    }

    func testProfileUpdateAndSignOutTransitions() async {
        var editedProfile = profile
        editedProfile.displayName = "Updated Pilot"
        let repository = FakeAccountRepository()
        repository.restoredProfile = profile
        repository.updatedProfile = editedProfile
        let store = AccountStore(repository: repository)
        await store.start()

        let didUpdateName = await store.updateDisplayName("  Updated Pilot ")
        XCTAssertTrue(didUpdateName)
        XCTAssertEqual(repository.lastDisplayName, "Updated Pilot")
        XCTAssertEqual(store.state, .signedIn(editedProfile))

        let didSignOut = await store.signOut()
        XCTAssertTrue(didSignOut)
        XCTAssertEqual(repository.signOutCallCount, 1)
        XCTAssertEqual(store.state, .signedOut)
        XCTAssertNil(store.notice)
    }

    func testSignOutFailureStillClosesProtectedApplicationState() async {
        let repository = FakeAccountRepository()
        repository.restoredProfile = profile
        repository.signOutError = .offline
        let store = AccountStore(repository: repository)
        await store.start()

        let didCompleteSignOut = await store.signOut()

        XCTAssertFalse(didCompleteSignOut)
        XCTAssertEqual(repository.signOutCallCount, 1)
        XCTAssertEqual(store.state, .signedOut)
        XCTAssertEqual(store.notice?.title, "You appear to be offline")
    }

    func testAppleNonceIsCryptographicallySizedAndURLSafe() throws {
        let first = try AppleAuthenticationNonce.make()
        let second = try AppleAuthenticationNonce.make()

        XCTAssertEqual(Data(base64URLEncoded: first)?.count, 32)
        XCTAssertEqual(Data(base64URLEncoded: second)?.count, 32)
        XCTAssertNotEqual(first, second)
        XCTAssertNil(first.range(of: #"[^A-Za-z0-9_-]"#, options: .regularExpression))
    }

    func testSessionExpirationEventSignsOutWithoutTouchingLocalState() async {
        let repository = FakeAccountRepository()
        repository.restoredProfile = profile
        let store = AccountStore(repository: repository)
        await store.start()

        repository.send(.sessionExpired)
        await allowEventDelivery()

        XCTAssertEqual(store.state, .signedOut)
        XCTAssertEqual(store.notice?.title, "Session expired")
    }

    func testRecoveryEventPresentsSecurePasswordCompletion() async {
        let repository = FakeAccountRepository()
        let store = AccountStore(repository: repository)
        await store.start()

        repository.send(.passwordRecovery(profile))
        await allowEventDelivery()

        XCTAssertEqual(store.state, .signedIn(profile))
        XCTAssertTrue(store.isPasswordRecoveryPresented)
        let didUpdatePassword = await store.updateRecoveredPassword(
            "NewPilot1",
            confirmation: "NewPilot1"
        )
        XCTAssertTrue(didUpdatePassword)
        XCTAssertEqual(repository.updatedPasswordCallCount, 1)
        XCTAssertFalse(store.isPasswordRecoveryPresented)
    }

    func testLegacyDevelopmentRecordsRemainPreservedAndUnclaimed() async throws {
        let repository = FakeAccountRepository()
        repository.signInProfile = profile
        let container = try AppContainer(inMemory: true, accountRepository: repository)
        let legacyOwnerID = UUID(
            uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)
        )
        let medicationID = UUID()
        let logID = UUID()
        let date = Date(timeIntervalSince1970: 1_788_000_000)
        let medication = Medication(
            id: medicationID,
            ownerID: legacyOwnerID,
            name: "Local medication",
            usageType: .asNeeded,
            deliveryMethod: .oral,
            defaultDose: 1,
            doseUnit: .tablets,
            schedule: nil,
            createdAt: date,
            updatedAt: date
        )
        container.modelContainer.mainContext.insert(MedicationRecord(medication: medication))
        container.modelContainer.mainContext.insert(
            DoseLogRecord(
                log: DoseLog(
                    id: logID,
                    ownerID: legacyOwnerID,
                    medicationID: medicationID,
                    medicationName: medication.name,
                    penID: nil,
                    timestamp: date,
                    amount: 1,
                    unit: .tablets,
                    notes: nil,
                    createdAt: date,
                    updatedAt: date
                )
            )
        )
        try container.modelContainer.mainContext.save()
        await container.accountStore.start()

        let didSignIn = await container.accountStore.signIn(email: profile.email, password: "secret")
        XCTAssertTrue(container.medicationStore.activeMedications.isEmpty)
        XCTAssertTrue(container.medicationStore.recentLogs.isEmpty)
        let didUpdateName = await container.accountStore.updateDisplayName("Updated Pilot")
        let didSignOut = await container.accountStore.signOut()
        XCTAssertTrue(didSignIn)
        XCTAssertTrue(didUpdateName)
        XCTAssertTrue(didSignOut)

        let medications = try container.modelContainer.mainContext.fetch(FetchDescriptor<MedicationRecord>())
        let logs = try container.modelContainer.mainContext.fetch(FetchDescriptor<DoseLogRecord>())
        XCTAssertEqual(medications.map(\.id), [medicationID])
        XCTAssertEqual(logs.map(\.id), [logID])
        XCTAssertEqual(medications.first?.ownerID, legacyOwnerID)
        XCTAssertEqual(logs.first?.ownerID, legacyOwnerID)
    }

    func testAccountSwitchingIsolatesMedicationPensAndLogs() async throws {
        let userA = profile
        let userB = UserProfile(
            id: UUID(uuidString: "B00B0000-0000-0000-0000-000000000002")!,
            email: "other@example.com",
            displayName: "Other",
            isEmailVerified: true
        )
        let repository = FakeAccountRepository()
        let widgetWriter = RecordingMedicationWidgetSnapshotWriter()
        let container = try AppContainer(
            inMemory: true,
            accountRepository: repository,
            widgetSnapshotWriter: widgetWriter
        )
        await container.accountStore.start()

        repository.signInProfile = userA
        let userASignedIn = await container.accountStore.signIn(email: userA.email, password: "secret")
        XCTAssertTrue(userASignedIn)
        XCTAssertEqual(widgetWriter.snapshot?.ownerID, userA.id)
        XCTAssertTrue(widgetWriter.snapshot?.medications.isEmpty == true)
        let productA = try XCTUnwrap(
            container.medicationStore.catalogResults(matching: "Lantus").first
        )
        try await container.medicationStore.addMedication(
            AddMedicationInput(
                product: productA,
                deliveryMethod: .pen,
                defaultAmount: 1,
                usageType: .asNeeded,
                openedAt: .now,
                printedExpirationDate: nil,
                afterOpeningLifetimeDays: 28,
                initialQuantity: 10,
                schedule: nil,
                reminderEnabled: false,
                alarm: nil,
                notes: nil
            )
        )
        let userAMedicationID = try XCTUnwrap(container.medicationStore.activeMedications.first?.id)
        try await container.medicationStore.logUse(
            medicationID: userAMedicationID,
            amount: 1,
            timestamp: .now,
            notes: nil
        )
        XCTAssertEqual(container.medicationStore.activeMedications.count, 1)
        XCTAssertEqual(container.medicationStore.recentLogs.count, 1)
        XCTAssertEqual(widgetWriter.snapshot?.ownerID, userA.id)
        XCTAssertEqual(widgetWriter.snapshot?.medications.map(\.medicationID), [userAMedicationID])

        let userASignedOut = await container.accountStore.signOut()
        XCTAssertTrue(userASignedOut)
        XCTAssertTrue(container.medicationStore.activeMedications.isEmpty)
        XCTAssertTrue(container.medicationStore.medicationInstances.isEmpty)
        XCTAssertTrue(container.medicationStore.recentLogs.isEmpty)
        XCTAssertNil(widgetWriter.snapshot)

        repository.signInProfile = userB
        let userBSignedIn = await container.accountStore.signIn(email: userB.email, password: "secret")
        XCTAssertTrue(userBSignedIn)
        XCTAssertTrue(container.medicationStore.activeMedications.isEmpty)
        XCTAssertTrue(container.medicationStore.medicationInstances.isEmpty)
        XCTAssertTrue(container.medicationStore.recentLogs.isEmpty)
        XCTAssertEqual(widgetWriter.snapshot?.ownerID, userB.id)
        XCTAssertTrue(widgetWriter.snapshot?.medications.isEmpty == true)

        let productB = try XCTUnwrap(
            container.medicationStore.catalogResults(matching: "Toujeo").first
        )
        try await container.medicationStore.addMedication(
            AddMedicationInput(
                product: productB,
                deliveryMethod: .pen,
                defaultAmount: 2,
                usageType: .asNeeded,
                openedAt: .now,
                printedExpirationDate: nil,
                afterOpeningLifetimeDays: 42,
                initialQuantity: 20,
                schedule: nil,
                reminderEnabled: false,
                alarm: nil,
                notes: nil
            )
        )
        let userBMedicationID = try XCTUnwrap(container.medicationStore.activeMedications.first?.id)
        XCTAssertNotEqual(userBMedicationID, userAMedicationID)
        XCTAssertEqual(widgetWriter.snapshot?.ownerID, userB.id)
        XCTAssertEqual(widgetWriter.snapshot?.medications.map(\.medicationID), [userBMedicationID])
        XCTAssertFalse(widgetWriter.snapshot?.medications.contains { $0.medicationID == userAMedicationID } ?? true)

        let userBSignedOut = await container.accountStore.signOut()
        XCTAssertTrue(userBSignedOut)
        repository.signInProfile = userA
        let userASignedBackIn = await container.accountStore.signIn(email: userA.email, password: "secret")
        XCTAssertTrue(userASignedBackIn)
        XCTAssertEqual(container.medicationStore.activeMedications.map(\.id), [userAMedicationID])
        XCTAssertEqual(container.medicationStore.recentLogs.count, 1)
        XCTAssertFalse(container.medicationStore.activeMedications.contains { $0.id == userBMedicationID })
        XCTAssertEqual(widgetWriter.snapshot?.ownerID, userA.id)
        XCTAssertEqual(widgetWriter.snapshot?.medications.map(\.medicationID), [userAMedicationID])
        XCTAssertFalse(widgetWriter.snapshot?.medications.contains { $0.medicationID == userBMedicationID } ?? true)

        let records = try container.modelContainer.mainContext.fetch(
            FetchDescriptor<MedicationRecord>()
        )
        XCTAssertEqual(Set(records.map(\.ownerID)), Set([userA.id, userB.id]))
    }

    func testAccountDeletionRemovesAuthenticatedUserDataAndSignsOut() async {
        let repository = FakeAccountRepository()
        repository.restoredProfile = profile
        let userDataSession = FakeAuthenticatedUserDataSession()
        let store = AccountStore(repository: repository, userDataSession: userDataSession)
        await store.start()

        let didDelete = await store.deleteAccount()

        XCTAssertTrue(didDelete)
        XCTAssertEqual(repository.deleteAccountCallCount, 1)
        XCTAssertEqual(userDataSession.deletedUserIDs, [profile.id])
        XCTAssertNil(userDataSession.activeUserID)
        XCTAssertEqual(store.state, .signedOut)
        XCTAssertNil(store.notice)
    }

    func testAccountDeletionFailureKeepsAuthenticatedDataSessionActive() async {
        let repository = FakeAccountRepository()
        repository.restoredProfile = profile
        repository.deleteAccountError = .offline
        let userDataSession = FakeAuthenticatedUserDataSession()
        let store = AccountStore(repository: repository, userDataSession: userDataSession)
        await store.start()

        let didDelete = await store.deleteAccount()

        XCTAssertFalse(didDelete)
        XCTAssertEqual(repository.deleteAccountCallCount, 1)
        XCTAssertTrue(userDataSession.deletedUserIDs.isEmpty)
        XCTAssertEqual(userDataSession.activeUserID, profile.id)
        XCTAssertEqual(store.state, .signedIn(profile))
        XCTAssertEqual(store.notice?.title, "You appear to be offline")
    }

    func testAccountDeletionForwardsFreshAppleAuthorizationCode() async {
        let repository = FakeAccountRepository()
        repository.restoredProfile = UserProfile(
            id: profile.id,
            email: profile.email,
            displayName: profile.displayName,
            isEmailVerified: true,
            authenticationProvider: .apple
        )
        let store = AccountStore(
            repository: repository,
            userDataSession: FakeAuthenticatedUserDataSession()
        )
        await store.start()

        let didDelete = await store.deleteAccount(appleAuthorizationCode: "fresh-apple-code")

        XCTAssertTrue(didDelete)
        XCTAssertEqual(repository.lastAppleDeletionAuthorizationCode, "fresh-apple-code")
    }

    func testDeviceOnlyProfileWorksWithoutCloudConfiguration() async {
        let suiteName = "diaPilot.tests.deviceAccount.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let repository = DeviceAccountRepository(suiteName: suiteName)
        let userDataSession = FakeAuthenticatedUserDataSession()
        let store = AccountStore(repository: repository, userDataSession: userDataSession)

        XCTAssertFalse(store.supportsCloudAccounts)
        XCTAssertTrue(store.supportsDeviceOnlyAccount)

        await store.start()
        XCTAssertEqual(store.state, .signedOut)
        XCTAssertNil(store.notice)

        let didContinue = await store.continueOnThisDevice()
        XCTAssertTrue(didContinue)
        guard case let .signedIn(deviceProfile) = store.state else {
            return XCTFail("Expected a signed-in device profile")
        }
        XCTAssertTrue(deviceProfile.isDeviceOnly)
        XCTAssertEqual(userDataSession.activeUserID, deviceProfile.id)

        let didRename = await store.updateDisplayName("Pilot")
        XCTAssertTrue(didRename)
        XCTAssertEqual(store.state, .signedIn(UserProfile(
            id: deviceProfile.id,
            email: "",
            displayName: "Pilot",
            isEmailVerified: false,
            authenticationProvider: .device
        )))

        // The same device profile (and therefore the same local data) is restored on relaunch.
        let relaunched = AccountStore(
            repository: DeviceAccountRepository(suiteName: suiteName),
            userDataSession: FakeAuthenticatedUserDataSession()
        )
        await relaunched.start()
        guard case let .signedIn(restored) = relaunched.state else {
            return XCTFail("Expected the device profile to be restored")
        }
        XCTAssertEqual(restored.id, deviceProfile.id)
        XCTAssertEqual(restored.displayName, "Pilot")

        // Signing out keeps the identity so history returns after continuing again.
        let didSignOut = await store.signOut()
        XCTAssertTrue(didSignOut)
        XCTAssertEqual(store.state, .signedOut)
        XCTAssertNil(store.notice)
        _ = await store.continueOnThisDevice()
        guard case let .signedIn(resumed) = store.state else {
            return XCTFail("Expected to resume the device profile")
        }
        XCTAssertEqual(resumed.id, deviceProfile.id)
    }

    func testDeletingDeviceOnlyProfileRemovesLocalDataAndStartsFresh() async {
        let suiteName = "diaPilot.tests.deviceAccount.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDataSession = FakeAuthenticatedUserDataSession()
        let store = AccountStore(
            repository: DeviceAccountRepository(suiteName: suiteName),
            userDataSession: userDataSession
        )
        await store.start()
        _ = await store.continueOnThisDevice()
        guard case let .signedIn(original) = store.state else {
            return XCTFail("Expected a signed-in device profile")
        }

        let didDelete = await store.deleteAccount()

        XCTAssertTrue(didDelete)
        XCTAssertEqual(userDataSession.deletedUserIDs, [original.id])
        XCTAssertEqual(store.state, .signedOut)
        _ = await store.continueOnThisDevice()
        guard case let .signedIn(fresh) = store.state else {
            return XCTFail("Expected a new device profile")
        }
        XCTAssertNotEqual(fresh.id, original.id)
    }

    func testCloudRepositoriesDoNotOfferDeviceOnlyProfiles() async {
        let store = AccountStore(repository: FakeAccountRepository())
        XCTAssertTrue(store.supportsCloudAccounts)
        XCTAssertFalse(store.supportsDeviceOnlyAccount)
        let didContinue = await store.continueOnThisDevice()
        XCTAssertFalse(didContinue)
        XCTAssertNotEqual(store.state, .signedIn(profile))
    }

    private func allowEventDelivery() async {
        for _ in 0..<20 { await Task.yield() }
    }
}

@MainActor
private final class FakeAuthenticatedUserDataSession: AuthenticatedUserDataSession {
    private(set) var activeUserID: UUID?
    private(set) var deletedUserIDs: [UUID] = []

    func activate(userID: UUID) async throws {
        activeUserID = userID
    }

    func deactivate() {
        activeUserID = nil
    }

    func deleteLocalData(userID: UUID) async throws {
        deletedUserIDs.append(userID)
        activeUserID = nil
    }
}

@MainActor
private final class RecordingMedicationWidgetSnapshotWriter: MedicationWidgetSnapshotWriting {
    private(set) var snapshot: MedicationWidgetSnapshot?

    func publish(_ snapshot: MedicationWidgetSnapshot) {
        self.snapshot = snapshot
    }

    func clear() {
        snapshot = nil
    }
}

private final class FakeAccountRepository: AccountRepository, @unchecked Sendable {
    var restoredProfile: UserProfile?
    var restoreError: AccountRepositoryError?
    var signInProfile: UserProfile?
    var signInError: AccountRepositoryError?
    var socialSignInProfile: UserProfile?
    var socialSignInError: AccountRepositoryError?
    var signInDelay: Duration?
    var signUpResult: AccountSignUpResult?
    var updatedProfile: UserProfile?
    var signOutError: AccountRepositoryError?
    var deleteAccountError: AccountRepositoryError?
    private(set) var lastSignInEmail: String?
    private(set) var lastDisplayName: String?
    private(set) var lastPasswordResetEmail: String?
    private(set) var signUpCallCount = 0
    private(set) var signInCallCount = 0
    private(set) var googleSignInCallCount = 0
    private(set) var lastAppleIDToken: String?
    private(set) var lastAppleNonce: String?
    private(set) var lastAppleDisplayName: String?
    private(set) var signOutCallCount = 0
    private(set) var deleteAccountCallCount = 0
    private(set) var lastAppleDeletionAuthorizationCode: String?
    private(set) var updatedPasswordCallCount = 0
    private var eventContinuation: AsyncStream<AccountEvent>.Continuation?

    func restoreSession() async throws -> UserProfile? {
        if let restoreError { throw restoreError }
        return restoredProfile
    }

    func authStateChanges() async -> AsyncStream<AccountEvent> {
        AsyncStream { continuation in
            eventContinuation = continuation
        }
    }

    func signIn(email: String, password: String) async throws -> UserProfile {
        signInCallCount += 1
        lastSignInEmail = email
        if let signInDelay { try await Task.sleep(for: signInDelay) }
        if let signInError { throw signInError }
        return signInProfile ?? UserProfile(
            id: UUID(),
            email: email,
            displayName: nil,
            isEmailVerified: true
        )
    }

    func signInWithApple(
        idToken: String,
        nonce: String,
        displayName: String?
    ) async throws -> UserProfile {
        lastAppleIDToken = idToken
        lastAppleNonce = nonce
        lastAppleDisplayName = displayName
        if let socialSignInError { throw socialSignInError }
        return socialSignInProfile ?? profile(for: "apple@example.com")
    }

    func signInWithGoogle() async throws -> UserProfile {
        googleSignInCallCount += 1
        if let socialSignInError { throw socialSignInError }
        return socialSignInProfile ?? profile(for: "google@example.com")
    }

    func signUp(
        email: String,
        password: String,
        displayName: String?
    ) async throws -> AccountSignUpResult {
        signUpCallCount += 1
        lastDisplayName = displayName
        return signUpResult ?? .emailVerificationRequired(email: email)
    }

    func signOut() async throws {
        signOutCallCount += 1
        if let signOutError { throw signOutError }
    }

    func deleteAccount(appleAuthorizationCode: String?) async throws {
        deleteAccountCallCount += 1
        lastAppleDeletionAuthorizationCode = appleAuthorizationCode
        if let deleteAccountError { throw deleteAccountError }
    }

    func requestPasswordReset(email: String) async throws {
        lastPasswordResetEmail = email
    }

    func updateDisplayName(_ displayName: String) async throws -> UserProfile {
        lastDisplayName = displayName
        if let updatedProfile { return updatedProfile }
        guard var profile = restoredProfile ?? signInProfile else {
            throw AccountRepositoryError.sessionExpired
        }
        profile.displayName = displayName
        return profile
    }

    func updatePassword(_ password: String) async throws {
        updatedPasswordCallCount += 1
    }

    func handleIncomingURL(_ url: URL) { }

    func send(_ event: AccountEvent) {
        eventContinuation?.yield(event)
    }

    private func profile(for email: String) -> UserProfile {
        UserProfile(id: UUID(), email: email, displayName: nil, isEmailVerified: true)
    }
}

private extension Data {
    init?(base64URLEncoded value: String) {
        var base64 = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        self.init(base64Encoded: base64)
    }
}
