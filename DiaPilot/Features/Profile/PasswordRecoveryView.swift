import SwiftUI

struct PasswordRecoveryView: View {
    let accountStore: AccountStore
    @State private var password = ""
    @State private var confirmation = ""
    @FocusState private var focusedField: Field?

    private enum Field: Hashable { case password, confirmation }

    var body: some View {
        @Bindable var accountStore = accountStore

        NavigationStack {
            Form {
                Section {
                    Text("Choose a new password")
                        .font(.title2.bold())
                    Text("The reset link has been verified. Enter a new password for your account.")
                        .foregroundStyle(.secondary)
                }
                Section {
                    SecureField("New password", text: $password)
                        .textContentType(.newPassword)
                        .focused($focusedField, equals: .password)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .confirmation }
                        .accessibilityIdentifier("account-new-password-field")
                    SecureField("Confirm new password", text: $confirmation)
                        .textContentType(.newPassword)
                        .focused($focusedField, equals: .confirmation)
                        .submitLabel(.go)
                        .accessibilityIdentifier("account-confirm-password-field")
                } footer: {
                    Text(AccountInputValidator.passwordRequirement)
                }
                Section {
                    Button {
                        focusedField = nil
                        Task {
                            await accountStore.updateRecoveredPassword(
                                password,
                                confirmation: confirmation
                            )
                        }
                    } label: {
                        Text(accountStore.isSubmitting ? "Updating…" : "Update Password")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(accountStore.isSubmitting)
                    .accessibilityIdentifier("account-update-password-button")
                }
            }
            .navigationTitle("Reset Password")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled()
        }
        .tint(DiaPilotStyle.appPrimary)
        .alert(item: $accountStore.notice) { notice in
            Alert(
                title: Text(notice.title),
                message: Text(notice.message),
                dismissButton: .default(Text("OK")) { accountStore.dismissNotice() }
            )
        }
    }
}
