extends Node

func _is_admin_session() -> bool:
	var account_manager := get_node_or_null("/root/PlayerAccountManager")
	return account_manager != null and account_manager.get("is_admin") == true

signal item_produced(item_id: String, amount: int)
## Emitted only after a production slot is collected into storage; identifies its owning factory/store.
signal item_collected(item_id: String, amount: int, supplier_id: String)
signal automatic_chain_changed(chain_id: String, status: String)

var _recipe_validation_report: Dictionary = {}
var _automatic_chain_tick_elapsed: float = 0.0
var _automatic_chain_sequence: int = 0
const AUTOMATIC_CHAIN_TICK_SECONDS: float = 0.5

# SCBI Industrial Buildings timings are the canonical source for raw production.
# Keep legacy keys (time/value/level) because existing gameplay and HUD code reads them.
var raw_materials := {
	"metal": {"name":"Metal", "time":60.0, "time_sec":60, "value":10, "level":1, "source":"Fandom"},
	"wood": {"name":"Wood", "time":180.0, "time_sec":180, "value":20, "level":2, "source":"Fandom"},
	"plastic": {"name":"Plastic", "time":540.0, "time_sec":540, "value":25, "level":5, "source":"Fandom"},
	"seeds": {"name":"Seeds", "time":1200.0, "time_sec":1200, "value":30, "level":7, "source":"Fandom"},
	"minerals": {"name":"Minerals", "time":1800.0, "time_sec":1800, "value":40, "level":11, "source":"Fandom"},
	"chemicals": {"name":"Chemicals", "time":7200.0, "time_sec":7200, "value":60, "level":13, "source":"Fandom"},
	"textiles": {"name":"Textiles", "time":10800.0, "time_sec":10800, "value":90, "level":15, "source":"Fandom"},
	"sugar_spices": {"name":"Sugar and Spices", "time":14400.0, "time_sec":14400, "value":110, "level":17, "source":"Fandom"},
	"glass": {"name":"Glass", "time":18000.0, "time_sec":18000, "value":120, "level":19, "source":"Fandom"},
	"animal_feed": {"name":"Animal Feed", "time":21600.0, "time_sec":21600, "value":140, "level":23, "source":"Fandom"},
	"electrical": {"name":"Electrical Components", "time":25200.0, "time_sec":25200, "value":160, "level":29, "source":"Fandom"},
	"coconut": {"name":"Coconut", "time":7200.0, "time_sec":7200, "value":80, "level":25, "source":"Mshin Regional"},
	"snowberry": {"name":"Snowberry", "time":10800.0, "time_sec":10800, "value":95, "level":30, "source":"Mshin Regional"},
	"cactus_fruit": {"name":"Cactus Fruit", "time":14400.0, "time_sec":14400, "value":110, "level":35, "source":"Mshin Regional"},
	"herbs": {"name":"Herbs", "time":18000.0, "time_sec":18000, "value":125, "level":40, "source":"Mshin Regional"},
	"olives": {"name":"Olives", "time":21600.0, "time_sec":21600, "value":140, "level":45, "source":"Mshin Regional"},
	"silicon_wafers": {"name":"Silicon Wafers", "time":28800.0, "time_sec":28800, "value":210, "level":36, "source":"Mshin custom design"},
	"microchips": {"name":"Microchips", "time":36000.0, "time_sec":36000, "value":280, "level":38, "source":"Mshin custom design"}
}

# Recipes are stored as "requires" for compatibility with Building.gd and as
# exact SCBI time_sec/input data for the new inventory-driven craft flow.
var factory_materials := {
	# Five distinct production identities: foundational, resource, bulk, precision and semiconductor.
	"factory_small":["metal","wood","plastic"],
	"factory_basic":["seeds","minerals","animal_feed"],
	"factory_mass":["chemicals","textiles","sugar_spices"],
	"factory_hightech":["glass","electrical"],
	"factory_nano":["silicon_wafers","microchips"],
	"industrial_1":["metal","wood"],
	"industrial_2":["metal","wood"],
	"industrial_3":["metal","wood","plastic"],
	"coconut_grove":["coconut"],
	"snowberry_farm":["snowberry"],
	"cactus_farm":["cactus_fruit"],
	"herb_garden":["herbs"],
	"olive_grove":["olives"]
}

