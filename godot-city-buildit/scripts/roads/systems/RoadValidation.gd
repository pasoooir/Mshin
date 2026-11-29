extends RefCounted
class_name RoadValidation


static func validate_network(network: RoadNetworkData) -> Array[String]:
	var errors: Array[String] = []
	if network == null:
		errors.append("Network resource is null.")
		return errors
	if network.schema_version != 1:
		errors.append("Unsupported road network schema version: %d." % network.schema_version)
		return errors

	var path_ids: Dictionary = {}
	for path in network.paths:
		if path == null:
			errors.append("Network contains a null path resource.")
			continue
		if path.stable_id.strip_edges().is_empty():
			errors.append("Every road path must have a stable ID.")
			continue
		if path_ids.has(path.stable_id):
			errors.append("Duplicate road path ID: %s." % path.stable_id)
			continue
		path_ids[path.stable_id] = true
		if not path.is_valid():
			errors.append("Road path %s has invalid centerline geometry." % path.stable_id)

	var junction_ids: Dictionary = {}
	for junction in network.junctions:
		if junction == null:
			errors.append("Network contains a null junction resource.")
			continue
		if junction_ids.has(junction.stable_id):
			errors.append("Duplicate junction ID: %s." % junction.stable_id)
			continue
		junction_ids[junction.stable_id] = true
		if not junction.is_valid():
			errors.append("Junction %s has invalid topology or coordinates." % junction.stable_id)
			continue
		for path_id in junction.connected_path_ids:
			if not path_ids.has(path_id):
				errors.append("Junction %s references missing path %s." % [junction.stable_id, path_id])
	return errors
