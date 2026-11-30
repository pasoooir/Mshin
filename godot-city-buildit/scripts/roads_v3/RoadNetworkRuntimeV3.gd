class_name RoadNetworkRuntimeV3
extends Node3D
## Runtime owner for Road V3 graph data and its generated road surfaces.
## Mutations are staged on a candidate graph and fully rendered before commit.

const Graph = preload("res://scripts/roads_v3/RoadGraphV3.gd")
const Geometry = preload("res://scripts/roads_v3/geometry/RoadGeometryV3.gd")
const AsphaltGenerator = preload("res://scripts/roads_v3/geometry/RoadMeshGeneratorV3.gd")
const DetailGenerator = preload("res://scripts/roads_v3/geometry/RoadDetailMeshGeneratorV3.gd")
const JunctionGenerator = preload("res://scripts/roads_v3/geometry/RoadJunctionMeshGeneratorV4.gd")
const PlacementController = preload("res://scripts/roads_v3/RoadPlacementControllerV3.gd")
const RoadSurfaceMaterialScript = preload("res://scripts/systems/RoadSurfaceMaterial.gd")
const WayfindingGenerator = preload("res://scripts/roads_v3/geometry/RoadWayfindingMeshGeneratorV3.gd")

const SHOULDER_WIDTH := 0.34
const EDGE_LINE_WIDTH := 0.12
const EDGE_LINE_INSET := 0.16
const MARKING_LIFT := 0.008
const JUNCTION_LIFT := 0.012

signal network_changed(path_count: int, junction_count: int)
signal road_mode_changed(active: bool)

var graph: RoadGraphV3
var is_road_mode: bool = false
var render_scene_nodes: bool = true
var _generated_path_mesh_count: int = 0
var _generated_junction_mesh_count: int = 0
var _stroke_preview_mesh: ArrayMesh
var _stroke_graph: RoadGraphV3
var _stroke_controller: RoadPlacementControllerV3
var _path_render_nodes: Dictionary = {}
var _junction_render_nodes: Dictionary = {}
var _asphalt_material: StandardMaterial3D
var _shoulder_material: StandardMaterial3D
var _marking_material: StandardMaterial3D
var _wayfinding_material: StandardMaterial3D
var _preview_material: StandardMaterial3D
var _stroke_preview_node: MeshInstance3D

func _init() -> void:
	graph = Graph.new()
	_create_materials()

func set_render_scene_nodes_enabled(enabled: bool) -> void:
	render_scene_nodes = enabled

func get_generated_path_mesh_count() -> int:
	return _generated_path_mesh_count

func get_path_shoulder_width(_path_id: String) -> float:
	return SHOULDER_WIDTH

func get_path_edge_marking_sides(_path_id: String) -> Array:
	return [1.0, -1.0]

func get_generated_junction_mesh_count() -> int:
	return _generated_junction_mesh_count

func get_stroke_preview_mesh() -> ArrayMesh:
	return _stroke_preview_mesh

func set_road_mode(active: bool) -> void:
	if is_road_mode == active:
		return
	is_road_mode = active
	if not active:
		cancel_stroke()
	road_mode_changed.emit(is_road_mode)

func begin_stroke(start: Vector3, width: float = 1.16) -> bool:
	if not is_road_mode or _stroke_controller != null:
		return false
	_stroke_graph = Graph.from_dict(graph.to_dict())
	if _stroke_graph == null:
		return false
	_stroke_controller = PlacementController.new(_stroke_graph)
	if not _stroke_controller.begin_stroke(start, width):
		cancel_stroke()
		return false
	return true

func append_stroke_point(point: Vector3, width: float = 1.16) -> bool:
	if _stroke_controller == null or not _stroke_controller.append_point(point, width):
		return false
	return update_stroke_preview()

func update_stroke_preview() -> bool:
	if _stroke_controller == null:
		return false
	var points := _stroke_controller.get_preview_points()
	var widths := _stroke_controller.get_preview_widths()
	if points.size() < 2:
		return true
	var preview_mesh := AsphaltGenerator.build_surface(points, widths, _preview_material)
	if preview_mesh == null:
		return false
	_stroke_preview_mesh = preview_mesh
	if not render_scene_nodes:
		return true
	if _stroke_preview_node == null:
		_stroke_preview_node = MeshInstance3D.new()
		_stroke_preview_node.name = "RoadV3_StrokePreview"
		_stroke_preview_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stroke_preview_node.mesh = preview_mesh
		add_child(_stroke_preview_node)
	else:
		_stroke_preview_node.mesh = preview_mesh
	return true

