# Unique Realistic City-Building Asset Matrix

Status: **first LA architectural pack implemented; full catalog remains in progress**. The six showcase scenes below are locally authored and assigned by exact game type. Remaining catalog assets and device-level visual/performance review are still open.

## Non-negotiable visual target

Every player-placeable building type must resolve to its own recognizable 3D asset (or a documented, deliberately shared architectural family only where the gameplay item is genuinely the same building). A generic category model, white box, untextured fallback, or recolored copy does **not** satisfy this requirement.

Each asset must be attractive at the normal mobile isometric camera distance and remain legible when zoomed in. It needs a distinct silhouette, use-specific architecture, coherent scale, authored material palette, roof treatment, facade openings, entrance, signage/equipment, ground contact, and appropriate surroundings where footprint allows. Color variation must be designed per asset, not applied as a single category tint.

## Inventory verified from BuildManager.gd on main

The inventory below is based on `building_types` in `scripts/autoload/BuildManager.gd`. It lists player-facing entries and marks legacy entries separately. Names are current in-code names, not a claim that all have final localized labels.

### Residential

| Type ID | Required distinct visual |
|---|---|
| `residential_1` | Compact starter detached home; pitched roof, porch, garden and driveway |
| `residential_villa` | Premium villa; different footprint composition, roofline, glazing and landscaped yard |
| `residential_2` | Mid-rise apartment block; multiple balconies, repeated but varied windows, lobby |
| `residential_apartment` | Distinct contemporary apartment building; different facade rhythm and roof silhouette |
| `residential_farm` | Farmstead; farmhouse, barn/shed, crop rows and rural yard |
| `la_glass_tower` | Tall blue-green curtain-wall residential tower with podium and stepped crown |
| `la_dome_tower` | Warm stone residential tower with a glazed dome crown and ringed cornice |
| `la_modern_apartment` | Four-floor contemporary apartment with balcony slabs and recessed glazing |
| `la_roof_garden_villa` | Low horizontal villa with extensive planted roof and rooftop trees |

### Commercial / shops

Every shop below must be identifiable by its actual trade, not by a generic shop shell with a changed sign.

| Type ID | Required distinct visual identity |
|---|---|
| `building_supplies` | Building-materials retailer; lumber/brick display, loading bay and industrial shelving visible through glazing |
| `shop_chain` | Modern chain convenience store; branded canopy, broad storefront glazing and parking |
| `restaurant_traditional` | Traditional restaurant; warm materials, dining frontage, terrace and kitchen exhaust |
| `fast_food` | Fast-food outlet; bold contemporary frontage, drive-through lane/window where footprint permits |
| `art_supplies` | Art-supplies shop; creative colorful facade, display windows and art motifs |
| `hardware_store` | Hardware store; workshop-style frontage, tool displays and loading access |
| `farmers_market` | Open-air / covered farmers market; stalls, awnings, produce colors and canopy |
| `furniture_store` | Furniture showroom; large display windows, modern showroom massing and delivery access |
| `gardening_supplies` | Garden center; greenhouse glazing, plant racks, pots and green roof accents |
| `donut_shop` | Small bakery/donut shop; distinctive shopfront, display glazing and warm bakery palette |
| `home_appliances` | Appliance showroom; large glazed display bays and clean modern facade |
| `fashion_store` | Fashion boutique; elegant storefront, mannequins/display glazing and tailored facade |
| `sports_shop` | Sports retailer; energetic facade, equipment display and athletic graphic elements |
| `toy_store` | Toy store; playful but polished color blocking, display windows and playful roof/sign silhouette |
| `restoration_office` | Restoration/conservation office; professional civic-commercial architecture and workshop annex |
| `farmers_store` | Country store; rural timber/stone details, porch and agricultural goods display |
| `dessert_shop` | Dessert/patisserie; refined pastel facade, display windows and distinctive canopy |
| `la_office_tower` | Glass office slab with horizontal floor bands, podium and rooftop plant |
| `la_commercial_arcade` | Coastal retail pavilion with broad storefront glazing, colonnade and shaded forecourt |

### Industrial / factories

Each production tier is a different facility design. Do not use the same factory mesh scaled or tinted for all tiers.

