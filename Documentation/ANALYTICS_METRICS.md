# Analytics metric definitions

"Analytics" in diaPilot means descriptive summaries of what the signed-in user recorded. Nothing is sent to a server, nothing is used for advertising or behavioral tracking, and nothing recommends, predicts, or infers causation. All values are computed on-device by `AnalyticsEngine` (`DiaPilot/Domain/Analytics/AnalyticsEngine.swift`) from the active owner's persisted SwiftData records, so the existing per-account data isolation applies unchanged.

## Inputs

| Input | Source | Notes |
|---|---|---|
| Records | `DoseLog` rows for the active owner with `deletedAt == nil` | Edited records use their current time and notes. Deleted records are excluded. |
| Medications | Active and previous (finished) medications | Archived medications are not shown in Home/History and are not analyzed. |
| Plans | Each medication's **current** daily/weekly schedule | Schedule history is not stored, so past occurrences are planned from today's schedule. |
| Skips | `OccurrenceAction` rows of kind `skipped` | Snoozes do not affect analytics. |

## Periods

- **7D / 30D / 90D**: the N whole local days ending with today (today included).
- **Custom**: every local day from the chosen start date to the chosen end date, inclusive. Reversed bounds are swapped.
- **Previous period**: the same number of local days immediately before the selected period.
- Days are local calendar days in the iPhone's current time zone. A day with a daylight-saving change is still one day (23 or 25 hours).

## Dose metrics (per medication and unit)

Doses are only ever summed within **one medication and one unit**. A medication whose records carry two different units produces two separate series. Different medications are never totalled together, even if they share a unit, because they can be different categories (for example basal and rapid insulin).

| Metric | Definition |
|---|---|
| Records | Count of records with a timestamp inside the period. |
| Days with records | Distinct local days in the period with at least one record. |
| Daily total | Sum of recorded amounts per local day. Days without records are shown as 0, which means *nothing recorded*, not *nothing taken*. |
| Total recorded | Sum of all recorded amounts in the period. |
| Per day with records | Total recorded ÷ days with records. |
| Previous period total | Total recorded for the same medication and unit in the previous period. |
| Timing | Each record's local time of day, plotted by day. The planned times of the medication's current plan are drawn as reference lines. |
| Median time | Median local minute-of-day of the period's records. This is a linear median, so records on both sides of midnight are not averaged into a misleading time. |

## Planned-dose logging (completion)

Only **Planned** medications with a valid daily or weekly schedule are included. **As-needed medications have no planned doses and are excluded.**

1. **Occurrences.** Each planned time on each matching local day is one occurrence (`DoseOccurrencePlanner`). Occurrences start when the medication was added to diaPilot (`createdAt`) and stop when it was finished (`endedAt`).
2. **Countable.** An occurrence counts once one hour (the due window) has passed since its scheduled time, so a dose that is just due is not reported as "not logged".
3. **Matching.** A record can only satisfy an occurrence of the **same medication on the same local day**. Within a day, candidate pairs are matched closest-in-time first, and **each record matches at most one occurrence** (and each occurrence at most one record). Extra records remain visible as records but do not raise completion.
4. **Statuses.**
   - *Logged*: matched to a record. A matching record always wins over a skip for the same occurrence.
   - *Skipped*: the user explicitly chose Skip.
   - *Not logged*: no matching record and not skipped. This only means nothing was recorded; **it does not mean the medication was not taken**.
5. **Rate** = logged ÷ (planned − skipped). If every occurrence was skipped, the rate is shown as "—".
6. **Comparison**: the same calculation for the previous period, shown as a difference in percentage points.

### How changes affect the calculation

| Change | Effect |
|---|---|
| Editing a record's time | Re-matched on the next calculation using the new time; may move it to another occurrence or day. |
| Deleting a record | The record no longer matches anything; its occurrence becomes "not logged" (or "skipped" if a skip exists). |
| Skipping / undoing a skip | Moves the occurrence in or out of the denominator. |
| Changing the schedule | All past occurrences are re-planned from the new schedule (no schedule history is kept). |
| Changing time zone | Occurrences are identified by local day and clock time; days and times are evaluated in the current time zone. |
| Finishing a medication | No occurrences after the finish time. |

## Glucose

diaPilot does not record glucose readings or connect to a CGM. The Analytics screen therefore shows an explicit empty state instead of glucose trends or time in range; no values are estimated or fabricated. The preferred glucose unit (mg/dL or mmol/L) is stored in Settings for future use.

## States

| State | When |
|---|---|
| Loading | The store is loading and no records are available yet. |
| Error | The store reports a load error; a retry action is offered. |
| Empty | No records and no countable planned doses in the period. |
| Limited data | Fewer than three records in the period; charts are shown with a notice. |

## Tests

`DiaPilotTests/AnalyticsEngineTests.swift` and `DiaPilotTests/DoseOccurrenceTests.swift` cover zero-filled daily totals, unit and medication separation, the previous period, timing and median, one-record-one-occurrence matching, skip handling, the due window, as-needed exclusion, start/finish bounds, DST days, custom periods, and empty or sparse data.
