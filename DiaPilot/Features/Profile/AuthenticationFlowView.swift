import SwiftUI
import AuthenticationServices
import CryptoKit
import Security

enum AuthenticationMode: String, Identifiable {
    case signIn
    case signUp
    case forgotPassword

    var id: String { rawValue }
}

struct AuthenticationFlowView: View {
    @Environment(\.dismiss) private var dismiss
    let accountStore: AccountStore
    @State private var mode: AuthenticationMode
    @State private var email = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var displayName = ""
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case displayName
        case email
        case password
        case confirmation
    }

    init(initialMode: AuthenticationMode, accountStore: AccountStore) {
        self.accountStore = accountStore
        _mode = State(initialValue: initialMode)
    }

    var body: some View {
        @Bindable var accountStore = accountStore

        NavigationStack {
            Form {
                switch mode {
                case .signIn: signInContent
                case .signUp: signUpContent
                case .forgotPassword: forgotPasswordContent
                }
            }
            .scrollContentBackground(.hidden)
            .background(DiaPilotStyle.appBackground)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(accountStore.isSubmitting)
                }
            }
            .interactiveDismissDisabled(accountStore.isSubmitting)
        }
        .tint(DiaPilotStyle.appPrimary)
        .onAppear { configureUITestFieldsIfNeeded() }
    }

    private var title: LocalizedStringResource {
        switch mode {
        case .signIn: "Sign In"
        case .signUp: "Create Account"
        case .forgotPassword: "Reset Password"
        }
    }

    private var signInContent: some View {
        Group {
            accountIntroduction(
                title: "Welcome back",
                message: "Sign in without changing medication history stored on this device."
            )
            credentialsSection(includesConfirmation: false)
            Section {
                submitButton(title: "Sign In", identifier: "account-sign-in-button") {
                    if await accountStore.signIn(email: email, password: password) { dismiss() }
                }
                Button("Forgot Password?") { changeMode(to: .forgotPassword) }
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("account-forgot-password-button")
            }
        }
    }

    private var signUpContent: some View {
        Group {
            accountIntroduction(
                title: "Create your account",
                message: "Your email becomes the account identity. Display name can be changed later."
            )
            Section("Profile") {
                TextField("Display name (optional)", text: $displayName)
                    .textContentType(.name)
                    .focused($focusedField, equals: .displayName)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .email }
                    .accessibilityIdentifier("account-display-name-field")
            }
            credentialsSection(includesConfirmation: true)
            Section {
                submitButton(title: "Create Account", identifier: "account-create-account-button") {
                    if await accountStore.signUp(
                        email: email,
                        password: password,
                        confirmation: confirmation,
                        displayName: displayName
                    ) {
                        dismiss()
                    }
                }
            } footer: {
                Text("By creating an account, you are only creating an identity. Medication cloud sync is not enabled in this phase.")
            }
        }
    }

    private var forgotPasswordContent: some View {
        Group {
            accountIntroduction(
                title: "Recover access",
                message: "Enter your email. For privacy, the confirmation is the same whether or not an account exists."
            )
            Section("Email") {
                emailField
            }
            Section {
                submitButton(title: "Send Reset Link", identifier: "account-send-reset-button") {
                    if await accountStore.requestPasswordReset(email: email) { dismiss() }
                }
            } footer: {
                Text("The email link returns to diaPilot so you can choose a new password.")
            }
        }
    }

    private func accountIntroduction(
        title: LocalizedStringResource,
        message: LocalizedStringResource
    ) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(.title2.bold())
                Text(message).font(.body).foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
        }
    }

    private func credentialsSection(includesConfirmation: Bool) -> some View {
        Section {
            emailField
            SecureField("Password", text: $password)
                .textContentType(includesConfirmation ? .newPassword : .password)
                .focused($focusedField, equals: .password)
                .submitLabel(includesConfirmation ? .next : .go)
                .onSubmit {
                    if includesConfirmation { focusedField = .confirmation }
                }
                .accessibilityIdentifier("account-password-field")
            if includesConfirmation {
                SecureField("Confirm password", text: $confirmation)
                    .textContentType(.newPassword)
                    .focused($focusedField, equals: .confirmation)
                    .submitLabel(.go)
                    .accessibilityIdentifier("account-confirm-password-field")
            }
        } header: {
            Text("Account")
        } footer: {
            if includesConfirmation { Text(AccountInputValidator.passwordRequirement) }
        }
    }

    private var emailField: some View {
        TextField("Email", text: $email)
            .keyboardType(.emailAddress)
            .textContentType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focusedField, equals: .email)
            .submitLabel(.next)
            .onSubmit { focusedField = .password }
            .accessibilityIdentifier("account-email-field")
    }

    private func submitButton(
        title: LocalizedStringResource,
        identifier: String,
        action: @escaping () async -> Void
    ) -> some View {
        Button {
            focusedField = nil
            Task { await action() }
        } label: {
            HStack {
                Spacer()
                if accountStore.isSubmitting { ProgressView().controlSize(.small) }
                if accountStore.isSubmitting {
                    Text("Please wait…").fontWeight(.semibold)
                } else {
                    Text(title).fontWeight(.semibold)
                }
                Spacer()
            }
            .frame(minHeight: 32)
        }
        .disabled(accountStore.isSubmitting)
        .accessibilityIdentifier(identifier)
    }

    private func changeMode(to newMode: AuthenticationMode) {
        mode = newMode
        password = ""
        confirmation = ""
        accountStore.dismissNotice()
        focusedField = .email
    }

    private func configureUITestFieldsIfNeeded() {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-ui-test-prefill-authentication") else {
            return
        }
        email = "pilot@example.com"
        password = "DiaPilot1"
        confirmation = "DiaPilot1"
        displayName = "Pilot Person"
        #endif
    }
}