func clear_stroke_preview() -> void:
	if is_instance_valid(_stroke_preview_node):
		if _stroke_preview_node.is_inside_tree():
			_stroke_preview_node.hide()
			_stroke_preview_node.queue_free()
		else:
			_stroke_preview_node.free()
	_stroke_preview_node = null
	_stroke_preview_mesh = null

func get_stroke_preview_points() -> PackedVector3Array:
	return _stroke_controller.get_preview_points() if _stroke_controller != null else PackedVector3Array()

func get_stroke_preview_widths() -> PackedFloat32Array:
	return _stroke_controller.get_preview_widths() if _stroke_controller != null else PackedFloat32Array()

func commit_stroke(path_id: String) -> bool:
	if _stroke_controller == null or not _stroke_controller.can_commit():
		return false
	var candidate := Graph.from_dict(_stroke_graph.to_dict())
	if candidate == null:
		return false
	if not candidate.add_path(path_id, _stroke_controller.get_preview_points(), _stroke_controller.get_preview_widths()):
		return false
	if not _commit_candidate(candidate):
		return false
	_stroke_controller.cancel_stroke()
	_stroke_controller = null
	_stroke_graph = null
	clear_stroke_preview()
	return true

func cancel_stroke() -> void:
	if _stroke_controller != null:
		_stroke_controller.cancel_stroke()
	_stroke_controller = null
	_stroke_graph = null
	clear_stroke_preview()

func add_path(path_id: String, points: PackedVector3Array, widths: PackedFloat32Array) -> bool:
	if _stroke_controller != null:
		return false
	var candidate := Graph.from_dict(graph.to_dict())
	if candidate == null:
		return false
	if not candidate.add_path(path_id, points, widths):
		return false
	return _commit_candidate(candidate)

func update_path_widths(path_id: String, widths: PackedFloat32Array) -> bool:
	if _stroke_controller != null:
		return false
	var candidate := Graph.from_dict(graph.to_dict())
	if candidate == null or not candidate.set_path_widths(path_id, widths):
		return false
	return _commit_candidate(candidate)

func remove_path(path_id: String) -> bool:
	if _stroke_controller != null:
		return false
	var candidate := Graph.from_dict(graph.to_dict())
	if candidate == null:
		return false
	# Graph splitting creates child IDs (root#split-..., root#cross-...).
	# Removing a logical route must remove all of its generated fragments,
	# otherwise a supposedly demolished Gateway path can remain half alive.
	var fragments: Array[String] = []
	for candidate_path_id in candidate.get_path_ids():
		if candidate_path_id == path_id or candidate_path_id.begins_with(path_id + "#"):
			fragments.append(candidate_path_id)
	if fragments.is_empty():
		return false
	for fragment_id in fragments:
		if not candidate.remove_path(fragment_id):
			return false
	return _commit_candidate(candidate)

func restore_network(snapshot: Dictionary) -> bool:
	if _stroke_controller != null:
		return false
	var candidate := Graph.from_dict(snapshot)
	if candidate == null:
		return false
	return _commit_candidate(candidate)

func to_dict() -> Dictionary:
	return graph.to_dict()

func get_path_count() -> int:
	return graph.get_path_count()

func get_junction_count() -> int:
	return graph.get_junction_count()

func get_nearest_road_sample(world_position: Vector3, required_component_path_id: String = "") -> Dictionary:
	if not is_finite(world_position.x) or not is_finite(world_position.y) or not is_finite(world_position.z):
		return {}
	var best: Dictionary = {}
	var best_distance := INF
	for path_id in graph.get_path_ids():
		if not required_component_path_id.is_empty() and not graph.are_paths_connected(str(path_id), required_component_path_id):
			continue
		var path := graph.get_path(path_id)
		var points: PackedVector3Array = path["points"]
		var widths: PackedFloat32Array = path["widths"]
		for index in range(points.size() - 1):
			var start := points[index]
			var finish := points[index + 1]
			var segment := Vector2(finish.x - start.x, finish.z - start.z)
			var segment_length_squared := segment.length_squared()
			if segment_length_squared <= 0.00000001:
				continue
			var offset := Vector2(world_position.x - start.x, world_position.z - start.z)
			var weight := clampf(offset.dot(segment) / segment_length_squared, 0.0, 1.0)
			var closest := start.lerp(finish, weight)
			var distance := Vector2(world_position.x - closest.x, world_position.z - closest.z).length()
			if distance < best_distance:
				best_distance = distance
				best = {
					"path_id": path_id,
					"point": closest,
					"distance": distance,
					"width": lerpf(widths[index], widths[index + 1], weight),
					"segment_index": index,
					"segment_weight": weight
				}
	return best

