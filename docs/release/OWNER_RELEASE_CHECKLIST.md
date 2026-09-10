# diaPilot Owner Release Checklist

Perform these steps in order. Items marked **Codex cannot verify** require access to your Apple, Supabase, Google, hosting, or App Store Connect account. Do not paste secrets into source files, tickets, screenshots, or App Review notes.

## 1. Finalize owner and public destinations

- [ ] Choose the exact legal app provider name, support contact, contact address if required, governing law/jurisdiction, and effective date. Obtain legal review appropriate to your situation. **Codex cannot decide these legal facts.**
- [ ] Replace every bracketed placeholder in `docs/legal/privacy-policy-en.md`, `privacy-policy-he.md`, `terms-of-use-en.md`, and `terms-of-use-he.md`.
- [ ] Publish the final English and Hebrew privacy policy and terms on public, stable HTTPS pages with no login requirement.
- [ ] Publish a public HTTPS support page with a monitored contact method. Publish a feedback form or choose a monitored support email. Do not ask for unnecessary medication or health information.
- [ ] Create `Configurations/Release.xcconfig` from `Release.xcconfig.example` and enter the real Privacy, Terms, Support, and either Feedback URL or Support Email. This file is ignored by Git. Build and verify that all four Settings rows open the intended destinations and none says “Not configured.”

## 2. Apple Developer — identifiers and capabilities

Open **developer.apple.com/account → Certificates, Identifiers & Profiles → Identifiers**.

- [ ] Open or register the explicit App ID `com.diapilot.app`. Verify the display name, Team, and **Sign in with Apple** and **App Groups** capabilities. Assign `group.com.diapilot.app`.
- [ ] Open or register the extension App ID `com.diapilot.app.widgets`. Enable **App Groups** and assign the same `group.com.diapilot.app`. Do not enable Sign in with Apple on the widget.
- [ ] Under **Identifiers → App Groups**, verify `group.com.diapilot.app` exists and both App IDs are associated.
- [ ] Under **Certificates**, verify a valid Apple Distribution certificate exists for the submitting team.
- [ ] If automatic signing is not used for distribution, create matching App Store provisioning profiles for the app and widget extension after capabilities are final.

For Apple token revocation, open **Certificates, Identifiers & Profiles → Keys**:

- [ ] Create or identify a server key with **Sign in with Apple** enabled and configured for the primary App ID. Record the Team ID and Key ID and securely download the `.p8` private key. Apple allows a private key download only once. **Codex cannot retrieve or protect this key.**
- [ ] Confirm `APPLE_CLIENT_ID` for the native Sign in with Apple exchange is `com.diapilot.app` unless your Apple/Supabase setup deliberately uses a different client identifier.

## 3. Supabase — production project

Open **Supabase Dashboard → your production project**.

- [ ] Confirm this is the intended production project and record its project ref, API URL, and current publishable/anon client key. A publishable/anon key is safe in a client by design; never put the service-role key in the iOS app.
- [ ] Create/update the ignored `Configurations/Supabase.xcconfig` from its example. Verify it contains the production URL and publishable key, not placeholders. **Do not commit it.**
- [ ] Review **Database → Migrations/Table Editor/SQL Editor** and apply all repository migrations in order. Prefer the CLI from the repository: link the correct project, run `supabase db push --dry-run`, inspect the plan, then run `supabase db push`. Confirm the `profiles` table trigger/cascade and all RLS policies are enabled.
- [ ] In **Authentication → Providers → Email**, choose email-confirmation/password settings and production mail delivery that a public user can complete. Set rate limits appropriately.
- [ ] In **Authentication → URL Configuration**, set the production Site URL and add `diapilot://auth-callback` to allowed redirect URLs. Preserve any Supabase callback URLs required by social providers.
- [ ] In **Authentication → Providers → Apple**, enable the provider and enter the Apple client ID/secret configuration generated from the correct Team, Key, and App ID. Test native Apple sign-in on a physical device.
- [ ] In **Authentication → Providers → Google**, enable Google and enter the production OAuth client credentials. Use the exact Supabase callback URL displayed by the dashboard.