struct AuthenticationGateView: View {
    let accountStore: AccountStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var presentedMode: AuthenticationMode?
    @State private var appleNonce: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    Spacer(minLength: 20)
                    VStack(spacing: 16) {
                        DiaPilotBrandMark()
                        VStack(spacing: 8) {
                            Text(AppBrand.name)
                                .font(.largeTitle.bold())
                            Text("Medication tracking that stays clear, calm, and close at hand.")
                                .font(.body)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }

                    if accountStore.supportsCloudAccounts {
                        VStack(spacing: 12) {
                            SignInWithAppleButton(.continue) { request in
                                do {
                                    let nonce = try AppleAuthenticationNonce.make()
                                    appleNonce = nonce
                                    request.requestedScopes = [.email, .fullName]
                                    request.nonce = AppleAuthenticationNonce.sha256(nonce)
                                } catch {
                                    appleNonce = nil
                                    accountStore.reportAuthenticationFailure()
                                }
                            } onCompletion: { result in
                                handleAppleCompletion(result)
                            }
                            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .clipShape(.rect(cornerRadius: 12))
                            .disabled(accountStore.isSubmitting)
                            .accessibilityIdentifier("auth-continue-apple")

                            Button {
                                Task { await accountStore.signInWithGoogle() }
                            } label: {
                                HStack(spacing: 10) {
                                    Text("G")
                                        .font(.headline.weight(.bold))
                                        .accessibilityHidden(true)
                                    Text("Continue with Google")
                                        .fontWeight(.semibold)
                                }
                                .frame(maxWidth: .infinity, minHeight: 50)
                            }
                            .buttonStyle(.bordered)
                            .tint(.primary)
                            .disabled(accountStore.isSubmitting)
                            .accessibilityIdentifier("auth-continue-google")

                            if accountStore.isSubmitting {
                                ProgressView("Signing in")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        HStack(spacing: 12) {
                            Rectangle().frame(height: 1).foregroundStyle(.quaternary)
                            Text("or use email")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize()
                            Rectangle().frame(height: 1).foregroundStyle(.quaternary)
                        }

                        VStack(spacing: 12) {
                            Button("Sign In with Email") { presentedMode = .signIn }
                                .buttonStyle(.borderedProminent)
                                .tint(DiaPilotStyle.appPrimary)
                                .controlSize(.large)
                                .frame(maxWidth: .infinity)
                                .accessibilityIdentifier("auth-email-sign-in")
                            Button("Create Account with Email") { presentedMode = .signUp }
                                .buttonStyle(.bordered)
                                .tint(DiaPilotStyle.appPrimary)
                                .controlSize(.large)
                                .frame(maxWidth: .infinity)
                                .accessibilityIdentifier("auth-email-sign-up")
                        }
                    }

                    if accountStore.supportsDeviceOnlyAccount {
                        deviceOnlyContent
                    }

                    Label(
                        "Medication and log history stays on this device when you sign out.",
                        systemImage: "lock.shield.fill"
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .diaPilotCard()
                    Spacer(minLength: 10)
                }
                .frame(maxWidth: 480)
                .padding(.horizontal, 24)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity)
            }
            .background(DiaPilotStyle.appBackground)
            .accessibilityIdentifier("authentication-gate")
        }
        .sheet(item: $presentedMode) { mode in
            AuthenticationFlowView(initialMode: mode, accountStore: accountStore)
        }
    }

    private var deviceOnlyContent: some View {
        VStack(spacing: 12) {
            Button {
                Task { await accountStore.continueOnThisDevice() }
            } label: {
                HStack(spacing: 8) {
                    if accountStore.isSubmitting { ProgressView().controlSize(.small) }
                    Text("Get Started").fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.borderedProminent)
            .tint(DiaPilotStyle.appPrimary)
            .controlSize(.large)
            .disabled(accountStore.isSubmitting)
            .accessibilityIdentifier("auth-continue-on-device")

            Text("Your profile, medications, and logs are kept privately on this iPhone. No account or internet connection is needed.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private func handleAppleCompletion(
        _ result: Result<ASAuthorization, any Error>
    ) {
        defer { appleNonce = nil }
        switch result {
        case let .success(authorization):
            guard
                let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                let tokenData = credential.identityToken,
                let token = String(data: tokenData, encoding: .utf8),
                let nonce = appleNonce
            else {
                accountStore.reportAuthenticationFailure()
                return
            }
            let displayName = credential.fullName?
                .formatted()
                .trimmingCharacters(in: .whitespacesAndNewlines)
            Task {
                await accountStore.signInWithApple(
                    idToken: token,
                    nonce: nonce,
                    displayName: displayName?.isEmpty == false ? displayName : nil
                )
            }
        case let .failure(error):
            if let authorizationError = error as? ASAuthorizationError,
               authorizationError.code == .canceled {
                return
            }
            accountStore.reportAuthenticationFailure()
        }
    }
}

struct DiaPilotBrandMark: View {
    @ScaledMetric(relativeTo: .largeTitle) private var size = 88.0

    var body: some View {
        Image("diaPilot Icon")
            .resizable()
            .renderingMode(.original)
            .scaledToFit()
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
            .accessibilityHidden(true)
    }
}

enum AppleAuthenticationNonce {
    static func make(byteCount: Int = 32) throws -> String {
        guard byteCount > 0 else { throw AppleAuthenticationNonceError.invalidByteCount }
        var bytes = [UInt8](repeating: 0, count: byteCount)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            throw AppleAuthenticationNonceError.randomGenerationFailed(status)
        }
        return Data(bytes)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}

enum AppleAuthenticationNonceError: Error, Equatable {
    case invalidByteCount
    case randomGenerationFailed(OSStatus)
}
