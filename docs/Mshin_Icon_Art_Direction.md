# Mshin — Unified 3D Icon Art Direction

Status: mandatory production standard; visual implementation and per-asset acceptance are tracked separately.

## Reference standard

The four user-supplied PNG references (police station, power facility, industrial factory, and wind turbine) define the target family. Every redesigned icon must look like it belongs beside those examples.

## Non-negotiable asset rules

1. Deliver each icon as an individual PNG with a genuinely transparent alpha channel. A checkerboard, white/black matte, gradient, studio backdrop, or opaque canvas is not transparency.
2. Use a consistent high-quality 3D/isometric game-asset treatment: three-quarter elevated view, coherent perspective, readable volume, modeled materials, crisp silhouettes, realistic but controlled details, ambient occlusion, and one consistent upper-left key light.
3. Design from the exact icon ID, catalog description, and in-game role. Never substitute a generic symbol where the catalog calls for a specific building, product, service, or object.
4. Keep the complete subject inside the canvas with consistent visual scale and padding. Use an object-specific footprint/base only when it is part of the subject (e.g. a building lot); do not add decorative cards, frames, badges, UI tiles, or unrelated scenery.
5. No embedded labels, captions, watermarks, logos, or fake UI. Distinctive readable details must survive at the actual mobile HUD/menu display size.
6. Match material response, color saturation, edge sharpness, shadow softness, camera elevation, and object scale across the whole catalog. Category identity may change; rendering language may not.
7. PNG alpha must be validated programmatically. Do not accept a visually checkerboard-looking preview as proof of transparency.
8. Preserve stable resource IDs, file paths, runtime mappings, and gameplay behavior. Asset replacement must not silently change code-side identity or UI semantics.

## Asset families

- Buildings: trade/service-specific silhouettes, facade, roofline, entrances, and functional props.
- Industrial and energy: distinct machinery, tanks, stacks, turbines, substations, and utility structures.
- Crafted goods and raw materials: recognizable individual 3D objects, not flat pictograms.
- Residential and specializations: unique architecture/landmarks appropriate to the exact catalog entry.
- Status and feedback: compact, unmistakable 3D scene/object cues; legibility takes priority over decorative detail.
- HUD and navigation: same 3D rendering family, simplified only as needed for small-size recognition; retain clear directional/action meaning.

## Production and acceptance sequence

1. Inventory every catalogued PNG and map it to its exact runtime ID, description, family, and use site.
2. Visually inspect existing assets and mark each as KEEP, REFINE, or REDESIGN. Recently corrected assets are protected from accidental regression; notably retain the merged transparent 3D hard-hat work unless a concrete defect is demonstrated.
3. Generate and review one family at a time. A multi-icon contact sheet is a review aid only; every shipped icon must be its own PNG.
4. Check transparency, dimensions, subject bounds, visual family consistency, and small-size readability.
5. Verify runtime path resolution and capture the actual game UI where each icon appears. Static file existence is not proof of runtime display.
6. Ship in reviewable PR batches. Do not claim the full catalog is complete until every catalog entry has an accepted asset or an explicitly documented KEEP decision.

## Known inventory baseline

The current `ICON_CATALOG_AUDIT.txt` on `main` inventories 264 image files. It documents runtime mappings and several filename/path mismatches; it explicitly does not claim that every file is visually good or displayed at runtime. Re-run the inventory against the branch before each asset batch because the count and mappings may change.

## Explicitly protected work

- Preserve the merged `hard_hat_3d.png` transparent marker and its texture-only treatment.
- Preserve the merged tutorial advisor artwork and its existing panel treatment.
- Do not reintroduce the removed in-game 2D/3D building gallery. Use external contact sheets and normal gameplay screenshots for review.
- Do not overwrite assets merely because they appear in the inventory; visually classify them first.