| Type ID | Required distinct visual identity |
|---|---|
| `factory_small` | Small local workshop; low industrial shed, compact chimney/vent and loading door |
| `factory_basic` | Standard factory; larger production hall, office block and loading dock |
| `factory_mass` | Mass-production plant; multiple halls, service pipes, loading yard and machinery |
| `factory_hightech` | High-tech campus; clean modular buildings, glass/metal facade and rooftop equipment |
| `factory_nano` | Nano-tech facility; precision cleanroom campus, controlled access and advanced roof plant |

Legacy save-compatible types `industrial_1`, `industrial_2`, and `industrial_3` must continue loading. They may resolve to their closest canonical factory asset only if the save compatibility mapping is explicit and tested; they are not new player-facing catalog items.

### Services / civic infrastructure

Each service facility needs a building form that communicates its function at a glance. Variants in the same service family must still have visibly different scale and design.

| Type ID | Required distinct visual identity |
|---|---|
| `power_wind` | Wind turbine installation with tower, blades, transformer pad and access |
| `power_coal` | Coal power station; boiler hall, stacks, coal handling and service yard |
| `power_wind_deluxe` | Larger wind farm / substation compound, not a scaled copy of the single turbine |
| `power_solar` | Solar farm; visible panel arrays, inverter structures and maintenance paths |
| `power_oil` | Oil-fired power plant; fuel tanks, pipework, stacks and turbine hall |
| `power_nuclear` | Nuclear station; iconic containment structure, turbine hall, cooling infrastructure and secured perimeter |
| `water_tower` | Elevated water tower with tank, legs, ladder and pipe connections |
| `water_pump` | Water pumping station; low utility building, pump hall, pipes and settling infrastructure |
| `fire_station_small` | Compact fire station; one-bay garage, red identity, apron and visible fire engine |
| `fire_station` | Full fire station; multiple apparatus bays, tower/training feature and forecourt |
| `fire_station_deluxe` | Large emergency response campus; multiple bays, training yard and support wing |
| `police_small` | Neighborhood police post; compact secure entrance and marked patrol vehicle |
| `police_station` | Police station; public entrance, secure vehicle bays and civic signage |
| `police_basic` | Mid-size police facility; distinct massing and larger vehicle court |
| `police_precinct` | Large precinct; multi-wing civic complex, secure yard and parking |
| `clinic_small` | Small neighborhood clinic; welcoming entrance, medical signage and compact parking |
| `clinic` | Larger clinic; reception wing, treatment wing and ambulance access |
| `hospital` | Full hospital; multi-storey medical massing, emergency entrance, ambulance bay and rooftop helipad only if scale supports it |
| `sewage_small` | Small wastewater outflow facility; settling tank, pipes and compact service shed |
| `sewage_basic` | Standard wastewater treatment plant; clarifier tanks, channels and operations building |
| `sewage_deluxe` | Advanced wastewater treatment campus; multiple treatment basins, covered process halls and clean landscaping |
| `waste_dump_small` | Small managed waste depot; bins, sorting pad and service shed |
| `waste_dump` | Larger landfill/transfer site; earth berms, tipping area, machinery and access road |
| `waste_incinerator` | Waste incineration plant; furnace hall, tall stack, conveyors and emission-control equipment |
| `waste_recycling` | Recycling center; sorting hall, colored material bays, conveyors and public drop-off |
| `town_hall` | Town hall; civic landmark architecture, public steps/plaza, flagpoles and clock/signage |

### Parks and recreation

| Type ID | Required distinct visual identity |
|---|---|
| `park_small` | Designed neighborhood pocket park; paths, lawn, trees, seating, play/ornamental feature and varied planting |

As new park, recreation, entertainment, education, transport, beach, mountain, or landmark types are added to the catalog, each must be added to this matrix before being marked visually complete. The current BuildManager inventory only confirms `park_small`; it does not establish that a larger park catalog already exists.

## First LA showcase pack implemented

The first six LA-inspired building scenes are implemented and assigned through exact type IDs: four residential silhouettes (glass tower, dome tower, modern apartment, roof-garden villa) and two commercial/office silhouettes (office tower and coastal arcade). Their geometry is created once per instance using low-complexity primitives and cached local materials. The new entries are available through the residential and commercial catalog ID arrays. This is a first playable pack, not full catalog completion; all remaining player-placeable types still need per-type review and many need dedicated assets.

## Current verified gap

