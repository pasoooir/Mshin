# Mshin Building Visual Acceptance — Phase 10

## Purpose

Prove that architectural progression is rendered by the actual game scene, not merely represented by source code or additional mesh counts. This workflow creates repeatable evidence for every buildable catalog type and each stage that the catalog says is available.

## Capture method

- Load the live `BuildManager.building_types` catalog at test runtime; do not maintain a second hard-coded list of building IDs.
- Instantiate the production `BuildingGallery.gd` overlay and let it build previews through `Building.tscn` and `Building._create_visual()`.
- Use the gallery's isolated SubViewport, fixed initial lighting and camera fit.
- Capture one PNG per exact building type, with all real stages visible side by side.
- Record each stage's mesh instance count, transformed bounds, catalog footprint and stage index.
- Compare adjacent stage image regions using a simple pixel-delta ratio. Flag very low deltas for manual review; never treat the ratio as an aesthetic score or automatic acceptance.
- Upload `building-gallery/*.png` and `manifest.json` in the existing `mshin-webgl-browser-acceptance-<commit>` Actions artifact.

## Running locally

From the repository root:

```bash
cd godot-city-buildit
mkdir -p artifacts/visual-acceptance
xvfb-run -a env LIBGL_ALWAYS_SOFTWARE=1 godot --audio-driver Dummy --path . res://tests/building_gallery_visual_smoke.tscn
```

When `GITHUB_WORKSPACE` is set, output is written to `$GITHUB_WORKSPACE/artifacts/visual-acceptance/building-gallery/`. Otherwise it is written to the game's `user://visual_acceptance/building-gallery/` directory.

## Interpretation

A passing run proves that every current catalog entry was instantiated through the production renderer path and that non-empty captures and diagnostic metadata were produced. It does **not** prove that the architecture is attractive, clearly differentiated at normal gameplay scale, free of all clipping, or correct on a physical Android device.

The manifest deliberately keeps every building at `visual_review_pending`. Human reviewers must inspect all captures and record a type/stage-specific outcome. A low adjacent-stage pixel delta is a review flag, not an automatic failure or proof of identical architecture; a high delta is not proof of good design.

## Remaining acceptance gates

- Inspect every catalog PNG at gallery scale and at normal gameplay camera scale.
- Review silhouette, massing, facade, entrance, roof, materials, functional details and plot fit.
- Test rotated occupied cells and adjacent-building overlap.
- Compare rendered Save/Load for representative and maximum-stage buildings.
- Measure frame time and memory with the gallery closed and open on low-quality settings.
- Complete a physical Android landscape review; Chromium and Xvfb are not device acceptance.
