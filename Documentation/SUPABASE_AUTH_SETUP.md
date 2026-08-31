# Supabase Auth setup

Dia Pilot contains no Supabase secret. A developer or release environment must supply only the project URL and the public publishable/anon client key.

## Local Xcode configuration

1. Copy `Configurations/Supabase.xcconfig.example` to `Configurations/Supabase.xcconfig`.
2. Set `SUPABASE_URL` to the project URL.
3. Set `SUPABASE_PUBLISHABLE_KEY` to a public `sb_publishable_…` key, or the project's legacy public anon key.
4. Keep the copied file local. It is ignored by Git.

The checked-in `Base.xcconfig` loads the local file when present. CI may instead provide the same two values as environment/build settings. If they are absent or invalid, DiaPilot remains at the authentication gate and reports that account access is unavailable.

Never use a service-role, secret, or other privileged key in this iOS application. Rotate and remove it immediately if one is ever exposed.

## Connected Dia Pilot project

The repository is configured locally for the existing `diaPilot` Supabase project (`elnmouxnfkzqjltnvvho`). The local URL and enabled public publishable key live only in the ignored `Configurations/Supabase.xcconfig` file.

The hosted project was inspected and migrated on 2026-09-01:

- Auth and email/password sign-up are enabled.
- Email confirmation is required.
- Apple and Google providers are currently disabled.
- No Auth users or public application rows existed before migration.
- `profiles`, `medications`, `pens`, and `dose_logs` now exist with RLS enabled. `profiles.id` and every medication-table `user_id` reference `auth.users.id`.
- A deployed transaction-level security probe passed all 15 cross-account SELECT, INSERT, UPDATE, DELETE, and ownership-transfer checks and rolled its test data back.
- The connector cannot inspect the redirect allow list, so the two redirects below must still be verified in the Dashboard.

## Supabase Dashboard configuration

In Authentication URL Configuration, allow both redirect URLs:

- `diapilot://auth/callback`
- `diapilot://auth/reset-password`

The app's Info.plist already registers the `diapilot` URL scheme. The reset-password email must preserve Supabase's generated recovery link so its verified recovery session can return to the app.

## Sign in with Apple

1. In Apple Developer Certificates, Identifiers & Profiles, enable **Sign in with Apple** for the App ID whose bundle ID is `com.diapilot.app` (or the release bundle ID if it differs).
2. Regenerate/download the development and distribution provisioning profiles after enabling the capability. The checked-in entitlement requests `com.apple.developer.applesignin = Default`; no Apple private key is stored in the app.
3. In Supabase Dashboard → Authentication → Providers → Apple, enable Apple and add every native DiaPilot bundle ID to **Client IDs**. For this repository the default is `com.diapilot.app`.
4. Native-only Apple authentication does not require an Apple OAuth secret in the iOS source. If a web Apple flow is later added, configure its Services ID and rotating private-key-derived secret only in Apple/Supabase administration, never in this repository.

Test native Apple authentication on a signed physical device. The simulator can validate the screen and cancellation path but is not authoritative for the complete Apple credential exchange.

## Sign in with Google

DiaPilot uses Supabase's PKCE OAuth flow in the system authentication session, so no Google client secret or reversed client ID is embedded in the app.

1. In Google Auth Platform, create a **Web application** OAuth client and configure its consent screen.
2. Add `https://elnmouxnfkzqjltnvvho.supabase.co/auth/v1/callback` as an authorized redirect URI.
3. In Supabase Dashboard → Authentication → Providers → Google, enable Google and enter that web client ID and client secret.
4. Keep `diapilot://auth/callback` in the Supabase redirect allow list. The app already registers the `diapilot` URL scheme and supplies this callback to the SDK.

Google's client secret belongs only in Google/Supabase hosted configuration. Do not place it in `Supabase.xcconfig`, Info.plist, or source control.

Email/password sign-up respects the project's Confirm Email setting:

- When confirmation is enabled, Dia Pilot remains signed out and asks the user to open the verification email.
- When confirmation is disabled, Supabase may return a session immediately and Dia Pilot signs in.

The repository's local Supabase config sets an eight-character minimum with letters and digits. Apply equivalent production Auth password policy in the hosted project; hosted Dashboard settings remain authoritative.

## Verification checklist

- Create a test account and confirm the expected email-verification behavior.
- Follow the verification link and sign in.
- Request a password reset for both a registered and unregistered-looking address; the app should show the same privacy-preserving confirmation.
- Open the recovery email on the test device, verify Dia Pilot opens, choose a new password, then sign in with it.
- Relaunch the app and verify the session restores without flashing the wrong Profile state.
- Complete native Apple sign-in on a physical device, cancel once, and verify cancellation remains on the authentication screen.
- Complete Google sign-in and verify the system authentication session returns to DiaPilot.
- Sign out and confirm persisted medication and log history remains unchanged while all medication UI state clears immediately.
- Perform the A → B → A account-switch scenario and confirm each account sees only its own local medication, pen, and log rows.

These hosted email/deep-link checks require a configured Supabase project and cannot be proven by the offline unit suite alone.
