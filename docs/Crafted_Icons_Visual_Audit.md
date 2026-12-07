# Crafted Icon Folder — Visual Audit

Audit date: 2026-12-07
Source: `godot-city-buildit/assets/icons/crafted/` on `main`
Inventory inspected: 75 PNG files (75/75)

## User-approved target

Every final icon must match the supplied Mshin reference family: detailed 3D/isometric game asset, consistent elevated three-quarter camera, coherent lighting/materials, clean silhouette, individual PNG, true transparent alpha background, no card/frame/text/checkerboard/opaque matte. Each item must be designed from its actual catalog meaning, not replaced with a generic symbol.

## Audit result

**No file in this folder is accepted as final under the new standard yet.** The current set is visually mixed:
- Most files are flat, front-facing vector pictograms. They do not meet the 3D/isometric requirement.
- A smaller subset uses realistic/photo-like cutouts, but has inconsistent rendering, perspective, scale and/or visible opaque white backing; these are not members of the approved family either.
- A few items are semantically too simplified to remain recognizable at small display sizes.
- Two measuring-tape filenames coexist: `meassuring_tape.png` (legacy misspelling) and `measuring_tape.png` (canonical recipe ID). Keep both paths until runtime references are traced; do not delete or rename either as part of art replacement.

## Complete file-by-file audit

All 75 current files were visually opened and reviewed. All require a new asset or a deliberate, verified exception before the folder can be declared complete.

