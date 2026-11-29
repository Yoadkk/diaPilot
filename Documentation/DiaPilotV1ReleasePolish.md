# DiaPilot V1 release-polish notes

## Tracking Mode compatibility

The user-facing Tracking Mode has two values:

| Stored value | User-facing value | Migration behavior |
| --- | --- | --- |
| `scheduled` | Planned | Preserved. A valid daily or weekly schedule is required for new edits. |
| `as_needed` / `asNeeded` | As Needed | Preserved. Routine and missed-dose notifications are disabled. |
| `other` | Planned or As Needed | Mapped to Planned when an explicit schedule exists; otherwise mapped to As Needed. |

The SwiftData migration is owner-scoped, marks changed rows for upload, and does not delete medications, physical-item history, or logs. The Supabase migration applies the same deterministic mapping before constraining new cloud values to `scheduled` and `as_needed`.

Medication strength remains in catalog and persistence models for compatibility with existing records, but it is no longer part of the normal medication, log, or widget UI.

## Notifications

Routine and end-of-day missed-dose notifications are eligible only for Planned medications. Changing a medication to As Needed removes its schedule and both routine and priority reminder configuration. Reconciliation on app activation, edits, sound changes, logout, and account switches removes obsolete pending requests before scheduling the current owner’s eligible reminders.

The reminder-sound preference is stored in the shared app group so the app and widget use one preference namespace. Default, DiaPilot Gentle, and DiaPilot Pulse are supported for UserNotifications-based reminders. On iOS versions that use AlarmKit for a priority reminder, Apple controls the system-alarm sound.

## Localization

The app and widget use String Catalogs with English source strings and complete Hebrew translations. The selected System, English, or Hebrew preference is stored in the app group. Explicit Hebrew selection applies a Hebrew locale and right-to-left SwiftUI layout to authentication and protected app screens; widgets resolve the same preference independently.

## Log notes

Dose-log notes remain part of `DoseLog`, `DoseLogRecord`, `CloudChangeBatch`, and the existing owner-scoped `public.dose_logs.notes` column. Creating and editing a log preserves multiline notes, marks the local record for upload, and displays the note in both the timeline and detail screen.
