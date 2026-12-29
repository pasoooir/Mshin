# Mshin Vegetation Asset Acquisition Ledger

Scope: Godot 4.3, GL Compatibility, WebGL/mobile. This ledger records source inspection and the decision made before any third-party model is added to the production build.

## Accepted for integration

No third-party model has been accepted yet. A source page or CC0 declaration alone is not sufficient: the downloadable geometry and preview must be inspected, then the optimized export must be tested in the live game.

## Evaluated sources

| Asset/source | Author | License | Source format / published size | Evaluation | Decision |
|---|---|---|---|---|---|
| Poly Haven Pine Tree 01 | Rico Cilliers (model), Rob Tuytel (photography) | CC0 | glTF/GLB available; page reports 1.31 GB download and about 17M triangles | Natural layered branch structure, but original package is far too large for direct game import. Requires a separate optimized export and texture bake. | Do not import original. Revisit only if a lightweight downloadable LOD can be extracted and inspected. |
| Polyy.AI 3D Coniferous Trees Pack | Polyy.AI | CC0 1.0 | 65 GLB models, PBR textures, 275 MB pack; approximately 51k–55k triangles per model | Strong species/silhouette variety is advertised (pine, fir, spruce, cedar, juniper, cypress, hemlock, yew, arborvitae, araucaria). Tagged Low-poly and AI-assisted; actual per-model previews and geometry still require inspection. | Best next acquisition candidate. Download only after verifying individual preview/model quality; select a small subset and decimate/bake before runtime integration. |
| Polyy.AI 3D Deciduous Trees Pack | Polyy.AI | CC0 1.0 | 14 GLB models, PBR textures, 116 MB pack | Broadleaf variety is advertised, but the pack is explicitly tagged Low-poly. Geometry must be inspected rather than accepted from the promotional description. | Candidate for inspection only; no production import yet. |
| Mint Pine Tree | Mint | CC0 1.0 | GLB, 2.8 MB, 19,446 triangles | Published geometry description identifies eight stacked foliage tiers and a conical silhouette. | Rejected for the required naturalistic conifer silhouette. |
| 3DAssets.dev Temperate Forest Ecology / Dense Temperate Forest Flora | 3DAssets.dev | CC0 1.0 (as advertised by source) | Pack contents include woodland flora and forest-floor props | Useful understory candidates, but each mesh must be previewed and checked for style consistency and polygon budget. | Not accepted without per-model inspection. |
| ambientCG Leaf Set 027/028, Bark 001/014, Scattered Leaves 008 | ambientCG | CC0 | PBR texture downloads | Potential source for bark/forest-floor materials; not tree geometry. | Revisit after checking map channels, resolution and texture memory budget. |
| Quaternius Simple Nature / Stylized Nature MegaKit | Quaternius | CC0 | Game-ready nature packs | Secondary stylized source; must not shift Mshin toward a cartoon art style. | Not selected for primary trees. |

## Source pages

- https://polyhaven.com/a/pine_tree_01
- https://polyyai.itch.io/3d-coniferous-trees-pack
- https://polyyai.itch.io/3d-deciduous-trees-pack
- https://mint.gg/free-3d-models/pine-tree
- https://3dassets.dev/packs/temperate-forest-ecology
- https://3dassets.dev/packs/dense-temperate-forest-flora
- https://ambientcg.com/view?id=LeafSet027
- https://ambientcg.com/view?id=LeafSet028
- https://ambientcg.com/view?id=Bark001
- https://ambientcg.com/view?id=Bark014
- https://ambientcg.com/view?id=ScatteredLeaves008
- https://quaternius.com/packs/simplenature.html
- https://quaternius.com/packs/stylizednaturemegakit.html

## Runtime acceptance budget

- Keep MultiMesh batching where it reduces draw calls.
- Do not ship the original high-poly Poly Haven packages.
- Select only a few distinct species after preview inspection.
- Optimize geometry and textures before import; retain silhouette at gameplay distance.
- Record exact source file, author, license, modifications, and optimized output for every accepted model.
- Preserve locked/unowned-land placement checks, road/highway/beach exclusions, wind behavior, and existing camera/gameplay contracts.