var crafted_items := {
	"nails": {"name":"Nails", "time":300.0, "time_sec":300, "value":80, "requires":{"metal":2}, "level":1, "store":"building_supplies", "source":"Fandom"},
	"planks": {"name":"Planks", "time":1800.0, "time_sec":1800, "value":120, "requires":{"wood":2}, "level":3, "store":"building_supplies", "source":"Fandom"},
	"bricks": {"name":"Bricks", "time":1200.0, "time_sec":1200, "value":190, "requires":{"minerals":2}, "level":13, "store":"building_supplies", "source":"Fandom"},
	"cement": {"name":"Cement", "time":3000.0, "time_sec":3000, "value":440, "requires":{"minerals":2,"chemicals":1}, "level":14, "store":"building_supplies", "source":"Fandom"},
	"glue": {"name":"Glue", "time":3600.0, "time_sec":3600, "value":440, "requires":{"plastic":1,"chemicals":2}, "level":15, "store":"building_supplies", "source":"Fandom"},
	"paint": {"name":"Paint", "time":3600.0, "time_sec":3600, "value":320, "requires":{"metal":2,"minerals":1,"chemicals":2}, "level":16, "required_stars":1, "store":"building_supplies", "source":"Fandom"},
	"hammer": {"name":"Hammer", "time":840.0, "time_sec":840, "value":90, "requires":{"metal":1,"wood":1}, "level":4, "store":"hardware_store", "source":"Fandom"},
	"measuring_tape": {"name":"Measuring Tape", "time":1200.0, "time_sec":1200, "value":110, "requires":{"metal":1,"plastic":1}, "level":6, "store":"hardware_store", "source":"Fandom"},
	"shovel": {"name":"Shovel", "time":1800.0, "time_sec":1800, "value":150, "requires":{"metal":1,"wood":1,"plastic":1}, "level":9, "store":"hardware_store", "source":"Fandom"},
	"cooking_utensils": {"name":"Cooking Utensils", "time":2700.0, "time_sec":2700, "value":250, "requires":{"metal":2,"wood":2,"plastic":2}, "level":17, "store":"hardware_store", "source":"Fandom"},
	"ladder": {"name":"Ladder", "time":3600.0, "time_sec":3600, "value":420, "requires":{"planks":2,"metal":2}, "level":20, "required_stars":1, "store":"hardware_store", "source":"Fandom"},
	"drill": {"name":"Drill", "time":7200.0, "time_sec":7200, "value":590, "requires":{"metal":2,"plastic":2,"electrical":1}, "level":30, "store":"hardware_store", "source":"Fandom"},
	"chair": {"name":"Chair", "time":1200.0, "time_sec":1200, "value":300, "requires":{"wood":2,"nails":1,"hammer":1}, "level":10, "store":"furniture_store", "source":"Fandom"},
	"home_textiles": {"name":"Home Textiles", "time":4500.0, "time_sec":4500, "value":610, "requires":{"textiles":2,"measuring_tape":1}, "level":25, "store":"furniture_store", "source":"Fandom"},
	"cupboard": {"name":"Cupboard", "time":2700.0, "time_sec":2700, "value":900, "requires":{"planks":2,"glass":2,"paint":1}, "level":26, "required_stars":1, "store":"furniture_store", "source":"Fandom"},
	"couch": {"name":"Couch", "time":9000.0, "time_sec":9000, "value":1810, "requires":{"textiles":3,"drill":1,"glue":1}, "level":33, "store":"furniture_store", "source":"Fandom"},
	"table": {"name":"Table", "time":1800.0, "time_sec":1800, "value":500, "requires":{"planks":1,"nails":2,"hammer":1}, "level":16, "store":"furniture_store", "source":"Fandom"},
	"vegetables": {"name":"Vegetables", "time":1200.0, "time_sec":1200, "value":160, "requires":{"seeds":2}, "level":8, "store":"farmers_market", "source":"Fandom"},
	"flour_bag": {"name":"Flour Bag", "time":1800.0, "time_sec":1800, "value":570, "requires":{"seeds":2,"textiles":2}, "level":17, "store":"farmers_market", "source":"Fandom"},
	"cream": {"name":"Cream", "time":4500.0, "time_sec":4500, "value":440, "requires":{"animal_feed":1}, "level":23, "store":"farmers_market", "source":"Fandom"},
	"corn": {"name":"Corn", "time":3600.0, "time_sec":3600, "value":280, "requires":{"minerals":1,"seeds":4}, "level":24, "required_stars":1, "store":"farmers_market", "source":"Fandom"},
	"cheese": {"name":"Cheese", "time":6300.0, "time_sec":6300, "value":660, "requires":{"animal_feed":2}, "level":26, "store":"farmers_market", "source":"Fandom"},
	"beef": {"name":"Beef", "time":7200.0, "time_sec":7200, "value":860, "requires":{"animal_feed":3}, "level":27, "store":"farmers_market", "source":"Fandom"},
	"fruit_berries": {"name":"Fruit & Berries", "time":5400.0, "time_sec":5400, "value":730, "requires":{"seeds":2,"tree_sapling":1}, "level":18, "store":"farmers_market", "source":"HubsInfo;Fandom"},
	"bread_roll": {"name":"Bread Roll", "time":3600.0, "time_sec":3600, "value":1840, "requires":{"flour_bag":2,"cream":1}, "level":24, "store":"donut_shop", "source":"Fandom"},
	"bbq_grill": {"name":"BBQ Grill", "time":9900.0, "time_sec":9900, "value":530, "requires":{"metal":3,"cooking_utensils":1}, "level":29, "store":"home_appliances", "source":"Fandom"},
	"microwave_oven": {"name":"Microwave Oven", "time":7200.0, "time_sec":7200, "value":480, "requires":{"metal":4,"glass":1,"electrical":1}, "level":42, "required_stars":1, "store":"home_appliances", "source":"Fandom"},
	"pizza": {"name":"Pizza", "time":1440.0, "time_sec":1440, "value":2560, "requires":{"flour_bag":1,"cheese":1,"beef":1}, "level":28, "store":"fast_food", "source":"Fandom"},
	"cheese_fries": {"name":"Cheese Fries", "time":1200.0, "time_sec":1200, "value":1050, "requires":{"cheese":1,"vegetables":1}, "level":33, "store":"fast_food", "source":"Fandom"},
	"ice_cream_sandwich": {"name":"Ice Cream Sandwich", "time":840.0, "time_sec":840, "value":2560, "requires":{"cream":1,"bread_roll":1}, "level":25, "store":"fast_food", "source":"Fandom"},
	"burger": {"name":"Burger", "time":2100.0, "time_sec":2100, "value":3620, "requires":{"beef":1,"bread_roll":1,"bbq_grill":1}, "level":31, "store":"fast_food", "source":"Fandom"},
	"lemonade_bottle": {"name":"Lemonade Bottle", "time":3600.0, "time_sec":3600, "value":1690, "requires":{"glass":2,"sugar_spices":2,"fruit_berries":1}, "level":37, "store":"fast_food", "source":"Fandom"},
	"popcorn": {"name":"Popcorn", "time":1800.0, "time_sec":1800, "value":1250, "requires":{"corn":2,"microwave_oven":1}, "level":43, "required_stars":1, "store":"fast_food", "source":"Fandom"},
	"grass": {"name":"Grass", "time":1800.0, "time_sec":1800, "value":310, "requires":{"seeds":1,"shovel":1}, "level":14, "store":"gardening_supplies", "source":"HubsInfo"},
	"tree_sapling": {"name":"Tree Saplings", "time":5400.0, "time_sec":5400, "value":420, "requires":{"seeds":2,"shovel":1}, "level":16, "store":"gardening_supplies", "source":"HubsInfo"},
	"lawn_mower": {"name":"Lawn Mower", "time":7200.0, "time_sec":7200, "value":840, "requires":{"metal":3,"electrical":1,"paint":1}, "level":30, "required_stars":1, "store":"gardening_supplies", "source":"Fandom"},
	"garden_furniture": {"name":"Garden Furniture", "time":8100.0, "time_sec":8100, "value":820, "requires":{"plastic":2,"textiles":2,"planks":2}, "level":21, "store":"gardening_supplies", "source":"HubsInfo"},
	"fire_pit": {"name":"Fire Pit", "time":14400.0, "time_sec":14400, "value":1740, "requires":{"bricks":2,"cement":2,"shovel":1}, "level":28, "store":"gardening_supplies", "source":"HubsInfo"},
	"garden_gnome": {"name":"Garden Gnomes", "time":5400.0, "time_sec":5400, "value":1600, "requires":{"cement":2,"glue":1}, "level":34, "store":"gardening_supplies", "source":"HubsInfo"},
	"donuts": {"name":"Donuts", "time":2700.0, "time_sec":2700, "value":950, "requires":{"sugar_spices":1,"flour_bag":1}, "level":18, "store":"donut_shop", "source":"HubsInfo"},
	"green_smoothie": {"name":"Green Smoothie", "time":1800.0, "time_sec":1800, "value":1150, "requires":{"vegetables":1,"fruit_berries":1}, "level":20, "store":"donut_shop", "source":"HubsInfo"},
	"cherry_cheesecake": {"name":"Cherry Cheesecake", "time":5400.0, "time_sec":5400, "value":2240, "requires":{"flour_bag":1,"fruit_berries":1,"cheese":1}, "level":27, "store":"donut_shop", "source":"HubsInfo"},
	"frozen_yogurt": {"name":"Frozen Yogurt", "time":14400.0, "time_sec":14400, "value":1750, "requires":{"sugar_spices":1,"fruit_berries":1,"cream":1}, "level":28, "store":"donut_shop", "source":"HubsInfo"},
	"coffee": {"name":"Coffee", "time":3600.0, "time_sec":3600, "value":750, "requires":{"seeds":2,"sugar_spices":1,"cream":1}, "level":33, "required_stars":1, "store":"donut_shop", "source":"HubsInfo;Fandom"},
	"cap": {"name":"Cap", "time":3600.0, "time_sec":3600, "value":600, "requires":{"textiles":2,"measuring_tape":1}, "level":19, "store":"fashion_store", "source":"HubsInfo"},
	"shoes": {"name":"Shoes", "time":4500.0, "time_sec":4500, "value":980, "requires":{"plastic":1,"textiles":2,"glue":1}, "level":21, "store":"fashion_store", "source":"HubsInfo"},
	"watch": {"name":"Watch", "time":5400.0, "time_sec":5400, "value":580, "requires":{"plastic":2,"glass":1,"chemicals":1}, "level":22, "store":"fashion_store", "source":"HubsInfo"},
	"business_suit": {"name":"Business Suits", "time":12600.0, "time_sec":12600, "value":1170, "requires":{"textiles":3,"glue":1,"measuring_tape":1}, "level":32, "store":"fashion_store", "source":"HubsInfo"},
	"refrigerator": {"name":"Refrigerator", "time":12600.0, "time_sec":12600, "value":1060, "requires":{"plastic":2,"chemicals":2,"electrical":2}, "level":35, "store":"home_appliances", "source":"HubsInfo"},
	"lighting_system": {"name":"Lighting System", "time":6300.0, "time_sec":6300, "value":890, "requires":{"chemicals":1,"glass":1,"silicon_wafers":1}, "level":36, "store":"home_appliances", "source":"HubsInfo; Mshin nano-material integration"},
	"tv": {"name":"TV", "time":9000.0, "time_sec":9000, "value":1800, "requires":{"plastic":2,"glass":2,"microchips":2}, "level":38, "store":"home_appliances", "source":"HubsInfo; Mshin nano-material integration and economy rebalance"},
	"ping_pong_table": {"name":"Ping-Pong Table", "time":5400.0, "time_sec":5400, "value":1245, "requires":{"table":1,"minerals":4,"wood":4}, "level":55, "required_stars":1, "store":"sports_shop", "source":"Fandom;Japanese"},
	"block_letters": {"name":"Letter Blocks", "time":3600.0, "time_sec":3600, "value":360, "requires":{"wood":4,"measuring_tape":1}, "level":40, "store":"toy_store", "source":"Fandom;Japanese"},
	"game_console": {"name":"Game Console", "time":4500.0, "time_sec":4500, "value":2240, "requires":{"lighting_system":1,"glass":3,"microchips":3}, "level":58, "required_stars":1, "store":"toy_store", "source":"Fandom;Japanese; Mshin nano-material integration"},
	"forged_iron": {"name":"Wrought Iron", "time":1800.0, "time_sec":1800, "value":560, "requires":{"metal":4,"hammer":2,"chemicals":2}, "level":45, "store":"restoration_office", "source":"Fandom;Japanese"},
	"carved_wood": {"name":"Carved Wood", "time":3600.0, "time_sec":3600, "value":2800, "requires":{"planks":5,"measuring_tape":2,"drill":2}, "level":54, "store":"restoration_office", "source":"Fandom;Japanese"},
	"wool_shirt": {"name":"Wool Shirt", "time":4500.0, "time_sec":4500, "value":1700, "requires":{"textiles":4,"measuring_tape":2,"paint":2}, "level":50, "store":"farmers_store", "source":"Fandom;Japanese"},
	"picnic_basket": {"name":"Picnic Basket", "time":3600.0, "time_sec":3600, "value":6000, "requires":{"fruit_berries":4,"textiles":4,"glue":2}, "level":59, "store":"farmers_store", "source":"Fandom;Japanese"},
	"apple_jam": {"name":"Apple Jam", "time":3600.0, "time_sec":3600, "value":3700, "requires":{"seeds":4,"glass":2,"flour_bag":4}, "level":73, "required_stars":1, "store":"farmers_store", "source":"Fandom;Japanese"},
	"tiramisu": {"name":"Tiramisu", "time":2700.0, "time_sec":2700, "value":1250, "requires":{"sugar_spices":1,"vegetables":1,"cream":1}, "level":55, "store":"dessert_shop", "source":"Fandom;Japanese"},
	"churros": {"name":"Churros", "time":2100.0, "time_sec":2100, "value":1750, "requires":{"cooking_utensils":1,"flour_bag":2}, "level":63, "store":"dessert_shop", "source":"Fandom;Japanese"},
	"profiterole": {"name":"Profiterole", "time":2100.0, "time_sec":2100, "value":6550, "requires":{"donuts":2,"bread_roll":2,"cream":1}, "level":71, "store":"dessert_shop", "source":"Fandom;Japanese"},
	"mochi": {"name":"Mochi", "time":2700.0, "time_sec":2700, "value":3950, "requires":{"frozen_yogurt":1,"green_smoothie":1}, "level":79, "store":"dessert_shop", "source":"Fandom;Japanese"},
	"pavlova": {"name":"Pavlova", "time":5400.0, "time_sec":5400, "value":3470, "requires":{"cooking_utensils":1,"fruit_berries":2,"cream":2}, "level":87, "required_stars":1, "store":"dessert_shop", "source":"Fandom;Japanese"},
	"backpack": {"name":"Backpack", "time":7200.0, "time_sec":7200, "value":430, "requires":{"textiles":2,"plastic":2,"measuring_tape":1}, "level":34, "store":"fashion_store", "source":"Fandom"},
	"tennis_racket": {"name":"Tennis Racket", "time":2700.0, "time_sec":2700, "value":780, "requires":{"minerals":4,"hammer":2}, "level":35, "store":"sports_shop", "source":"Fandom 2024"},
	"sports_drink": {"name":"Sports Drink", "time":2100.0, "time_sec":2100, "value":270, "requires":{"fruit_berries":2,"sugar_spices":4}, "level":39, "store":"sports_shop", "source":"Fandom 2024"},
	"protein_bar": {"name":"Protein Bar", "time":2700.0, "time_sec":2700, "value":1045, "requires":{"cherry_cheesecake":1,"sugar_spices":2}, "level":35, "store":"sports_shop", "source":"Fandom 2024"},
	"cut_stone": {"name":"Chiseled Stone", "time":9000.0, "time_sec":9000, "value":2300, "requires":{"hammer":2,"minerals":6,"drill":2}, "level":59, "store":"restoration_office", "source":"Fandom 2024"},
	"stained_glass": {"name":"Stained Glass", "time":14400.0, "time_sec":14400, "value":2300, "requires":{"metal":5,"glass":6,"glue":2}, "level":76, "required_stars":1, "store":"restoration_office", "source":"Fandom 2024"},
	# Official product unlock levels remain unresolved. Mshin uses the supplier's
	# verified building unlock as a clearly-labelled fallback; these are not
	# represented as official SimCity BuildIt item levels.
	"soccer_shoes": {"name":"Football Shoes", "time":2100.0, "time_sec":2100, "value":920, "requires":{"shoes":1,"chemicals":3}, "level":0, "unlock_level_verified":false, "mshin_unlock_level":35, "store":"sports_shop", "source":"Fandom 2024; official item unlock unresolved; Mshin fallback follows Sports Shop unlock"},
	"kite": {"name":"Kite", "time":4500.0, "time_sec":4500, "value":1000, "requires":{"home_textiles":2,"planks":2,"paint":2}, "level":0, "unlock_level_verified":false, "mshin_unlock_level":40, "store":"toy_store", "source":"Fandom 2024; official item unlock unresolved; Mshin fallback follows Toy Store unlock"},
	"teddy_bear": {"name":"Teddy Bear", "time":3600.0, "time_sec":3600, "value":600, "requires":{"home_textiles":4,"plastic":2}, "level":0, "unlock_level_verified":false, "mshin_unlock_level":40, "store":"toy_store", "source":"Fandom 2024; official item unlock unresolved; Mshin fallback follows Toy Store unlock"},
	# Mshin-designed Art Supplies recipes. These are intentionally labelled as
	# custom game-balance data, not presented as official SimCity BuildIt recipes.
	"art_canvas": {"name":"Artist Canvas", "time":2400.0, "time_sec":2400, "value":1100, "requires":{"textiles":2,"planks":1,"glue":1}, "level":5, "store":"art_supplies", "source":"Mshin custom design"},
	"paint_brush_set": {"name":"Paint Brush Set", "time":1800.0, "time_sec":1800, "value":620, "requires":{"wood":1,"metal":1,"paint":1}, "level":5, "store":"art_supplies", "source":"Mshin custom design"},
	"ceramic_vase": {"name":"Ceramic Vase", "time":3600.0, "time_sec":3600, "value":1200, "requires":{"minerals":2,"paint":1,"glue":1}, "level":7, "store":"art_supplies", "source":"Mshin custom design"},
	"framed_artwork": {"name":"Framed Artwork", "time":5400.0, "time_sec":5400, "value":1650, "requires":{"planks":2,"glass":1,"paint":1,"glue":1}, "level":9, "store":"art_supplies", "source":"Mshin custom design"},
	"stone_sculpture": {"name":"Stone Sculpture", "time":7200.0, "time_sec":7200, "value":1800, "requires":{"minerals":4,"glue":2}, "level":12, "store":"art_supplies", "source":"Mshin custom design"},
	# Mshin-designed Traditional Restaurant menu; all dishes use existing
	# farm/factory supply chains and have explicit custom balance provenance.
	"vegetable_soup": {"name":"Vegetable Soup", "time":1800.0, "time_sec":1800, "value":1050, "requires":{"vegetables":1,"cream":1,"herbs":1}, "level":4, "store":"restaurant_traditional", "source":"Mshin custom design"},
	"grilled_beef_plate": {"name":"Grilled Beef Plate", "time":3600.0, "time_sec":3600, "value":1650, "requires":{"beef":1,"vegetables":1,"herbs":1}, "level":6, "store":"restaurant_traditional", "source":"Mshin custom design"},
	"cheese_pasta": {"name":"Cheese Pasta", "time":2700.0, "time_sec":2700, "value":2300, "requires":{"flour_bag":1,"cheese":1,"cream":1}, "level":8, "store":"restaurant_traditional", "source":"Mshin custom design"},
	"berry_pie": {"name":"Berry Pie", "time":4500.0, "time_sec":4500, "value":2450, "requires":{"flour_bag":1,"fruit_berries":1,"cream":1}, "level":10, "store":"restaurant_traditional", "source":"Mshin custom design"},
	# Mshin-designed playable variant: source table uses Textiles x4; references disagree on x3 vs x4.
	"tapestries": {"name":"Tapestry", "time":12600.0, "time_sec":12600, "value":2560, "requires":{"textiles":4,"paint":2,"glue":2}, "level":12, "store":"restoration_office", "source":"Mshin custom design; Bureau table Textiles x4 selection; project-specific input choice"},

}

