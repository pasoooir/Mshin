extends Resource
class_name RoadPathData

## Serializable centerline description. Rendering resources are deliberately
## excluded so road data can be saved, migrated, validated, and regenerated.

@export var stable_id: String = ""
@export var profile_id: String = "street_standard"
@export var centerline: PackedVector3Array = PackedVector3Array()
@export var widths: PackedFloat32Array = PackedFloat32Array()
@export var source_legacy_cells: Array[Vector2i] = []


func is_valid() -> bool:
	return RoadGeometryUtils.is_valid_centerline(centerline, widths)


func duplicate_path() -> RoadPathData:
	var copy := RoadPathData.new()
	copy.stable_id = stable_id
	copy.profile_id = profile_id
	copy.centerline = centerline.duplicate()
	copy.widths = widths.duplicate()
	copy.source_legacy_cells = source_legacy_cells.duplicate()
	return copy
