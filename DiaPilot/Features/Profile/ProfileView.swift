import AuthenticationServices
import SwiftUI
import UIKit

struct SettingsView: View {
    let accountStore: AccountStore
    let store: MedicationStore
    @State private var presentedSheet: SettingsSheet?
    @State private var confirmsSignOut = false
    @State private var confirmsAccountDeletion = false
    @AppStorage(
        AppPreferences.appearanceKey,
        store: AppPreferences.sharedDefaults
    ) private var appearanceRaw = AppAppearance.system.rawValue
    @AppStorage(
        AppPreferences.languageKey,
        store: AppPreferences.sharedDefaults
    ) private var languageRaw = AppLanguage.system.rawValue
    @AppStorage(
        AppPreferences.glucoseUnitKey,
        store: AppPreferences.sharedDefaults
    ) private var glucoseUnitRaw = GlucoseUnit.default.rawValue

    var body: some View {
        NavigationStack {
            Group {
                switch accountStore.state {
                case .resolving, .signedOut, .error:
                    ProgressView("Checking your account")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityIdentifier("profile-resolving")
                case let .signedIn(profile):
                    settingsList(profile: profile)
                }
            }
            .background(DiaPilotStyle.appBackground)
            .navigationTitle("Settings")
            .task { await store.refreshReminderDiagnostics() }
            .navigationDestination(for: SettingsDestination.self) { destination in
                switch destination {
                case .notifications:
                    MedicationNotificationSettingsView(store: store)
                }
            }
        }
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case let .editProfile(profile):
                EditProfileView(profile: profile, accountStore: accountStore)
            case .deleteAppleAccount:
                AppleAccountDeletionView(accountStore: accountStore)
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
        .confirmationDialog(
            "Permanently delete your account?",
            isPresented: $confirmsAccountDeletion,
            titleVisibility: .visible
        ) {
            Button("Delete Account", role: .destructive) {
                Task { await accountStore.deleteAccount() }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            if isDeviceOnlyProfile {
                Text("This permanently deletes your profile and all of its medication and log data from this device. This cannot be undone.")
            } else {
                Text("This permanently deletes your diaPilot account and its associated cloud profile. Medication and log data for this account will also be removed from this device. This cannot be undone.")
            }
        }
    }

    private var isDeviceOnlyProfile: Bool {
        if case let .signedIn(profile) = accountStore.state { return profile.isDeviceOnly }
        return false
    }

    private func settingsList(profile: UserProfile) -> some View {
        List {
            Section("Profile") {
                ProfileSummary(profile: profile)
                LabeledContent("Name", value: profile.preferredName)
                if !profile.email.isEmpty {
                    LabeledContent("Email", value: profile.email)
                }
                LabeledContent("Account information") {
                    if profile.isDeviceOnly {
                        Text("Stored on this device")
                    } else if profile.isEmailVerified {
                        Text("Email verified")
                    } else {
                        Text("Signed in")
                    }
                }
                Button("Edit Profile", systemImage: "pencil") {
                    presentedSheet = .editProfile(profile)
                }
                .accessibilityIdentifier("profile-edit-button")
            }

            Section("Appearance") {
                Picker("Appearance", selection: $appearanceRaw) {
                    ForEach(AppAppearance.allCases) { option in
                        Text(option.title).tag(option.rawValue)
                    }
                }
                .accessibilityIdentifier("settings-appearance-picker")
            }

            Section {
                NavigationLink(value: SettingsDestination.notifications) {
                    HStack(spacing: DPSpacing.m) {
                        Label("Medication Reminders", systemImage: "bell.badge.fill")
                        Spacer(minLength: DPSpacing.s)
                        ReminderStatusSummary(diagnostics: store.reminderDiagnostics)
                    }
                }
                .accessibilityIdentifier("settings-reminders")
            } header: {
                Text("Reminders")
            } footer: {
                if store.reminderDiagnostics.issue != nil {
                    Text("Reminders need attention. Open Medication Reminders for details.")
                }
            }

            Section("Language") {
                Picker("Language", selection: $languageRaw) {
                    ForEach(AppLanguage.allCases) { option in
                        Text(option.title).tag(option.rawValue)
                    }
                }
                .accessibilityIdentifier("settings-language-picker")
            }

            Section {
                Picker("Glucose unit", selection: $glucoseUnitRaw) {
                    ForEach(GlucoseUnit.allCases) { unit in
                        Text(unit.symbol).tag(unit.rawValue)
                    }
                }
                .accessibilityIdentifier("settings-glucose-unit-picker")
            } header: {
                Text("Units")
            } footer: {
                Text("Dose units come from each medication’s catalog entry and can’t be changed, so records stay accurate. The glucose unit is used wherever glucose values are shown.")
            }

            Section {
                Label("Medication records, schedules, and reminders are stored and calculated on this iPhone.", systemImage: "iphone")
                Label("Analytics are computed on-device. diaPilot has no advertising or behavioral tracking.", systemImage: "chart.bar.xaxis")
                Label("Notifications on the Lock Screen never show medication names.", systemImage: "lock.fill")
            } header: {
                Text("Privacy")
            }
            .font(DPFont.caption)
            .foregroundStyle(DPColor.textSecondary)

            Section("Account") {
                Button(
                    "Sign Out",
                    systemImage: "rectangle.portrait.and.arrow.right",
                    role: .destructive
                ) {
                    confirmsSignOut = true
                }
                .accessibilityIdentifier("profile-sign-out-button")

                Button("Delete Account", systemImage: "person.crop.circle.badge.minus", role: .destructive) {
                    if profile.authenticationProvider == .apple {
                        presentedSheet = .deleteAppleAccount
                    } else {
                        confirmsAccountDeletion = true
                    }
                }
                .disabled(accountStore.isSubmitting)
                .accessibilityIdentifier("profile-delete-account-button")
            }

            Section("App") {
                LabeledContent("Version", value: AppVersion.displayValue)
            }

            Section("Support & Legal") {
                releaseLink(
                    title: "Privacy Policy",
                    systemImage: "hand.raised.fill",
                    url: ReleaseLinks.privacyPolicyURL
                )
                releaseLink(
                    title: "Terms of Use",
                    systemImage: "doc.text.fill",
                    url: ReleaseLinks.termsOfUseURL
                )
                releaseLink(
                    title: "Contact Support",
                    systemImage: "questionmark.circle.fill",
                    url: ReleaseLinks.supportURL
                )
                releaseLink(
                    title: "Send Feedback",
                    systemImage: "envelope.fill",
                    url: ReleaseLinks.feedbackURL
                )
            }

            Section {
                Group {
                    if profile.isDeviceOnly {
                        Text("Medication records are stored only on this device. Signing out keeps them here for when you return.")
                    } else {
                        Text("Account identity is separate from medication records on this device.")
                    }
                }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private func releaseLink(
        title: LocalizedStringResource,
        systemImage: String,
        url: URL?
    ) -> some View {
        if let url {
            Link(destination: url) {
                Label(title, systemImage: systemImage)
            }
        } else {
            LabeledContent {
                Text("Not configured")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } label: {
                Label(title, systemImage: systemImage)
            }
            .accessibilityHint("This destination must be configured before release.")
        }
    }
}

private enum SettingsDestination: Hashable {
    case notifications
}

private enum SettingsSheet: Identifiable {
    case editProfile(UserProfile)
    case deleteAppleAccount

    var id: String {
        switch self {
        case let .editProfile(profile): "edit-\(profile.id)"
        case .deleteAppleAccount: "delete-apple-account"
        }
    }
}

private struct ProfileSummary: View {
    let profile: UserProfile
    @ScaledMetric(relativeTo: .title) private var avatarSize = 58.0

    var body: some View {
        HStack(spacing: 14) {
            Text(profile.preferredName.prefix(1).uppercased())
                .font(.title.bold())
                .foregroundStyle(.white)
                .frame(width: avatarSize, height: avatarSize)
                .background(DiaPilotStyle.appPrimary, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(profile.preferredName)
                    .font(.headline)
                if !profile.email.isEmpty {
                    Text(profile.email)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            profile.email.isEmpty
                ? Text(profile.preferredName)
                : Text("\(profile.preferredName), \(profile.email)")
        )
    }
}

private struct AppleAccountDeletionView: View {
    let accountStore: AccountStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var nonce: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                Label("Permanently delete your account?", systemImage: "exclamationmark.triangle.fill")
                    .font(.title2.bold())
                    .foregroundStyle(.red)
                Text("This permanently deletes your diaPilot account and its associated cloud profile. Medication and log data for this account will also be removed from this device. This cannot be undone.")
                    .foregroundStyle(.secondary)
                Text("Continue with Apple to confirm your identity and revoke diaPilot’s Sign in with Apple access before deletion.")
                    .font(.callout)

                SignInWithAppleButton(.continue) { request in
                    do {
                        let newNonce = try AppleAuthenticationNonce.make()
                        nonce = newNonce
                        request.nonce = AppleAuthenticationNonce.sha256(newNonce)
                    } catch {
                        nonce = nil
                        accountStore.reportAuthenticationFailure()
                    }
                } onCompletion: { result in
                    handleCompletion(result)
                }
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(maxWidth: .infinity, minHeight: 52)
                .clipShape(.rect(cornerRadius: 12))
                .disabled(accountStore.isSubmitting)
                .accessibilityIdentifier("profile-confirm-apple-account-deletion")

                if accountStore.isSubmitting {
                    ProgressView("Deleting account…")
                        .frame(maxWidth: .infinity)
                }
                Spacer()
            }
            .padding(24)
            .background(DiaPilotStyle.appBackground)
            .navigationTitle("Delete Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(accountStore.isSubmitting)
                }
            }
        }
        .interactiveDismissDisabled(accountStore.isSubmitting)
    }

    private func handleCompletion(_ result: Result<ASAuthorization, any Error>) {
        defer { nonce = nil }
        switch result {
        case let .success(authorization):
            guard
                nonce != nil,
                let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                let codeData = credential.authorizationCode,
                let code = String(data: codeData, encoding: .utf8),
                !code.isEmpty
            else {
                accountStore.reportAuthenticationFailure()
                return
            }
            Task {
                if await accountStore.deleteAccount(appleAuthorizationCode: code) {
                    dismiss()
                }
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

private struct ReminderStatusSummary: View {
    let diagnostics: ReminderDiagnostics

    var body: some View {
        let locale = AppPreferences.localizationLocale
        Group {
            if diagnostics.issue != nil {
                StatusBadge(
                    title: String(localized: "Needs attention", locale: locale),
                    systemImage: "exclamationmark.circle.fill",
                    foreground: DPColor.warning,
                    background: DPColor.warningSoft
                )
            } else if diagnostics.remindersRequested == 0 {
                Text("Off")
                    .font(DPFont.caption)
                    .foregroundStyle(DPColor.textSecondary)
            } else {
                Text("On")
                    .font(DPFont.caption)
                    .foregroundStyle(DPColor.textSecondary)
            }
        }
    }
}

/// Reminder configuration and honest diagnostics: permission state, what is scheduled,
/// and any scheduling problem. Scheduled requests are never described as delivered.
private struct MedicationNotificationSettingsView: View {
    let store: MedicationStore
    @Environment(\.openURL) private var openURL
    @AppStorage(
        AppPreferences.reminderSoundKey,
        store: AppPreferences.sharedDefaults
    ) private var soundRaw = ReminderSound.default.rawValue
    @State private var testResult: TestNotificationResult?
    @State private var isWorking = false

    var body: some View {
        let diagnostics = store.reminderDiagnostics
        let locale = AppPreferences.localizationLocale
        List {
            Section {
                LabeledContent("Notification permission") {
                    Text(permissionText(diagnostics.settings.authorization))
                        .foregroundStyle(diagnostics.settings.authorization.allowsScheduling ? DPColor.success : DPColor.warning)
                }
                if diagnostics.settings.authorization == .notDetermined {
                    Button("Allow Notifications", systemImage: "bell") {
                        Task {
                            isWorking = true
                            _ = await store.requestReminderAuthorization()
                            await store.refreshNotificationSchedules()
                            isWorking = false
                        }
                    }
                    .disabled(isWorking)
                } else {
                    Button("Open Notification Settings", systemImage: "gear") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                            openURL(url)
                        }
                    }
                }
                if diagnostics.settings.authorization.allowsScheduling {
                    LabeledContent("Banners and Lock Screen") {
                        Text(diagnostics.settings.alertsEnabled || diagnostics.settings.lockScreenEnabled
                             ? String(localized: "On", locale: locale)
                             : String(localized: "Off", locale: locale))
                    }
                    LabeledContent("Sounds") {
                        Text(diagnostics.settings.soundsEnabled
                             ? String(localized: "On", locale: locale)
                             : String(localized: "Off", locale: locale))
                    }
                }
            } header: {
                Text("Permission")
            } footer: {
                if let issue = diagnostics.issue {
                    Text(issueExplanation(issue))
                }
            }

            Section {
                LabeledContent("Medications with reminders", value: diagnostics.remindersRequested.formatted(.number.locale(locale)))
                LabeledContent("Pending requests", value: diagnostics.pendingCount.formatted(.number.locale(locale)))
                LabeledContent("Next scheduled") {
                    Text(diagnostics.nextReminder.map { $0.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute().locale(locale)) } ?? "—")
                }
                LabeledContent("Scheduled through") {
                    Text(diagnostics.scheduledThrough.map { $0.formatted(.dateTime.month(.abbreviated).day().hour().minute().locale(locale)) } ?? "—")
                }
                if diagnostics.failedCount > 0 {
                    LabeledContent("Scheduling errors", value: diagnostics.failedCount.formatted(.number.locale(locale)))
                    if let error = diagnostics.lastErrorDescription {
                        Text(error)
                            .font(DPFont.micro)
                            .foregroundStyle(DPColor.textSecondary)
                    }
                }
                if diagnostics.truncatedCount > 0 {
                    LabeledContent("Waiting for space", value: diagnostics.truncatedCount.formatted(.number.locale(locale)))
                }
                if let message = store.priorityReminderIssue {
                    Text(message)
                        .font(DPFont.micro)
                        .foregroundStyle(DPColor.warning)
                }
                Button("Refresh Status", systemImage: "arrow.clockwise") {
                    Task {
                        isWorking = true
                        await store.refreshNotificationSchedules()
                        await store.refreshReminderDiagnostics()
                        isWorking = false
                    }
                }
                .disabled(isWorking)
            } header: {
                Text("Status")
            } footer: {
                Text("“Scheduled” means iOS accepted the request. diaPilot can’t confirm that a notification was delivered or seen. Reminders are planned a week ahead and refreshed each time you open the app.")
            }

            Section {
                Button("Send Test Notification", systemImage: "paperplane") {
                    Task {
                        isWorking = true
                        testResult = await store.sendTestNotification()
                        await store.refreshReminderDiagnostics()
                        isWorking = false
                    }
                }
                .disabled(isWorking)
                .accessibilityIdentifier("settings-test-notification")
                if let testResult {
                    Text(testResultText(testResult))
                        .font(DPFont.caption)
                        .foregroundStyle(testResult == .scheduled ? DPColor.textSecondary : DPColor.warning)
                }
            } footer: {
                Text("Schedules a notification for about 5 seconds from now. Lock your iPhone or leave diaPilot open to see it.")
            }

            Section {
                Picker("Sound", selection: $soundRaw) {
                    ForEach(ReminderSound.allCases) { sound in
                        Text(sound.title).tag(sound.rawValue)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .accessibilityIdentifier("settings-reminder-sound-picker")
            } header: {
                Text("Reminder Sound")
            } footer: {
                Text("Changing the sound reschedules pending medication notifications. Apple controls the sound used by system-alarm presentations on supported iOS versions.")
            }

            Section {
                Label("Turn reminders on or off for each Planned medication from its Edit screen.", systemImage: "slider.horizontal.3")
                Label("A reminder fires at each planned time. Logging or skipping that dose removes it; a check-in follows if a day’s planned doses aren’t recorded.", systemImage: "calendar.badge.clock")
                Label("Snooze delays one reminder by a fixed number of minutes. The planned time itself doesn’t change.", systemImage: "zzz")
                Label("diaPilot can’t bypass Silent mode, Focus, or other iOS notification settings, and doesn’t use Critical Alerts.", systemImage: "info.circle")
            } header: {
                Text("How reminders work")
            }
            .font(DPFont.caption)
            .foregroundStyle(DPColor.textSecondary)
        }
        .navigationTitle("Medication Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .task { await store.refreshReminderDiagnostics() }
        .refreshable {
            await store.refreshNotificationSchedules()
            await store.refreshReminderDiagnostics()
        }
        .onChange(of: soundRaw) {
            Task { await store.refreshNotificationSchedules() }
        }
    }

    private func permissionText(_ state: NotificationAuthorizationState) -> String {
        let locale = AppPreferences.localizationLocale
        return switch state {
        case .authorized: String(localized: "Allowed", locale: locale)
        case .provisional: String(localized: "Delivered quietly", locale: locale)
        case .ephemeral: String(localized: "Allowed temporarily", locale: locale)
        case .denied: String(localized: "Turned off", locale: locale)
        case .notDetermined: String(localized: "Not requested", locale: locale)
        }
    }

    private func issueExplanation(_ issue: ReminderIssue) -> String {
        let locale = AppPreferences.localizationLocale
        return switch issue {
        case .permissionNotRequested:
            String(localized: "diaPilot needs permission before any reminder can be scheduled.", locale: locale)
        case .permissionDenied:
            String(localized: "Notifications are off for diaPilot in iOS Settings, so no reminders are scheduled.", locale: locale)
        case .alertsDisabled:
            String(localized: "Banners and the Lock Screen are off, so reminders only appear in Notification Center.", locale: locale)
        case let .schedulingFailed(count):
            String(localized: "iOS rejected \(count) reminder requests. Tap Refresh Status to try again.", locale: locale)
        case let .budgetExceeded(count):
            String(localized: "iOS allows 64 pending notifications per app. \(count) later reminders will be scheduled as earlier ones pass.", locale: locale)
        }
    }

    private func testResultText(_ result: TestNotificationResult) -> String {
        let locale = AppPreferences.localizationLocale
        return switch result {
        case .scheduled:
            String(localized: "Test notification scheduled. If it doesn’t appear, check Focus and notification settings.", locale: locale)
        case .notAuthorized:
            String(localized: "Notifications aren’t allowed for diaPilot, so the test couldn’t be scheduled.", locale: locale)
        case .failed:
            String(localized: "iOS didn’t accept the test notification. Try again.", locale: locale)
        }
    }
}

private enum AppVersion {
    static var displayValue: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "\(version) (\(build))"
    }
}

private enum ReleaseLinks {
    static let privacyPolicyURL = configuredURL(for: "DiaPilotPrivacyPolicyURL")
    static let termsOfUseURL = configuredURL(for: "DiaPilotTermsOfUseURL")
    static let supportURL = configuredURL(for: "DiaPilotSupportURL")
    static let feedbackURL = configuredURL(for: "DiaPilotFeedbackURL") ?? feedbackEmailURL

    private static var feedbackEmailURL: URL? {
        guard let email = configuredValue(for: "DiaPilotSupportEmail"), email.contains("@") else {
            return nil
        }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = email
        components.queryItems = [
            URLQueryItem(name: "subject", value: "diaPilot feedback"),
            URLQueryItem(
                name: "body",
                value: """
                Feedback type: Bug / Feature request / General feedback

                What happened or what would you like to suggest?


                App version: \(AppVersion.displayValue)
                iOS version: \(UIDevice.current.systemVersion)
                Device model: \(deviceModel)

                Please do not include medication or other health information unless it is necessary to explain the issue.
                """
            )
        ]
        return components.url
    }

    private static func configuredURL(for key: String) -> URL? {
        guard let value = configuredValue(for: key),
              let url = URL(string: value),
              ["https", "mailto"].contains(url.scheme?.lowercased() ?? "")
        else { return nil }
        return url
    }

    private static func configuredValue(for key: String) -> String? {
        let value = (Bundle.main.object(forInfoDictionaryKey: key) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !value.isEmpty, !value.hasPrefix("$("), !value.contains("YOUR_DOMAIN") else {
            return nil
        }
        return value
    }

    private static var deviceModel: String {
        var info = utsname()
        uname(&info)
        return withUnsafePointer(to: &info.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(cString: $0)
            }
        }
    }
}
