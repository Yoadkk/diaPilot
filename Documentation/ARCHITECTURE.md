# Dia Pilot architecture foundation

## Foundation status and scope

This document freezes the approved Dia Pilot foundation after validation against the 2026-08-29 diabetes-medication and insulin-pump research workbooks. Dia Pilot is an iPhone-first tracking application: it records user-entered medication information and derives objective facts such as dates and logged doses. It does not prescribe medication, recommend insulin doses, or make unsupported medical safety judgments.

The foundation includes domain rules, repository boundaries, SwiftData persistence, cloud/auth/sync contracts, a minimal SwiftUI shell, Supabase schema groundwork, and tests. Authentication, cloud synchronization, dose-entry UI, and other product features are later milestones.

## Architectural shape

Dia Pilot remains a layered monolith in one application target:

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
  - future Supabase cloud adapter
  - future synchronization coordinator
```

Dependencies point inward. Domain code imports Foundation only. SwiftUI does not call Supabase. SwiftData records are persistence representations mapped to plain domain values at repository boundaries. Business rules are domain/application logic, and `AppContainer` is the composition root.

## Folder structure

- `DiaPilot/App`: composition root and app entry point.
- `DiaPilot/Domain`: plain models, repository contracts, and pure policies.
- `DiaPilot/Application`: use cases and observable feature models.
- `DiaPilot/Infrastructure/Local`: SwiftData records, mapping, and repository implementation.
- `DiaPilot/Infrastructure/Cloud`: authentication and cloud contracts; no SDK adapter yet.
- `DiaPilot/Infrastructure/Sync`: synchronization contract; no sync engine yet.
- `DiaPilot/Features`: small SwiftUI views.
- `DiaPilotTests`: deterministic domain and in-memory repository tests.
- `supabase`: reproducible PostgreSQL schema and RLS tests.

## Core domain

### Medication

`Medication` is a user-owned medication configuration, not a catalog row. It contains the patient's display/product name, usage type, delivery method, default dose/unit, optional user-selected schedule, and timestamps. It can exist without a `Pen`, which is required for oral, inhaled, non-pen injectable, and future pump-delivered medications.

`DeliveryMethod` classifies the user's method as pen, injection, oral, inhaled, pump, or other. A pump delivery classification never makes the pump a `Pen`; a future pump remains its own domain entity.

### Pen

`Pen` is one physical medication instance. It contains its owner and medication IDs, opening date, optional after-opening lifetime, optional printed expiration date, medication-name/default-dose/dose-unit/full-schedule snapshots, explicit lifecycle, and timestamps. Pumps, CGMs, cartridges, reservoirs, pods, infusion sets, and inventory are not forced into `Pen`; they can receive suitable domain models later.

### DoseLog

`DoseLog` belongs to an owner and medication and may reference a pen. Its medication-name, amount, and unit snapshots are historical facts for that log. Changing a medication name, unit, schedule, or default does not rewrite historical pen or log meaning.

### Usage and scheduling

`MedicationUsageType` distinguishes `scheduled`, `asNeeded`, and `other`. A compact schedule supports daily or weekly recurrence and one or more user-local times. Multiple daily times cover the real twice-daily and 2–3-times-daily patterns without introducing a general clinical scheduling engine. Weekly schedules retain one weekday and one or more times.

As-needed medication has no expected schedule. The repository and PostgreSQL schema reject an expected schedule for `asNeeded`, so absence of an as-needed dose log cannot be interpreted as a missed dose.

The catalog also contains prescription-specific, meal-linked, divided-dose, and formulation-dependent patterns. Dia Pilot does not convert these catalog descriptions into patient schedules; the user records the schedule they were given. Irregular intervals beyond daily/weekly remain out of V1 until a real user requirement appears.

## Medication and device catalog boundary

The workbook review justifies explicit catalog entities eventually, but not seeding them in this foundation. The medication workbook's 119 rows mix product families, regional aliases, multiple concentrations, and multiple presentations in single rows. The pump workbook shows that safe compatibility requires finer keys than those rows currently provide: exact pump model, market, hardware/software or controller version when applicable, exact insulin brand and presentation, concentration, reservoir/cartridge/pod context, compatibility status, in-device time, source version, and verification date.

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

`CGMModel` and pump-to-CGM compatibility are separate catalog concerns. A CGM is not a medication container. Compatibility belongs between versioned catalog products/models, not as arbitrary text on a patient's pump instance.

Catalog implementation is deferred until medication search/catalog or pump work begins. At that milestone the data must first be normalized to product presentation, concentration, market, and source version. A nullable catalog reference can then be added to existing user-owned medication/device records without changing their ownership or historical semantics. The research workbook itself is reference evidence, not a live formulary or prescribing source.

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

Expiration is evaluated from stored inputs and the supplied current date every time it is needed. No background task, notification, launch-time mutation, database job, synchronization event, or other device is required. If an active pen expired while Dia Pilot was closed, its first evaluation after reopening immediately returns derived-expired while the persisted lifecycle remains `active`.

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

## Supabase, ownership, and future doctors

Supabase Auth will provide the patient `user_id`. Every cloud record has a non-null owner ID. Cross-owner-safe foreign keys prevent a pen or dose log from referencing another patient's data. Medication and pen schedules store one or more bounded local minutes; as-needed rows cannot carry an expected schedule. Pen and dose-log rows retain medication-name/unit/schedule snapshots where relevant. Exposed tables have explicit authenticated grants, RLS, and separate owner-scoped select/insert/update/delete policies. Current owner-only RLS must not be weakened for future features.

Future doctor access will use explicit doctor-patient relationship or grant records. It will not rely on user-editable metadata or broad role access. Doctor accounts and dashboards are not part of this foundation.

## Frozen synchronization direction

The approved V1 direction is:

- local-first UI backed by SwiftData;
- pending synchronization metadata;
- Supabase cloud persistence;
- record-level last-write-wins initially;
- deletion tombstones;
- foreground synchronization triggers initially.

Both phones synchronize expiration inputs, not an expired mutation. Given the same opening date, lifetime, printed expiration, and explicit lifecycle, each phone independently derives the same expiration result for its local evaluation date. The full sync engine, conflict handling, retries, account switching, and background execution remain for a later task.

## Frozen authentication direction

V1 authentication will support Sign in with Apple and email/password. Magic link is not the primary authentication method. Authentication is not implemented in this foundation.

## Future boundaries

- Inventory: future unopened-pen inventory remains possible but has no V1 screens or business logic now.
- Apple Health: HealthKit can be connected later without becoming core medication lifecycle logic; no health analysis is implemented now.
- Devices: pumps, CGMs, and other delivery methods receive separate user-instance and catalog models later; their concepts are not added to `Pen`.
- Widgets and notifications: later consumers of the same domain/repository interfaces; neither drives expiration correctness.

## Next milestone

After this foundation is frozen, the next milestone is a Supabase development project, pinned Supabase Swift SDK, Sign in with Apple plus email/password authentication, authenticated ownership, and initial multi-device synchronization. It is intentionally not part of this task.
