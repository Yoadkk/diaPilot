# diaPilot V1 architecture

## Foundation status and scope

This document describes the approved diaPilot foundation, the Phase 5 medication-management implementation, and the Phase 6 account/profile implementation. diaPilot is an iPhone-first tracking application: it records user-entered medication information and derives objective facts such as dates and logged doses. It does not prescribe medication, recommend insulin doses, or make unsupported medical safety judgments.

The V1 implementation includes domain rules, repository boundaries, SwiftData persistence, deterministic catalog visuals, exact physical-instance history, native SwiftUI medication workflows, required Supabase authentication with Apple, Google, and email/password options, editable non-clinical profiles, schema groundwork, and tests. Medication cloud synchronization remains a later milestone.

## Architectural shape

diaPilot remains a layered monolith in one application target:

```text
SwiftUI features
      |
Application use cases / view models
      |
Domain models, repository protocols, pure policies
      ^
      |
Infrastructure adapters
  - SwiftData local store
  - Supabase Auth account adapter
  - unavailable-configuration account adapter
  - future synchronization coordinator
```

Dependencies point inward. Domain code imports Foundation only. SwiftUI does not call Supabase. SwiftData records are persistence representations mapped to plain domain values at repository boundaries. Business rules are domain/application logic, and `AppContainer` is the composition root.

## Folder structure

- `DiaPilot/App`: composition root and app entry point.
- `DiaPilot/Domain`: plain models, repository contracts, and pure policies.
- `DiaPilot/Application`: use cases and observable feature models.
- `DiaPilot/Infrastructure/Local`: SwiftData records, mapping, and repository implementation.
- `DiaPilot/Infrastructure/Cloud`: Supabase Auth and unavailable-configuration adapters.
- `DiaPilot/Infrastructure/Sync`: synchronization contract; no sync engine yet.
- `DiaPilot/Features`: small SwiftUI views.
- `DiaPilotTests`: deterministic domain and in-memory repository tests.
- `supabase`: reproducible PostgreSQL schema and RLS tests.

## Core domain

### Medication

`Medication` is a user-owned medication configuration, not a catalog row. It contains stable catalog and presentation references, the patient-facing product name, usage type, delivery method, default dose/unit, optional user-selected schedule, notes, and timestamps. It can exist without a physical instance, which is the V1 behavior for oral and unsupported delivery categories.

`DeliveryMethod` classifies the user's method as pen, injection, oral, inhaled, pump, or other. A pump delivery classification never makes the pump a `Pen`; a future pump remains its own domain entity.

### Pen

`Pen` is the legacy type name retained for migration compatibility and represents one physical V1 medication instance: a pen, injectable package, or inhaled device. It contains its owner and medication IDs; catalog, presentation, strength, and delivery-method snapshots; opening date; optional after-opening lifetime; optional printed expiration date; medication-name/default-dose/dose-unit/schedule snapshots; explicit lifecycle; and timestamps. Pumps, CGMs, reservoirs, pods, infusion sets, and inventory are not forced into this model.

### DoseLog

`DoseLog` belongs to an owner and medication and may reference a pen. Its medication-name, amount, and unit snapshots are historical facts for that log. Changing a medication name, unit, schedule, or default does not rewrite historical pen or log meaning.

### Usage and scheduling

`MedicationUsageType` distinguishes `scheduled`, `asNeeded`, and `other`. A compact schedule supports daily or weekly recurrence and one or more user-local times. Multiple daily times cover the real twice-daily and 2–3-times-daily patterns without introducing a general clinical scheduling engine. Weekly schedules retain one weekday and one or more times.

As-needed medication has no expected schedule. The repository and PostgreSQL schema reject an expected schedule for `asNeeded`, so absence of an as-needed dose log cannot be interpreted as a missed dose.

The catalog also contains prescription-specific, meal-linked, divided-dose, and formulation-dependent patterns. diaPilot does not convert these catalog descriptions into patient schedules; the user records the schedule they were given. Irregular intervals beyond daily/weekly remain out of V1 until a real user requirement appears.

## Medication and device catalog boundary

The bundled medication catalog and authoritative visual manifest provide exact catalog and presentation identities. Selection persists those identities and the physical-instance snapshot; approved visuals resolve only through `catalogID::presentationID`. Display names remain user-facing snapshots and are never visual lookup keys. Unknown, legacy, held, oral, or missing-image records use deterministic category fallbacks.

The future boundary is:

```text
MedicationProduct (catalog product/presentation)
        ^ optional reference
        |
Medication (user-owned configuration)
        |
Pen (physical user instance)

PumpModel (catalog device model) <-> MedicationProductCompatibility
        ^ optional reference
        |
Pump (user-owned device instance)
```

`CGMModel` and pump-to-CGM compatibility remain separate future catalog concerns. A CGM is not a medication container. The research workbook remains reference evidence, not a live formulary or prescribing source.

## Frozen pen lifecycle

The explicit persisted lifecycle contains exactly:

```text
active
finished
archived
```

`expired` is not a `PenLifecycleState`, SwiftData lifecycle value, or allowed PostgreSQL lifecycle value. Expiration is derived and must never be synchronized as a time-triggered lifecycle mutation.

- `active`: current pen unless it is derived-expired; still retained on Home when derived-expired.
- `finished`: explicitly finished by the user; retained on Home until replacement.
- `archived`: historical pen; not shown on Home and retained until explicit deletion.

V1 supports exactly one usable/current active pen per medication. Concurrent usable active pens are intentionally unsupported.

## Derived expiration

`ExpirationPolicy` is pure domain logic. It calculates the effective expiration calendar date from persisted inputs:

1. When an after-opening lifetime exists, calculate opening date plus that many calendar days.
2. When a printed expiration exists, normalize it as a calendar date.
3. When both exist, use the earlier candidate.
4. When only one exists, use it.
5. When neither exists, expiration is unknown.

The pen remains valid throughout its effective expiration date in the evaluating user's local calendar. It becomes derived-expired on the following local calendar day. Domain presentation is concrete: `daysRemaining`, `expiresToday`, `expired`, or `noKnownExpiration`. There are no qualitative good/warning/bad states.

Expiration is evaluated from stored inputs and the supplied current date every time it is needed. No background task, notification, launch-time mutation, database job, synchronization event, or other device is required. If an active pen expired while diaPilot was closed, its first evaluation after reopening immediately returns derived-expired while the persisted lifecycle remains `active`.

## Home retention

Home presentation is derived from explicit lifecycle plus expiration:

| Persisted lifecycle | Derived expiration | Home presentation | Visible |
|---|---:|---|---:|
| `active` | no | active | yes |
| `active` | yes | expired | yes |
| `finished` | either | finished | yes |
| `archived` | either | archived | no |

Reading Home is read-only with respect to lifecycle and sync metadata. It does not persist an expired state or update timestamps merely because time passed.

## Starting a replacement

Starting a replacement is one repository/domain operation:

1. Load existing, non-deleted pens for the same owner and medication.
2. Archive previous explicitly `finished` pens.
3. Archive previous `active` pens whose expiration is derived as passed on the replacement date.
4. Reject replacement when another usable, non-expired `active` pen exists.
5. Insert the new `active` pen.

Old pens are updated to `archived`; they are never overwritten or deleted. Pen fields, default snapshots, and related dose logs remain stored. An active pen archived because of derived expiration does not acquire a persisted expired lifecycle.

## Local persistence

SwiftData is the responsive on-device source used by the UI. It persists medication configurations independently of pens, compact multi-time schedules, pen/log historical snapshots, opening date, after-opening lifetime, optional printed expiration, explicit lifecycle, timestamps, and sync metadata needed to reproduce expiration independently. A repository actor owns lifecycle transactions and mapping.

Local sync metadata (`syncStatus`, `deletedAt`, and server timestamps) stays outside the pure domain. Deletion tombstones prevent an offline deletion from being resurrected by another device.

## Account and profile

`AccountRepository` is the domain-facing identity boundary. `AccountStore` owns explicit `resolving`, `signedOut`, `signedIn`, and secure error presentation state, validation, duplicate-submission protection, and user-safe error translation. SwiftUI views depend on that store and never import or call Supabase.

`SupabaseAccountRepository` implements email/password sign-up and sign-in, native Sign in with Apple token exchange, Google OAuth through an `ASWebAuthenticationSession`, secure session restoration/refresh, sign-out, reset-email initiation, reset-link completion, display-name update, and auth-state events. The SDK uses its supported Apple Keychain session storage, PKCE redirects, and automatic token refresh. The pinned SDK version and transitive revisions are recorded in `Package.resolved`.

Profile email and the stable user ID come from the authenticated Supabase user. `profiles.id` is both the profile primary key and a foreign key to `auth.users.id`, so a profile cannot introduce a second identity. The editable display name is non-authoritative presentation data and is never used for authorization or medication ownership. Additional non-clinical profile fields can be added behind the account boundary without introducing Supabase types into medication models.

After Supabase authentication, the account repository idempotently creates or resolves that user's profile. `AccountStore` then activates the medication data session with the same UUID and waits for the owner-scoped SwiftData load before exposing the protected tab hierarchy. A profile or medication-load failure remains behind the authentication gate. Signing out, session expiry, or profile-resolution failure immediately removes the in-memory owner and clears visible medication state without deleting persisted rows.

Authentication is a root application gate. While state is `resolving`, only a neutral branded loading view exists; the protected tab hierarchy is not constructed. A signed-out or expired session presents authentication, and only `signedIn` constructs Home, Log, History, Profile, medication details, and setup workflows. If public Supabase client configuration is absent, the app remains signed out and reports that account access is unavailable.

## Supabase, ownership, and future doctors