# Every commercial store currently has an active, selectable recipe set.
var store_catalog := {}

# Residential material plans below are Mshin fallback templates, not an exact
# SimCity BuildIt plan-roll table. The reference system randomizes material type
# and quantity per requirement slot; do not treat these rows as verified SCBI data.
var upgrade_requirements := {
	1: [{"item":"nails","amount":1},{"item":"metal","amount":1}],
	2: [{"item":"planks","amount":1},{"item":"wood","amount":1}],
	3: [{"item":"hammer","amount":1},{"item":"nails","amount":2}],
	4: [{"item":"bricks","amount":1},{"item":"cement","amount":1}],
	5: [{"item":"paint","amount":1},{"item":"planks","amount":2},{"item":"glass","amount":1}]
}
var residential_population: Dictionary = CityRules.RESIDENTIAL_POPULATION_BY_STAGE.duplicate(true)

# Residential upgrade demand is distributed across every distinct home archetype.
# The legacy IDs remain aliases so old saves keep their intended villa/apartment plan.
const RESIDENTIAL_HOME_LEVELS := {
	"residential_villa": 1,
	"residential_apartment": 3,
	"residential_farm": 2,
	"la_modern_apartment": 12,
	"la_roof_garden_villa": 16,
	"la_glass_tower": 24,
	"la_dome_tower": 28,
	"island_cottage": 25,
	"fjord_chalet": 30,
	"desert_hacienda": 35,
	"valley_eco_home": 40,
	"cliffside_villa": 45
}
const RESIDENTIAL_HOME_ALIASES := {
	"residential_1": "residential_villa",
	"residential_2": "residential_apartment"
}
var _residential_upgrade_plan_cache: Dictionary = {}

func _ready() -> void:
	# ProductionManager is the authoritative item catalogue. Storage's display
	# metadata is a derived cache so item names/types are never maintained twice.
	for item_id in raw_materials:
		StorageManager.register_item_definition(str(item_id), str(raw_materials[item_id].get("name", item_id)), "raw")
	for item_id in crafted_items:
		StorageManager.register_item_definition(str(item_id), str(crafted_items[item_id].get("name", item_id)), "crafted")
	for store_id in store_catalog:
		for product in store_catalog[store_id]:
			StorageManager.register_item_definition(str(product.get("id", "")), str(product.get("name", product.get("id", ""))), "crafted")
	print("[ProductionManager] SCBI catalog: %d raw, %d crafted" % [raw_materials.size(), crafted_items.size()])
	_recipe_validation_report = get_recipe_validation_report()
	for validation_error in _recipe_validation_report.get("errors", []):
		push_warning("[ProductionManager] Invalid recipe catalog: " + str(validation_error))

func get_recipe_validation_report() -> Dictionary:
	# Validate the complete enabled recipe graph before any item can enter a
	# production queue. This is structural validation, not a claim that
	# community-sourced numeric values are officially verified by EA.
	var errors: Array[String] = []
	var invalid_recipe_ids: Array[String] = []
	for item_variant in crafted_items.keys():
		var item_id := str(item_variant)
		var recipe: Dictionary = crafted_items[item_variant]
		var item_errors: Array[String] = []
		var store_id := str(recipe.get("store", ""))
		# store_catalog is only the exceptional/unresolved-product registry; it is
		# not the supplier registry. Supplier buildings are declared centrally by
		# BuildManager.building_types.
		if store_id.is_empty() or not BuildManager.building_types.has(store_id):
			item_errors.append("missing or unknown supplier building")
		else:
			var supplier_definition: Dictionary = BuildManager.building_types[store_id]
			if str(supplier_definition.get("category", "")) != "commercial":
				item_errors.append("supplier building is not commercial")
			var declared_shop_id := str(supplier_definition.get("shop_id", store_id))
			if declared_shop_id != store_id:
				item_errors.append("recipe store ID does not match supplier shop_id")
		var base_time_sec := float(recipe.get("time_sec", 0))
		var legacy_time_sec := float(recipe.get("time", base_time_sec))
		if base_time_sec <= 0.0:
			item_errors.append("production duration must be positive")
		elif not is_equal_approx(base_time_sec, legacy_time_sec):
			item_errors.append("legacy time and time_sec values do not match")
		if str(recipe.get("source", "")).strip_edges().is_empty():
			item_errors.append("recipe source provenance is missing")
		if int(recipe.get("level", 0)) <= 0 and bool(recipe.get("unlock_level_verified", true)):
			item_errors.append("verified recipe must have a positive unlock level")
		var inputs: Dictionary = recipe.get("requires", {})
		if inputs.is_empty():
			item_errors.append("recipe has no declared inputs")
		for input_variant in inputs.keys():
			var input_id := str(input_variant)
			var quantity := int(inputs[input_variant])
			if quantity <= 0:
				item_errors.append("input %s has non-positive quantity" % input_id)
			elif not raw_materials.has(input_id) and not crafted_items.has(input_id):
				item_errors.append("input %s has no raw or crafted definition" % input_id)
		if not bool(recipe.get("unlock_level_verified", true)):
			var mshin_unlock_level := int(recipe.get("mshin_unlock_level", 0))
			if mshin_unlock_level <= 0:
				item_errors.append("official unlock level is unresolved and no Mshin fallback unlock is configured")
			else:
				var fallback_supplier: Dictionary = BuildManager.building_types.get(store_id, {})
				var supplier_unlock_level := int(fallback_supplier.get("level", 1))
				if mshin_unlock_level < supplier_unlock_level:
					item_errors.append("Mshin fallback unlock is earlier than its supplier building unlock")
				for fallback_input_variant in inputs.keys():
					var fallback_input_id := str(fallback_input_variant)
					var fallback_input_unlock_level := get_item_effective_unlock_level(fallback_input_id)
					if fallback_input_unlock_level > mshin_unlock_level:
						item_errors.append("Mshin fallback unlock is earlier than input %s" % fallback_input_id)
		if not item_errors.is_empty():
			invalid_recipe_ids.append(item_id)
			for detail in item_errors:
				errors.append("%s: %s" % [item_id, detail])
	# Every product ID has exactly one commercial supplier. Catalog-only
	# entries are unresolved products and must not shadow an enabled recipe or
	# appear under more than one store.
	var catalog_owners: Dictionary = {}
	for store_variant in store_catalog.keys():
		var catalog_store_id := str(store_variant)
		for product in store_catalog[store_variant]:
			var catalog_item_id := str(product.get("id", ""))
			if catalog_item_id.is_empty():
				errors.append("%s catalog: product ID is empty" % catalog_store_id)
				continue
			if not BuildManager.building_types.has(catalog_store_id):
				errors.append("%s: catalog owner has no matching building definition" % catalog_item_id)
			else:
				var catalog_supplier: Dictionary = BuildManager.building_types[catalog_store_id]
				if str(catalog_supplier.get("category", "")) != "commercial":
					errors.append("%s: catalog owner is not a commercial building" % catalog_item_id)
				if str(catalog_supplier.get("shop_id", catalog_store_id)) != catalog_store_id:
					errors.append("%s: catalog owner shop_id does not match" % catalog_item_id)
			if float(product.get("time_sec", 0)) <= 0.0:
				errors.append("%s: catalog-only product duration must be positive" % catalog_item_id)
			if str(product.get("source", "")).strip_edges().is_empty():
				errors.append("%s: catalog-only product source provenance is missing" % catalog_item_id)
			if catalog_owners.has(catalog_item_id):
				errors.append("%s: catalog product is duplicated between %s and %s" % [
					catalog_item_id, str(catalog_owners[catalog_item_id]), catalog_store_id
				])
			else:
				catalog_owners[catalog_item_id] = catalog_store_id
			if crafted_items.has(catalog_item_id):
				errors.append("%s: product is declared in both enabled recipes and the catalog-only registry" % catalog_item_id)
				if not invalid_recipe_ids.has(catalog_item_id):
					invalid_recipe_ids.append(catalog_item_id)
	for item_variant in crafted_items.keys():
		var enabled_item_id := str(item_variant)
		if catalog_owners.has(enabled_item_id):
			if not invalid_recipe_ids.has(enabled_item_id):
				invalid_recipe_ids.append(enabled_item_id)

	var residential_audit := get_residential_upgrade_catalog_audit()
	if not residential_audit.get("missing_items", []).is_empty():
		errors.append("Residential upgrade plans omit production items: %s" % ", ".join(residential_audit.missing_items))
	if int(residential_audit.get("home_types", 0)) != RESIDENTIAL_HOME_LEVELS.size():
		errors.append("Residential upgrade plans do not cover every home archetype.")
	if not residential_audit.get("missing_stores", []).is_empty():
		errors.append("Residential upgrade plans omit commercial suppliers: %s" % ", ".join(residential_audit.missing_stores))
	if not residential_audit.get("empty_upgrade_transitions", []).is_empty():
		errors.append("Residential upgrade plans contain empty transitions: %s" % ", ".join(residential_audit.empty_upgrade_transitions))
	if not residential_audit.get("unlock_gate_violations", []).is_empty():
		errors.append("Residential upgrade plans violate product unlock gates: %s" % ", ".join(residential_audit.unlock_gate_violations))
	if int(residential_audit.get("duplicate_item_references", -1)) != 0:
		errors.append("Residential upgrade plans must allocate each production item exactly once.")
	if int(residential_audit.get("item_reference_count", 0)) != int(residential_audit.get("expected_item_count", -1)):
		errors.append("Residential upgrade plan references do not match the complete production catalog.")
	var cycle_state: Dictionary = {}
	var cycle_stack: Array[String] = []
	var cycle_nodes: Dictionary = {}
	for item_variant in crafted_items.keys():
		_visit_recipe_graph(str(item_variant), cycle_state, cycle_stack, cycle_nodes)
	for cycle_id in cycle_nodes.keys():
		var id := str(cycle_id)
		if not invalid_recipe_ids.has(id):
			invalid_recipe_ids.append(id)
		errors.append("%s: dependency cycle detected" % id)
	invalid_recipe_ids.sort()
	errors.sort()
	return {
		"valid": errors.is_empty(),
		"errors": errors,
		"invalid_recipe_ids": invalid_recipe_ids,
		"recipe_count": crafted_items.size(),
		"validated_at_unix": int(Time.get_unix_time_from_system())
	}

func _visit_recipe_graph(item_id: String, state: Dictionary, stack: Array[String], cycle_nodes: Dictionary) -> void:
	var node_state := int(state.get(item_id, 0))
	if node_state == 2:
		return
	if node_state == 1:
		var cycle_start := stack.find(item_id)
		if cycle_start >= 0:
			for index in range(cycle_start, stack.size()):
				cycle_nodes[stack[index]] = true
			cycle_nodes[item_id] = true
		return
	if not crafted_items.has(item_id):
		return
	state[item_id] = 1
	stack.append(item_id)
	var requirements: Dictionary = crafted_items[item_id].get("requires", {})
	for input_variant in requirements.keys():
		var input_id := str(input_variant)
		if crafted_items.has(input_id):
			_visit_recipe_graph(input_id, state, stack, cycle_nodes)
	stack.pop_back()
	state[item_id] = 2

func _process(delta: float) -> void:
	_automatic_chain_tick_elapsed += delta
	if _automatic_chain_tick_elapsed < AUTOMATIC_CHAIN_TICK_SECONDS:
		return
	_automatic_chain_tick_elapsed = 0.0
	_process_automatic_chains()

func _get_active_automatic_chain_id() -> String:
	if not is_inside_tree():
		return ""
	var fallback_chain_id := ""
	for component in get_tree().get_nodes_in_group("production_components"):
		if not is_instance_valid(component) or not component is ProductionComponent:
			continue
		for slot in component.slots:
			var chain_id := str(slot.get("auto_chain_id", ""))
			if chain_id.is_empty():
				continue
			if fallback_chain_id.is_empty():
				fallback_chain_id = chain_id
			if bool(slot.get("auto_chain_root", false)):
				return chain_id
	return fallback_chain_id

