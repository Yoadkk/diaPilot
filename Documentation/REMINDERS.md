# Medication reminders: audit and design

This document records the audit of the previous reminder service, the defects found and their causes, and how the current implementation works. Code: `DiaPilot/Application/Reminders/` (planner, client, coordinator, response handler) and `DiaPilot/Domain/Scheduling/DoseOccurrence.swift`.

## Supported reminder types

| Type | Trigger | When |
|---|---|---|
| Dose reminder | One-shot calendar trigger at the occurrence's local clock time | Each future occurrence of a Planned medication with reminders on, within a 7-day horizon, unless it is already logged, skipped, or snoozed |
| Snooze follow-up | One-shot **time-interval** trigger | After the user snoozes an occurrence (10 minutes from a notification, or 15/30/60 minutes in the app) |
| Check-in | One-shot calendar trigger | Once per day when that day's planned doses are not all logged or skipped: 2 hours after the last unrecorded planned time, capped at 23:30, and never at or before the dose it asks about |
| Expiration notice | One-shot calendar trigger | 09:00 on the day before a current physical item's derived in-use expiration, only while that 09:00 is still in the future |
| Horizon notice | One-shot calendar trigger | 30 minutes after the last scheduled dose reminder. It only fires if diaPilot was not opened in the meantime and asks the user to open the app so reminders continue |
| Priority reminder | AlarmKit on iOS 26+, otherwise a repeating notification fallback | Unchanged; managed by `LocalMedicationAlarmService` |
| Test notification | 5-second interval trigger | User-triggered from Settings → Medication Reminders |

**Clock time vs. elapsed interval.** Dose, check-in, expiration and horizon requests use floating `DateComponents` with no time zone, so they follow the device's current local time: an 08:00 dose stays at 08:00 after travel or a daylight-saving change. A snooze is a fixed elapsed interval. Its absolute deadline is persisted, and each reconciliation derives the remaining interval from that deadline, so re-planning never extends a snooze.

## Defects found in the previous implementation

| # | Defect | Cause |
|---|---|---|
| 1 | Tapping a notification only opened the app; it never went to a relevant screen. There were no actions (snooze, skip, log). | No `UNUserNotificationCenterDelegate` was installed and no notification categories were registered. |
| 2 | A "due" reminder still fired after that dose had been logged. | Routine reminders were *repeating* calendar triggers, which cannot be suppressed for a single day. |
| 3 | The "missed" check-in could fire **before** the dose it asked about, and one record silenced it on multi-dose days. | It was fixed at 23:00 regardless of schedule (a 23:30 dose got a 23:00 "not logged" notice), and any log on that day cancelled it. |
| 4 | Duplicate "medication ending soon" notifications on the day before expiration. | After 09:00 the planner scheduled a "now + 60 s" notice. Because every reconciliation removed and re-added all requests, each app open or data change on that day issued another notice. |
| 5 | Delivered reminders disappeared from Notification Center whenever the app reloaded data, including reminders for doses that were still unrecorded. | Each reconciliation removed delivered notifications for every managed identifier. |
| 6 | Reconciliation was not idempotent: every pass removed and re-added every request. This caused churn and briefly left nothing pending. | Diff-free "remove all, add all" design. |
| 7 | The 64-request limit could be exceeded silently. | Reminders were capped at 60 without counting the priority-reminder notification fallbacks (pre-iOS 26), which share the same per-app limit. |
| 8 | With notifications denied or never requested, reminders appeared "on" but nothing was scheduled, and nothing in the UI said so. | Reconcile returned silently when unauthorized. There were no diagnostics. |
| 9 | A priority-reminder scheduling failure raised a blocking alert on **every** data reload. | The alarm result was written to the store's modal `errorMessage`. |
| 10 | Reminders were not re-planned after a time-zone or clock change. | No observers for `NSSystemTimeZoneDidChange` or significant time change. Foreground and day-change refreshes were added in the previous fix. |
| 11 | A reconcile in flight during sign-out could reschedule the signed-out owner's reminders. | Concurrent reconcile/deactivate were not ordered. Fixed in the previous change by serialization, which is kept here. |

## Current design

**Source of truth.** Schedules live on the persisted `Medication` (SwiftData). Logged state comes from persisted `DoseLog` records. Skip and snooze decisions are persisted as `OccurrenceAction` records: a new, owner-scoped, soft-deleted SwiftData entity that migrates additively. Pending system requests are always derived from these; they are never the source of truth.

**Occurrence identity.** `medicationID | local day | minute-of-day`. Notification identifiers embed the owner and this key, for example `diaPilot.reminders.owner.<owner>.dose.<key>` and `…snooze.<key>`, so they are stable across launches and time zones, and a second snooze replaces the first instead of adding another.