Supabase Auth `user.id` is the authoritative patient identity everywhere. `profiles.id` equals that Auth UUID, every SwiftData medication record stores it as `ownerID`, and every cloud medication record stores it as non-null `user_id`. Repository reads and writes require the owner explicitly. Cross-owner-safe foreign keys prevent a pen or dose log from referencing another patient's data. Medication and pen schedules store one or more bounded local minutes; as-needed rows cannot carry an expected schedule. Pen and dose-log rows retain medication-name/unit/schedule snapshots where relevant. Exposed tables have explicit authenticated grants, RLS, and separate owner-scoped select/insert/update/delete policies using `auth.uid() = user_id`. Current owner-only RLS must not be weakened for future features.

The pre-release ownership migration is intentionally non-destructive. Existing development SwiftData rows that used the former fixed sentinel owner remain persisted under that sentinel and are quarantined from all authenticated accounts. They are never silently claimed by the next person who signs in. The hosted project contained no public application tables or rows before these migrations, so the server schema was created without reassigning or deleting server data. A developer who wants to recover legacy sentinel data must perform an explicit, reviewed one-owner migration; automatic reassignment is forbidden.

Future doctor access will use explicit doctor-patient relationship or grant records. It will not rely on user-editable metadata or broad role access. Doctor accounts and dashboards are not part of this foundation.

## Frozen synchronization direction

The approved V1 direction is:

- local-first UI backed by SwiftData;
- pending synchronization metadata;
- Supabase cloud persistence;
- record-level last-write-wins initially;
- deletion tombstones;
- foreground synchronization triggers initially.

Both phones synchronize expiration inputs, not an expired mutation. Given the same opening date, lifetime, printed expiration, and explicit lifecycle, each phone independently derives the same expiration result for its local evaluation date. Local account switching is owner-scoped now; the full sync engine, multi-device conflict handling, retries, and background execution remain for a later task.

## Authentication scope

Authentication supports native Sign in with Apple, Google OAuth, and the existing email/password account flows. Email verification follows the Supabase project setting: sign-up either establishes a session immediately or presents verification instructions. Password recovery always uses an account-enumeration-safe confirmation and returns through `diapilot://auth/reset-password` to complete the verified password update in-app. Sign out clears the account session without deleting device-local medication data.

Magic-link primary sign-in, multifactor authentication, and account deletion are not implemented in this phase.

## Medication alarms and notifications

Medication alarms are an explicit, owner-scoped configuration on `Medication`, independent from its expected-dose schedule and notification opt-in. Each alarm supports one user-local time with either daily recurrence or one weekly weekday. A stable medication UUID is also the AlarmKit identifier, while a persisted fingerprint changes only when the owner, medication name, or alarm schedule changes. Consequently, editing or disabling an alarm reschedules or cancels it, finishing/archiving a medication removes it during reconciliation, and logging a dose leaves the recurring alarm untouched.

On iOS 26 and later, `LocalMedicationAlarmService` uses Apple's public AlarmKit API to create a prominent system alarm owned by diaPilot. AlarmKit does not create or edit an entry in Apple's Clock app. On iOS 17 through iOS 25, the same configuration uses a repeating time-sensitive local notification as a clearly disclosed fallback. The AlarmKit usage description and permission flow are separate from local-notification authorization.

The existing notification planner remains separate and continues to schedule routine reminders, a 23:00 not-logged fallback, and one-day-prior expiration notices. Its identifiers and persisted bookkeeping do not overlap with alarm identifiers.

## V1 medication application behavior

- Home presents the current `active` instance or a just-finished instance awaiting replacement, with exact approved imagery, dates, derived expiration, configured amount, schedule context, and quick logging.
- Logging always stores the medication ID and, when present, the physical-instance ID. A one-off amount is a log snapshot and never changes the configured usual amount.
- Configuration editing is restricted to non-identity fields. Only an active physical instance receives updated expiration/configuration snapshots; finished and archived history is immutable.
- Starting another physical item creates a new UUID, copies safe product/configuration values, requires fresh item-specific dates, activates the new item, and archives the prior finished or derived-expired item atomically.
- History queries exact instances so presentation snapshots and associated logs remain readable even if catalog availability later changes.
- Permanent deletion is offered only from an archived physical item's history detail. Deletion tombstones and hides the pen for safe future synchronization, clears its optional `penID` from associated dose logs, and preserves those logs under their medication/name/unit snapshots. Active and merely finished items cannot use the repository deletion operation.

## Future boundaries

- Inventory: future unopened-pen inventory remains possible but has no V1 screens or business logic now.
- Apple Health: HealthKit can be connected later without becoming core medication lifecycle logic; no health analysis is implemented now.
- Devices: pumps, CGMs, and other delivery methods receive separate user-instance and catalog models later; their concepts are not added to `Pen`.
- Widgets, alarms, and notifications consume the same domain/repository interfaces; none drives expiration correctness.

Medication cloud synchronization, multi-device conflict handling, pumps, CGM integrations, and medical recommendations remain outside Phase 6. Account-to-local-data association is implemented and is a prerequisite for any future synchronization work.