func has_road_near_position(world_position: Vector3, extra_clearance: float = 0.0) -> bool:
	if not is_finite(extra_clearance) or extra_clearance < 0.0:
		return false
	var sample := get_nearest_road_sample(world_position)
	return not sample.is_empty() and float(sample["distance"]) <= float(sample["width"]) * 0.5 + extra_clearance

func are_paths_connected(first_path_id: String, second_path_id: String) -> bool:
	return graph.are_paths_connected(first_path_id, second_path_id)

func get_rendered_path_count() -> int:
	return _path_render_nodes.size()

func get_rendered_junction_count() -> int:
	return _junction_render_nodes.size()

func _commit_candidate(candidate: RoadGraphV3) -> bool:
	if candidate == null or not candidate.validate().is_empty():
		return false
	var staged_path_meshes: Variant = _build_path_render_meshes(candidate)
	if staged_path_meshes == null:
		return false
	var staged_junction_meshes: Variant = _build_junction_render_meshes(candidate)
	if staged_junction_meshes == null:
		return false
	_generated_path_mesh_count = staged_path_meshes.size()
	_generated_junction_mesh_count = staged_junction_meshes.size()
	if not render_scene_nodes:
		graph = candidate
		_path_render_nodes = {}
		_junction_render_nodes = {}
		network_changed.emit(graph.get_path_count(), graph.get_junction_count())
		return true
	var staged_paths := _instantiate_path_render_nodes(staged_path_meshes)
	var staged_junctions := _instantiate_junction_render_nodes(staged_junction_meshes)
	var previous_nodes: Array[Node] = []
	for nodes in _path_render_nodes.values():
		previous_nodes.append_array(nodes)
	for nodes in _junction_render_nodes.values():
		previous_nodes.append_array(nodes)
	for nodes in staged_paths.values():
		for node in nodes:
			add_child(node)
	for nodes in staged_junctions.values():
		for node in nodes:
			add_child(node)
	graph = candidate
	_path_render_nodes = staged_paths
	_junction_render_nodes = staged_junctions
	for old_node in previous_nodes:
		if not is_instance_valid(old_node):
			continue
		if old_node.is_inside_tree():
			if old_node is VisualInstance3D:
				(old_node as VisualInstance3D).hide()
			old_node.queue_free()
		else:
			old_node.free()
	network_changed.emit(graph.get_path_count(), graph.get_junction_count())
	return true

func should_render_path(_path_id: String) -> bool:
	return true

func should_render_lane_guides(_path_id: String) -> bool:
	return true

func should_render_center_dashes(path_id: String) -> bool:
	return should_render_lane_guides(path_id)

func should_render_direction_arrows(path_id: String) -> bool:
	return should_render_lane_guides(path_id)

func should_render_street_lighting(_path_id: String) -> bool:
	return true

func _build_path_render_meshes(source_graph: RoadGraphV3) -> Variant:
	var result := {}
	for path_id in source_graph.get_path_ids():
		if not should_render_path(path_id):
			continue
		var path := source_graph.get_path(path_id)
		var points: PackedVector3Array = path["points"]
		var widths: PackedFloat32Array = path["widths"]
		var asphalt_mesh := AsphaltGenerator.build_surface(points, widths, _asphalt_material)
		if asphalt_mesh == null:
			push_warning("[RoadNetworkRuntimeV3] Asphalt mesh staging failed for path: " + str(path_id))
			return null
		var shoulders := DetailGenerator.build_shoulder_surfaces(points, widths, get_path_shoulder_width(path_id), _shoulder_material)
		if shoulders.size() != 2 or shoulders[0] == null or shoulders[1] == null:
			push_warning("[RoadNetworkRuntimeV3] Shoulder mesh staging failed for path: " + str(path_id))
			return null
		var markings := DetailGenerator.build_edge_markings(points, widths, EDGE_LINE_WIDTH, EDGE_LINE_INSET, _marking_material, get_path_edge_marking_sides(path_id))
		if markings.is_empty():
			push_warning("[RoadNetworkRuntimeV3] Edge-marking mesh staging failed for path: " + str(path_id))
			return null
		for marking_mesh in markings:
			if marking_mesh == null:
				push_warning("[RoadNetworkRuntimeV3] Edge-marking mesh staging returned a null side for path: " + str(path_id))
				return null
		var lane_guides: ArrayMesh = null
		var direction_arrows: ArrayMesh = null
		if should_render_center_dashes(str(path_id)):
			lane_guides = WayfindingGenerator.build_center_dashes(points, widths, 0.72, 0.48, 0.035, _wayfinding_material)
		if should_render_direction_arrows(str(path_id)):
			direction_arrows = WayfindingGenerator.build_direction_arrows(points, widths, _wayfinding_material)
		result[path_id] = {
			"asphalt": asphalt_mesh,
			"shoulders": shoulders,
			"markings": markings,
			"lane_guides": lane_guides,
			"direction_arrows": direction_arrows,
			"points": points,
			"widths": widths
		}
	return result

