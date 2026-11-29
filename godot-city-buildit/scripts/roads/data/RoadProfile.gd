extends Resource
class_name RoadProfile

## Physical and visual contract for a road class. Values are authored in metres.

@export var profile_id: String = "street_standard"
@export var display_name: String = "Standard Street"
@export_range(1.0, 40.0, 0.1) var pavement_width: float = 7.0
@export_range(1, 12, 1) var lane_count: int = 2
@export_range(0.0, 8.0, 0.05) var shoulder_width: float = 0.0
@export_range(0.0, 6.0, 0.05) var sidewalk_width: float = 1.5
@export_range(0.0, 1.0, 0.01) var curb_width: float = 0.12
@export var has_median: bool = false
@export_range(0.0, 12.0, 0.05) var median_width: float = 0.0
@export var material_key: String = "asphalt_city"


func is_valid() -> bool:
	if profile_id.strip_edges().is_empty() or material_key.strip_edges().is_empty():
		return false
	if pavement_width <= 0.0 or lane_count <= 0:
		return false
	if shoulder_width < 0.0 or sidewalk_width < 0.0 or curb_width < 0.0 or median_width < 0.0:
		return false
	if not has_median and median_width > 0.0:
		return false
	return true
