# Dia Pilot

Dia Pilot is an iPhone-first medication and diabetes-device tracking app. The runnable V1 includes exact-presentation catalog selection, category-aware setup, local SwiftData persistence, per-instance dose logging, derived expiration, safe configuration editing, finish/replacement lifecycle flows, retained history, and native SwiftUI screens. Cloud/sync boundaries and Supabase schema groundwork remain available for a later authenticated sync milestone.

The app records user-entered medication activity. It does not prescribe doses or provide medical recommendations.

## Getting started

1. Open `DiaPilot.xcodeproj` in Xcode.
2. Select an iPhone simulator running iOS 17 or later.
3. Build and run the `DiaPilot` scheme.
4. Run the `DiaPilot` scheme tests to execute both unit/integration and end-to-end UI coverage.

The current app runs entirely against its local SwiftData store. Supabase credentials and the Supabase Swift SDK are intentionally not wired yet; the database contract and client-facing protocols are in place for the authentication/sync task.

See `Documentation/ARCHITECTURE.md` for the architecture and product invariants.
