# diaPilot App Store Compliance Review

Reviewed against Apple's App Review Guidelines and App Store Connect references available on 4 September 2026. This is a product/release review, not legal or regulatory advice.

## Release classification

### P0 — must be complete before submission

1. **Production configuration and live backend must be verified.** The repository intentionally contains no production Supabase URL/publishable key, and the legal/support destinations are blank. The submitted archive must receive real non-secret public configuration through ignored local xcconfig files. Placeholder or non-functional links will fail the in-app privacy-policy requirement and can prevent review access.
2. **Deploy and exercise account deletion.** The client deletion flow and `delete-account` Edge Function are implemented. The production function must be deployed with JWT verification and server-only Apple revocation secrets, then tested using disposable email, Google, and Apple accounts. An Apple-authenticated deletion asks the user to authenticate with Apple again, exchanges the fresh authorization code on the server, verifies the Apple subject, revokes the grant, deletes the Supabase Auth user, cascades the profile, clears local data/widget/reminders, and signs out. Do not ship a build whose function is absent or whose Apple secrets are missing.
3. **Reviewer access must work.** Provide an active, verified, non-MFA review account in App Store Connect and keep Supabase/auth providers live during review.

These are external release-configuration gates, not unimplemented repository defects.

### P1 — strongly recommended before submission

1. **Legal-entity enrollment check.** Guideline 5.1.1(ix) says apps in highly regulated fields such as healthcare, or apps requiring sensitive user information, should be submitted by the legal entity providing the service rather than an individual developer. Confirm the Apple Developer account type and the actual legal operator of diaPilot. Ask Apple Developer Support or counsel if the current individual/organization status is unclear.
2. **Mandatory-login rationale.** Medication records currently remain local and Supabase is used for account identity/profile. Apple may question mandatory sign-in when significant server-backed features are limited. App Review notes explain that authentication is the account boundary used to keep local medication records separated and hidden; however, the owner should be prepared to explain why account identity is material or to add a non-account mode in a later release if Apple requests it. Do not add speculative scope before review.
3. **Hosted privacy facts.** Confirm Supabase production logging/retention, region, subprocessors, and whether IP/network data accessible to the developer must be disclosed. Client code alone cannot establish hosted settings.
4. **Manual current-build coverage.** Existing automated core-flow UI tests skip behind the real authentication gate. Perform a signed Release-candidate device pass covering medication add/edit/log/note/archive/delete/replacement, weekly schedules, account switching, widget refresh, notification denial, Apple/Google/email auth, and account deletion.
5. **Startup-store failure behavior.** `DiaPilotApp` stops with `fatalError` if the SwiftData container cannot be created. The current schema builds and tests, so this is not a confirmed V1 blocker, but a future migration failure would crash rather than show recovery guidance. Address after submission unless an RC migration test reproduces it.
6. **Trademark/artwork review.** The repository includes medication artwork and product names. Confirm the owner has rights to distribute every image/name presentation and that the images do not imply manufacturer endorsement.
7. **Legal owner decisions.** Finalize operator identity, contact, effective dates, governing law/jurisdiction, and local legal review before publishing policies.

### P2 — safe to ship and improve later

- Expand authenticated end-to-end automation with a dedicated isolated test project.
- Add a web privacy-choices portal beyond in-app deletion.
- Add richer feedback categorization/backend triage if early-user volume warrants it.
- Harden startup data-store recovery after a migration strategy is defined.
- Create marketing-overlay automation after the final localized screenshot set is approved.

## Guideline mapping