Configure server-only Edge Function secrets using **Project Settings → Edge Functions/Secrets** or `supabase secrets set` for:

- [ ] `APPLE_TEAM_ID`
- [ ] `APPLE_KEY_ID`
- [ ] `APPLE_CLIENT_ID`
- [ ] `APPLE_PRIVATE_KEY` (full `.p8` PEM; keep newlines intact or escaped as `\n`)

Then:

- [ ] Deploy `delete-account` from this repository with JWT verification enabled. Example: `supabase functions deploy delete-account --project-ref [PROJECT_REF] --use-api`. Do not pass `--no-verify-jwt`.
- [ ] In **Edge Functions → delete-account → Logs**, verify requests authenticate and that no token, authorization code, private key, email, or health data is logged.
- [ ] Test deletion end to end with three disposable accounts: email/password, Google, and Apple. For each, add fictional local data and a widget; delete; verify the Supabase Auth user/profile are gone, the app is signed out, the local data/widget are cleared, and sign-in can create/use a fresh account normally.
- [ ] For Apple deletion, verify the app presents a fresh Apple confirmation and the function completes token exchange/revocation. Missing Apple secrets must fail closed rather than reporting success.
- [ ] Confirm production Auth/database log retention, processing region, subprocessors, and IP/network logging for the privacy policy and App Privacy answers. **Codex cannot inspect hosted settings.**

## 4. Google Cloud — OAuth

Open **Google Cloud Console → APIs & Services**.

- [ ] Under **OAuth consent screen / Google Auth Platform → Branding, Audience, and Data Access**, verify the production app name, support email, authorized domain, privacy URL, terms URL, user type, and only the scopes needed for basic sign-in.
- [ ] Under **Clients / Credentials**, open the Web OAuth client used by Supabase and add the exact authorized redirect URI shown in **Supabase → Authentication → Providers → Google** (normally `https://[PROJECT_REF].supabase.co/auth/v1/callback`).
- [ ] Publish the consent screen if still in testing and remove unintended test-user restrictions.
- [ ] Test Google sign-in, cancellation, session restoration, sign-out, account switch, and deletion on the Release candidate. **Codex cannot verify Google Cloud state.**

## 5. Xcode — final Release candidate

- [ ] Open the generated `DiaPilot.xcodeproj`; select the DiaPilot scheme and **Any iOS Device (arm64)**.
- [ ] In **Targets → DiaPilot → Signing & Capabilities**, select the correct team; verify bundle ID `com.diapilot.app`, Automatically manage signing (or the intended profile), Sign in with Apple, and App Groups `group.com.diapilot.app`.
- [ ] In **Targets → DiaPilotWidgets → Signing & Capabilities**, verify bundle ID `com.diapilot.app.widgets`, the same team, and the same App Group.
- [ ] Decide whether the public first version remains `0.1.0` or is marketed as `1.0.0`. Update `MARKETING_VERSION` once in `project.yml`; increment `CURRENT_PROJECT_VERSION` for every upload. Regenerate the Xcode project with `xcodegen generate` after changing `project.yml`.
- [ ] Confirm `diaPilot` is the installed display name and that icon/widget branding shows `diaPilot`, never “Dia Pilot” or “DiaPilot.”
- [ ] Verify `Configurations/Supabase.xcconfig` and `Release.xcconfig` are present locally and contain production values. Inspect the built app's expanded Info.plist without printing secrets to logs.
- [ ] Run the final automated suite and a manual physical-device checklist. Use fictional data for account switching/deletion tests.
- [ ] In Xcode choose **Product → Archive**. In **Window → Organizer → Archives**, select the archive, run **Validate App**, resolve signing/entitlement/privacy-manifest issues, then **Distribute App → App Store Connect → Upload**.
- [ ] Confirm the uploaded archive contains the app and widget with matching version/build and correct entitlements. **Codex cannot complete signed distribution or upload.**

