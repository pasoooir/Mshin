extends Resource
class_name RoadNetworkData

@export var schema_version: int = 1
@export var paths: Array[RoadPathData] = []
@export var junctions: Array[RoadJunctionData] = []


func is_valid() -> bool:
	if schema_version != 1:
		return false
	return RoadValidation.validate_network(self).is_empty()
