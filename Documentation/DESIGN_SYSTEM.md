# diaPilot design system

Code: `DiaPilot/DesignSystem/DPTheme.swift` (tokens) and `DPComponents.swift` (components). The legacy `DiaPilotStyle` names map onto these tokens, so older screens share the same palette.

## Principles

Calm, precise, effortless. Medication name, dose, unit, and time are always the most prominent information on a row or card. Color carries meaning only where it has to: the primary blue for actions and scheduled items, green for logged, violet for snoozed, neutral gray for skipped and not logged. Amber and red are reserved for states that need attention (overdue, expiring, permission problems). There are no decorative gradients or glass effects, and surfaces use a hairline border with at most a faint shadow in light mode.

## Tokens

| Group | Tokens |
|---|---|
| Color | `primary`, `primaryStrong`, `primarySoft`, `onPrimary`, `background`, `surface`, `surfaceRaised`, `surfaceMuted`, `separator`, `textPrimary/Secondary/Tertiary`, `success(Soft)`, `warning(Soft)`, `critical(Soft)`, `snoozed(Soft)`, `neutral(Soft)`, `chartSeries` |
| Typography | `screenTitle`, `sectionTitle`, `cardTitle`, `body`, `bodyEmphasis`, `caption`, `captionEmphasis`, `micro`, `doseValueLarge`, `doseValue`, `doseValueCompact`, `time`, `metricValue`. All are built on Dynamic Type text styles; numbers use rounded, monospaced digits. |
| Spacing | `xxs 2`, `xs 4`, `s 8`, `m 12`, `l 16`, `xl 20`, `xxl 28`, `xxxl 40`, `screen 16` |
| Radius | `s 8`, `m 12`, `l 16`, `xl 22` |
| Elevation | `flat`, `card`, `raised` (shadow only in light mode) |
| Motion | `DPMotion.standard` via `dpAnimation(value:)`, which becomes instant when Reduce Motion is on |

Every color token defines light and dark values. Foreground tokens were chosen for at least 4.5:1 contrast on `surface`; verify on device with Accessibility Inspector before release.

## Components

`DPButtonStyle` (primary, secondary, tertiary, destructive; regular and compact), `dpCard`, `StatusBadge` and `DoseStatusStyle` (the single mapping from an occurrence status to wording, symbol, and color), `DoseAmountText`, `DPSectionHeader`, `DPIconTile`, `DPEmptyState`, `DPBanner`, `DPMetricTile`, and `DPToast` with `storeFeedbackToast` (a haptic plus a VoiceOver announcement after saving).

## Accessibility and localization

- Layouts switch to vertical stacks at accessibility text sizes (`AnyLayout`, `ViewThatFits`).
- Rows combine into one VoiceOver element. Timeline rows expose Log, Snooze, and Skip as accessibility actions, and dose amounts read as "12 units".
- Leading/trailing alignment is used throughout, so Hebrew right-to-left layout mirrors correctly. English and Hebrew strings live in `Localizable.xcstrings`.