`BuildManager.BUILDING_MODEL_REGISTRY` now maps available GLTF assets by exact gameplay type ID instead of applying one model to every entry in a category. The villa and apartment archetypes, `shop_chain`, `factory_small` (plus explicit legacy save IDs), and five trade-specific commercial scene assets (`restaurant_traditional`, `fast_food`, `hardware_store`, `farmers_market`, `furniture_store`) are now mapped by exact type ID. Other commercial types retain their own type-specific procedural identity geometry; larger factory tiers retain distinct industrial procedural designs; Farm, regional homes, services and parks also remain procedural. The five new commercial scenes are local Godot 3D scenes with unique silhouettes and trade-specific props, not GLTF files. This prevents an unrelated shop or factory from silently inheriting a generic model, but it does **not** complete the asset matrix: most player-placeable types still need their own dedicated GLB/GLTF assets, documented scale, materials, import checks and visual review.


A shared procedural PBR surface library is now integrated into the procedural mesh primitives. It generates deterministic, cached 128×128 Base Color, Normal, Roughness and Metallic maps for plaster, brick, timber, glass, metal, roof tile and concrete; window glazing and frames receive explicit semantic material hints. These are procedural textures, not photographic scans. They improve surface response but do not turn the current procedural silhouettes into individually authored GLTF assets, and they do not close any per-type model requirement.

## Asset production and integration rules

1. Create a per-type asset registry keyed by the exact `building_types` ID. Do not select a model solely from `category`.
2. Produce original or openly licensed assets. For third-party assets record source URL, creator, exact license/version, attribution obligations, modifications, and local file path. Prefer CC0 / permissive sources; never assume a license from a download page.
3. Keep all runtime assets local and offline. No CDN or runtime download dependency.
4. Use GLB/GLTF with PBR materials. Preserve meaningful material separation (glass, painted metal, brick, concrete, roof, vegetation, signage) rather than one white material or a single flat tint.
5. Keep dimensions and pivots grounded in each building's footprint and stated real-world scale. A 1x1 utility structure must not be stretched into a 4x2 facility; use an asset designed for its actual footprint.
6. Provide LOD / mesh simplification and texture budgets appropriate to mobile GL Compatibility. Use atlases/instancing where practical without making different buildings look identical.
7. Preserve gameplay data, save IDs, production recipes, service values, costs, unlock levels and placement footprints unless a separately scoped gameplay change is required.
8. A missing/invalid model must be visible in validation and must not silently present as a white cube. In development builds show a clear diagnostic placeholder; do not mark the asset complete.
9. Add automated checks for registry coverage, local file existence, GLTF import, non-empty meshes, material assignments, dimensions, and per-type uniqueness (with explicit allowlist only for legacy aliases).
10. Add visual regression evidence from the actual game camera: one gallery/contact sheet covering every catalog item, plus mobile-sized screenshots at normal gameplay zoom. Automated import tests alone do not pass visual acceptance.
11. Verify representative and then full catalog rendering on Web/Chromium mobile and desktop; benchmark draw calls, triangles, texture memory and frame time before expanding the city population.

## Acceptance checklist

- [ ] Every current player-placeable catalog ID has an explicit asset-registry entry.
- [ ] Every distinct player-facing building type has a unique, use-appropriate model and palette.
- [ ] No player-placeable building renders as a white cube or generic category fallback.
- [ ] Every asset has recorded provenance/license and is packaged locally.
- [ ] All models import in Godot and have valid meshes, materials, bounds, pivots and scale.
- [ ] All catalog models are reviewed together in an in-game gallery/contact sheet.
- [ ] Normal mobile gameplay camera shows recognizable silhouettes and readable color/material variation.
- [ ] Mobile Web performance budget is measured and passes on the agreed target device.
- [ ] README and implementation audit are updated only with evidence-backed statuses.

## Delivery sequencing

1. Asset registry + automated catalog coverage audit; eliminate silent category-wide assignment.
2. Residential showcase pack and in-game gallery.
3. Commercial pack (each trade-specific shop).
4. Industrial pack (five distinct factory tiers).
5. Civic/service pack (each facility and tier).
6. Parks/recreation pack, then future specializations as they enter the catalog.
7. Full mobile visual/performance validation and evidence-backed README update.

This is a multi-stage asset production milestone. A planning document or successful importer test is not completion of the visual work.

## Mandatory per-Level architectural progression audit — 2026-12-07