## 6. Current-build manual QA

- [ ] Fresh install: resolving → signed-out gate; no medication/widget data visible.
- [ ] Email sign-up, verification, sign-in, password reset, restart/session restoration, and sign-out.
- [ ] Sign in with Apple and Google; cancel each flow; switch between two disposable accounts; confirm no cross-account medication/log/widget state.
- [ ] Add and edit planned daily, planned weekly, and as-needed medications; opening/expiration; dose log; note persistence; archive/finish/delete; replacement/current flow.
- [ ] Notification permission allow and deny; routine/weekly scheduling; 23:00 missed-routine check-in; day-before expiration; sound selection; priority reminder fallback and AlarmKit on supported iOS.
- [ ] Small and medium Home Screen widgets and all shipped Lock Screen families; loading/empty/expired/finished states; deep links; logout clearing.
- [ ] Light/dark, Hebrew/English, RTL, largest practical Dynamic Type, VoiceOver labels, iPhone SE/small-screen critical flows.
- [ ] Settings Privacy/Terms/Support/Feedback/version; feedback draft contains diagnostics only and no medication or account data.
- [ ] Delete disposable email, Google, and Apple accounts and verify backend/local/widget cleanup.

## 7. App Store Connect — create and complete the record

Open **appstoreconnect.apple.com → Apps**.

- [ ] Click **+ → New App**. Platforms: iOS. Name: `diaPilot`. Primary language: choose the language you will maintain first. Bundle ID: `com.diapilot.app`. SKU: create a stable internal value such as `diapilot-ios` (not user-visible). User Access: Full Access unless your organization requires otherwise.
- [ ] Under **General → App Information**, add English and Hebrew localizations; enter name/subtitle; select **Medical** primary and **Health & Fitness** secondary; complete Content Rights and the age-rating questionnaire honestly; do not select Made for Kids.
- [ ] Under **App Store Regulations & Permits**, complete **Regulated Medical Device**. Based on current functionality, choose No unless qualified counsel/operator facts require Yes. Confirm trader/DSA and regional declarations applicable to your account and storefronts.
- [ ] Under **App Privacy**, enter the public Privacy Policy URL and complete the questionnaire using `app-privacy-questionnaire.md` after confirming hosted Supabase/support practices.
- [ ] Open the first **iOS App Version** page. Enter version matching the archive, promotional text, description, keywords, Support URL, optional Marketing URL, copyright, and the prepared App Review notes.
- [ ] Upload 1–10 current 6.9-inch English screenshots and a separately captured Hebrew set. Do not use the old repository images that show legacy branding. Confirm every file is opaque and an accepted size.
- [ ] In **Build**, select the processed uploaded build. Complete export compliance. The bundle sets `ITSAppUsesNonExemptEncryption = NO` based on standard HTTPS/authentication/hash usage; confirm this answer remains accurate for the actual binary and your legal obligations.
- [ ] In **App Review Information**, enter a monitored contact and the dedicated verified reviewer account. Enter credentials only in App Store Connect, never in Git.
- [ ] In **Pricing and Availability**, set base price to Free and choose countries/regions. Confirm any required business/tax agreements even for a free app.
- [ ] Choose the release option: manually release after approval is safest for V1; automatic release is acceptable if you are ready to support users immediately.
- [ ] Review all localizations and product-page previews. Resolve every Missing Compliance or metadata warning.
- [ ] Click **Add for Review**, inspect the submission items, then **Submit for Review**.

## 8. Launch and first users

- [ ] Keep the support route monitored and use the severity rules in `early-user-feedback-plan.md`.
- [ ] After Apple releases the app, copy the public App Store URL into the prepared English/Hebrew community messages.
- [ ] Test the public link and a fresh production install before broad sharing.
- [ ] Stop promotion and prepare a hotfix for any confirmed crash, cross-account exposure, protected-data leak, destructive data loss, or broken account deletion.
