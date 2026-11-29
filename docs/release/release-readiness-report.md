# diaPilot Release Readiness Report

Audit date: 4 September 2026  
Candidate: `0.1.0 (1)`  
Verdict: **READY AFTER OWNER CONFIGURATION**

## Executive summary

The repository has no confirmed code-level P0 defect after this sprint. The previously missing in-app account deletion capability was implemented end to end, including owner-scoped local deletion, protected widget/reminder cleanup, server-side Supabase Auth deletion, and Sign in with Apple token revocation support. Release builds, unit tests, the available UI tests, the widget extension, and an unsigned generic iOS archive pass locally.

The candidate is not ready to upload unchanged because several release gates exist outside the repository: the account-deletion Edge Function and its Apple secrets must be deployed and tested, legal/support URLs and an actual feedback destination must be configured, current screenshots must be captured, provider and App Group configuration must be verified in their dashboards, and a signed archive must be validated and uploaded. These are ordered in [OWNER_RELEASE_CHECKLIST.md](OWNER_RELEASE_CHECKLIST.md).

## Initial repository audit

| Area | Current source of truth |
|---|---|
| Platform | Swift 6, SwiftUI/SwiftData, iOS 17.0+, iPhone only |
| App identity | Display name `diaPilot`; bundle ID `com.diapilot.app` |
| Widget | Bundle ID `com.diapilot.app.widgets`; small, medium, and accessory families; shared App Group `group.com.diapilot.app` |
| Signing | Automatic signing; team value exists in project settings, but portal/profile validity was not independently verified |
| Authentication | Supabase email/password, Sign in with Apple, and Google OAuth; restored sessions fail closed before protected UI is shown |
| Medication storage | SwiftData on the device, partitioned by the authenticated Supabase user UUID; medication records are not currently uploaded to Supabase |
| Cloud data | Supabase Auth account/profile metadata; database migrations enable RLS on profile/medication-related tables |
| Notifications | Local routine, weekly, medication-ending, 23:00 missed-routine, and AlarmKit-capable flows; lock-screen copy is now generic |
| Privacy SDKs | No analytics, advertising, tracking, crash-reporting, HealthKit, CGM, camera, photo, contacts, or location integration found |
| Localization | English and Hebrew string catalogs; zero translatable catalog entries missing Hebrew |
| Branding | Valid opaque 1024×1024 App Store icon; user-facing name normalized to `diaPilot` |
| Legal/support | Settings surfaces now exist; destinations remain blank until the owner supplies hosted URLs/contact details |
| Repository state | The worktree was already dirty and contained overlapping owner changes before the sprint; no commit was created to avoid claiming or mixing those changes |

## P0 disposition

### Account deletion — fixed in the repository

- Settings provides a deliberate destructive confirmation.
- Apple-authenticated users are asked for a fresh Sign in with Apple authorization code.
- The iOS client calls a user-authenticated `delete-account` Supabase Edge Function and never contains a service-role key.
- The function verifies the caller, validates an Apple authorization code against the same Apple subject when applicable, revokes the Apple token, and deletes the Supabase Auth user server-side.
- Cloud deletion completes before destructive local cleanup. A backend failure leaves the user signed in with local data intact so the operation can be retried safely.
- Successful deletion removes only the exact owner UUID's local medications, pens, and logs; clears reminders/alarms and App Group widget snapshots; and signs out.
- Unit tests cover success, cloud failure, exact-owner deletion, and Apple-code forwarding.

