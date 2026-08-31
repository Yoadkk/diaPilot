# Dia Pilot

Dia Pilot is an iPhone-first medication and diabetes-device tracking app. The runnable V1 includes exact-presentation catalog selection, category-aware setup, local SwiftData persistence, per-instance dose logging, derived expiration, safe configuration editing, finish/replacement lifecycle flows, retained history, required Supabase authentication with Apple, Google, and email/password options, and a native Profile experience. Cloud synchronization remains a later milestone.

The app records user-entered medication activity. It does not prescribe doses or provide medical recommendations.

## Getting started

1. Open `DiaPilot.xcodeproj` in Xcode.
2. Select an iPhone simulator running iOS 17 or later.
3. Build and run the `DiaPilot` scheme.
4. Run the `DiaPilot` scheme tests to execute both unit/integration and end-to-end UI coverage.

Medication tracking remains local-first and works without an account. Supabase Auth is integrated through the pinned Swift SDK, but a checkout with no local public client configuration intentionally presents account access as unavailable while preserving the rest of the app. See `Documentation/SUPABASE_AUTH_SETUP.md` for safe client configuration and redirect setup.

See `Documentation/ARCHITECTURE.md` for the architecture and product invariants.