func should_render_junction(source_graph: RoadGraphV3, node_id: int) -> bool:
	return true

func _build_junction_render_meshes(source_graph: RoadGraphV3) -> Variant:
	var result := {}
	for node_id in source_graph.get_node_ids():
		if not JunctionGenerator.requires_patch(source_graph, node_id) or not should_render_junction(source_graph, node_id):
			continue
		var shoulder_widths: Dictionary = {}
		for path_id in source_graph.get_node_paths(node_id):
			if should_render_path(str(path_id)):
				shoulder_widths[str(path_id)] = get_path_shoulder_width(str(path_id))
		var junction_mesh := JunctionGenerator.build_junction_surface(source_graph, node_id, _asphalt_material, shoulder_widths)
		if junction_mesh == null:
			push_warning("[RoadNetworkRuntimeV3] Junction mesh staging failed at node %d; incident paths: %s" % [int(node_id), str(source_graph.get_node_paths(node_id))])
			return null
		var crosswalk_mesh := WayfindingGenerator.build_junction_crosswalks(source_graph, node_id, _wayfinding_material)
		result[node_id] = {
			"surface": junction_mesh,
			"crosswalks": crosswalk_mesh
		}
	return result

func _instantiate_path_render_nodes(meshes_by_path: Dictionary) -> Dictionary:
	var result := {}
	for path_id in meshes_by_path.keys():
		var meshes: Dictionary = meshes_by_path[path_id]
		var nodes: Array[Node3D] = []
		nodes.append(_mesh_node("RoadV3_Asphalt_" + str(path_id), meshes["asphalt"]))
		var shoulders: Array = meshes["shoulders"]
		for index in range(shoulders.size()):
			nodes.append(_mesh_node("RoadV3_Shoulder_%d_%s" % [index, str(path_id)], shoulders[index]))
		var markings: Array = meshes["markings"]
		for index in range(markings.size()):
			var marking_node := _mesh_node("RoadV3_EdgeLine_%d_%s" % [index, str(path_id)], markings[index])
			marking_node.position.y += MARKING_LIFT
			nodes.append(marking_node)
		for detail_key in ["lane_guides", "direction_arrows"]:
			var detail_mesh: ArrayMesh = meshes[detail_key]
			if detail_mesh != null:
				var detail_node := _mesh_node("RoadV3_%s_%s" % [str(detail_key), str(path_id)], detail_mesh)
				detail_node.position.y += MARKING_LIFT
				nodes.append(detail_node)
		if should_render_street_lighting(str(path_id)):
			var lighting_node := _build_street_lighting_node(str(path_id), meshes["points"], meshes["widths"])
			if lighting_node != null:
				nodes.append(lighting_node)
		result[path_id] = nodes
	return result

func _instantiate_junction_render_nodes(meshes_by_node: Dictionary) -> Dictionary:
	var result := {}
	for node_id in meshes_by_node.keys():
		var details: Dictionary = meshes_by_node[node_id]
		var junction_node := _mesh_node("RoadV3_Junction_%d" % int(node_id), details["surface"])
		junction_node.position.y += JUNCTION_LIFT
		var nodes: Array[Node3D] = [junction_node]
		var crosswalk_mesh: ArrayMesh = details["crosswalks"]
		if crosswalk_mesh != null:
			var crosswalk_node := _mesh_node("RoadV3_Crosswalk_%d" % int(node_id), crosswalk_mesh)
			crosswalk_node.position.y += MARKING_LIFT
			nodes.append(crosswalk_node)
		result[node_id] = nodes
	return result

