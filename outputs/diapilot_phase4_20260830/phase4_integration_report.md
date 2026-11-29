# DiaPilot Phase 4 — Production Device Asset Integration

Date: 2026-08-30

## A. Architecture

The production source-of-truth chain is now:

`medication_catalog.json` → stable `catalogID` + `presentationID` → bundled unchanged Phase 3 manifest → `MedicationVisualResolver` → `MedicationDeviceImage` → SwiftUI screens.

The stable presentation identity is the deterministic composite `catalogID::requestedAssetStem`, for example `MED-0095::novorapid_flexpen`. Oral records use `catalogID::deferred-oral`. Resolution is an exact dictionary lookup and does not use medication names, localization, search normalization, fuzzy matching, image recognition, or PNG contents. Search remains display-only and cannot choose an asset.

The unchanged Phase 3 JSON is the sole presentation-to-asset mapping. The import script reproducibly validates and packages its referenced PNGs as Xcode imagesets. Swift does not contain a second hand-maintained product mapping.

`MedicationVisual` exposes the presentation identity, mapping status, local asset name, category, and fallback reason. `MedicationDeviceImage` loads only the requested local image through the native asset system. It preserves aspect fit and transparency, supports arbitrary frames, has an adaptive light/dark surface, and renders a category-level SF Symbol fallback when the mapping is HELD, oral/deferred, unknown, or the compiled image is missing. It is hidden from accessibility when adjacent text already supplies identity; callers can provide a domain-derived label when the image communicates identity independently.

`presentationID` was added as optional SwiftData-backed medication metadata. New catalog selections persist the exact presentation identity. Existing records without it deliberately use a neutral category fallback rather than guessing. `catalogID` remains the semantic medication product identity.

## B. Important files changed

- `DiaPilot/Resources/device_asset_manifest.json`: byte-identical authoritative Phase 3 manifest.
- `DiaPilot/Resources/DeviceAssets.xcassets/`: 102 approved PNGs in 102 imagesets; original bytes, filenames, transparency, and resolution preserved.
- `Scripts/sync_phase3_device_assets.py`: reproducible manifest/asset validation and import.
- `DiaPilot/Domain/Visuals/MedicationVisual.swift`: production visual/status/fallback model.
- `DiaPilot/Infrastructure/Visuals/DeviceAssetManifest.swift`: manifest decoder and stable composite identity.
- `DiaPilot/Infrastructure/Visuals/MedicationVisualResolver.swift`: exact resolver and manifest validation.
- `DiaPilot/Infrastructure/Catalog/MedicationCatalog.swift`: joins 119 catalog records to 128 device mappings plus 67 oral fallbacks.
- `DiaPilot/Domain/Models/Medication.swift`, `MedicationCatalogProduct.swift`, `Infrastructure/Local/Models/MedicationRecord.swift`, `Infrastructure/Local/Mapping/LocalModelMapper.swift`, and `Application/MedicationStore.swift`: carry and persist presentation identity and expose resolution.
- `DiaPilot/Features/Shared/MedicationDeviceImage.swift`: reusable renderer and safe fallback.
- `DiaPilot/Features/AddMedication/AddMedicationFlow.swift`, `Home/HomeView.swift`, `Shared/MedicationCard.swift`, `MedicationDetail/MedicationDetailView.swift`, `Logging/LogUseView.swift`, `Log/MedicationLogView.swift`, and `History/MedicationHistoryView.swift`: production UI integration.
- `DiaPilot/Features/Debug/DeviceVisualValidationView.swift` and `App/DiaPilotApp.swift`: DEBUG-only integrated validation surface.
- `DiaPilotTests/MedicationVisualResolverTests.swift` and `MedicationDeviceImageRenderingTests.swift`: integrity, identity, fallback, persistence, and rendering coverage.
- `project.yml` and regenerated `DiaPilot.xcodeproj`: include the asset catalog. The stale generated AppIcon build setting was cleared because the repository has no AppIcon imageset.

No dose, expiration policy, medication safety, CGM, insulin-on-board, pump dosing, or lifecycle-state logic was modified.

## C. Asset integration

