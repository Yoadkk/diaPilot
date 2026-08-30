# Generated output policy

DiaPilot tracks application source, Xcode project/workspace configuration, tests,
runtime manifests, approved production assets, reproducibility scripts, database
migrations, and project documentation.

Bulk research downloads, contact sheets, scratch work, simulator result bundles,
and generated QA workspaces are reproducible or temporary and are intentionally
ignored. The concise Phase 4 integration report remains tracked as the baseline
record. Phase 5 retains its implementation report and a small curated set of
representative visual-QA screenshots under `outputs/diapilot_phase5_20260830/`.

Credentials and machine-specific configuration are never tracked. A distributable
template such as `.env.example` may be committed, but `.env` variants, signing
material, provisioning profiles, and `Supabase.xcconfig` remain ignored.
