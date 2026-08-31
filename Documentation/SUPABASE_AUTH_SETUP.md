# Supabase Auth setup

Dia Pilot contains no Supabase secret. A developer or release environment must supply only the project URL and the public publishable/anon client key.

## Local Xcode configuration

1. Copy `Configurations/Supabase.xcconfig.example` to `Configurations/Supabase.xcconfig`.
2. Set `SUPABASE_URL` to the project URL.
3. Set `SUPABASE_PUBLISHABLE_KEY` to a public `sb_publishable_…` key, or the project's legacy public anon key.
4. Keep the copied file local. It is ignored by Git.

The checked-in `Base.xcconfig` loads the local file when present. CI may instead provide the same two values as environment/build settings. If they are absent or invalid, account actions report that account access is unavailable and local medication tracking continues normally.

Never use a service-role, secret, or other privileged key in this iOS application. Rotate and remove it immediately if one is ever exposed.

## Supabase Dashboard configuration

In Authentication URL Configuration, allow both redirect URLs:

- `diapilot://auth/callback`
- `diapilot://auth/reset-password`

The app's Info.plist already registers the `diapilot` URL scheme. The reset-password email must preserve Supabase's generated recovery link so its verified recovery session can return to the app.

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
- Sign out and confirm local medication and log history remains unchanged.

These hosted email/deep-link checks require a configured Supabase project and cannot be proven by the offline unit suite alone.
