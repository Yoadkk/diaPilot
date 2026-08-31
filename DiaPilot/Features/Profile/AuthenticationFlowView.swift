import SwiftUI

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
            .background(DiaPilotStyle.canvas)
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
        .tint(DiaPilotStyle.teal)
        .alert(item: $accountStore.notice) { notice in
            Alert(
                title: Text(notice.title),
                message: Text(notice.message),
                dismissButton: .default(Text("OK")) { accountStore.dismissNotice() }
            )
        }
        .onAppear { configureUITestFieldsIfNeeded() }
    }

    private var title: String {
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
                Text("The email link returns to DiaPilot so you can choose a new password.")
            }
        }
    }

    private func accountIntroduction(title: String, message: String) -> some View {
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
        title: String,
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
                Text(accountStore.isSubmitting ? "Please wait…" : title).fontWeight(.semibold)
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
