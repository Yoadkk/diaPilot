# Proposed Apple App Privacy Answers

Prepared from the current iOS source and resolved dependencies on 4 September 2026. Apple defines “collect” as transmitting data off the device in a form accessible to the developer or a partner for longer than needed to service a real-time request. Data used only on the device is not collected for the App Privacy label.

## Recommended selections

| Apple data type | Collected | Linked to identity | Tracking | Purpose | Code evidence | Confidence |
|---|---:|---:|---:|---|---|---|
| Contact Info — Email Address | Yes | Yes | No | App Functionality: account creation, authentication, verification, recovery | `SupabaseAccountRepository.signUp`, `signIn`, `requestPasswordReset`; Supabase Auth | High |
| Contact Info — Name | Yes, optional | Yes | No | App Functionality: display name and account profile | `signUp(displayName:)`, Apple credential full name, `profiles.display_name` | High |
| Identifiers — User ID | Yes | Yes | No | App Functionality: authenticate, isolate account/profile data, delete account | Supabase `User.id`, `profiles.id`, authenticated owner UUID | High |
| User Content — Customer Support | Owner confirmation | Usually yes | No | App Functionality: respond to a support/feedback request | Settings opens a configured feedback URL or user-visible email draft | Medium |
| Diagnostics — Other Diagnostic Data | Owner confirmation | Depends on support setup | No | App Functionality: optional troubleshooting | Feedback draft contains app version/build, iOS version, and device model | Medium |
| Health & Fitness — Health | No in current build | No | No | Processed on device for app functionality; not uploaded | Medication, dose, schedule, expiration, and log models use local SwiftData; no cloud medication repository implementation | High |
| User Content — Other User Content | No in current build | No | No | Notes are processed on device only | `MedicationUseLog.note`, local repository, no upload path | High |
| Device ID | No evidence | No | No | — | No IDFA/AdSupport/identifier-for-vendor collection path | High |
| Usage Data — Product Interaction | No | No | No | — | No analytics SDK or event pipeline | High |
| Diagnostics — Crash Data | No | No | No | — | No third-party crash-reporting SDK | High |
| Diagnostics — Performance Data | No | No | No | — | No performance telemetry SDK | High |
| Location — Precise / Coarse | No | No | No | — | No Core Location import or usage description | High |
| Contacts | No | No | No | — | No Contacts import or usage description | High |
| Photos or Videos | No | No | No | — | No Photos permission or upload path | High |
| Audio Data | No | No | No | — | No microphone permission or recording path | High |
| Sensitive Info | No | No | No | — | No requested sensitive-demographic fields | High |
| Purchases / Financial Info | No | No | No | — | No StoreKit, payments, or subscription code | High |
| Advertising Data | No | No | No | — | No advertising SDK | High |
| Browsing History / Search History | No | No | No | — | OAuth/legal/support navigation is not retained as browsing history | High |
| Other Data Types | No evidence | No | No | — | No additional app telemetry or cloud model | Medium |

## Apple questionnaire entry sequence

Select **Yes, data is collected** because account data is stored by Supabase.

Select these data types:

1. **Contact Info → Name**
   - Used for App Functionality.
   - Linked to the user's identity: Yes.
   - Used for tracking: No.
2. **Contact Info → Email Address**
   - Used for App Functionality.
   - Linked to the user's identity: Yes.
   - Used for tracking: No.
3. **Identifiers → User ID**
   - Used for App Functionality.
   - Linked to the user's identity: Yes.
   - Used for tracking: No.

Add **User Content → Customer Support** and possibly **Diagnostics → Other Diagnostic Data** if the final support/feedback destination retains submissions and the owner does not rely on Apple's optional-disclosure exception. The current mailto flow is optional, initiated each time by the user, and displays the diagnostic text before sending; that may meet Apple's optional-disclosure criteria. Confirm the actual feedback URL, form fields, retention, and account-name presentation before deciding.

Do **not** select Health merely because the app processes medication data locally. Apple's guidance says data processed only on the device is not collected. If medication/log sync, remote backup, analytics, or support auto-upload is enabled later, update the label before releasing that version.

## Local information that is outside the current label

The following health-related information is stored locally and is important to the privacy policy even though it is not “collected” for Apple's label:

- medication and pen names/details;
- opening, printed expiration, in-use expiration, and expected-ending dates;
- planned or as-needed pattern and daily/weekly schedule;
- dose/use logs, quantities, timestamps, and user notes;
- reminder/alarm settings; and
- widget snapshot content.

The widget snapshot contains an owner UUID and medication presentation data in the App Group container. It remains on the same device, uses file protection, and is cleared when the authenticated session is deactivated.

## Dependency inspection

- Direct third-party dependency: `supabase-swift` 2.54.1 for Auth, Functions, and profile database calls.
- Transitive packages: Swift Crypto, Swift ASN.1, Swift HTTP Types, Swift Clocks, Swift Concurrency Extras, and XCTest Dynamic Overlay.
- No Firebase, Google Analytics, Meta SDK, advertising network, Sentry, Crashlytics, Mixpanel, Amplitude, or similar SDK was resolved.
- Swift Crypto includes privacy manifests declaring no tracking, no collected data, and no required-reason API entries. No separate privacy manifest was found in the resolved Supabase package.
- Apple services used directly: AuthenticationServices, UserNotifications, AlarmKit, WidgetKit, SwiftData, and App Groups. Apple states developers are not responsible for disclosing information collected independently by Apple.

## Owner confirmations required

Before completing App Privacy in App Store Connect, confirm:

1. Supabase's production Auth logging and project log-retention settings, especially whether IP address or device/network metadata is retained and accessible. The client source cannot prove the hosted project's configuration. If IP data is retained, classify it according to Apple's current guidance and its actual use.
2. The final support/feedback processor, fields, retention, privacy policy, and whether diagnostic text is retained.
3. That no server trigger, Edge Function, proxy, or dashboard process outside this repository copies medication or log data.
4. That no analytics/crash SDK or remote configuration is injected into the archive outside the checked dependency graph.
5. That the production privacy practices match both English and Hebrew policies.

## Evidence index

- Account implementation: `DiaPilot/Infrastructure/Cloud/SupabaseAccountRepository.swift`
- Supabase config: `DiaPilot/Infrastructure/Cloud/SupabaseConfiguration.swift`
- Local storage: `DiaPilot/Infrastructure/Local/Repositories/SwiftDataMedicationRepository.swift`
- Ownership boundary: `DiaPilot/Application/MedicationStore.swift`
- Widget snapshot: `DiaPilot/WidgetSupport/MedicationWidgetSnapshot.swift`
- Feedback draft: `DiaPilot/Features/Profile/ProfileView.swift`
- Packages: `project.yml` and `Package.resolved`

## Apple reference

[App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/)
