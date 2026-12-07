# Mshin local building models

All five GLTF files in this directory are original procedural architectural meshes authored for Pasoo City BuildIt. They are self-contained (embedded geometry buffers; no external textures, URLs, or runtime downloads) and dedicated to **CC0 1.0**. No third-party model files are included.

| Model | Runtime path | Declared dimensions (m) | Use |
|---|---|---:|---|
| Villa house | `residential/villa_house.gltf` | 3.715 × 4.205 × 5.91 | `residential_villa` and legacy `residential_1` only; level-one starter hero remains procedural |
| Apartment mid-rise | `residential/apartment_tower.gltf` | 3.5 × 4.15 × 18.175 | `residential_apartment` and legacy `residential_2` only |
| Residential tower | `residential/residential_tower_75m.gltf` | 3.5 × 4.15 × 74.575 | Prepared asset; not assigned until large building footprints are supported |
| Neighborhood shop | `commercial/neighborhood_shop.gltf` | 3.5 × 4.04 × 5.2 | `shop_chain` archetype only; other shops keep their own type-specific procedural architecture |
| Small factory | `industrial/small_factory.gltf` | 3.5 × 3.53 × 7.68 | `factory_small` and legacy `industrial_1` only; larger factory tiers keep distinct procedural facilities |

Materials use glTF 2.0 metallic-roughness PBR factors plus embedded procedural PNG texture maps for Base Color, tangent-space Normal and Metallic-Roughness. The texture maps are generated patterns, not photographic scans or high-resolution photogrammetry textures. Their geometry includes facade openings/frames, glass, entry features, roof structures, balconies, signage, loading door and industrial equipment details as appropriate.

| Traditional restaurant | `commercial/restaurant_traditional.tscn` | 3.4 × 3.4 plot target | `restaurant_traditional`; bespoke warm masonry, pitched roof, dining terrace and kitchen flue |
| Fast-food outlet | `commercial/fast_food.tscn` | 3.4 × 3.4 plot target | `fast_food`; low modern volume, glazed counter, branded canopy and drive-through marker |
| Hardware store | `commercial/hardware_store.tscn` | 3.4 × 3.4 plot target | `hardware_store`; warehouse roof, loading shutter, lumber racks and steel display frames |
| Farmers market | `commercial/farmers_market.tscn` | 3.4 × 3.4 plot target | `farmers_market`; open pavilion, timber posts, stall counters, awnings and produce crates |
| Furniture store | `commercial/furniture_store.tscn` | 3.4 × 3.4 plot target | `furniture_store`; glazed showroom, interior furniture displays and delivery dock |

These five authored scene assets are original local Godot 3D scenes driven by `scripts/buildings/BuildingAssetModel.gd`; their mesh geometry and PBR materials are created from local primitives and the shared surface library. They are separate exact-type scene assets, not GLTF binaries. Their scene/import/runtime and camera-scale checks are covered by GameplaySmoke; visual review on physical mobile hardware remains separate.

## Procedural building surface library

The procedural building mesh path also uses `scripts/buildings/BuildingSurfaceLibrary.gd`. It creates and caches local 128×128 maps for Base Color, tangent-space Normal, Roughness and Metallic. Surface families include plaster, brick courses, timber grain, reflective glass, brushed metal, roof tiles and concrete aggregate. The window helpers explicitly request glass and painted-metal frame profiles; the library is deterministic and has no CDN/runtime dependency.

These generated maps are procedural texture patterns, not photographic scans or third-party texture downloads. They improve material response and visual breakup, but they do not count as high-resolution photogrammetry textures or as a replacement for the dedicated per-building GLTF models still listed in the asset matrix.

## Validation

`BuildManager.BUILDING_MODEL_REGISTRY` assigns each available GLTF to exact building type IDs; it does not infer a model from a broad category. The Godot GameplaySmoke test loads each local model through `BuildingModelLoader`, instantiates the imported PackedScene, checks renderable MeshInstance3D surfaces, and verifies that unrelated commercial/factory types do not inherit generic GLTF paths. CI Import/Parse also validates Godot's glTF importer. These checks do not claim a real-device visual/performance review.

## License

CC0 1.0 Universal: https://creativecommons.org/publicdomain/zero/1.0/


## Los Angeles architectural variety — first playable pack

The first LA-inspired showcase pack adds six locally authored Godot scenes, all driven by the shared low-overhead BuildingAssetModel.gd mesh builder. These are original stylized interpretations of common Southern California architecture, not replicas of named buildings.

