import SwiftUI

struct ProfileView: View {
    let accountStore: AccountStore
    @State private var presentedSheet: ProfileSheet?
    @State private var confirmsSignOut = false

    var body: some View {
        @Bindable var accountStore = accountStore

        NavigationStack {
            Group {
                switch accountStore.state {
                case .resolving, .signedOut, .error:
                    ProgressView("Checking your account")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityIdentifier("profile-resolving")
                case let .signedIn(profile):
                    SignedInProfileView(
                        profile: profile,
                        edit: { presentedSheet = .edit(profile) },
                        signOut: { confirmsSignOut = true }
                    )
                }
            }
            .background(DiaPilotStyle.appBackground)
            .navigationTitle("Profile")
        }
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case let .edit(profile):
                EditProfileView(profile: profile, accountStore: accountStore)
            }
        }
        .confirmationDialog(
            "Sign out of diaPilot?",
            isPresented: $confirmsSignOut,
            titleVisibility: .visible
        ) {
            Button("Sign Out", role: .destructive) {
                Task { await accountStore.signOut() }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Your medication and log history will remain on this device.")
        }
    }
}

private enum ProfileSheet: Identifiable {
    case edit(UserProfile)

    var id: String {
        switch self {
        case let .edit(profile): "edit-\(profile.id)"
        }
    }
}

private struct SignedInProfileView: View {
    let profile: UserProfile
    let edit: () -> Void
    let signOut: () -> Void
    @ScaledMetric(relativeTo: .title) private var avatarSize = 64.0

    var body: some View {
        List {
            Section {
                HStack(spacing: 16) {
                    Text(profile.preferredName.prefix(1).uppercased())
                        .font(.title.bold())
                        .foregroundStyle(.white)
                        .frame(width: avatarSize, height: avatarSize)
                        .background(DiaPilotStyle.appPrimary, in: .circle)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(profile.preferredName)
                            .font(.title3.bold())
                        Text(profile.email)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .padding(.vertical, 8)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(profile.preferredName), \(profile.email)")
            }

            Section("Account") {
                LabeledContent("Email", value: profile.email)
                LabeledContent(
                    "Account state",
                    value: profile.isEmailVerified ? "Email verified" : "Signed in"
                )
                Button("Edit Profile", systemImage: "pencil", action: edit)
                    .accessibilityIdentifier("profile-edit-button")
                Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive, action: signOut)
                    .accessibilityIdentifier("profile-sign-out-button")
            }

            Section("App") {
                LabeledContent("Version", value: AppVersion.displayValue)
            }

            Section {
                Text("Account identity is separate from medication records on this device.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
    }
}

private enum AppVersion {
    static var displayValue: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "\(version) (\(build))"
    }
}
