import SwiftUI

struct EditProfileView: View {
    @Environment(\.dismiss) private var dismiss
    let accountStore: AccountStore
    @State private var displayName: String
    @FocusState private var displayNameIsFocused: Bool

    init(profile: UserProfile, accountStore: AccountStore) {
        self.accountStore = accountStore
        _displayName = State(initialValue: profile.displayName ?? profile.preferredName)
    }

    var body: some View {
        @Bindable var accountStore = accountStore

        NavigationStack {
            Form {
                Section {
                    TextField("Display name", text: $displayName)
                        .textContentType(.name)
                        .focused($displayNameIsFocused)
                        .submitLabel(.done)
                        .onSubmit { Task { await save() } }
                        .accessibilityIdentifier("profile-display-name-field")
                } header: {
                    Text("Profile")
                } footer: {
                    Text("Your display name is not used for medication ownership or account authorization.")
                }
            }
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(accountStore.isSubmitting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .fontWeight(.semibold)
                        .disabled(accountStore.isSubmitting)
                        .accessibilityIdentifier("profile-save-button")
                }
            }
            .interactiveDismissDisabled(accountStore.isSubmitting)
            .overlay { if accountStore.isSubmitting { ProgressView("Saving profile") } }
        }
        .tint(DiaPilotStyle.appPrimary)
        .alert(item: $accountStore.notice) { notice in
            Alert(
                title: Text(notice.title),
                message: Text(notice.message),
                dismissButton: .default(Text("OK")) { accountStore.dismissNotice() }
            )
        }
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-ui-test-prefill-profile-edit") {
                displayName = "Updated Pilot"
            }
            #endif
        }
    }

    private func save() async {
        displayNameIsFocused = false
        if await accountStore.updateDisplayName(displayName) { dismiss() }
    }
}