func _can_resolve_automatic_chain_item(
		item_id: String, amount: int, ancestry: Dictionary,
		reserved_root_component: ProductionComponent = null
	) -> bool:
	if amount <= 0 or StorageManager.get_count(item_id) >= amount:
		return true
	if ancestry.has(item_id):
		return false
	var next_ancestry := ancestry.duplicate(true)
	next_ancestry[item_id] = true
	var components: Array = get_tree().get_nodes_in_group("production_components") if is_inside_tree() else []
	if raw_materials.has(item_id):
		if int(raw_materials[item_id].get("level", 1)) > GameManager.level:
			return false
		for supplier in components:
			if not is_instance_valid(supplier) or not supplier is ProductionComponent or not supplier.is_factory:
				continue
			if not get_factory_material_ids(str(supplier.factory_type)).has(item_id) or not supplier._owner_has_road_access():
				continue
			# Busy factory slots are a scheduling delay, not a missing supplier.
			if supplier.get_slot_count() > 0:
				return true
		return false
	if not crafted_items.has(item_id):
		return false
	var recipe := get_recipe(item_id)
	if recipe.is_empty() or not are_recipe_inputs_unlocked(recipe):
		return false
	var store_id := str(recipe.get("store", ""))
	var supplier_found := false
	for supplier in components:
		if not is_instance_valid(supplier) or not supplier is ProductionComponent or supplier.is_factory:
			continue
		if str(supplier.shop_id) != store_id or not supplier._owner_has_road_access():
			continue
		if not get_recipe_lock_reason(item_id, supplier.store_star_level).is_empty():
			continue
		var reserved_root_slots := 0
		for existing_slot in supplier.slots:
			if bool(existing_slot.get("auto_chain_root", false)):
				reserved_root_slots += 1
		if supplier == reserved_root_component:
			reserved_root_slots += 1
		# Other active/manual jobs can finish and free their slots. Root slots
		# cannot: they are waiting for this very dependency and would deadlock
		# a one-lane store if no other lane/building exists.
		if supplier.get_slot_count() - reserved_root_slots > 0:
			supplier_found = true
			break
	if not supplier_found:
		return false
	for input_variant in recipe.get("inputs", {}).keys():
		var input_id := str(input_variant)
		var required := int(recipe.inputs[input_variant])
		var input_missing := maxi(0, required - StorageManager.get_count(input_id))
		if input_missing > 0 and not _can_resolve_automatic_chain_item(input_id, input_missing, next_ancestry, reserved_root_component):
			return false
	return true

func request_automatic_chain(component: ProductionComponent, recipe_id: String, slot_index: int) -> bool:
	if not is_instance_valid(component) or component.is_factory:
		return false
	if not component._owner_has_road_access() or slot_index < 0 or slot_index >= component.get_slot_count():
		return false
	if not component.slots[slot_index].is_empty():
		return false
	var recipe := get_recipe(recipe_id)
	if recipe.is_empty() or str(recipe.get("store", "")) != component.shop_id:
		return false
	if not get_recipe_lock_reason(recipe_id, component.store_star_level).is_empty():
		return false
	if not are_recipe_inputs_unlocked(recipe):
		return false
	for input_variant in recipe.get("inputs", {}).keys():
		var input_id := str(input_variant)
		var required := int(recipe.inputs[input_variant])
		var missing := maxi(0, required - StorageManager.get_count(input_id))
		if missing > 0 and not _can_resolve_automatic_chain_item(input_id, missing, {recipe_id: true}, component):
			return false
	# Multiple roots may run concurrently. Every recipe consumes its complete
	# input set through StorageManager.remove_items on the main thread, while
	# per-chain outstanding slots prevent duplicate dependency scheduling.
	_automatic_chain_sequence += 1
	var chain_id := "chain_%d_%d" % [int(Time.get_unix_time_from_system()), _automatic_chain_sequence]
	component._queue_sequence_counter += 1
	component.slots[slot_index] = {
		"item_id": recipe_id,
		"queue_sequence": component._queue_sequence_counter,
		"start_unix": 0,
		"finish_unix": 0,
		"ready": false,
		"queued": true,
		"auto_chain_id": chain_id,
		"auto_chain_root": true,
		"auto_chain_started": false
	}
	component._emit_slots_changed()
	automatic_chain_changed.emit(chain_id, "accepted")
	return true

func _process_automatic_chains() -> void:
	if not is_inside_tree():
		return
	var components: Array = get_tree().get_nodes_in_group("production_components")
	# Collect completed automatic outputs first. Their inventory becomes
	# available to dependent jobs in this same scheduler pass.
	for component in components:
		if not is_instance_valid(component) or not component is ProductionComponent:
			continue
		for index in range(component.slots.size()):
			var slot: Dictionary = component.slots[index]
			if str(slot.get("auto_chain_id", "")).is_empty() or not bool(slot.get("ready", false)):
				continue
			component.collect(index)
	# Advance store jobs after collection. Raw factory jobs are started directly
	# by _schedule_automatic_chain_item and only need their ready outputs collected.
	for component in components:
		if not is_instance_valid(component) or not component is ProductionComponent or component.is_factory:
			continue
		for index in range(component.slots.size()):
			var slot: Dictionary = component.slots[index]
			if str(slot.get("auto_chain_id", "")).is_empty() or bool(slot.get("ready", false)):
				continue
			_advance_automatic_chain_store_job(component, index)

func _advance_automatic_chain_store_job(component: ProductionComponent, slot_index: int) -> void:
	if not component._owner_has_road_access() or slot_index < 0 or slot_index >= component.slots.size():
		return
	var slot: Dictionary = component.slots[slot_index]
	if not component.is_oldest_waiting_store_order(slot_index):
		return
	if bool(slot.get("auto_chain_started", false)):
		return
	var recipe_id := str(slot.get("item_id", ""))
	var chain_id := str(slot.get("auto_chain_id", ""))
	var recipe := get_recipe(recipe_id)
	if recipe.is_empty() or str(recipe.get("store", "")) != component.shop_id:
		return
	if not get_recipe_lock_reason(recipe_id, component.store_star_level).is_empty():
		return
	if not are_recipe_inputs_unlocked(recipe):
		return
	var requirements: Dictionary = recipe.get("inputs", {})
	if requirements.is_empty():
		return
	var missing_inputs: Array[String] = []
	for input_variant in requirements.keys():
		var input_id := str(input_variant)
		var required := int(requirements[input_variant])
		if required <= 0:
			return
		var missing := maxi(0, required - StorageManager.get_count(input_id))
		if missing > 0:
			missing_inputs.append(input_id)
			_schedule_automatic_chain_item(input_id, missing, chain_id, {recipe_id: true})
	if not missing_inputs.is_empty():
		return
	# Store lanes are single-active-order: manual and automatic jobs share the
	# same physical production component and may not overlap.
	for other_index in range(component.slots.size()):
		if other_index == slot_index:
			continue
		var other: Dictionary = component.slots[other_index]
		if other.is_empty() or bool(other.get("ready", false)):
			continue
		if int(other.get("finish_unix", 0)) > 0:
			return
	var input_cost: Dictionary = StorageManager.get_cost_basis(requirements)
	if not StorageManager.remove_items(requirements):
		return
	var now := int(Time.get_unix_time_from_system())
	var duration := maxi(1, int(ceil(component.get_item_production_time(recipe_id))))
	slot["start_unix"] = now
	slot["finish_unix"] = now + duration
	slot["ready"] = false
	slot["queued"] = false
	slot["auto_chain_started"] = true
	slot["cost_known"] = bool(input_cost.get("known", false))
	slot["cost_total"] = int(input_cost.get("total_cost", 0))
	component.slots[slot_index] = slot
	component._emit_slots_changed()
	automatic_chain_changed.emit(chain_id, "producing:" + recipe_id)

func _get_automatic_chain_required_input_total(item_id: String, chain_id: String) -> int:
	# Aggregate the still-unconsumed demand across every pending automatic job.
	# Counting only already-reserved outputs is insufficient: two different
	# branches may each consume the same raw input (e.g. Nails and Hammer both
	# consume Metal). Their requirements must be added before reserving supply.
	var total := 0
	if not is_inside_tree():
		return total
	for component in get_tree().get_nodes_in_group("production_components"):
		if not is_instance_valid(component) or not component is ProductionComponent:
			continue
		for slot in component.slots:
			if str(slot.get("auto_chain_id", "")) != chain_id:
				continue
			if bool(slot.get("ready", false)) or bool(slot.get("auto_chain_started", false)):
				continue
			var recipe := get_recipe(str(slot.get("item_id", "")))
			for input_variant in recipe.get("inputs", {}).keys():
				if str(input_variant) == item_id:
					total += int(recipe.inputs[input_variant])
	return total

func _schedule_automatic_chain_item(item_id: String, amount: int, chain_id: String, ancestry: Dictionary) -> bool:
	if amount <= 0:
		return true
	if chain_id.is_empty() or ancestry.has(item_id):
		return false
	var outstanding := 0
	var components: Array = get_tree().get_nodes_in_group("production_components") if is_inside_tree() else []
	for component in components:
		if not is_instance_valid(component) or not component is ProductionComponent:
			continue
		for slot in component.slots:
			if not str(slot.get("auto_chain_id", "")).is_empty() and str(slot.get("item_id", "")) == item_id:
				outstanding += 1
	# Reconcile inventory, all pending consumers, and already-reserved outputs.
	# This prevents one branch's Metal reservation from being incorrectly
	# treated as available to a sibling branch that also consumes that Metal.
	var total_demand := _get_automatic_chain_required_input_total(item_id, chain_id)
	if total_demand <= 0:
		total_demand = amount
	var needed := maxi(0, total_demand - StorageManager.get_count(item_id) - outstanding)
	if needed <= 0:
		return true
	if raw_materials.has(item_id):
		var started := 0
		for component in components:
			if started >= needed:
				break
			if not is_instance_valid(component) or not component is ProductionComponent or not component.is_factory:
				continue
			if not get_factory_material_ids(str(component.factory_type)).has(item_id) or not component._owner_has_road_access():
				continue
			for slot_index in range(component.get_slot_count()):
				if started >= needed:
					break
				if component.slots[slot_index].is_empty() and component.start_factory(item_id, slot_index, chain_id):
					started += 1
		return started > 0
	if not crafted_items.has(item_id):
		return false
	var recipe: Dictionary = crafted_items[item_id]
	if not are_recipe_inputs_unlocked(recipe):
		return false
	var store_id := str(recipe.get("store", ""))
	var scheduled := 0
	for component in components:
		if scheduled >= needed:
			break
		if not is_instance_valid(component) or not component is ProductionComponent or component.is_factory:
			continue
		if str(component.shop_id) != store_id or not component._owner_has_road_access():
			continue
		# Required Store Stars are checked against the actual supplier selected
		# for this dependency, not an artificial zero-star virtual store.
		if not get_recipe_lock_reason(item_id, component.store_star_level).is_empty():
			continue
		for slot_index in range(component.get_slot_count()):
			if scheduled >= needed:
				break
			if not component.slots[slot_index].is_empty():
				continue
			component._queue_sequence_counter += 1
			component.slots[slot_index] = {
				"item_id": item_id,
				"queue_sequence": component._queue_sequence_counter,
				"start_unix": 0,
				"finish_unix": 0,
				"ready": false,
				"queued": true,
				"auto_chain_id": chain_id,
				"auto_chain_root": false,
				"auto_chain_started": false
			}
			component._emit_slots_changed()
			scheduled += 1
	return scheduled > 0

func get_automatic_chain_statuses() -> Array[Dictionary]:
	var status_by_chain: Dictionary = {}
	if not is_inside_tree():
		return []
	for component in get_tree().get_nodes_in_group("production_components"):
		if not is_instance_valid(component) or not component is ProductionComponent:
			continue
		for slot in component.slots:
			var chain_id := str(slot.get("auto_chain_id", ""))
			if chain_id.is_empty():
				continue
			if not status_by_chain.has(chain_id):
				status_by_chain[chain_id] = {
					"active": true, "chain_id": chain_id, "root_item": "",
					"pending_jobs": 0, "ready_jobs": 0, "root_present": false
				}
			var status: Dictionary = status_by_chain[chain_id]
			status["pending_jobs"] = int(status.pending_jobs) + 1
			if bool(slot.get("ready", false)):
				status["ready_jobs"] = int(status.ready_jobs) + 1
			if bool(slot.get("auto_chain_root", false)):
				status["root_item"] = str(slot.get("item_id", ""))
				status["root_present"] = true
			status_by_chain[chain_id] = status
	var result: Array[Dictionary] = []
	for status in status_by_chain.values():
		result.append(status)
	return result

