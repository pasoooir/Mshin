# Land expansion and desert livestock

## Land expansion behavior

- The playable land grid is divided into 8×8-cell plots.
- A 6×6 block of plots is owned at the start; the remaining grid is shaded darker and outlined when directly adjacent to owned land.
- Expansion follows the SimCity BuildIt interaction pattern: select a connected adjacent plot, inspect its item requirements, then confirm the claim.
- The three special items are Dozer Wheel, Dozer Blade and Dozer Exhaust. A claim checks all requirements first and removes them atomically from City Storage.
- Mayor Level 10 is required to claim land. Requirement counts vary by plot distance and a deterministic plot variation; this is Mshin balancing, not a claim that EA uses these exact numbers.
- Happy citizen opinion bubbles can award one expansion item from Mayor Level 8. Global Trade market refreshes surface all three expansion item types from Mayor Level 10.
- A claimed plot immediately becomes buildable for buildings and roads. Ownership is stored per region in the existing region snapshot and survives save/load.

## Livestock boundaries

- The existing sheep and cattle MultiMeshes are retained; they are no longer static.
- Animals wander within two sandy pasture strips at the far north and south map edges.
- Every movement step validates pasture bounds, asphalt exclusion, unlocked land exclusion and nearby road cells. Invalid steps are rejected and the animal turns back.
- Sheep and cattle parts are moved as linked MultiMesh instances, avoiding one scene node per body part/animal.

## Reference

The interaction model is based on EA's official SimCity BuildIt beginner guide: expansion plots must connect to current city limits, each plot displays its required bulldozer special items, and the player confirms after collecting them.

https://help.ea.com/en/articles/simcity/simcity-buildit/beginner-guide/

The special-item set (Dozer Wheel, Dozer Blade, Dozer Exhaust) follows the established SimCity BuildIt land-expansion mechanic. Plot size, initial ownership, level gate and exact Mshin item counts are implementation choices for this project.


## Backward-compatible saves

- Save version 3 predates land ownership. During load, every plot containing an already-saved road or building footprint is migrated to owned land before restoration. This prevents existing cities from losing placed objects or failing to load.
- New version 4 saves store the complete owned-plot set per region.


Expansion items are special inventory goods, not factory raw materials. They are collectible from eligible happy-citizen bubbles and tradeable through the existing Global Trade system; factories do not manufacture them.


## Map geography guard

- Expansion plots are generated only in the connected north/south land corridor. The western motorway asphalt reserve and eastern ocean/coastline tiles are excluded from purchase, so no expansion offer places buildable land over the highway or sea.


The camera pan boundary now reaches the map edge (90 world units), so players can actually view the newly expanded plots and both desert grazing strips.


The visible build grid is generated from owned plots rather than a fixed starter rectangle. When a plot is purchased, its build grid appears immediately; locked plots remain shaded and do not receive build-grid lines.


## City expansion equipment presentation

The land-expansion economy uses the three SimCity BuildIt-style bulldozer Special Items:
- `dozer_wheel` — Dozer Wheel
- `dozer_blade` — Dozer Blade
- `dozer_exhaust` — Dozer Exhaust

Mshin ships original, locally bundled transparent PNG artwork for these three items in `assets/icons/special/`. The images are authored for this project and are not copied from EA artwork. They are imported as local Godot resources so the Web build does not depend on a runtime CDN request or network availability.

The expansion plot picker shows all three quantities on every adjacent available plot. Selecting a plot shows each required quantity beside the player's current City Storage quantity. The SimCash shop uses the same icon catalog, and purchases still add the real Special Item to City Storage; they never bypass the normal expansion transaction.

The existing progression contract remains authoritative: Mayor Level 10, adjacency to owned land, the curved-coast/highway exclusions, each plot's own item requirements, atomic item consumption, ownership update, and save/load persistence.


## Complete visible plot-ownership layer

- The expansion preview now shades every valid inland parcel, not only the next purchasable ring.
- Owned parcels use a restrained green overlay, adjacent purchasable parcels use a high-contrast gold fill/border, and non-adjacent future parcels remain visibly locked with a muted dark overlay.
- All parcel overlays and borders are batched into two mesh surfaces; no per-plot scene nodes are created. The permanent highway corridor and coastal reserve remain excluded.
- Each parcel represents 8×8 cells at 2 m per cell (256 m²). The panel shows coordinates and expansion ring, and the selected plot shows its area and live Dozer Wheel/Blade/Exhaust stock-versus-cost.
- Equipment requirements remain location-based: the ring distance from the free starter district drives the item counts. The player can only claim a plot adjacent to currently owned land, so the city grows as a connected network.
- Plot ownership, expansion purchases, legacy migration, and build/road placement validation continue to use the same authoritative LandExpansionManager state. The overlay is a view of that state, not a second ownership database.
- Automated regression coverage now checks owned/available/locked classification, the 256 m² parcel size, and the presence of the batched ownership overlay.