| File | Current visual issue / target subject | Decision |
|---|---|---|
| apple_jam.png | Flat jar pictogram; replace with detailed glass jar of apple jam | REDESIGN |
| backpack.png | Flat front-facing bag; model straps, seams and volume | REDESIGN |
| bbq_grill.png | Flat grill pictogram; create 3D metal barbecue grill | REDESIGN |
| beef.png | Flat meat cross-section; create recognizable fresh beef cut | REDESIGN |
| block_letters.png | Flat abstract cube; create colorful wooden alphabet blocks | REDESIGN |
| bread_roll.png | Flat oval bread; create baked roll with crust and scoring | REDESIGN |
| bricks.png | Realistic bricks but inconsistent backing/render style | REDESIGN |
| burger.png | Flat burger pictogram; create layered 3D burger | REDESIGN |
| business_suit.png | Flat shirt silhouette; create folded/tailored suit garment | REDESIGN |
| cap.png | Flat cap silhouette; create detailed fabric cap | REDESIGN |
| carved_wood.png | Flat wood panel; create carved timber piece with visible grain | REDESIGN |
| cement.png | Realistic sack/cement pile but opaque white backing and inconsistent view | REDESIGN |
| chair.png | Realistic chair but opaque/striped backing and inconsistent framing | REDESIGN |
| cheese.png | Flat cheese wedge; create textured cheese wedge with holes | REDESIGN |
| cheese_fries.png | Flat fries cup; create 3D fries with cheese sauce | REDESIGN |
| cherry_cheesecake.png | Flat cake slice; create layered cheesecake with cherry topping | REDESIGN |
| churros.png | Flat churros; create ridged fried pastries with sugar | REDESIGN |
| coffee.png | Flat cup; create ceramic cup with coffee/foam | REDESIGN |
| cooking_utensils.png | Flat two-tool glyph; create coherent utensil set | REDESIGN |
| corn.png | Flat corn cob; create detailed ear of corn and husk | REDESIGN |
| couch.png | Flat front-facing sofa; create upholstered 3D couch | REDESIGN |
| cream.png | Flat carton; create dairy cream bottle/carton | REDESIGN |
| cupboard.png | Flat cabinet icon; create detailed wooden cupboard | REDESIGN |
| cut_stone.png | Flat stone block; create cut/chiseled stone pieces | REDESIGN |
| donuts.png | Flat donut; create glazed donut with toppings | REDESIGN |
| drill.png | Flat drill silhouette; create detailed cordless/power drill | REDESIGN |
| fire_pit.png | Flat flame/bowl; create outdoor stone-and-metal fire pit | REDESIGN |
| flour_bag.png | Flat sack; create flour bag with visible flour texture | REDESIGN |
| forged_iron.png | Flat metal block; create forged iron bar/ornamental piece | REDESIGN |
| frozen_yogurt.png | Flat cup; create frozen-yogurt serving with toppings | REDESIGN |
| fruit_berries.png | Flat fruit silhouette; create small assortment of berries | REDESIGN |
| game_console.png | Flat console glyph; create recognizable game console and controller | REDESIGN |
| garden_furniture.png | Flat table glyph; create outdoor garden furniture set | REDESIGN |
| garden_gnome.png | Flat gnome silhouette; create detailed garden gnome statue | REDESIGN |
| glue.png | Realistic bottle but inconsistent opaque/striped backing | REDESIGN |
| grass.png | Flat grass tuft; create small turf/grass bundle | REDESIGN |
| green_smoothie.png | Flat cup; create transparent glass smoothie with garnish | REDESIGN |
| hammer.png | Realistic hammer but inconsistent opaque/striped backing | REDESIGN |
| home_textiles.png | Flat fabric bundle; create folded textile stack | REDESIGN |
| ice_cream_sandwich.png | Flat sandwich; create detailed ice-cream sandwich | REDESIGN |
| kite.png | Flat kite; create fabric kite with frame and string | REDESIGN |
| ladder.png | Flat ladder; create wooden/metal 3D ladder | REDESIGN |
| lawn_mower.png | Flat side-view mower; create detailed lawn mower | REDESIGN |
| lemonade_bottle.png | Flat bottle; create glass lemonade bottle with lemon | REDESIGN |
| lighting_system.png | Flat bulb glyph; create lighting fixture/system item | REDESIGN |
| meassuring_tape.png | Realistic tape measure but inconsistent backing; legacy misspelled filename | REDESIGN; KEEP PATH |
| measuring_tape.png | Minimal flat/underspecified glyph; canonical recipe ID | REDESIGN; KEEP PATH |
| microwave_oven.png | Flat front-facing appliance; create 3D microwave oven | REDESIGN |
| mochi.png | Flat circles; create distinct mochi pieces with soft rice texture | REDESIGN |
| nails.png | Realistic nails but inconsistent opaque/striped backing | REDESIGN |
| paint.png | Realistic paint can/brush but inconsistent opaque/striped backing | REDESIGN |
| pavlova.png | Flat dessert silhouette; create pavlova with meringue/fruit | REDESIGN |
| picnic_basket.png | Flat basket; create woven basket with visible picnic contents | REDESIGN |
| ping_pong_table.png | Flat table glyph; create ping-pong table with net and legs | REDESIGN |
| pizza.png | Flat triangular slice; create baked pizza slice with toppings | REDESIGN |
| planks.png | Realistic planks but inconsistent opaque/striped backing | REDESIGN |
| popcorn.png | Flat tub; create 3D popcorn tub with kernels | REDESIGN |
| profiterole.png | Flat pastry circles; create filled choux pastries | REDESIGN |
| protein_bar.png | Flat wrapper; create wrapped protein bar with visible product detail | REDESIGN |
| refrigerator.png | Flat front-facing appliance; create 3D refrigerator | REDESIGN |
| shoes.png | Flat shoe silhouette; create detailed pair of shoes | REDESIGN |
| shovel.png | Realistic shovel but inconsistent opaque/striped backing | REDESIGN |
| soccer_shoes.png | Flat boot silhouette; create detailed football boots with studs | REDESIGN |
| sports_drink.png | Flat bottle; create sports drink bottle with cap/label shapes (no text) | REDESIGN |
| stained_glass.png | Flat window panes; create a small crafted stained-glass panel | REDESIGN |
| table.png | Realistic table but inconsistent opaque/striped backing | REDESIGN |
| tapestries.png | Flat wall hanging; create folded/displayed woven tapestry | REDESIGN |
| teddy_bear.png | Flat bear silhouette; create plush teddy bear with fabric texture | REDESIGN |
| tennis_racket.png | Flat racket; create detailed racket with strings and grip | REDESIGN |
| tiramisu.png | Flat dessert block; create layered tiramisu portion | REDESIGN |
| tree_sapling.png | Flat tree glyph; create young potted/tree sapling | REDESIGN |
| tv.png | Flat front-facing TV; create 3D television set | REDESIGN |
| vegetables.png | Realistic basket but inconsistent opaque/striped backing | REDESIGN |
| watch.png | Flat watch glyph; create detailed wristwatch | REDESIGN |
| wool_shirt.png | Flat shirt silhouette; create folded wool shirt with knit texture | REDESIGN |

## Runtime and identity safeguards

- Keep the 75 current filenames and resource IDs unchanged during artwork replacement.
- Trace both measuring-tape filename variants before any cleanup.
- The item definitions in `scripts/autoload/ProductionManager.gd` establish semantic subjects for the crafted products; use those exact IDs and names as generation inputs.
- After replacement, verify every PNG has a real alpha channel with transparent pixels, inspect the rendered icon on both light and dark UI surfaces, and confirm the actual runtime resource loads.
- A folder is not complete until all 75 icons pass the visual standard and the runtime/alpha checks. No partial batch may be reported as completion.