Deployment and a live disposable-account test are still mandatory owner configuration. Apple requires in-app account deletion when an app supports account creation, and Sign in with Apple accounts require token revocation where applicable: [account deletion guidance](https://developer.apple.com/support/offering-account-deletion-in-your-app/) and [TN3194](https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple).

## Automated validation

| Validation | Result |
|---|---|
| Clean Release simulator build | **Passed** on iPhone 16 Pro simulator, iOS 18.3.1 |
| Unit tests | **114 passed, 0 failed** |
| Full UI suite | **8 executed: 5 passed, 3 skipped, 0 failed** |
| Additional small-screen/RTL checks | **2 passed, 0 failed** on iPhone SE (3rd generation), iOS 18.3.1 |
| Widget build | **Passed**; extension compiled, embedded, and `ValidateEmbeddedBinary` passed |
| Generic iOS archive | **Passed unsigned**; arm64 archive created at version `0.1.0 (1)` |
| Signed distribution archive/upload | **Not performed**; this Mac exposes one Apple Development identity and no local distribution provisioning profile |
| Edge Function static validation | **Passed** (`deno fmt` and type check) |
| Localization catalog validation | **Passed**; 0 app and 0 widget translatable entries missing Hebrew |
| Diff whitespace validation | **Passed** (`git diff --check`) |
| Secret scan | **Passed with expected guard/test literals only**; no credential found outside ignored local configuration |

The three UI skips are protected medication flows that intentionally require a real Supabase session; the project has no mock-auth production bypass. The owner's prior physical-device test is useful evidence, but it is not treated here as validation of this newly changed release candidate.

## Authentication and ownership evidence

- Protected tabs are not constructed as authenticated content until Supabase session restoration resolves successfully.
- Every SwiftData medication, pen, and log fetch/mutation uses the active authenticated owner UUID.
- Data supplied to repositories is normalized to the active owner rather than trusting embedded ownership.
- Session revision checks reject stale async responses after sign-out or account switching.
- Sign-out immediately fail-closes the visible store and clears App Group widget snapshots, pending medication reminders, and alarms.
- Account deletion uses exact-owner predicates and tests that another user's rows survive.
- Supabase schema migrations enable row-level security. Dashboard policy state was not queried against the production project and must be verified by the owner.
- Widget previews contain synthetic UUIDs only; no production user UUID is hard-coded.

## Core workflow evidence

The unit suite covers add/edit, planned/as-needed and daily/weekly schedules, logging and notes, pen replacement/lifecycle, expiration/end behavior, archive/delete paths, notification planning, deep links, snapshots, and account/session transitions. Static review found no unscoped medication repository operation. Authenticated end-to-end interaction for these flows still needs the short manual release-candidate matrix in the owner checklist.

## Notification and widget release check

- Routine, weekly, ending, missed-routine, and supported AlarmKit scheduling paths compile and have planner coverage.
- Permission denial is handled without blocking medication tracking.
- Notification bodies no longer expose medication names on the lock screen; a regression test enforces this.
- The app does not promise that ordinary notifications are Apple Clock alarms; AlarmKit behavior remains capability/permission dependent.
- Widget snapshots are owner-bound, cleared on sign-out/deletion, and use `diapilot://` deep links.
- Small, medium, and Lock Screen families compile. Empty/loading and medication lifecycle rendering are present in source.
- Live widget refresh/deep-link checks on a signed device remain manual.

## Privacy, permissions, and policy

- Account identifiers and optional profile contact information are processed by Supabase for authentication.
- Medication details, dose logs, schedules, timestamps, and notes are currently device-local SwiftData. A minimized snapshot is written to the shared App Group for widgets.
- Local notification/AlarmKit configuration is device-side.
- No implemented HealthKit, CGM, analytics, advertising, tracking, camera, photo, contact, or location data path was found.
- No stale protected-resource usage-description key was found in the app plist.
- The legal drafts disclose actual behavior and avoid diagnosis, dosing, emergency-monitoring, or guaranteed-reminder claims.
- Apple review risk is concentrated in external configuration, mandatory-login justification, the health/medical declarations, and ensuring the seller is a legal entity if App Review determines the app is primarily a regulated or highly sensitive medical service. See [app-store-compliance-review.md](app-store-compliance-review.md) and Apple's [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/).

## P0 issues

None confirmed in the repository.

The owner configuration items in the checklist are release gates: do not submit until they are completed and verified.

## P1 issues

1. No live disposable-account test has yet proved the deployed Supabase deletion function, Apple token revocation, partial-failure behavior, and server data cleanup.
2. The current release candidate has not received the complete authenticated manual matrix on a physical iPhone after these changes.
3. No current App Store-ready screenshot set exists. Older QA captures use legacy branding and must not be submitted.
4. Privacy/Terms/support/feedback destinations are deliberately unconfigured. The app shows `Not configured` until the owner supplies real values.
5. A signed distribution archive has not been validated or uploaded.
6. The SwiftData container still terminates via `fatalError` if storage initialization fails; unlikely, but a graceful recovery path is preferable after V1.
7. The owner must confirm medication artwork rights, final legal identity/contact/jurisdiction, privacy-questionnaire optional support/diagnostic collection, and App Store health-device declarations.

## P2 observations

- Medication cloud synchronization is not implemented; current UI and legal language correctly describe the data as device-local.
- Automated authenticated UI coverage can be expanded later using a dedicated non-production test environment.
- A hosted support form may eventually be preferable to an email/URL fallback, but the configurable V1 feedback surface is sufficient once a destination is supplied.

## Prepared App Store package

| Asset | Status |
|---|---|
| English/Hebrew Privacy Policy | Draft ready; owner placeholders and hosting remain |
| English/Hebrew Terms of Use | Draft ready; owner placeholders and hosting remain |
| Name, subtitle, promotional text, description | Ready for owner review |
| Keywords and What's New | Ready; What's New is retained for later updates because App Store Connect does not show it for the first version |
| Category/age-rating recommendations | Ready; final questionnaire calculation remains in App Store Connect |
| App Review notes | Ready; reviewer access method/credentials remain an owner action |
| App Privacy proposal | Ready with confidence/evidence and explicit confirmation items |
| Screenshot plan and bilingual overlay copy | Ready |
| Generated screenshots | **Not ready**; current authenticated raw captures are required |
| In-app feedback flow | Implemented; destination requires owner configuration |
| English/Hebrew early-user launch copy | Ready |

Apple's current metadata limits and screenshot specifications were checked against [App information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/), [platform version information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/), and [screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/).

## Manual/external validation not represented as passed

- Apple Developer App ID, App Group, Sign in with Apple capability, certificates, and provisioning profiles.
- App Store Connect app record, seller/legal entity, privacy labels, regulated-medical-device declaration, age rating, territories, and review state.
- Production Supabase provider configuration, redirect URLs, RLS policy state, Edge Function deployment/secrets, and live deletion.
- Google Cloud OAuth configuration and consent-screen production status.
- Real-device notification delivery, AlarmKit behavior, denial/re-enable path, Lock Screen privacy, widget refresh/deep links, and current-RC full workflows.
- Hosted URLs, support destination, screenshots, accessibility spot checks across the owner-supported OS/device set, and final signed archive validation.

## Release recommendation

Yes—this version can reasonably be published to the public App Store for early diabetes-community feedback **after** every release gate in [OWNER_RELEASE_CHECKLIST.md](OWNER_RELEASE_CHECKLIST.md) is completed. The repository itself has no confirmed P0 issue, but deploying and live-testing account deletion, configuring legal/support destinations, capturing screenshots, and validating a signed archive are non-optional before submission.
