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
                case .resolving:
                    ProgressView("Checking your account")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityIdentifier("profile-resolving")
                case .signedOut:
                    SignedOutProfileView(
                        signIn: { presentedSheet = .authentication(.signIn) },
                        createAccount: { presentedSheet = .authentication(.signUp) }
                    )
                case let .signedIn(profile):
                    SignedInProfileView(
                        profile: profile,
                        edit: { presentedSheet = .edit(profile) },
                        signOut: { confirmsSignOut = true }
                    )
                }
            }
            .background(DiaPilotStyle.canvas)
            .navigationTitle("Profile")
        }
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case let .authentication(mode):
                AuthenticationFlowView(initialMode: mode, accountStore: accountStore)
            case let .edit(profile):
                EditProfileView(profile: profile, accountStore: accountStore)
            }
        }
        .confirmationDialog(
            "Sign out of DiaPilot?",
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
        .alert(item: $accountStore.notice) { notice in
            Alert(
                title: Text(notice.title),
                message: Text(notice.message),
                dismissButton: .default(Text("OK")) { accountStore.dismissNotice() }
            )
        }
    }
}

private enum ProfileSheet: Identifiable {
    case authentication(AuthenticationMode)
    case edit(UserProfile)

    var id: String {
        switch self {
        case let .authentication(mode): "authentication-\(mode.rawValue)"
        case let .edit(profile): "edit-\(profile.id)"
        }
    }
}

private struct SignedOutProfileView: View {
    let signIn: () -> Void
    let createAccount: () -> Void
    @ScaledMetric(relativeTo: .largeTitle) private var symbolSize = 62.0

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: symbolSize, weight: .regular))
                    .foregroundStyle(DiaPilotStyle.teal)
                    .accessibilityHidden(true)

                VStack(spacing: 8) {
                    Text("Your DiaPilot account")
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                    Text("Keep using medication tracking locally. An account prepares DiaPilot for secure device sync and future sharing or integrations when those features arrive.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 12) {
                    Button("Sign In", action: signIn)
                        .buttonStyle(.borderedProminent)
                        .tint(DiaPilotStyle.teal)
                        .controlSize(.large)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("profile-sign-in")
                    Button("Create Account", action: createAccount)
                        .buttonStyle(.bordered)
                        .tint(DiaPilotStyle.teal)
                        .controlSize(.large)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("profile-create-account")
                }

                Label(
                    "Signing in never uploads, merges, or removes local medication history.",
                    systemImage: "iphone.and.arrow.forward"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .diaPilotCard()
            }
            .padding(.horizontal, 24)
            .padding(.top, 36)
            .padding(.bottom, 32)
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
                        .background(DiaPilotStyle.teal, in: .circle)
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