The repository-wide README contract now requires a real, camera-readable architectural change at every actual upgrade level. This section records the baseline findings from the current `Building.gd`; it is not a visual-completion claim.

| Family | Current implementation evidence | Confirmed gap against the mandatory contract |
|---|---|---|
| Residential | `_build_residential_level_architecture()` has separate villa/apartment/farm paths and six-stage profiles; legacy `residential_1` and `residential_2` now declare explicit `villa` and `apartment` subtypes. | Code and catalog contract implemented; full per-type, per-level in-game gallery, plot-fit, overlap, Save/Load and physical mobile visual review remain pending. |
| Commercial | `_build_commercial()` has per-stage procedural milestones. External commercial models now pass through `_build_commercial_scene_progression()`; authored `.tscn` assets retain their trade-specific base and receive connected annex, upper-floor, corner-tower, terrace and rooftop-pavilion generations at stages 2–6. Signature Building Supplies and Art Supplies models also receive this progression. | Code path is implemented in this phase; adjacent-stage gallery, silhouette comparison, Save/Load and physical mobile visual review remain pending. Do not mark the commercial family visually accepted until those checks pass. |
| Industrial | `_build_industrial()` has stage-dependent massing/details and `_build_industrial_identity()` distinguishes factory tiers. | Tier identity and upgrade-stage identity are separate. The identity function's additional roof/skylight milestone begins at stage 4; all consecutive stages still require evidence of distinct architecture for every factory type. |
| Services | `_build_service_identity()` receives the actual upgrade stage and applies a shared stage-aware architecture pass while preserving service-family identity. | Code-implemented; complete per-type gallery, footprint, overlap, Save/Load and physical mobile visual acceptance remain pending. |
| Parks / public spaces | `_build_park()` dispatches to distinct pocket-park, public-plaza and botanical-garden builders; each public-space family has cumulative six-stage functional features. | Code-implemented for current catalog types; fixed-camera gallery, occupied-bounds, adjacent-stage and physical mobile review remain pending. |
| Historic / cultural | Museum, library, arts center, historic landmark and performing-arts hall are buildable specialization types with dedicated procedural identities and six-stage architecture. | Code-implemented; all types and stages remain `visual_review_pending` until actual in-game gallery and device review. |

### Mandatory visual progression profile

For every buildable type, create a profile keyed by exact building type ID and actual progression stage. Each stage record must state:

- the architectural intent and a one-sentence description of the new generation;
- the intended silhouette and massing change;
- facade/opening and roof treatment;
- functional equipment/props specific to the building's use;
- materials and authored palette;
- footprint, scale, pivot and placement/rotation compatibility;
- model/scene/builder source and local asset provenance;
- expected visible difference from the immediately preceding stage.

A stage is incomplete until its profile is implemented and its in-game output is reviewed. Recoloring, scaling, a sign swap, or a few unrelated props cannot be the sole difference.

### Visual evidence and regression gate

- Capture all real upgrade stages from a fixed game camera, fixed lighting and fixed grid scale.
- Compare adjacent stages, including silhouettes and occupied bounds; do not rely on source-code string checks as proof of visual difference.
- Verify that upgrade completion swaps/rebuilds the correct visual, that no old-stage geometry remains, and that Save/Load restores the exact stage.
- Keep a clear status per type: `not_started`, `in_progress`, `code_implemented`, `visual_review_pending`, or `accepted`. Only the last status means visually accepted.
- Record screenshots, test runs and performance measurements. Chromium viewport checks are not physical Android acceptance.

This audit must be refreshed from the live main-branch catalog before each asset-production phase. Never infer completion from an old PR, a planning document, a registry entry, or a successful headless test alone.



### In-game gallery and visual evidence implementation — phase 9

The in-game gallery is an overlay on the live city HUD, not a scene replacement. It reads the live BuildManager catalog, filters by category/type, and creates one preview per actual stage using the production Building scene and _create_visual() renderer path. The preview world is isolated in a SubViewport with fixed initial lighting/framing; mouse/touch drag orbits the display and wheel/touch drag adjusts zoom. It captures a PNG and a JSON report containing stage mesh counts and transformed mesh bounds under user://visual_acceptance/.

The capture/report pipeline is evidence generation only. All types remain visual_review_pending until actual images are inspected at normal gameplay scale. No automated geometry count, bounds measurement or successful import may mark a building visually accepted. Image-difference thresholds must be established only after representative baseline captures have been reviewed and approved.