func get_automatic_chain_status() -> Dictionary:
	var statuses := get_automatic_chain_statuses()
	if statuses.is_empty():
		return {"active": false, "chain_id": "", "pending_jobs": 0, "ready_jobs": 0}
	return statuses[0]

func get_available_raw() -> Array:
	var result: Array = []
	for item_id in raw_materials:
		if _is_admin_session() or int(raw_materials[item_id].level) <= GameManager.level:
			result.append(item_id)
	return result

func get_available_crafted() -> Array:
	var result: Array = []
	for item_id in crafted_items:
		if is_item_unlock_available(str(item_id)):
			result.append(item_id)
	return result

func get_item_unlock_level(item_id: String) -> int:
	if raw_materials.has(item_id):
		return int(raw_materials[item_id].get("level", 1))
	if not crafted_items.has(item_id):
		return 0
	var recipe: Dictionary = crafted_items[item_id]
	if bool(recipe.get("unlock_level_verified", true)):
		return int(recipe.get("level", 1))
	return int(recipe.get("mshin_unlock_level", 0))


func get_item_effective_unlock_level(item_id: String) -> int:
	return _get_item_effective_unlock_level(item_id, {})


func _get_item_effective_unlock_level(item_id: String, ancestry: Dictionary) -> int:
	if raw_materials.has(item_id):
		return int(raw_materials[item_id].get("level", 1))
	if not crafted_items.has(item_id):
		return 0
	if ancestry.has(item_id):
		return 2147483647
	var recipe: Dictionary = crafted_items[item_id]
	var effective_level := get_item_unlock_level(item_id)
	if effective_level <= 0:
		return 0
	var supplier_definition: Dictionary = BuildManager.building_types.get(str(recipe.get("store", "")), {})
	effective_level = maxi(effective_level, int(supplier_definition.get("level", 1)))
	var next_ancestry := ancestry.duplicate()
	next_ancestry[item_id] = true
	for input_variant in recipe.get("requires", {}).keys():
		var input_level := _get_item_effective_unlock_level(str(input_variant), next_ancestry)
		if input_level <= 0:
			return 0
		effective_level = maxi(effective_level, input_level)
	return effective_level


func is_item_unlock_available(item_id: String, level_override: int = -1) -> bool:
	if _is_admin_session():
		return get_item_definition(item_id).size() > 0
	var required_level := get_item_effective_unlock_level(item_id)
	var effective_level := GameManager.level if level_override < 0 else level_override
	return required_level > 0 and required_level < 2147483647 and effective_level >= required_level


func are_recipe_inputs_unlocked(recipe: Dictionary) -> bool:
	if _is_admin_session():
		return true
	for input_id in recipe.get("inputs", {}):
		var id := str(input_id)
		if (raw_materials.has(id) or crafted_items.has(id)) and not is_item_unlock_available(id):
			return false
	return true

func can_craft(item_id: String) -> bool:
	if _is_admin_session():
		return not get_recipe(item_id).is_empty()
	var recipe := get_recipe(item_id)
	return not recipe.is_empty() and get_recipe_lock_reason(item_id).is_empty() and are_recipe_inputs_unlocked(recipe) and StorageManager.has_items(recipe.get("inputs", {}))

func get_recipe_lock_reason(item_id: String, store_star_level: int = 0) -> String:
	if _recipe_validation_report.is_empty():
		_recipe_validation_report = get_recipe_validation_report()
	var invalid_ids: Array = _recipe_validation_report.get("invalid_recipe_ids", [])
	if invalid_ids.has(item_id):
		return "Recipe definition invalid — production disabled; see catalog validation report"
	var recipe := get_recipe(item_id)
	if recipe.is_empty():
		var catalog_definition := get_item_definition(item_id)
		if bool(catalog_definition.get("recipe_conflict", false)):
			return "Recipe data conflict — production disabled until verified"
		return "Recipe not verified — production disabled"
	var source_text := str(recipe.get("source", "")).to_lower()
	if source_text.contains("conflict") or source_text.contains("variant") or source_text.contains("verify"):
		return "Recipe data unresolved — production disabled until verified"
	if _is_admin_session():
		return ""
	var recipe_unlock_level := get_item_effective_unlock_level(item_id)
	if not is_item_unlock_available(item_id):
		if not bool(recipe.get("unlock_level_verified", true)):
			if recipe_unlock_level > 0:
				return "Mshin custom unlock at Level %d" % recipe_unlock_level
			return "Mayor Level unlock not verified — production disabled"
		return "Unlocks at Level %d" % recipe_unlock_level
	var required_stars := int(recipe.get("required_stars", 0))
	if store_star_level < required_stars:
		return "Requires %d Store Star%s" % [required_stars, "" if required_stars == 1 else "s"]
	for input_id in recipe.get("inputs", {}):
		var id := str(input_id)
		if raw_materials.has(id) and int(raw_materials[id].get("level", 1)) > GameManager.level:
			return "%s unlocks at Level %d" % [str(raw_materials[id].name), int(raw_materials[id].level)]
		if crafted_items.has(id) and not is_item_unlock_available(id):
			var input_unlock_level := get_item_effective_unlock_level(id)
			if not bool(crafted_items[id].get("unlock_level_verified", true)):
				if input_unlock_level > 0:
					return "%s unlocks in Mshin at Level %d" % [str(crafted_items[id].name), input_unlock_level]
				return "%s unlock level is not verified" % str(crafted_items[id].name)
			return "%s unlocks at Level %d" % [str(crafted_items[id].name), input_unlock_level]
	return ""

func consume_inputs(item_id: String) -> bool:
	if not can_craft(item_id):
		return false
	return StorageManager.remove_items(get_recipe(item_id).get("inputs", {}))

# Legacy immediate craft API remains available to old callers. New building
# production uses Building.start_commercial_production() and timestamped timers.
func craft_item(item_id: String) -> bool:
	if not can_craft(item_id) or not StorageManager.can_add(item_id, 1):
		return false
	if not consume_inputs(item_id):
		return false
	if StorageManager.add_item(item_id, 1):
		item_produced.emit(item_id, 1)
		GameManager.add_experience(5)
		return true
	return false

func get_recipe(item_id: String) -> Dictionary:
	if not crafted_items.has(item_id):
		return {}
	var recipe: Dictionary = crafted_items[item_id].duplicate(true)
	recipe["inputs"] = recipe.get("requires", {}).duplicate(true)
	return recipe

func get_factory_material_ids(factory_type: String) -> Array:
	if factory_materials.has(factory_type):
		return factory_materials[factory_type].duplicate()
	return raw_materials.keys()

func get_store_recipe_ids(store_id: String) -> Array:
	var result: Array = []
	for item_id in crafted_items:
		if str(crafted_items[item_id].get("store", "")) == store_id:
			result.append(str(item_id))
	return result

func get_catalog_supplier_id(item_id: String) -> String:
	for store_id in store_catalog:
		for product in store_catalog[store_id]:
			if str(product.get("id", "")) == item_id:
				return str(store_id)
	return ""

func get_store_catalog_ids(store_id: String) -> Array:
	var result := get_store_recipe_ids(store_id)
	for product in store_catalog.get(store_id, []):
		var item_id := str(product.get("id", ""))
		if not item_id.is_empty() and not result.has(item_id):
			result.append(item_id)
	return result

func get_store_item_definition(store_id: String, item_id: String) -> Dictionary:
	if crafted_items.has(item_id) and str(crafted_items[item_id].get("store", "")) == store_id:
		return crafted_items[item_id].duplicate(true)
	for product in store_catalog.get(store_id, []):
		if str(product.get("id", "")) == item_id:
			return product.duplicate(true)
	return {}

func get_default_factory_product() -> String:
	return "metal"

func get_default_recipe_for_building(building_type: String) -> String:
	var recipe_store := "building_supplies" if building_type in ["shop_chain","building_supplies"] else building_type
	for item_id in crafted_items:
		if str(crafted_items[item_id].get("store","")) == recipe_store and bool(crafted_items[item_id].get("unlock_level_verified", true)) and int(crafted_items[item_id].level) <= GameManager.level:
			return item_id
	return ""

func get_item_definition(item_id: String) -> Dictionary:
	if LandExpansionManager.EXPANSION_ITEM_IDS.has(item_id):
		return LandExpansionManager.get_expansion_item_definition(item_id)
	if raw_materials.has(item_id):
		return raw_materials[item_id].duplicate(true)
	if crafted_items.has(item_id):
		return crafted_items[item_id].duplicate(true)
	for store_id in store_catalog:
		for product in store_catalog[store_id]:
			if str(product.get("id", "")) == item_id:
				return product.duplicate(true)
	return {}

func get_recipe_dependency_text(item_id: String) -> String:
	var lines: Array[String] = []
	var remaining_stock: Dictionary = {}
	_append_recipe_dependency_lines(item_id, 1, 0, lines, {}, remaining_stock)
	return "\n".join(lines)

func _append_recipe_dependency_lines(item_id: String, amount: int, depth: int, lines: Array[String], ancestry: Dictionary, remaining_stock: Dictionary) -> void:
	var definition := get_item_definition(item_id)
	if definition.is_empty():
		lines.append("%s• %s ×%d — definition unavailable" % ["  ".repeat(depth), item_id, amount])
		return
	var item_name := str(definition.get("name", item_id))
	var stock_available := int(remaining_stock.get(item_id, StorageManager.get_count(item_id)))
	var used_from_stock := mini(amount, stock_available)
	var missing_amount := maxi(0, amount - used_from_stock)
	remaining_stock[item_id] = maxi(0, stock_available - used_from_stock)
	var stock_line := "%s• %s — required %d | stock %d | missing %d" % [
		"  ".repeat(depth), item_name, amount, stock_available, missing_amount
	]
	lines.append(stock_line)
	if missing_amount <= 0:
		return
	if raw_materials.has(item_id):
		lines[lines.size() - 1] += " | factory raw material"
		return
	if not crafted_items.has(item_id):
		lines[lines.size() - 1] += " | recipe not verified; do not assume inputs"
		return
	var source_text := str(definition.get("source", "")).to_lower()
	if source_text.contains("conflict") or source_text.contains("variant") or source_text.contains("verify"):
		lines[lines.size() - 1] += " | recipe data unresolved"
		return
	if ancestry.has(item_id):
		lines[lines.size() - 1] += " | dependency cycle detected"
		return
	var next_ancestry := ancestry.duplicate(true)
	next_ancestry[item_id] = true
	var requirements: Dictionary = crafted_items[item_id].get("requires", {})
	for input_id in requirements:
		_append_recipe_dependency_lines(
			str(input_id),
			missing_amount * int(requirements[input_id]),
			depth + 1,
			lines,
			next_ancestry,
			remaining_stock
		)

func get_live_factory_queue_delay_seconds(material_id: String) -> float:
	# Factory slots run independently. The next batch can begin immediately in
	# any free slot; otherwise it waits for the earliest occupied slot.
	if material_id.is_empty() or not is_inside_tree():
		return 0.0
	var best_delay := -1.0
	for component in get_tree().get_nodes_in_group("production_components"):
		if not is_instance_valid(component) or not component is ProductionComponent:
			continue
		if not bool(component.is_factory):
			continue
		if not get_factory_material_ids(str(component.factory_type)).has(material_id):
			continue
		var component_delay := -1.0
		for slot in component.slots:
			if slot.is_empty() or bool(slot.get("ready", false)):
				component_delay = 0.0
				break
			var finish_unix := int(slot.get("finish_unix", 0))
			var paused_at := int(slot.get("paused_at_unix", 0))
			var now := int(Time.get_unix_time_from_system())
			var remaining := maxi(0, finish_unix - now) if paused_at <= 0 else maxi(0, finish_unix - paused_at)
			if component_delay < 0.0 or float(remaining) < component_delay:
				component_delay = float(remaining)
		if component_delay >= 0.0 and (best_delay < 0.0 or component_delay < best_delay):
			best_delay = component_delay
	return maxf(0.0, best_delay)