## Phase 1 ownership and transaction hardening

- The existing `LandExpansionManager` remains the sole owner of plot state. The claim path now rejects synchronous re-entry while `StorageManager.remove_items()` emits its inventory-change signal, preventing a listener from starting a second claim before the first ownership commit.
- The mobile plot picker switches to a single column below 720 logical pixels, reduces margins and typography, and lets plot cards fill the available width rather than forcing two 250 px cards into a narrow viewport.
- The selected plot's three equipment counts refresh immediately when City Storage changes. This refresh does not repeatedly trigger advisor messages. Level, ownership and viewport-size changes rebuild the list while retaining a still-valid selection.
- The picker continues to use the shared `Icons` catalog and the original local PNG files: `dozer_wheel.png`, `dozer_blade.png`, and `dozer_exhaust.png`. No replacement or remote artwork is introduced.
- GameplaySmoke now exercises the real manager transaction: starter ownership and plot area, negative-cell floor mapping, level gating, partial-inventory failure without consumption, successful exact consumption, synchronous re-entry rejection, duplicate-claim rejection, save/restore without a purchase event, highway reserve exclusion, four-direction adjacency, and legacy road ownership migration.
- These changes harden and validate Phase 1 only. Terrain meshes, world geometry, camera behavior, RoadSystem construction behavior and the existing batched ownership overlay are not redesigned in this phase.

## Phase 2 — purchased-land terrain and road integration

- Purchased plots remain level construction surfaces at the existing world build datum. The surrounding unowned terrain now transitions back to its natural relief over a 3 m buffer, including diagonal parcel corners, so coarse terrain triangles do not create a sharp lip or isolated spikes at plot boundaries.
- The transition buffer is visual-only. It does not change `LandExpansionManager.is_cell_unlocked()`, `is_cell_buildable()` or `is_cell_road_buildable()`; adjacent unowned plots remain unavailable to building and road placement.
- Tree, shrub and ground-cover placement excludes both owned plots and the terrain transition buffer. The buffer must remain visually clear so vegetation does not grow through the newly levelled edge.
- Existing `BuildManager` and `RoadSystem` continue to consume the same authoritative LandExpansionManager checks. No second road/buildable-area map is introduced.
- A land-ownership change rebuilds the terrain, ownership overlay, plot grid and natural-detail batches, but does not recreate the coastline's unchanged `CoastalWater` and `ShallowWater` meshes. Region changes still rebuild the complete climate/coast presentation.
- VisualPresentationSmoke checks the exact purchased-plot center and edge heights, adjacent transition falloff, visual-only buffer behavior, foliage clearance, building/road eligibility and the land-change water-mesh preservation contract.
- No changes are made to road width, road topology, Gateway geometry, camera controls, starter-city terrain or the existing asphalt materials.


## Phase 3 — compact purchase panel and exact plot selection feedback

- The land purchase panel is a focused confirmation surface, not a plot browser: the player chooses a specific available parcel directly in the world and the panel shows only that parcel's three bulldozer requirements.
- Each of the three local Special Item icons displays live City Storage stock versus the exact required quantity. A green check appears only when that item's requirement is satisfied; incomplete items remain visibly pending.
- The Expand action stays disabled until the authoritative LandExpansionManager.can_expand_tile() check passes, including Mayor Level, four-direction adjacency, valid coastal bounds and all three inventory quantities.
- The missing-parts action opens the existing SimCash store. The existing per-item purchase transaction remains authoritative: it checks unlock level, SimCash balance and free City Storage capacity, then adds the actual item to storage. The land purchase itself still consumes the complete required set atomically.
- The selected parcel receives a dedicated cyan translucent surface tint and bright perimeter outline in the world. The highlight tracks the exact selected tile, is removed when the panel closes or selection is cleared, and is rebuilt on selection changes without rebuilding the complete parcel ownership mesh.
- Responsive layout keeps the three item indicators and both actions legible on narrow mobile screens; it does not introduce a second ownership model or modify build/road eligibility.
- GameplaySmoke verifies the live item counts, pending/complete check states, wallet-store handoff, disabled/enabled purchase state, selected-plot highlight contract and mobile/wide layout transition.
