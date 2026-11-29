# Mshin Road System V2 — Audit and Migration Plan

Date: 2026-11-29
Base: main
Target branch: rebuild/road-system-v2-20261129
Engine target: Godot 4.3, GL Compatibility

## Audit scope

Initial repository inspection covered the main scene, road and traffic scripts, world presentation, save/restore, build placement, and current gameplay/visual smoke tests.

## Verified current ownership

- `scripts/systems/RoadSystem.gd` owns the grid road dictionary, road levels, placement validation and economy transaction, gateway connectivity, demolition impact checks, building frontage refresh, per-tile mesh generation, chunk composition, markings, curbs, sidewalks, and service/traffic recalculation.
- `scripts/systems/RoadSurfaceMaterial.gd` procedurally creates and caches a shared asphalt albedo and normal texture.
- `scripts/world/WorldPresentation.gd` owns coastal world presentation and the permanent highway: highway pavement, shoulders, lane markings, guardrail clearance, ramps, signage, reflectors, and lighting.
- `scripts/autoload/TrafficManager.gd` consumes the cell graph and road levels for routing, capacity, lane behavior, highway traffic, and station access.
- `scripts/autoload/BuildManager.gd` consumes road occupancy and gateway-connected frontage for building placement and operational access.
- `scripts/autoload/SaveManager.gd` serializes road cells as [x, z, level] and restores them through the RoadSystem API. Current save version is 5.
- `scenes/main.tscn` instantiates both WorldPresentation and RoadSystem under World.
- `tests/GameplaySmoke.gd` contains gameplay, grid-path, gateway, traffic, road access, and material contract tests.
- `tests/visual_presentation_smoke.gd` contains source-contract checks for road chunking and highway/ramp geometry. These checks are not a substitute for rendered visual acceptance.

## Confirmed architectural problems

1. RoadSystem is a multi-responsibility class: domain data, economy, graph connectivity, building access, rendering, chunking, and service notifications are coupled.
2. The city-road domain is a cardinal grid of 2 m cells. It is useful for legacy placement/save compatibility but does not represent arbitrary path geometry or a true road graph.
3. City road rendering first creates detached per-cell mesh nodes, then merges their surfaces into 8x8 chunks. This retains redundant intermediate mesh objects and makes local edits rebuild the chunk composition.
4. Highway generation lives inside WorldPresentation rather than a dedicated road subsystem.
5. TrafficManager and BuildManager directly depend on RoadSystem-specific cell APIs and constants.
6. SaveManager restores roads sequentially from the gateway and assumes cell adjacency. Replacing the data model without a migration adapter would risk user cities.
7. Existing visual tests inspect source strings and generated mesh metadata; they do not prove that the WebGL scene has no cracks, z-fighting, terrain bleed, or visually incorrect ramp transitions.

## Migration decisions

### Rewrite behind compatibility contracts
- RoadSystem: replace internals with a domain/network manager and a renderer facade. Preserve currently consumed public methods during migration.
- RoadSurfaceMaterial: replace with a shared profile/material library. Preserve local-only assets and GL Compatibility-safe opaque materials.
- WorldPresentation highway/ramp code: extract into HighwayGenerator, RampGenerator, RoadMarkingGenerator, and signage/lighting sub-generators. WorldPresentation should orchestrate presentation only.

### Preserve as consumers, then adapt
- TrafficManager: retain routing and vehicle simulation behavior; replace direct assumptions incrementally with graph/network queries.
- BuildManager: retain building placement/economy rules; use a stable road-access query interface.
- SaveManager: retain existing save payloads and version-5 compatibility; add a versioned migration only after the new graph schema is implemented and tested.
- CityInput/HUD: retain user interaction semantics while moving path preview/commit to RoadPlacementController.

### Preserve and replace tests
- Keep economy, connectivity, building-access, upgrade, demolition, and traffic behavioral coverage.
- Replace tests that assert old source-code strings or internal mesh composition with public API tests, geometry invariants, scene checks, and captured WebGL visual evidence.
- Do not delete or weaken tests to make CI pass.

## Proposed target architecture

- RoadNetworkData: authoritative graph and stable IDs for nodes/edges/junctions.
- RoadPathData and RoadProfile: path centerline, width, lane count, shoulder/sidewalk and material profile.
- RoadGeometryUtils: robust tangent/normal, offset, miter limit, bevel fallback, triangulation and height interpolation.
- RoadMeshGenerator: continuous road ribbons and profile surfaces.
- RoadJunctionGenerator: topology-aware junction surfaces and marking continuity.
- HighwayGenerator and RampGenerator: separate permanent highway and access geometry.
- RoadMarkingGenerator: lane, edge, stop-line, crosswalk and directional markings.
- RoadMaterialLibrary: shared local materials/textures.
- RoadNetworkManager: graph lifecycle, stable IDs, dirty-region tracking and compatibility queries.
- RoadPlacementController: pointer/touch path preview, snapping and atomic commit.
- RoadUpgradeManager: profile changes and economy integration.
- RoadValidation: graph, geometry, collision and persistence invariants.

The legacy cell grid remains an adapter/index for land occupancy and old saves during migration. It must not remain the source of truth for rendered road geometry.

## Merged PR review (2026-11-29)

The following road-system PRs are merged into main:
- #761 establishes the initial Road System V2 data resources, bounded join geometry, continuous road mesh generator, network manager and geometry smoke probes. Its original scope explicitly excludes live-scene replacement, traffic/building adapters, save migration and WebGL visual acceptance.
- #762 routes permanent highway slip-ramp pavement through RoadPathData and RoadMeshGenerator and reuses RoadGeometryUtils join frames. Its PR description explicitly states that the legacy city-road grid renderer and save/traffic/building adapters remain.
- #760 widens ramp pavement and matching guardrail portals and extends VisualPresentationSmoke with width/portal assertions.

These merges are incremental geometry/foundation work, not completion of the V2 migration. At the audit base commit, main still instantiates the legacy RoadSystem node; RoadNetworkManager is not part of the live scene hierarchy. WorldPresentation uses the V2 path/mesh helpers for the highway ramps, while the city grid, gameplay adapters and persistence remain legacy-owned.

## Deletion policy

No legacy road file, scene resource, material, texture, or test will be deleted until:
1. all references and serialized contracts have been inventoried;
2. the replacement is wired into the live main scene;
3. old saves are migrated without data loss;
4. gameplay and visual acceptance tests pass;
5. the old implementation has no remaining runtime callers.

## Acceptance gates

- deterministic path geometry for straight, curved, S-curve, and tight-turn inputs;
- bounded miter joins and bevel fallback with no degenerate triangles;
- continuous ramp-to-highway and ramp-to-city surfaces;
- T, four-way, and multi-arm junction geometry with marking continuity;
- collision and road-access behavior;
- upgrade/demolition/economy invariants;
- save/load round-trip and version-5 migration;
- only affected chunks rebuilt after edits;
- Godot headless validation and actual GL Compatibility/WebGL browser captures at city, medium, close, and junction/ramp detail scales.

## Evidence status

This document records repository inspection only. No replacement implementation, runtime test, WebGL build, or visual acceptance result is claimed by this audit.