func _build_street_lighting_node(path_id: String, points: PackedVector3Array, widths: PackedFloat32Array) -> Node3D:
	if not Geometry.is_valid_centerline(points, widths):
		return null
	var total_length := 0.0
	for index in range(1, points.size()):
		total_length += points[index - 1].distance_to(points[index])
	if total_length < 7.0:
		return null
	var pole_positions: Array[Vector3] = []
	var head_positions: Array[Vector3] = []
	var light_positions: Array[Vector3] = []
	var distance := 6.0
	var lamp_index := 0
	while distance < total_length - 2.5 and lamp_index < 10:
		var sample := _sample_road_path(points, widths, distance)
		if sample.is_empty():
			return null
		var tangent: Vector3 = sample["tangent"]
		var side := Vector3(-tangent.z, 0.0, tangent.x)
		if lamp_index % 2 == 1:
			side = -side
		var lateral := float(sample["width"]) * 0.5 + 0.38
		var base: Vector3 = sample["position"] + side * lateral
		pole_positions.append(base + Vector3.UP * 1.35)
		var head := base + Vector3.UP * 2.72 - side * 0.34
		head_positions.append(head)
		light_positions.append(head + Vector3.DOWN * 0.08)
		lamp_index += 1
		distance += 22.0
	if pole_positions.is_empty():
		return null
	var root := Node3D.new()
	root.name = "RoadV3_StreetLighting_" + path_id
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.035
	pole_mesh.bottom_radius = 0.055
	pole_mesh.height = 2.7
	var pole_material := StandardMaterial3D.new()
	pole_material.albedo_color = Color("#66737A")
	pole_material.metallic = 0.55
	pole_material.roughness = 0.48
	root.add_child(_make_runtime_multimesh("StreetLightPoles", pole_mesh, pole_positions, pole_material))
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.48, 0.09, 0.26)
	var head_material := StandardMaterial3D.new()
	head_material.albedo_color = Color("#F7E8B4")
	head_material.emission_enabled = true
	head_material.emission = Color("#FFE3A0")
	head_material.emission_energy_multiplier = 0.72
	head_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	root.add_child(_make_runtime_multimesh("StreetLightHeads", head_mesh, head_positions, head_material))
	for index in range(light_positions.size()):
		var light := OmniLight3D.new()
		light.name = "StreetLightGlow_%d" % index
		light.position = light_positions[index]
		light.light_color = Color("#FFE8BD")
		light.light_energy = 0.55
		light.omni_range = 4.5
		light.shadow_enabled = false
		root.add_child(light)
	return root

func _sample_road_path(points: PackedVector3Array, widths: PackedFloat32Array, target_distance: float) -> Dictionary:
	var remaining := target_distance
	for index in range(1, points.size()):
		var segment := points[index] - points[index - 1]
		var segment_length := segment.length()
		if segment_length <= 0.0001:
			continue
		if remaining <= segment_length or index == points.size() - 1:
			var ratio := clampf(remaining / segment_length, 0.0, 1.0)
			return {
				"position": points[index - 1].lerp(points[index], ratio),
				"tangent": segment.normalized(),
				"width": lerpf(widths[index - 1], widths[index], ratio)
			}
		remaining -= segment_length
	return {}

func _make_runtime_multimesh(node_name: String, mesh: Mesh, positions: Array[Vector3], material: Material) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = positions.size()
	for index in range(positions.size()):
		multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, positions[index]))
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance

func _mesh_node(node_name: String, mesh: ArrayMesh) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance

func _free_staged_nodes(staged: Dictionary) -> void:
	for nodes in staged.values():
		for node in nodes:
			if is_instance_valid(node):
				node.free()

func _create_materials() -> void:
	# Use the same locally generated seamless aggregate and normal maps for
	# every road class; no CDN or runtime network dependency is involved.
	_asphalt_material = RoadSurfaceMaterialScript.create_asphalt_material()
	_asphalt_material.albedo_color = Color("#555C59")
	_asphalt_material.uv1_scale = Vector3.ONE
	# Paved motorway shoulders use the same asphalt material as the carriageway.
	# A separate grey tint made the shoulder look like a detached concrete strip.
	_shoulder_material = _asphalt_material
	_marking_material = StandardMaterial3D.new()
	_marking_material.albedo_color = Color("#E6E7DF")
	_marking_material.roughness = 0.82
	_wayfinding_material = StandardMaterial3D.new()
	_wayfinding_material.albedo_color = Color("#F7F5E9")
	_wayfinding_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wayfinding_material.roughness = 0.82
	_preview_material = StandardMaterial3D.new()
	_preview_material.albedo_color = Color(0.18, 0.88, 0.35, 0.48)
	_preview_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_preview_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_preview_material.cull_mode = BaseMaterial3D.CULL_DISABLED