| Area | Apple concern | Current result |
|---|---|---|
| Medical safety | 1.4.1; inaccurate measurements or diagnosis/treatment claims receive greater scrutiny | No glucose measurement, diagnosis, treatment, emergency monitoring, or dose calculation. Metadata and legal copy repeatedly state the limits. Pass, subject to truthful marketing. |
| Complete/reviewable build | Before You Submit; backend must be live and reviewer gets full access | Code builds, but production config/reviewer account are owner gates. P0 external action. |
| Accurate metadata | 2.3.1, 2.3.7, 2.3.12 | Copy describes implemented behavior and avoids treatment/adherence guarantees. Pass. |
| Background behavior | 2.5.4 | No broad background mode. Reminders use intended local notification/AlarmKit mechanisms. Pass. |
| Widgets/extensions | 2.5.16 | Widget content is directly related to medication tracking, uses app deep links, and contains no advertising. Pass. |
| Notifications | 4.5.4 | Not required for core logging. User opts in through medication settings; denial does not block the app. Generic content avoids medicine names. Pass. |
| Login services | 4.8 | Google is accompanied by equivalent native Sign in with Apple. Email/password also exists. Pass after provider configuration. |
| Privacy policy | 5.1.1(i) | English/Hebrew policies exist and Settings surfaces configurable links. Public URL/configuration still required. |
| Data minimization | 5.1.1(ii–iv) | Only account/email/name are sent for authentication/profile. Medication data stays on-device; no unrelated permissions. Pass. |
| Account deletion | 5.1.1(v) and Apple's account-deletion guidance | In-app permanent deletion implemented. Server-side admin credentials remain off-device. Apple grant revocation included. Requires deployment and disposable-account testing. |
| Social credential revocation | 5.1.1(v), TN3194 | Apple deletion reauthenticates and calls Apple's token revocation endpoint. Supabase deletion removes app sessions/identities. The app does not use provider APIs after authentication. Verify live. |
| Health/privacy disclosure | App Privacy Details | Current proposal discloses name, email, user ID; medication/notes are on-device and not “collected” under Apple's definition. Hosted/support practices require owner confirmation. |
| User-generated content | 1.2 | Notes are private local entries, not posted or shared with a community. Public UGC moderation requirements do not apply. |
| Highly regulated field | 5.1.1(ix) | Potential enrollment/account-type review risk. Owner/legal confirmation required. |

## Medical-language review

No current product copy found that promises diagnosis, glucose management, automatic dosing, emergency prevention, or guaranteed adherence. The app calls AlarmKit presentations “priority reminders” and explicitly states that iOS permissions, Focus, mute behavior, and system restrictions control delivery. Continue to avoid these claims in website/community material:

- calculates or recommends insulin/medication doses;
- prevents hypoglycemia, hyperglycemia, missed doses, or emergencies;
- monitors a person or condition;
- guarantees that a notification/alarm will be delivered;
- replaces a prescription, clinician, emergency service, or medical advice.

## Permission / Info.plist review

- **Notifications:** used, requested at the point a user enables reminders. No Info.plist purpose string is required for standard local notifications.
- **AlarmKit:** used only on iOS 26+ for priority reminders; `NSAlarmKitUsageDescription` exists and accurately describes the purpose.
- **HealthKit:** absent; no entitlement or purpose string.
- **Camera / Photos / Contacts / Location / Microphone:** absent; no stale usage strings.
- **Tracking:** no ATT usage description because no tracking SDK or tracking behavior exists.
- **Background modes:** none requested.

No stale protected-resource permission key was identified.

## Regulated-medical-device declaration

App Store Connect now requires a declaration for apps categorized Medical or Health & Fitness in the EU/EEA, UK, or US. The current intended use is organization and reminder support; no regulated measurement, diagnosis, prevention, monitoring, or treatment functionality was identified. The proposed answer is **No**, but the legal operator must make and own this regulatory determination for every selected storefront.

## Sources

- [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [Offering account deletion in your app](https://developer.apple.com/support/offering-account-deletion-in-your-app/)
- [TN3194: account deletion and Sign in with Apple token revocation](https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple)
- [App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/)
- [Regulated medical device declaration](https://developer.apple.com/help/app-store-connect/manage-app-information/declare-regulated-medical-device-status)