| Model | Runtime path | Game type | Visual identity |
|---|---|---|---|
| LA glass residential tower | residential/la_glass_tower.tscn | la_glass_tower | Tall blue-green curtain wall, light mullions, podium and stepped crown |
| Dome crown residential tower | residential/la_dome_tower.tscn | la_dome_tower | Warm stone mid-rise with a glazed spherical dome and ringed cornice |
| Modern apartment | residential/la_modern_apartment.tscn | la_modern_apartment | Four-floor contemporary block, recessed glazing and projecting balcony slabs |
| Roof-garden villa | residential/la_roof_garden_villa.tscn | la_roof_garden_villa | Low horizontal glass villa with planted roof and compact rooftop trees |
| LA office tower | commercial/la_office_tower.tscn | la_office_tower | Rectilinear office slab, glass curtain wall, horizontal floor bands and roof plant |
| Coastal commercial arcade | commercial/la_commercial_arcade.tscn | la_commercial_arcade | Low retail pavilion, broad shopfront glazing, timber colonnade and shaded forecourt |

Geometry is generated once when each building is instantiated. The pack uses simple box, cylinder and sphere primitives, shared cached local surface maps, no animated geometry, no dynamic lights, and no real-time shadow casters added by these scenes. It is a first architectural pack, not completion of the full per-catalog asset matrix. Web/CI performance and visual review are still required before claiming device-level acceptance.


## Commercial upgrade progression — phase 2

The five dedicated shop scenes remain the stage-1 trade-specific architectural bases. At upgrade stages 2–6, Building._build_commercial_scene_progression() adds connected architectural generations (side annex, upper floor, corner tower, rooftop terrace and glazed pavilion/crown). The same progression is applied to external commercial models and the procedural Building Supplies / Art Supplies showcases. This is a shared stage progression layer, not a replacement for trade-specific base architecture. All adjacent stages still require fixed-camera in-game gallery review and Save/Load verification before visual acceptance.


## Industrial upgrade progression — phase 3

Industrial buildings keep their factory-tier identity while sharing a distinct upgrade-stage architecture layer. Stages 2–6 cumulatively add a side production annex, raised processing hall, twin storage silos, elevated pipe gantry, and glazed control room with a high exhaust stack. These additions are local procedural geometry and require six-stage in-game visual review for every factory type before acceptance.


## Services and parks upgrade progression — phase 4

Service buildings use a shared stage-aware architecture pass while retaining their individual fire, police, clinic, utility, sewage, waste and power identities. Wind-power and water-tower structures gain dedicated level milestones; all service families receive an elevated level-6 operations volume. Procedural parks now receive the actual upgrade stage and level 6 includes a roofed pavilion. All forms require in-game gallery and plot-fit review before visual acceptance.



## Historic and cultural specialization pack — phase 5

Four procedural local building types now have independent civic identities and six-stage architectural progression. They are registered as `specialization` types and appear under the existing Education, Entertainment and Landmarks groups; they are not assigned a municipal service role.

| Type | Footprint | Base architectural identity |
|---|---:|---|
| `public_library` | 2×2 | Civic stone reading hall with repeated glazed bays and a framed entrance |
| `city_museum` | 3×2 | Classical museum plinth, columned frontage and stone gallery mass |
| `arts_center` | 3×2 | Contemporary performance hall with expressive roof and alternating facade fins |
| `historic_landmark` | 2×2 | Stepped stone monument with a vertical commemorative crown |

Stages 2–6 add connected wings, upper galleries, colonnades, roof lanterns/pavilions and type-specific final crowns. The progression uses the existing local primitive/PBR material system and no runtime downloads. It is code-implemented only: six-stage in-game gallery, plot-fit, overlap, mobile camera-scale and Save/Load acceptance remain pending.


## Public architecture objects — phase 7

| Type ID | Local builder | Category | Footprint | Architectural identity | Status |
|---|---|---|---:|---|---|
| `performing_arts_hall` | `Building._build_cultural_identity()` | specialization | 3×2 | Auditorium mass, fly tower, glazed foyer and stage-specific roof/canopy | `code_implemented`; visual review pending |
| `public_plaza` | `Building._build_public_plaza()` | park | 2×2 | Civic paving, fountain, planted corners, public art and event pavilion | `code_implemented`; visual review pending |
| `botanical_garden` | `Building._build_botanical_garden()` | park | 3×3 | Conservatory, propagation wing, arboretum pergola, water garden and pavilion | `code_implemented`; visual review pending |

The Transportation specialization group remains intentionally unimplemented: no buildable transit station is added until a real transportation gameplay system, access rules and persistence contract exist. The new objects reuse local procedural geometry and existing construction, upgrade, move, placement and save systems; they do not add runtime network dependencies.