func get_live_store_queue_delay_seconds(store_id: String) -> float:
	# Query live production components, not UI estimates or duplicated queue state.
	if store_id.is_empty() or not is_inside_tree():
		return 0.0
	var best_delay := -1.0
	for component in get_tree().get_nodes_in_group("production_components"):
		if not is_instance_valid(component) or not component is ProductionComponent:
			continue
		if bool(component.is_factory) or str(component.shop_id) != store_id:
			continue
		var delay := float(component.get_queue_delay_seconds())
		if best_delay < 0.0 or delay < best_delay:
			best_delay = delay
	# No constructed supplier currently exists: retain the dependency-only
	# estimate. A live supplier, when present, contributes its actual queue delay.
	return maxf(0.0, best_delay)

func get_estimated_chain_seconds(item_id: String) -> float:
	# Display-only, inventory-aware schedule. Independent suppliers run in
	# parallel; work sharing a store/factory lane is serialized. This estimate
	# is never persisted as recipe data or used to start a production order.
	if crafted_items.has(item_id) and not bool(crafted_items[item_id].get("unlock_level_verified", true)):
		return -1.0
	var schedule_state := {
		"store_lanes": {},
		"factory_lanes": {},
		"planned_outputs": {}
	}
	return _estimate_item_chain_seconds(item_id, 1, {}, {}, schedule_state)

func _get_eta_store_lanes(store_id: String, schedule_state: Dictionary) -> Array:
	var lane_map: Dictionary = schedule_state.get("store_lanes", {})
	if lane_map.has(store_id):
		return lane_map[store_id]
	var lanes: Array = []
	if is_inside_tree():
		for component in get_tree().get_nodes_in_group("production_components"):
			if not is_instance_valid(component) or not component is ProductionComponent:
				continue
			if component.has_method("_owner_has_road_access") and not component._owner_has_road_access():
				continue
			if bool(component.is_factory) or str(component.shop_id) != store_id:
				continue
			lanes.append(maxf(0.0, float(component.get_queue_delay_seconds())))
		# Multiple constructed suppliers of the same type are independent lanes.
	# No built supplier: preserve the existing theoretical dependency-only
	# estimate using one virtual lane; this does not claim the building exists.
	if lanes.is_empty():
		lanes.append(0.0)
	lane_map[store_id] = lanes
	schedule_state["store_lanes"] = lane_map
	return lanes

func _get_eta_factory_lanes(material_id: String, schedule_state: Dictionary) -> Array:
	var lane_map: Dictionary = schedule_state.get("factory_lanes", {})
	if lane_map.has(material_id):
		return lane_map[material_id]
	var lanes: Array = []
	if is_inside_tree():
		var now := int(Time.get_unix_time_from_system())
		for component in get_tree().get_nodes_in_group("production_components"):
			if not is_instance_valid(component) or not component is ProductionComponent:
				continue
			if component.has_method("_owner_has_road_access") and not component._owner_has_road_access():
				continue
			if not bool(component.is_factory) or not get_factory_material_ids(str(component.factory_type)).has(material_id):
				continue
			for slot in component.slots:
				if slot.is_empty() or bool(slot.get("ready", false)):
					lanes.append(0.0)
					continue
				var finish_unix := int(slot.get("finish_unix", 0))
				var paused_at := int(slot.get("paused_at_unix", 0))
				var remaining := maxi(0, finish_unix - now) if paused_at <= 0 else maxi(0, finish_unix - paused_at)
				lanes.append(float(remaining))
	# Before a factory is placed, the dependency-only preview retains the
	# starter factory's two parallel production slots as a virtual baseline.
	# Once real factories exist, only their actual slot count is used.
	if lanes.is_empty():
		lanes.append(0.0)
		lanes.append(0.0)
	lane_map[material_id] = lanes
	schedule_state["factory_lanes"] = lane_map
	return lanes

func _schedule_eta_batches(lanes: Array, batch_count: int, start_after: float, duration: float) -> Array:
	var finishes: Array = []
	for _batch_index in range(batch_count):
		var selected_lane := 0
		for lane_index in range(1, lanes.size()):
			if float(lanes[lane_index]) < float(lanes[selected_lane]):
				selected_lane = lane_index
		var finish_at := maxf(float(lanes[selected_lane]), start_after) + maxf(1.0, duration)
		lanes[selected_lane] = finish_at
		finishes.append(finish_at)
	return finishes

func _estimate_item_chain_seconds(
		item_id: String, amount: int, remaining_stock: Dictionary,
		ancestry: Dictionary, schedule_state: Dictionary
	) -> float:
	if amount <= 0:
		return 0.0
	if ancestry.has(item_id):
		return -1.0
	var stock_available := int(remaining_stock.get(item_id, StorageManager.get_count(item_id)))
	var used_from_stock := mini(amount, stock_available)
	var missing_amount := maxi(0, amount - used_from_stock)
	remaining_stock[item_id] = maxi(0, stock_available - used_from_stock)
	var latest_finish := 0.0
	if missing_amount <= 0:
		return latest_finish

	# Reuse outputs already scheduled by another branch of this same dependency
	# graph before planning more production. This avoids double-counting shared
	# ingredients such as Cream used directly and inside Bread Roll.
	var planned_outputs: Dictionary = schedule_state.get("planned_outputs", {})
	var planned_units: Array = planned_outputs.get(item_id, [])
	while missing_amount > 0 and not planned_units.is_empty():
		latest_finish = maxf(latest_finish, float(planned_units.pop_front()))
		missing_amount -= 1
	planned_outputs[item_id] = planned_units
	schedule_state["planned_outputs"] = planned_outputs
	if missing_amount <= 0:
		return latest_finish

	if raw_materials.has(item_id):
		var raw_duration := float(raw_materials[item_id].get("time_sec", 0))
		if raw_duration <= 0.0:
			return -1.0
		var raw_lanes := _get_eta_factory_lanes(item_id, schedule_state)
		var raw_finishes := _schedule_eta_batches(raw_lanes, missing_amount, 0.0, raw_duration)
		for finish_at in raw_finishes:
			planned_units.append(float(finish_at))
		planned_outputs[item_id] = planned_units
		schedule_state["planned_outputs"] = planned_outputs
		return maxf(latest_finish, float(raw_finishes.max()))

	if not crafted_items.has(item_id):
		return -1.0
	var recipe: Dictionary = crafted_items[item_id]
	if not bool(recipe.get("unlock_level_verified", true)):
		return -1.0
	var source_text := str(recipe.get("source", "")).to_lower()
	if source_text.contains("conflict") or source_text.contains("variant") or source_text.contains("verify"):
		return -1.0
	var store_id := str(recipe.get("store", ""))
	var duration := float(recipe.get("time_sec", 0))
	var requirements: Dictionary = recipe.get("requires", {})
	if store_id.is_empty() or duration <= 0.0 or requirements.is_empty():
		return -1.0

	# Ingredient branches are scheduled independently where they have separate
	# suppliers. The shared lane state serializes branches using the same store.
	var dependency_finish := 0.0
	var next_ancestry := ancestry.duplicate(true)
	next_ancestry[item_id] = true
	for input_id in requirements:
		var quantity := int(requirements[input_id])
		if quantity <= 0:
			return -1.0
		var dependency_finish_at := _estimate_item_chain_seconds(
			str(input_id), missing_amount * quantity, remaining_stock,
			next_ancestry, schedule_state
		)
		if dependency_finish_at < 0.0:
			return -1.0
		dependency_finish = maxf(dependency_finish, dependency_finish_at)

	var store_lanes := _get_eta_store_lanes(store_id, schedule_state)
	var output_finishes := _schedule_eta_batches(store_lanes, missing_amount, dependency_finish, duration)
	for finish_at in output_finishes:
		planned_units.append(float(finish_at))
	planned_outputs[item_id] = planned_units
	schedule_state["planned_outputs"] = planned_outputs
	return maxf(latest_finish, float(output_finishes.max()))

 
func get_recipe_economy_profile(item_id: String) -> Dictionary:
	var recipe := get_recipe(item_id)
	if recipe.is_empty() or int(recipe.get("value", 0)) <= 0 or int(recipe.get("time_sec", 0)) <= 0:
		return {}
	var input_reference_value := 0
	for input_id in recipe.get("inputs", {}):
		var quantity := int(recipe.inputs[input_id])
		var unit_value := get_item_value(str(input_id))
		if quantity <= 0 or unit_value <= 0:
			return {}
		input_reference_value += quantity * unit_value
	var output_reference_value := int(recipe.value)
	var gross_reference_spread := output_reference_value - input_reference_value
	return {
		"item_id": item_id,
		"output_reference_value": output_reference_value,
		"input_reference_value": input_reference_value,
		"gross_reference_spread": gross_reference_spread,
		"production_seconds": int(recipe.time_sec),
		"gross_reference_spread_per_minute": float(gross_reference_spread) / (float(recipe.time_sec) / 60.0),
		"unlock_level_verified": bool(recipe.get("unlock_level_verified", true)),
		"basis": "Reference max-selling values only; excludes time opportunity cost, taxes, trade fees and player-specific bonuses."
	}

func get_economy_catalog_audit() -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var negative_reference_spread_items: Array[String] = []
	for item_id in raw_materials:
		var raw: Dictionary = raw_materials[item_id]
		if int(raw.get("value", 0)) <= 0 or int(raw.get("time_sec", 0)) <= 0:
			errors.append("Raw material %s has missing value or production time." % str(item_id))
	for item_id in crafted_items:
		var recipe: Dictionary = crafted_items[item_id]
		if str(recipe.get("store", "")).is_empty():
			errors.append("Recipe %s has no supplier store." % str(item_id))
		if int(recipe.get("value", 0)) <= 0 or int(recipe.get("time_sec", 0)) <= 0:
			errors.append("Recipe %s has missing reference value or production time." % str(item_id))
		var inputs: Dictionary = recipe.get("requires", {})
		if inputs.is_empty():
			errors.append("Recipe %s has no input definition." % str(item_id))
		for input_id in inputs:
			var input_key := str(input_id)
			var quantity := int(inputs[input_id])
			if quantity <= 0:
				errors.append("Recipe %s has non-positive input quantity for %s." % [str(item_id), input_key])
			if not raw_materials.has(input_key) and not crafted_items.has(input_key):
				errors.append("Recipe %s references unknown input %s." % [str(item_id), input_key])
			elif get_item_value(input_key) <= 0:
				errors.append("Recipe %s references input %s without a reference value." % [str(item_id), input_key])
		if not bool(recipe.get("unlock_level_verified", true)):
			warnings.append("Recipe %s has verified inputs/time/value but an unresolved Mayor Level gate; it remains locked." % str(item_id))
		var economy_profile := get_recipe_economy_profile(str(item_id))
		if not economy_profile.is_empty() and int(economy_profile.get("gross_reference_spread", 0)) < 0:
			negative_reference_spread_items.append(str(item_id))
			warnings.append("Recipe %s has a negative ingredient-to-output reference-value spread; do not treat its max trade value as production profit." % str(item_id))
	for store_id in store_catalog:
		for product in store_catalog[store_id]:
			var product_id := str(product.get("id", ""))
			if product_id.is_empty() or crafted_items.has(product_id):
				errors.append("Catalog-only product in %s has an empty or duplicated ID." % str(store_id))
			if bool(product.get("recipe_conflict", false)):
				warnings.append("Product %s has conflicting recipe evidence and remains disabled." % product_id)
	return {
		"recipe_count": crafted_items.size(),
		"catalog_only_count": store_catalog.values().reduce(func(total: int, products: Array) -> int: return total + products.size(), 0),
		"negative_reference_spread_items": negative_reference_spread_items,
		"errors": errors,
		"warnings": warnings
	}

func get_missing_inputs_text(item_id: String) -> String:
	var recipe := get_recipe(item_id)
	if recipe.is_empty():
		return "Unknown recipe"
	var missing: Array[String] = []
	for material in recipe.inputs:
		var needed := int(recipe.inputs[material])
		var available := StorageManager.get_count(str(material))
		if available < needed:
			var material_name := str(get_item_definition(str(material)).get("name", str(material).capitalize()))
			missing.append("%d %s" % [needed - available, material_name])
	return ", ".join(missing)

