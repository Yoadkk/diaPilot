# diaPilot

diaPilot is an iPhone-first medication and diabetes-device tracking app. The runnable V1 includes exact-presentation catalog selection, category-aware setup, local SwiftData persistence, per-instance dose logging, derived expiration, daily/weekly medication alarms, safe configuration editing, finish/replacement lifecycle flows, retained history, Supabase authentication with Apple, Google, and email/password options (or a private on-device profile when no Supabase configuration is present), and a native Profile experience. Cloud synchronization remains a later milestone.

The app records user-entered medication activity. It does not prescribe doses or provide medical recommendations.

## Getting started

1. Open `DiaPilot.xcodeproj` in Xcode.
2. Select an iPhone simulator running iOS 17 or later.
3. Build and run the `DiaPilot` scheme.
4. Run the `DiaPilot` scheme tests to execute both unit/integration and end-to-end UI coverage.

Medication data is local-first. When the build carries a public Supabase configuration, access requires a valid Supabase session (Apple, Google, or email/password). When it does not — for example a fresh clone without the ignored `Configurations/Supabase.xcconfig` — the app offers **Get Started**, which creates a private on-device profile so every medication, logging, reminder, and widget feature works without an account or network connection. Signing out of the device profile keeps its data for the next visit; deleting it removes that data from the device. See `Documentation/SUPABASE_AUTH_SETUP.md` for safe client configuration and redirect setup.

See `Documentation/ARCHITECTURE.md` for the architecture and product invariants, `Documentation/REMINDERS.md` for how reminders are scheduled and verified, `Documentation/ANALYTICS_METRICS.md` for analytics definitions, and `Documentation/DESIGN_SYSTEM.md` for the visual system.