**Planning** (`MedicationNotificationPlanner.plan`) is a pure function of medications, records, actions, `now`, calendar, locale and budget. It returns the desired requests, the set of resolved occurrence keys, the truncated count, and how far ahead doses are covered.

**Reconciliation** (`LocalMedicationReminderService.reconcile`) runs strictly in call order and converges the system to the plan:

1. Fetch pending requests with the diaPilot reminder prefix (current or legacy). The user-triggered test request is left alone.
2. Keep requests whose identifier **and** stored fingerprint (content, trigger, category, sound) match the plan. Remove everything else, including other owners' leftovers, edited schedules, and the old repeating requests.
3. Add only what is missing or changed. An identical second pass adds and removes nothing.
4. Remove *delivered* notifications only for occurrences that are now logged or skipped.
5. If notifications are not allowed, the desired set is empty, so nothing stale remains pending.

Reconciliation runs on launch and session activation, every data change, foreground, calendar-day change, time-zone change, significant time change, a sound change, and after a notification action.

**Budget.** iOS keeps only the soonest-firing 64 pending requests per app. Apple's legacy *Local and Remote Notification Programming Guide* documents this; the current API pages I could retrieve don't restate it. The planner uses `64 − priority fallbacks − 1` (one slot stays free for the test notification). Priority order is snoozes, then the soonest dose reminders, then expiration notices, then check-ins. One slot is kept for the horizon notice. Truncation is reported in diagnostics.

**Actions** (`NotificationResponseHandler`):

| Response | Effect |
|---|---|
| Tap (default) | Opens Today. An expiration notice opens the medication. **Never records a dose.** |
| Dismiss | Nothing. **Never records a dose.** |
| Log Dose… | Opens the app on the Log sheet with the medication's identity, usual amount, unit and current time visible. Nothing is saved until the user taps Save. |
| Snooze 10 Minutes | Persists a snooze for that occurrence, then reconciles. The occurrence's dose reminder is replaced by one follow-up. |
| Skip This Dose | Requires an unlocked device. Persists a skip, then reconciles. |

Snooze and Skip are ignored when the payload is malformed, the owner in the payload is not the signed-in owner on this device (persisted as `ReminderSession.activeOwnerID`, cleared on sign-out), the medication is no longer active, or the occurrence has already been logged. Actions work after a background launch because they use the repository directly instead of the on-screen store.

**Diagnostics.** Settings → Medication Reminders shows the notification permission, whether banners/Lock Screen and sounds are on, how many medications have reminders, the pending request count, the next scheduled request and how far ahead reminders are scheduled, scheduling errors, budget truncation, and priority-reminder problems. It also offers Allow Notifications, Open Notification Settings, Refresh Status and Send Test Notification. Today shows a banner only when something prevents reminders from working. "Scheduled" always means iOS accepted the request; diaPilot never claims a notification was delivered.

**Privacy.** Notification titles and bodies never contain medication names; the scheduled time is shown instead.

## Platform constraints (checked against Apple developer documentation retrieved 29 November 2026)

- The notification delegate must be assigned before the app finishes launching (`UNUserNotificationCenterDelegate`). diaPilot assigns it in `DiaPilotApp.init`, which runs before launch completes.
- With a delegate installed, a foreground notification is not presented unless `userNotificationCenter(_:willPresent:)` returns presentation options (`UNUserNotificationCenterDelegate`). diaPilot returns banner, list and sound.
- Critical alerts "require a special entitlement issued by Apple" (`UNAuthorizationOptions.criticalAlert`). diaPilot does not request or use critical alerts and cannot bypass Silent mode or Focus.
- Repeating calendar requests must be removed explicitly to stop (`UNCalendarNotificationTrigger.init(dateMatching:repeats:)`). diaPilot's reminders are one-shot; only the priority-reminder fallback repeats, and it is removed by its own reconciliation.
- AlarmKit is available from iOS 26.0 (`AlarmKit`). The priority-reminder fallback covers iOS 17–25.
- Local notifications do not need network access, so reminders work offline. They are only (re)planned while diaPilot runs; the horizon notice covers the case where the app is not opened for a week. Background refresh is not used, and its execution is not guaranteed.
- The notification fallback for priority reminders sets the `.timeSensitive` interruption level. The project has no Time Sensitive capability, and I could not retrieve the entitlement page (HTTP 404), so treat these as standard-priority notifications until that capability is verified in the developer portal.

## What is and is not verified

- Planner, reconciliation and action handling are covered by unit tests against a fake notification client and an in-memory store: `MedicationNotificationPlannerTests`, `ReminderReconciliationTests`, `NotificationResponseHandlerTests`, `DoseOccurrenceTests`.
- **Not verified:** actual delivery, sound, banner and Lock Screen presentation, action buttons on a device, and AlarmKit behavior. These need a manual test on a physical iPhone.