# Mshin-only factory order pricing: 5 Simoleons per started production
# minute (minimum 5). This is intentionally separate from "value", which is
# the community reference maximum Trade Depot sale value, not an order fee.
const FACTORY_ORDER_COST_PER_MINUTE := 5

func get_factory_order_cost(item_id: String) -> int:
	var definition: Dictionary = raw_materials.get(item_id, {})
	if definition.is_empty():
		return -1
	var duration_seconds := int(definition.get("time_sec", 0))
	if duration_seconds <= 0:
		return -1
	return maxi(1, int(ceil(float(duration_seconds) / 60.0))) * FACTORY_ORDER_COST_PER_MINUTE

func get_item_value(item_id: String) -> int:
	if LandExpansionManager.EXPANSION_ITEM_IDS.has(item_id):
		return 800
	if raw_materials.has(item_id): return int(raw_materials[item_id].value)
	if crafted_items.has(item_id): return int(crafted_items[item_id].value)
	var definition := get_item_definition(item_id)
	return int(definition.get("value", 0)) if not definition.is_empty() else 0

func get_production_time(item_id: String, store_star_level: int = 0) -> float:
	if raw_materials.has(item_id):
		return float(raw_materials[item_id].time_sec)
	if not crafted_items.has(item_id):
		return 0.0
	var recipe: Dictionary = crafted_items[item_id]
	var base_seconds := float(recipe.get("time_sec", 60))
	var store_id := str(recipe.get("store", ""))
	if store_star_level <= 0 or not is_store_star_upgrade_supported(store_id):
		return base_seconds
	var reduction: float = float([0.0, 0.10, 0.15, 0.20][clampi(store_star_level, 0, 3)])
	return maxf(1.0, ceil(base_seconds * (1.0 - reduction)))

# Each tier is enabled only when both its Mayor Level gate and Simoleon
# price are backed by store-specific references. Partial arrays intentionally
# stop before any tier whose level gate is still unknown.
func get_store_star_offer(store_id: String, current_star_level: int) -> Dictionary:
	var upgrade_data: Dictionary = {
		"building_supplies": [
			{"level": 13, "cost": 12000, "reduction": 10},
			{"level": 25, "cost": 24000, "reduction": 15},
			{"level": 33, "cost": 32000, "reduction": 20}
		],
		"hardware_store": [
			{"level": 16, "cost": 15000, "reduction": 10},
			{"level": 28, "cost": 27000, "reduction": 15},
			{"level": 36, "cost": 35000, "reduction": 20}
		],
		"farmers_market": [
			{"level": 20, "cost": 19000, "reduction": 10},
			{"level": 32, "cost": 31000, "reduction": 15},
			{"level": 40, "cost": 39000, "reduction": 20}
		],
		"furniture_store": [
			{"level": 22, "cost": 21000, "reduction": 10},
			{"level": 34, "cost": 33000, "reduction": 15},
			{"level": 42, "cost": 41000, "reduction": 20}
		],
		"gardening_supplies": [
			{"level": 27, "cost": 25000, "reduction": 10},
			{"level": 38, "cost": 37000, "reduction": 15},
			{"level": 46, "cost": 45000, "reduction": 20}
		],
		"fashion_store": [
			{"level": 31, "cost": 30000, "reduction": 10},
			{"level": 43, "cost": 42000, "reduction": 15},
			{"level": 51, "cost": 50000, "reduction": 20}
		],
		"home_appliances": [
			{"level": 41, "cost": 40000, "reduction": 10},
			{"level": 53, "cost": 52000, "reduction": 15},
			{"level": 61, "cost": 60000, "reduction": 20}
		],
		"fast_food": [
			{"level": 37, "cost": 36000, "reduction": 10},
			{"level": 49, "cost": 48000, "reduction": 15},
			{"level": 57, "cost": 56000, "reduction": 20}
		],
		"donut_shop": [
			{"level": 30, "cost": 29000, "reduction": 10},
			{"level": 42, "cost": 41000, "reduction": 15},
			{"level": 50, "cost": 49000, "reduction": 20}
		],
		"sports_shop": [
			{"level": 55, "cost": 250000, "reduction": 10},
			{"level": 60, "cost": 350000, "reduction": 15}
		],
		"toy_store": [
			{"level": 58, "cost": 280000, "reduction": 10}
		],
		"restoration_office": [
			{"level": 76, "cost": 450000, "reduction": 10},
			{"level": 81, "cost": 600000, "reduction": 15}
		],
		"farmers_store": [
			{"level": 73, "cost": 310000, "reduction": 10},
			{"level": 85, "cost": 400000, "reduction": 15}
		],
		"dessert_shop": [
			{"level": 87, "cost": 450000, "reduction": 10}
		]
	}
	if not upgrade_data.has(store_id):
		return {}
	var next_star := current_star_level + 1
	var tiers: Array = upgrade_data[store_id]
	if next_star < 1 or next_star > tiers.size():
		return {}
	var offer: Dictionary = tiers[next_star - 1].duplicate(true)
	offer["star"] = next_star
	return offer

func is_store_star_upgrade_supported(store_id: String) -> bool:
	return get_store_star_offer(store_id, 0).size() > 0

func get_store_star_status_note(store_id: String, current_star_level: int) -> String:
	var verified_tier_count := {
		"sports_shop": 2,
		"toy_store": 1,
		"restoration_office": 2,
		"farmers_store": 2,
		"dessert_shop": 1
	}
	var highest_verified := int(verified_tier_count.get(store_id, 3))
	if current_star_level >= highest_verified and current_star_level < 3:
		return "NEXT STAR LEVEL UNVERIFIED"
	return ""

func _build_residential_upgrade_plan_catalog() -> void:
	if not _residential_upgrade_plan_cache.is_empty():
		return
	var plans: Dictionary = {}
	var loads: Dictionary = {}
	for home_id in RESIDENTIAL_HOME_LEVELS:
		plans[home_id] = {}
		for from_stage in range(1, 6):
			plans[home_id][from_stage] = []
			loads["%s:%d" % [str(home_id), from_stage]] = 0

	# Preserve the familiar first starter-villa bill.
	plans["residential_villa"][1] = [
		{"item": "nails", "amount": 1},
		{"item": "metal", "amount": 1}
	]
	loads["residential_villa:1"] = 2

	# Supplier-to-home affinities make bills thematically coherent. These are
	# progression design choices, not claims about EA's randomized contractor rolls.
	var store_affinity := {
		"building_supplies": ["residential_villa", "residential_apartment", "la_modern_apartment", "la_glass_tower"],
		"hardware_store": ["residential_villa", "residential_apartment", "fjord_chalet", "cliffside_villa"],
		"furniture_store": ["residential_villa", "residential_apartment", "la_modern_apartment", "la_roof_garden_villa"],
		"farmers_market": ["residential_farm", "valley_eco_home", "desert_hacienda", "island_cottage"],
		"donut_shop": ["residential_farm", "valley_eco_home", "island_cottage", "desert_hacienda"],
		"fast_food": ["residential_apartment", "residential_farm", "valley_eco_home", "la_dome_tower"],
		"gardening_supplies": ["la_roof_garden_villa", "valley_eco_home", "island_cottage", "cliffside_villa"],
		"home_appliances": ["la_modern_apartment", "la_glass_tower", "la_dome_tower"],
		"fashion_store": ["residential_apartment", "la_modern_apartment", "island_cottage", "fjord_chalet"],
		"sports_shop": ["island_cottage", "fjord_chalet", "cliffside_villa", "la_modern_apartment"],
		"toy_store": ["residential_villa", "island_cottage", "fjord_chalet", "valley_eco_home"],
		"restoration_office": ["cliffside_villa", "la_dome_tower", "la_roof_garden_villa", "la_glass_tower"],
		"farmers_store": ["residential_farm", "valley_eco_home", "desert_hacienda", "island_cottage"],
		"dessert_shop": ["residential_farm", "valley_eco_home", "island_cottage", "la_dome_tower"],
		"art_supplies": ["la_roof_garden_villa", "cliffside_villa", "la_dome_tower", "residential_villa"],
		"restaurant_traditional": ["residential_farm", "valley_eco_home", "desert_hacienda", "island_cottage"]
	}
	var raw_affinity := {
		"metal": ["residential_villa", "residential_apartment", "la_glass_tower"],
		"wood": ["residential_villa", "fjord_chalet", "island_cottage"],
		"plastic": ["residential_apartment", "la_modern_apartment", "la_dome_tower"],
		"seeds": ["residential_farm", "valley_eco_home", "desert_hacienda"],
		"minerals": ["desert_hacienda", "cliffside_villa", "fjord_chalet"],
		"chemicals": ["la_glass_tower", "la_dome_tower", "la_modern_apartment"],
		"textiles": ["residential_villa", "fjord_chalet", "island_cottage"],
		"sugar_spices": ["residential_farm", "desert_hacienda", "valley_eco_home"],
		"glass": ["la_glass_tower", "la_dome_tower", "la_modern_apartment"],
		"animal_feed": ["residential_farm", "valley_eco_home"],
		"electrical": ["la_modern_apartment", "la_glass_tower", "la_dome_tower"],
		"coconut": ["island_cottage", "desert_hacienda"],
		"snowberry": ["fjord_chalet", "cliffside_villa"],
		"cactus_fruit": ["desert_hacienda", "valley_eco_home"],
		"herbs": ["residential_farm", "valley_eco_home", "la_roof_garden_villa"],
		"olives": ["desert_hacienda", "island_cottage", "valley_eco_home"],
		"silicon_wafers": ["la_glass_tower", "la_dome_tower"],
		"microchips": ["la_dome_tower", "la_glass_tower", "la_modern_apartment"]
	}

	var pool: Array[Dictionary] = []
	var unverified_products: Array[String] = []
	for item_id in raw_materials:
		var raw: Dictionary = raw_materials[item_id]
		pool.append({
			"id": str(item_id),
			"level": int(raw.get("level", 1)),
			"kind": "raw",
			"affinity": raw_affinity.get(str(item_id), [])
		})
	for item_id in crafted_items:
		var recipe: Dictionary = crafted_items[item_id]
		if not bool(recipe.get("unlock_level_verified", true)):
			unverified_products.append(str(item_id))
			continue
		var product_unlock_level := get_item_effective_unlock_level(str(item_id))
		pool.append({
			"id": str(item_id),
			"level": product_unlock_level,
			"kind": "crafted",
			"affinity": store_affinity.get(str(recipe.get("store", "")), [])
		})

	# Nails and Metal are already reserved in the starter bill.
	for pool_index in range(pool.size() - 1, -1, -1):
		if ["nails", "metal"].has(str(pool[pool_index].id)):
			pool.remove_at(pool_index)

	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.level) == int(b.level):
			return str(a.id) < str(b.id)
		return int(a.level) < int(b.level)
	)

	# Allocate each verified item exactly once. Eligibility follows the home's
	# Mayor-level band; load balancing prevents empty or overloaded transitions,
	# while supplier affinity breaks ties toward a fitting home archetype.
	for item in pool:
		var eligible: Array[Dictionary] = []
		var item_level := int(item.level)
		for home_id in RESIDENTIAL_HOME_LEVELS:
			var home_level := int(RESIDENTIAL_HOME_LEVELS[home_id])
			for from_stage in range(1, 6):
				var progression_ceiling := home_level + 10 + (from_stage - 1) * 15
				if item_level > progression_ceiling:
					continue
				var key := "%s:%d" % [str(home_id), from_stage]
				var affinity_rank: int = int(item.affinity.find(str(home_id)))
				if affinity_rank < 0:
					affinity_rank = item.affinity.size() + 2
				var preferred_stage := clampi(1 + int(floor(float(maxi(item_level - home_level, 0)) / 15.0)), 1, 5)
				eligible.append({
					"home": str(home_id),
					"stage": from_stage,
					"key": key,
					"load": int(loads[key]),
					"affinity_rank": affinity_rank,
					"stage_distance": absi(from_stage - preferred_stage)
				})
		if eligible.is_empty():
			push_error("Residential upgrade catalog has no eligible home tier for %s." % str(item.id))
			continue
		var preferred_eligible: Array[Dictionary] = []
		for candidate in eligible:
			if int(candidate.affinity_rank) < item.affinity.size():
				preferred_eligible.append(candidate)
		if not preferred_eligible.is_empty():
			eligible = preferred_eligible
		eligible.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a.load) != int(b.load):
				return int(a.load) < int(b.load)
			if int(a.stage_distance) != int(b.stage_distance):
				return int(a.stage_distance) < int(b.stage_distance)
			if int(a.affinity_rank) != int(b.affinity_rank):
				return int(a.affinity_rank) < int(b.affinity_rank)
			return str(a.key) < str(b.key)
		)
		var target: Dictionary = eligible[0]
		var amount := clampi(1 + int(floor(float(maxi(item_level, int(target.stage) * 8)) / 30.0)), 1, 3)
		plans[target.home][target.stage].append({"item": str(item.id), "amount": amount})
		loads[target.key] = int(loads[target.key]) + 1

	# Every one of the 60 transitions must have a bill. Move an already-allocated
	# item from a multi-item bill when a progression band would otherwise be empty;
	# this preserves one-to-one catalog coverage and never duplicates inventory.
	for home_id in RESIDENTIAL_HOME_LEVELS:
		for from_stage in range(1, 6):
			if not plans[home_id][from_stage].is_empty():
				continue
			var target_level := int(RESIDENTIAL_HOME_LEVELS[home_id]) + 10 + (from_stage - 1) * 15
			var donor_home := ""
			var donor_stage := 0
			var donor_index := -1
			var best_affinity_rank := 2147483647
			var best_item_level := 2147483647
			var best_donor_load := -1
			for candidate_home in RESIDENTIAL_HOME_LEVELS:
				for candidate_stage in range(1, 6):
					if str(candidate_home) == "residential_villa" and candidate_stage == 1:
						continue
					var donor_bill: Array = plans[candidate_home][candidate_stage]
					if donor_bill.size() <= 1:
						continue
					for candidate_index in range(donor_bill.size()):
						var candidate_id := str(donor_bill[candidate_index].get("item", ""))
						var candidate_level := get_item_effective_unlock_level(candidate_id)
						if candidate_level <= 0 or candidate_level > target_level:
							continue
						var candidate_affinity: Array = []
						if crafted_items.has(candidate_id):
							candidate_affinity = store_affinity.get(str(crafted_items[candidate_id].get("store", "")), [])
						else:
							candidate_affinity = raw_affinity.get(candidate_id, [])
						var affinity_rank: int = candidate_affinity.find(str(home_id))
						if affinity_rank < 0:
							affinity_rank = candidate_affinity.size() + 2
						if affinity_rank < best_affinity_rank or (affinity_rank == best_affinity_rank and candidate_level < best_item_level) or (affinity_rank == best_affinity_rank and candidate_level == best_item_level and donor_bill.size() > best_donor_load):
							best_affinity_rank = affinity_rank
							best_item_level = candidate_level
							best_donor_load = donor_bill.size()
							donor_home = str(candidate_home)
							donor_stage = candidate_stage
							donor_index = candidate_index
			if donor_index >= 0:
				var moved_requirement: Dictionary = plans[donor_home][donor_stage].pop_at(donor_index)
				plans[home_id][from_stage].append(moved_requirement)
			else:
				push_error("Residential upgrade catalog cannot populate %s stage %d without violating unlock gates." % [str(home_id), from_stage])

	# These three products have unresolved Mayor Level gates. Keep them in demand
	# only at the final transition of high-tier homes; never guess their unlocks.
	unverified_products.sort()
	var late_game_targets := [
		{"home": "cliffside_villa", "stage": 5},
		{"home": "valley_eco_home", "stage": 5},
		{"home": "la_dome_tower", "stage": 5}
	]
	for index in range(unverified_products.size()):
		var target: Dictionary = late_game_targets[index % late_game_targets.size()]
		plans[target.home][target.stage].append({"item": unverified_products[index], "amount": 1})
		loads["%s:%d" % [str(target.home), int(target.stage)]] += 1

	# Fail loudly if a future catalog change leaves a transition without a
	# unique eligible product. Never hide a gap by duplicating Nails or Metal.
	for home_id in RESIDENTIAL_HOME_LEVELS:
		for from_stage in range(1, 6):
			if plans[home_id][from_stage].is_empty():
				push_error("Residential upgrade catalog has no unique eligible product for %s:%d." % [str(home_id), from_stage])
	_residential_upgrade_plan_cache = plans

