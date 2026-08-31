# Phase 5 visual QA index

The `light_iphone_16_pro` and `dark_iphone_16_pro` directories contain matching,
curated captures from the completed medication-management workflow:

| File | Screen/state |
|---|---|
| `01-empty-home.png` | No-medication onboarding |
| `02-medication-selection.png` | Exact catalog presentation selection |
| `03-medication-setup.png` | Category-aware initial setup |
| `04-active-home.png` | Active instance on Home |
| `04a-add-log-sheet.png` | Manual dose/usage log sheet |
| `05-medication-detail.png` | Canonical instance detail |
| `06-finished-state.png` | Finished instance before replacement |
| `07-replacement-flow.png` | Start Another physical instance |
| `08-log-timeline.png` | Medication log history |
| `09-previous-instance.png` | Archived previous instance |
| `10-fallback-visuals.png` | HELD and oral category fallbacks |

Device: iPhone 16 Pro simulator, iOS 18.3.1. The dark set was captured with the
simulator in system dark appearance after correcting adaptive surface contrast.

The continued iPhone SE run was externally interrupted after application launch
progress and did not leave a result bundle. It is documented as indeterminate in
the implementation report; these primary-device captures do not substitute for it.