| Check | Result |
|---|---:|
| Phase 3 production PNGs discovered | 102 |
| PNGs integrated into application resources | 102 |
| Manifest presentation mappings | 128 |
| GENERATED mappings | 100 |
| REUSED mappings | 13 |
| HELD mappings | 15 |
| Oral/deferred catalog records | 67 |
| Application presentation identities | 195 |
| Orphan production PNGs | 0 |
| Missing referenced PNGs | 0 |
| Duplicate production filenames | 0 |
| Duplicate presentation identities | 0 |
| Unsupported statuses | 0 |
| Unresolved applicable catalog records | 0 |

The bundled manifest equals the Phase 3 source byte-for-byte and has SHA-256 `073040003f35348b25528f6dab6d1e9927abf4c4f5b34869685ca9ce74cae727`. REUSED mappings point to and load their canonical existing asset without physical duplication. HELD entries have no commercial asset and resolve to category fallback. The 67 oral records receive only the oral fallback; no oral images were created.

## D. Legacy migration

The previous hand-drawn `MedicationArtwork`/`PenArtwork` production path was removed from the app UI. Its role as a generic fallback was replaced by the single category-aware fallback inside `MedicationDeviceImage`. No competing hard-coded medication-image mapping remains; repository search finds local asset loading only in the resolver-backed component.

Phase 1–3 output/reference imagery outside the application source was retained and is unused at runtime. Unrelated design assets were not deleted.

## E. UI integration

The production visual system is used by:

- medication/presentation search and setup;
- active medication/home cards and empty-state fallback;
- medication detail;
- dose/log-use flow;
- log/history timeline rows;
- previous/finished medication views.

Every view continues to display textual medication identity; imagery is never the sole identifier. The repository contains no widget target, so no widget integration or redesign was performed.

## F. Validation evidence

- Reproducible import: passed with 102 copied assets, 128 mappings, status counts 100/13/15, hash-verified copies, zero source/manifest mismatches.
- JSON validation: both bundled catalog and manifest passed `jq empty`; source and bundled manifest passed `cmp`.
- Asset catalog: 102 imagesets, 102 PNGs, and 103 `Contents.json` files; Xcode `actool` compilation passed as part of the app build.
- Application build: `xcodebuild`, iPhone 16 Pro simulator / iOS 18.3.1 / iOS 17 deployment target, `** BUILD SUCCEEDED **`.
- Final unit suite: 44/44 tests passed, 0 failures.
- Resolver/integrity tests cover every GENERATED, REUSED, HELD, and deferred oral entry; unknown fallback; stable-name independence; identity uniqueness; 195-presentation catalog coverage; bundled images; and SwiftData round-trip.
- Component render test: 70 successful renders (7 representative states × 5 sizes × light/dark) plus a missing-compiled-asset fallback render.
- End-to-end UI suite: 1/1 passed, covering add, log, finish, history, and relaunch persistence.
- DEBUG validation surface rendered the real component on simulator in light and dark appearance. Captures are in `validation/device_visual_validation_light.png` and `validation/device_visual_validation_dark.png`. The checked set includes NovoRapid FlexPen, Garzulys reuse, Mounjaro 7.5 mg, Afrezza, NovoLog reuse, a HELD Mounjaro KwikPen, an oral fallback, and 64/96/128/192/256-point sizes.
- Existing lifecycle policy/repository tests remained green: persisted states stay active/finished/archived and expired remains derived.

## G. Exceptions and deliberate limits

- The 15 HELD mappings and 67 oral/deferred records intentionally use neutral fallbacks; they are accounted for, not unresolved defects.
- Existing persisted medication rows created before Phase 4 have no `presentationID`; they safely fall back and are not guessed from names. New selections persist the identity.
- No Supabase migration was needed. The current cloud layer is a protocol stub and no backend medication schema is implemented here; semantic `catalogID`/`presentationID` live in the domain/local model rather than storing PNG filenames.
- There is no widget target to integrate.
- This workspace has no Git metadata, so `git status` could not be produced. Changes were kept to app/project/test resources and the new Phase 4 output directory; synced `sources/` files were not modified.
- No Phase 3 PNG was altered or regenerated. No Phase 5 work was started.

## H. Phase 5 recommendation

Phase 5 should focus on catalog lifecycle and migration UX: establish a versioned catalog/manifest release pipeline, add an explicit user-confirmed presentation chooser for legacy records that lack `presentationID`, and conduct accessibility/device testing with real users on multiple device sizes. Keep visual mapping updates manifest-driven and retain the rule that structured catalog identity—not imagery—determines medication identity.