func get_upgrade_requirements(from_stage: int, building_type: String = "residential_villa") -> Array:
	if from_stage < 1 or from_stage > 5:
		return []
	_build_residential_upgrade_plan_catalog()
	var home_id := str(RESIDENTIAL_HOME_ALIASES.get(building_type, building_type))
	if not _residential_upgrade_plan_cache.has(home_id):
		home_id = "residential_villa"
	var result: Array = _residential_upgrade_plan_cache[home_id].get(from_stage, [])
	return result.duplicate(true)

func get_residential_upgrade_catalog_audit() -> Dictionary:
	_build_residential_upgrade_plan_catalog()
	var used: Dictionary = {}
	var reference_count := 0
	var plan_count := 0
	var empty_transitions: Array[String] = []
	var unlock_gate_violations: Array[String] = []
	var invalid_requirement_quantities: Array[String] = []
	var per_home_transition_counts: Dictionary = {}
	var per_home_stage_units: Dictionary = {}
	var total_required_units := 0
	for home_id in RESIDENTIAL_HOME_LEVELS:
		var home_key := str(home_id)
		per_home_transition_counts[home_key] = 0
		per_home_stage_units[home_key] = {}
		for from_stage in range(1, 6):
			plan_count += 1
			var bill: Array = _residential_upgrade_plan_cache[home_id][from_stage]
			var stage_units := 0
			if bill.is_empty():
				empty_transitions.append("%s:%d" % [home_key, from_stage])
			else:
				per_home_transition_counts[home_key] += 1
			for requirement in bill:
				var item_id := str(requirement.get("item", ""))
				var amount := int(requirement.get("amount", 0))
				if amount <= 0:
					invalid_requirement_quantities.append("%s:%d has invalid quantity %d for %s" % [home_key, from_stage, amount, item_id])
				else:
					stage_units += amount
					total_required_units += amount
				used[item_id] = int(used.get(item_id, 0)) + 1
				reference_count += 1
				var item_level := get_item_effective_unlock_level(item_id)
				var unresolved_gate := false
				if raw_materials.has(item_id):
					pass
				elif crafted_items.has(item_id):
					var recipe: Dictionary = crafted_items[item_id]
					unresolved_gate = not bool(recipe.get("unlock_level_verified", true))
					var supplier_definition: Dictionary = BuildManager.building_types.get(str(recipe.get("store", "")), {})
					item_level = maxi(item_level, int(supplier_definition.get("level", 1)))
					for input_variant in recipe.get("requires", {}).keys():
						item_level = maxi(item_level, get_item_effective_unlock_level(str(input_variant)))
				else:
					unlock_gate_violations.append("%s:%d references unknown item %s" % [str(home_id), from_stage, item_id])
				if unresolved_gate:
					if from_stage != 5 or not ["cliffside_villa", "valley_eco_home", "la_dome_tower"].has(str(home_id)):
						unlock_gate_violations.append("%s:%d uses unresolved product %s outside an approved final-tier bill" % [str(home_id), from_stage, item_id])
					if get_item_unlock_level(item_id) <= 0:
						unlock_gate_violations.append("%s has no Mshin fallback production unlock level" % item_id)
				var allowed_level := int(RESIDENTIAL_HOME_LEVELS[home_id]) + 10 + (from_stage - 1) * 15
				if item_level <= 0:
					unlock_gate_violations.append("%s:%d has no usable item/supplier/input unlock gate" % [str(home_id), from_stage, item_id])
				elif item_level > allowed_level:
					unlock_gate_violations.append("%s:%d requires level-%d item/supplier/input %s above its level-%d progression gate" % [str(home_id), from_stage, item_level, item_id, allowed_level])
			per_home_stage_units[home_key][str(from_stage)] = stage_units
	var expected: Dictionary = {}
	for item_id in raw_materials:
		expected[str(item_id)] = true
	for item_id in crafted_items:
		expected[str(item_id)] = true
	var missing: Array[String] = []
	for item_id in expected:
		if not used.has(item_id):
			missing.append(str(item_id))
	missing.sort()
	var duplicate_item_references := 0
	for item_id in used:
		duplicate_item_references += maxi(0, int(used[item_id]) - 1)
	var expected_stores: Dictionary = {}
	var used_stores: Dictionary = {}
	for recipe in crafted_items.values():
		expected_stores[str(recipe.get("store", ""))] = true
	for item_id in used:
		if crafted_items.has(item_id):
			used_stores[str(crafted_items[item_id].get("store", ""))] = true
	var missing_stores: Array[String] = []
	for store_id in expected_stores:
		if not used_stores.has(store_id):
			missing_stores.append(str(store_id))
	missing_stores.sort()
	return {
		"home_types": RESIDENTIAL_HOME_LEVELS.size(),
		"upgrade_transitions": plan_count,
		"expected_item_count": expected.size(),
		"used_item_count": used.size(),
		"item_reference_count": reference_count,
		"duplicate_item_references": duplicate_item_references,
		"empty_upgrade_transitions": empty_transitions,
		"unlock_gate_violations": unlock_gate_violations,
		"invalid_requirement_quantities": invalid_requirement_quantities,
		"total_required_units": total_required_units,
		"per_home_transition_counts": per_home_transition_counts,
		"per_home_stage_units": per_home_stage_units,
		"expected_store_count": expected_stores.size(),
		"used_store_count": used_stores.size(),
		"missing_items": missing,
		"missing_stores": missing_stores,
		"unverified_items_included_late_game": ["soccer_shoes", "kite", "teddy_bear"]
	}

func get_upgrade_plan_note(from_stage: int, building_type: String = "residential_villa") -> String:
	var home_id := str(RESIDENTIAL_HOME_ALIASES.get(building_type, building_type))
	return "MSHIN %s MATERIAL PLAN — stage %d to %d. Requirements draw from all factory/store products; items with unresolved unlock levels are reserved for late-game bills. This is a project-specific progression plan, not a claim of exact SCBI contractor rolls." % [home_id.replace("_", " ").to_upper(), from_stage, from_stage + 1]

func get_population_for_stage(stage: int) -> int:
	return residential_population.get(clampi(stage,1,6),15)

func get_residential_upgrade_rewards(from_stage: int, current_population: int) -> Dictionary:
	var stage := clampi(from_stage, 1, 6)
	if stage >= 6:
		return {
			"available": false,
			"target_stage": 6,
			"target_population": get_population_for_stage(6),
			"population_gain": 0,
			"xp": 0,
			"simoleons": 0
		}
	var target_stage := stage + 1
	var target_population := get_population_for_stage(target_stage)
	var population_gain := maxi(0, target_population - maxi(0, current_population))
	return {
		"available": true,
		"target_stage": target_stage,
		"target_population": target_population,
		"population_gain": population_gain,
		"xp": population_gain + 10,
		"simoleons": 50 * target_stage
	}

func can_afford_upgrade(from_stage: int, building_type: String = "residential_villa") -> bool:
	if _is_admin_session():
		return from_stage >= 1
	var aggregate: Dictionary = {}
	for requirement in get_upgrade_requirements(from_stage, building_type):
		var item_id := str(requirement.get("item", ""))
		var amount := int(requirement.get("amount", 0))
		if item_id.is_empty() or amount <= 0:
			return false
		aggregate[item_id] = int(aggregate.get(item_id, 0)) + amount
	return not aggregate.is_empty() and StorageManager.has_items(aggregate)

func consume_upgrade_materials(from_stage: int, building_type: String = "residential_villa") -> bool:
	if _is_admin_session():
		return from_stage >= 1
	var requirements := get_upgrade_requirements(from_stage, building_type)
	if requirements.is_empty() or not can_afford_upgrade(from_stage, building_type):
		return false
	var aggregate: Dictionary = {}
	for requirement in requirements:
		var id := str(requirement.item)
		aggregate[id] = int(aggregate.get(id,0)) + int(requirement.amount)
	return StorageManager.remove_items(aggregate)