### Commercial six-stage scene progression — phase 2 implementation

The commercial scene path must never return immediately after attaching a fixed authored .tscn and thereby freeze the building's appearance. The new _build_commercial_scene_progression() adds cumulative architectural generations to external commercial models and the two procedural showcase shops: stage 2 adds a connected side annex; stage 3 adds a second-floor volume and glazing; stage 4 adds a vertical corner tower; stage 5 adds a rooftop terrace canopy; stage 6 adds a glazed rooftop pavilion and crown. The underlying authored scene remains responsible for the shop's trade identity.

This is a code-implemented progression path, not visual acceptance. Validate all six levels for every commercial type, especially the five dedicated shop scenes and the two showcase shops, at normal gameplay camera scale. Confirm no overlap, floating geometry, clipping, old-stage residue, placement/rotation regression or Save/Load mismatch. Record failures per exact building ID before marking any type accepted.


### Industrial six-stage architecture — phase 3 implementation

Every industrial building now receives a shared six-stage architectural progression, including authored GLTF bases and procedural factories. Stage 2 adds a connected production annex and second loading bay; stage 3 adds a raised processing hall and clerestory; stage 4 adds twin storage silos; stage 5 links production and storage with an elevated pipe gantry; stage 6 adds a glazed control room and a high exhaust stack. Factory tier identity remains a separate layer and is not substituted for upgrade stage. This is code-implemented only: each factory type and all six levels require in-game gallery review, overlap/clipping checks, and Save/Load verification before visual acceptance.





### Historic and cultural specialization architecture — phase 5 implementation

Four real buildable specialization types are now registered and exposed through the existing catalog groups: Public Library (Education, Mayor Level 14), City Museum (Landmarks, Level 18), Arts and Culture Center (Entertainment, Level 22), and Historic Landmark (Landmarks, Level 26). Their category is `specialization`, not municipal service; they do not create artificial power/water/fire/police capacity or service prerequisites. Their material construction BOM and non-residential six-stage upgrade BOM use the existing Mshin construction system.

| Type ID | Stage 1 identity | Stage 2 | Stage 3 | Stage 4 | Stage 5 | Stage 6 |
|---|---|---|---|---|---|---|
| `city_museum` | Classical stone museum, broad plinth and columned entrance | Connected side wing | Raised gallery and glazed front | Monumental colonnade | Roof gallery / lantern volume | Distinctive museum dome/crown |
| `public_library` | Civic reading hall, stone frame and repeated glazed bays | Connected reading wing | Upper reading gallery | Entrance colonnade | Roof lantern and glazed pavilion | Elevated glazed library crown |
| `arts_center` | Contemporary performance hall, expressive roof and facade fins | Connected studio wing | Upper exhibition volume | Vertical entrance colonnade | Rooftop gallery pavilion | Sculptural roof canopy |
| `historic_landmark` | Stone monument on stepped plinth | Connected visitor annex | Raised viewing/gallery volume | Formal columned arcade | Elevated lantern structure | Taller landmark finial / crown |

All stages are cumulative and intended to change the massing or silhouette, not merely the palette. Stage profiles are code-implemented, but every type still requires a fixed-camera six-stage gallery, plot-boundary/overlap checks, adjacent-stage comparison, placement/rotation and Save/Load verification. Status remains `visual_review_pending`; no in-game or physical Android visual acceptance is claimed.

### Services and parks six-stage architecture — phase 4 implementation

The procedural park path now receives the real upgrade stage, matching the authored-model path; this prevents procedural parks from remaining visually frozen at level 1. Park level 6 gains a roofed pavilion structure. Service facilities receive a shared stage-aware architecture pass, including dedicated additions for wind power and water towers that previously lacked a complete progression, plus a level-6 elevated operations/control volume across service families. Existing fire, police, clinic, water, sewage, waste, and power identities remain in place. Visual acceptance is pending a complete in-game gallery across every service type and park, with plot-boundary, overlap, camera-scale and Save/Load checks.


### Residential six-stage architecture — phase 6 implementation

The live residential catalog now explicitly declares its architectural subtype for both legacy IDs as well as current entries: `residential_1` is `villa`, and `residential_2` is `apartment`. This prevents the legacy Apartment save/catalog ID from silently falling through to the villa builder. GameplaySmoke checks that every residential catalog entry declares one of the supported `villa`, `apartment` or `farm` identities.

The stage profiles remain distinct by subtype:
- Villa: 1, 2, 3, 7, 9 and 12 designed floors across stages 1–6, with the cumulative garage/roof wing, offset upper floor and balcony, glazed sunroom/pergola, split-level roof garden/solar canopy and premium penthouse progression.
- Apartment: 1, 3, 5, 7, 9 and 12 designed floors, with podium, curtain-wall glazing, vertical mullions, roof terraces and a final Art Deco crown.
- Farm: remains a one-storey rural home through all six stages; its visual progression is expressed through the barn, silo, greenhouse, expanded growing infrastructure and elevated farm canopy rather than conversion into an urban tower.

The new regression coverage checks every residential catalog subtype and the six-stage floor profile for all three families. This is code/catalog/test implementation only. Do not mark the residential family visually accepted until every residential type has been captured at all six stages in the in-game gallery and reviewed for plot fit, overlap, adjacent-stage silhouette, placement/rotation, Save/Load and physical Android scale/performance.


### Public architecture objects — phase 7 implementation

Phase 7 fills the remaining public-space and civic-venue gaps without introducing simulated transport or other unsupported gameplay systems. The existing Transportation specialization group remains empty until a real transport system is designed; no decorative station is presented as operational transit.

| Type ID | Category / footprint | Dedicated stage-one identity | Cumulative stage progression |
|---|---|---|---|
| `performing_arts_hall` | specialization / 3×2 | Wide auditorium, raised fly tower, glazed public foyer and bronze roof canopy | Connected venue wing, upper balcony/gallery, entrance colonnade, glazed roof lantern and final fly-tower/canopy composition |
| `public_plaza` | park / 2×2 | Stone civic forecourt, central fountain, planted corners and seating | Formal colonnade, public-art marker, shaded seating bay, reflecting-water axis and roofed event pavilion |
| `botanical_garden` | park / 3×3 | Curated planting beds, cross paths and central glasshouse | Propagation wing, arboretum pergola, second conservatory, reflecting pool and open public pavilion |

These are local procedural builders using the existing PBR surface library and standard placement/save systems. They add no runtime downloads, new service capacity, transit simulation or changes to existing building costs/unlocks. The three new catalog entries use explicit Mshin-only balance values. Code/catalog/menu/icon/move/BOM regression coverage is added; actual six-stage in-game screenshots, plot-boundary and collision review, Save/Load visual restoration, normal-camera readability and physical Android performance remain pending.

 
### Final visual acceptance — phase 8

Phase 8 adds renderer-backed plot-envelope checks for the three phase-7 public architecture types across all six actual upgrade stages. The test measures generated mesh bounds against the catalog footprint with a documented 0.65 m tolerance for eaves and fascia; it does not treat mesh-count growth alone as proof of plot fit. GameplaySmoke also locks the Save/Load contract: each building snapshot stores its exact `upgrade_stage` and quarter-turn rotation, and region restoration passes both values through the normal BuildManager placement path.

**Acceptance status remains pending** for full-catalog fixed-camera captures, rotated occupied-cell collision/overlap review, rendered Save/Load comparison, normal-camera readability, performance comparison and physical Android testing. Passing source/catalog and renderer-backed checks is not equivalent to visual acceptance of every building family.


### Full-catalog rendered gallery sweep — phase 10

The automated acceptance runner instantiates the same in-game `BuildingGallery.gd` overlay and uses its production `Building.tscn` / `Building._create_visual()` path for every ID currently present in `BuildManager.building_types`. For each catalog type it renders every real stage up to the catalog's `max_stage`, exports a fixed-camera PNG, and writes a JSON manifest with category, footprint, per-stage transformed mesh bounds/counts, and adjacent-stage pixel-delta ratios.

The workflow runs this sweep with Godot 4.3 GL Compatibility under Xvfb/software rendering and uploads the output alongside the existing browser visual evidence. Each record remains `visual_review_pending`. Pixel-delta ratios are diagnostic flags only: they are not image-quality scores and must not automatically set a building to `accepted`.

Remaining acceptance work: inspect every PNG for silhouette, facade, roof, clipping and normal-camera readability; add rotated adjacency/overlap and rendered Save/Load visual checks; profile gallery/game frame time and memory; complete physical Android landscape review.
