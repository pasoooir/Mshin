extends Node3D
class_name HighwayLandmarkDistrict

var _pixel_text_mesh_cache: Dictionary = {}

## Compact, fully procedural transport, spaceflight and ceremonial campuses.
## All geometry is generated from native Godot meshes; no external tower asset.
const DISTRICT_CENTER := Vector3(-164.0, 0.0, 4.0)
const AIRPORT_CENTER := Vector3(-198.0, 0.0, -5.0)
const SPACE_CENTER := Vector3(-150.0, 0.0, 100.0)
const BASE_CENTER := Vector3(-150.0, 0.0, -85.0)
const AIRPORT_FOOTPRINT := Rect2(-251.0, -39.0, 106.0, 68.0)
const SPACE_FOOTPRINT := Rect2(-177.5, 71.0, 55.0, 66.0)
const BASE_FOOTPRINT := Rect2(-177.0, -113.0, 54.0, 51.0)

var _aircraft: Array[Dictionary] = []
var _walkers: Array[Dictionary] = []
var _flag_mesh: MeshInstance3D
var _surface_noise := FastNoiseLite.new()
var _surface_detail_noise := FastNoiseLite.new()
var _surface_material_cache: Dictionary = {}
var _facility_lights: Array[Dictionary] = []

static func build(parent: Node3D) -> Node3D:
	var old := parent.get_node_or_null("HighwayLandmarkDistrict")
	if old != null:
		old.queue_free()
	var district := HighwayLandmarkDistrict.new()
	district.name = "HighwayLandmarkDistrict"
	parent.add_child(district)
	return district

func _ready() -> void:
	_build_airport()
	_build_space_center()
	_build_military_base()
	_build_people()

func get_facility_geometry_report() -> Dictionary:
	var footprints := {
		"airport": AIRPORT_FOOTPRINT,
		"space": SPACE_FOOTPRINT,
		"military": BASE_FOOTPRINT
	}
	var counts := {"airport": 0, "space": 0, "military": 0}
	var violations: Array[String] = []
	for node in find_children("*", "MeshInstance3D", true, false):
		var branch: Node = node
		while branch.get_parent() != self and branch.get_parent() != null:
			branch = branch.get_parent()
		var branch_name := str(branch.name)
		if branch_name == "PassengerAircraft":
			continue
		var owner := ""
		if branch_name.begins_with("Airport") or branch_name.begins_with("RunwayCenterline") or branch_name in ["PassengerRunway", "RunwayCenterline", "RunwayThreshold", "ThresholdStripe", "Taxiway", "Apron", "TerminalMain", "TerminalGlassFront", "TerminalRoofCanopy", "TerminalMullion", "ControlTowerShaft", "ControlTowerCab", "ControlTowerRoof", "ControlTowerAntenna", "AircraftHangar", "HangarDoor", "RunwayEdgeLight", "AirportServiceVan", "VanWindow", "ApronStandLine", "AirportConcourse"]:
			owner = "airport"
		elif branch_name.begins_with("NASA") or branch_name.begins_with("SpaceCenter") or branch_name in ["AssemblyBuildingRoof", "AssemblyFacadeBay", "NASAHighBayDoor", "LaunchPadFoundation", "LaunchDeck", "FlameTrench", "LaunchTowerFrame", "LaunchTowerRearLeg", "GantryPlatform", "GantryCrossBrace", "LightningMast", "VisitorCenterGlass", "NASAInsigniaDisc", "NASAInsigniaOrbit"]:
			owner = "space"
		elif branch_name.begins_with("Military") or branch_name.begins_with("SalutingSoldier") or branch_name.begins_with("MarchingSoldier") or branch_name.begins_with("ParadeGround") or branch_name in ["ParadeSquare", "BarracksRoof", "BarracksEntrance", "NationalFlagPole", "FlagpoleFinial", "CeremonialFlagCloth", "ParadeGroundLamp"]:
			owner = "military"
		if owner.is_empty():
			continue
		counts[owner] += 1
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			violations.append("%s mesh %s has no geometry resource" % [owner, node.name])
			continue
		var bounds := _transform_mesh_aabb(mesh_instance.mesh.get_aabb(), mesh_instance.global_transform)
		var mesh_rect := Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)
		var own_rect: Rect2 = footprints[owner]
		if mesh_rect.position.x < own_rect.position.x - 0.2 or mesh_rect.position.y < own_rect.position.y - 0.2 or mesh_rect.end.x > own_rect.end.x + 0.2 or mesh_rect.end.y > own_rect.end.y + 0.2:
			violations.append("%s mesh %s escapes its campus bounds: %s" % [owner, node.name, mesh_rect])
		for other in footprints:
			if other != owner and mesh_rect.intersects(footprints[other]):
				violations.append("%s mesh %s intersects %s: %s" % [owner, node.name, other, mesh_rect])
	return {"counts": counts, "violations": violations, "footprints": footprints}

func _transform_mesh_aabb(local_bounds: AABB, world_transform: Transform3D) -> AABB:
	var first_corner := world_transform * local_bounds.position
	var minimum := first_corner
	var maximum := first_corner
	for x_side in [0, 1]:
		for y_side in [0, 1]:
			for z_side in [0, 1]:
				var corner := Vector3(
					local_bounds.position.x + (local_bounds.size.x if x_side == 1 else 0.0),
					local_bounds.position.y + (local_bounds.size.y if y_side == 1 else 0.0),
					local_bounds.position.z + (local_bounds.size.z if z_side == 1 else 0.0)
				)
				var world_corner := world_transform * corner
				minimum = minimum.min(world_corner)
				maximum = maximum.max(world_corner)
	return AABB(minimum, maximum - minimum)

func _process(delta: float) -> void:
	_animate_aircraft(delta)
	_animate_people(delta)
	_animate_facility_lights()

func _add_facility_light(label: String, position: Vector3, color: Color, energy: float, light_range: float) -> void:
	var light := OmniLight3D.new()
	light.name = label
	light.position = position
	light.light_color = color
	light.light_energy = 0.0
	light.omni_range = light_range
	light.shadow_enabled = false
	light.light_specular = 0.35
	add_child(light)
	_facility_lights.append({"node": light, "energy": energy})

func _animate_facility_lights() -> void:
	var clock := get_node_or_null("/root/DayNightWeatherManager")
	if clock == null:
		return
	var hour := float(clock.get("game_time_hours"))
	var daylight := (sin((hour - 6.0) / 12.0 * PI) + 1.0) * 0.5
	var night_factor := 1.0 - clampf(daylight, 0.0, 1.0)
	for item in _facility_lights:
		var light := item.node as OmniLight3D
		light.light_energy = float(item.energy) * night_factor
		light.visible = night_factor > 0.015

func _mat(color: Color, roughness: float = 0.8, metallic: float = 0.0, emission: Color = Color.BLACK) -> StandardMaterial3D:
	var cache_key := "%s|%.3f|%.3f|%s" % [color.to_html(), roughness, metallic, emission.to_html()]
	if _surface_material_cache.has(cache_key):
		return _surface_material_cache[cache_key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	var uv_repeat := 10.0 if roughness > 0.9 and metallic < 0.1 else (4.0 if metallic > 0.4 else 2.0)
	m.uv1_scale = Vector3.ONE * uv_repeat
	# Compact generated surface maps give each material its own fine-scale grain
	# without network assets or expensive high-resolution image downloads.
	const TEX_SIZE := 128
	_surface_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_surface_noise.seed = abs(cache_key.hash())
	_surface_noise.frequency = 0.045 if metallic > 0.4 else (0.12 if roughness > 0.85 else 0.08)
	_surface_detail_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	_surface_detail_noise.seed = abs(cache_key.hash()) + 73
	_surface_detail_noise.frequency = 0.42
	_surface_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_surface_noise.fractal_octaves = 3
	var albedo := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	var normal := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	var roughness_map := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	var height_field: Array[float] = []
	var detail_field: Array[float] = []
	for y in range(TEX_SIZE):
		for x in range(TEX_SIZE):
			height_field.append(_surface_noise.get_noise_2d(float(x), float(y)))
			detail_field.append(_surface_detail_noise.get_noise_2d(float(x), float(y)))
	for y in range(TEX_SIZE):
		for x in range(TEX_SIZE):
			var index := y * TEX_SIZE + x
			var h := height_field[index]
			var detail := detail_field[index]
			var grain := clampf(0.91 + h * 0.055 + detail * 0.035, 0.78, 1.08)
			albedo.set_pixel(x, y, Color(grain, grain, grain, 1.0))
			roughness_map.set_pixel(x, y, Color(clampf(roughness + h * 0.045 + detail * 0.025, 0.0, 1.0), 0.0, 0.0, 1.0))
			var left_h: float = height_field[y * TEX_SIZE + maxi(x - 1, 0)]
			var right_h: float = height_field[y * TEX_SIZE + mini(x + 1, TEX_SIZE - 1)]
			var up_h: float = height_field[maxi(y - 1, 0) * TEX_SIZE + x]
			var down_h: float = height_field[mini(y + 1, TEX_SIZE - 1) * TEX_SIZE + x]
			var detail_left: float = detail_field[y * TEX_SIZE + maxi(x - 1, 0)]
			var detail_right: float = detail_field[y * TEX_SIZE + mini(x + 1, TEX_SIZE - 1)]
			var detail_up: float = detail_field[maxi(y - 1, 0) * TEX_SIZE + x]
			var detail_down: float = detail_field[mini(y + 1, TEX_SIZE - 1) * TEX_SIZE + x]
			var normal_x := 0.5 - (right_h - left_h) * 0.15 - (detail_right - detail_left) * 0.035
			var normal_y := 0.5 - (down_h - up_h) * 0.15 - (detail_down - detail_up) * 0.035
			normal.set_pixel(x, y, Color(normal_x, normal_y, 1.0, 1.0))
	m.albedo_texture = ImageTexture.create_from_image(albedo)
	m.normal_enabled = true
	m.normal_texture = ImageTexture.create_from_image(normal)
	m.normal_scale = 0.24
	m.roughness_texture = ImageTexture.create_from_image(roughness_map)
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 0.65
	_surface_material_cache[cache_key] = m
	return m



func _pixel_text_mesh(value: String, cell: float) -> ArrayMesh:
	var cache_key := "%s|%.3f" % [value, cell]
	if _pixel_text_mesh_cache.has(cache_key):
		return _pixel_text_mesh_cache[cache_key] as ArrayMesh
	var glyphs := {
		"A": ["01110","10001","10001","11111","10001","10001","10001"],
		"B": ["11110","10001","10001","11110","10001","10001","11110"],
		"C": ["01111","10000","10000","10000","10000","10000","01111"],
		"D": ["11110","10001","10001","10001","10001","10001","11110"],
		"E": ["11111","10000","10000","11110","10000","10000","11111"],
		"F": ["11111","10000","10000","11110","10000","10000","10000"],
		"G": ["01111","10000","10000","10111","10001","10001","01111"],
		"H": ["10001","10001","10001","11111","10001","10001","10001"],
		"I": ["11111","00100","00100","00100","00100","00100","11111"],
		"J": ["00111","00010","00010","00010","10010","10010","01100"],
		"K": ["10001","10010","10100","11000","10100","10010","10001"],
		"L": ["10000","10000","10000","10000","10000","10000","11111"],
		"M": ["10001","11011","10101","10101","10001","10001","10001"],
		"N": ["10001","11001","10101","10011","10001","10001","10001"],
		"O": ["01110","10001","10001","10001","10001","10001","01110"],
		"P": ["11110","10001","10001","11110","10000","10000","10000"],
		"Q": ["01110","10001","10001","10001","10101","10010","01101"],
		"R": ["11110","10001","10001","11110","10100","10010","10001"],
		"S": ["01111","10000","10000","01110","00001","00001","11110"],
		"T": ["11111","00100","00100","00100","00100","00100","00100"],
		"U": ["10001","10001","10001","10001","10001","10001","01110"],
		"V": ["10001","10001","10001","10001","10001","01010","00100"],
		"W": ["10001","10001","10001","10101","10101","10101","01010"],
		"X": ["10001","10001","01010","00100","01010","10001","10001"],
		"Y": ["10001","10001","01010","00100","00100","00100","00100"],
		"Z": ["11111","00001","00010","00100","01000","10000","11111"],
		" ": ["00000","00000","00000","00000","00000","00000","00000"]
	}
	var text_width := (float(value.length() * 6 - 1)) * cell
	var start_x := -text_width * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for char_index in range(value.length()):
		var character := value.substr(char_index, 1).to_upper()
		var rows: Array = glyphs.get(character, glyphs[" "])
		for row_index in range(7):
			var pattern := str(rows[row_index])
			for column in range(5):
				if pattern.substr(column, 1) != "1":
					continue
				var x := start_x + float(char_index * 6 + column) * cell
				var y := (3.0 - float(row_index)) * cell
				var a := Vector3(x, y, 0.0)
				var b := Vector3(x + cell, y, 0.0)
				var c := Vector3(x + cell, y + cell, 0.0)
				var d := Vector3(x, y + cell, 0.0)
				st.set_normal(Vector3(0.0, 0.0, 1.0))
				st.add_vertex(a)
				st.add_vertex(b)
				st.add_vertex(c)
				st.add_vertex(a)
				st.add_vertex(c)
				st.add_vertex(d)
	var mesh := st.commit() as ArrayMesh
	_pixel_text_mesh_cache[cache_key] = mesh
	return mesh

func _add_pixel_sign(parent: Node3D, sign_name: String, value: String, pos: Vector3, yaw: float, cell: float, panel_color: Color, text_color: Color) -> Node3D:
	var text_width := (float(value.length() * 6 - 1)) * cell
	var panel_size := Vector3(text_width + 0.62, cell * 7.0 + 0.38, 0.16)
	var sign_root := Node3D.new()
	sign_root.name = sign_name
	sign_root.position = pos
	sign_root.rotation.y = yaw
	sign_root.set_meta("sign_text", value)
	parent.add_child(sign_root)
	_box(sign_root, "SignPanel", panel_size, Vector3.ZERO, _mat(panel_color, 0.58, 0.12))
	var letters := MeshInstance3D.new()
	letters.name = "PixelTextMesh"
	letters.mesh = _pixel_text_mesh(value, cell)
	var text_material := _mat(text_color, 0.42, 0.0, text_color * 0.12)
	text_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	letters.material_override = text_material
	letters.position.z = 0.105
	sign_root.add_child(letters)
	return sign_root

func _box(parent: Node3D, name: String, size: Vector3, pos: Vector3, material: Material, rotation: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name = name
	var mesh := BoxMesh.new()
	mesh.size = size
	n.mesh = mesh
	n.position = pos
	n.rotation = rotation
	n.material_override = material
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(n)
	return n

func _cylinder(parent: Node3D, name: String, radius: float, height: float, pos: Vector3, material: Material, radial: int = 12) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name = name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = radial
	n.mesh = mesh
	n.position = pos
	n.material_override = material
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(n)
	return n

func _sphere(parent: Node3D, name: String, radius: float, pos: Vector3, material: Material, scale: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name = name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 8
	n.mesh = mesh
	n.position = pos
	n.scale = scale
	n.material_override = material
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(n)
	return n

func _ground(name: String, center: Vector3, size: Vector2, color: Color) -> void:
	var m := _mat(color, 0.96)
	_box(self, name, Vector3(size.x, 0.16, size.y), center + Vector3(0, 0.08, 0), m)

func _build_airport() -> void:
	var asphalt := _mat(Color("#343C43"), 0.96)
	var concrete := _mat(Color("#A8B0B2"), 0.94)
	var white := _mat(Color("#F4F4E9"), 0.75)
	var yellow := _mat(Color("#F4C84A"), 0.72)
	var glass := _mat(Color("#65A9C6"), 0.28, 0.22)
	var terminal := _mat(Color("#D5D6D1"), 0.78)
	var dark := _mat(Color("#46545E"), 0.7)
	_ground("AirportApron", AIRPORT_CENTER + Vector3(0, 0, 0), Vector2(106, 68), Color("#66736B"))
	_box(self, "PassengerRunway", Vector3(100, 0.12, 24), AIRPORT_CENTER + Vector3(0, 0.19, -20), asphalt)
	for dash in range(18):
		_box(self, "RunwayCenterlineDash", Vector3(2.5, 0.018, 0.22), AIRPORT_CENTER + Vector3(-44.0 + float(dash) * 5.2, 0.26, -20), white)
	for end_x in [-47.0, 47.0]:
		_box(self, "RunwayThreshold", Vector3(1.6, 0.025, 9.5), AIRPORT_CENTER + Vector3(end_x, 0.27, -20), white)
		for stripe in range(6):
			_box(self, "ThresholdStripe", Vector3(0.65, 0.028, 0.8), AIRPORT_CENTER + Vector3(end_x * 0.92, 0.28, -24.2 + stripe * 1.65), white)
	_box(self, "Taxiway", Vector3(70, 0.10, 7), AIRPORT_CENTER + Vector3(4, 0.18, 1), asphalt)
	_box(self, "AirportTaxiwayHoldingPad", Vector3(28, 0.10, 12), Vector3(-237, 0.18, -31), asphalt)
	_box(self, "Apron", Vector3(46, 0.10, 22), AIRPORT_CENTER + Vector3(-20, 0.18, 15), concrete)
	# Dedicated passenger parking bays and pedestrian access behind the terminal.
	_box(self, "AirportParkingSurface", Vector3(32, 0.07, 9), AIRPORT_CENTER + Vector3(-23, 0.22, 7.0), asphalt)
	for i in range(7):
		_box(self, "AirportParkingDivider", Vector3(0.12, 0.025, 7.2), AIRPORT_CENTER + Vector3(-38.0 + float(i) * 5.0, 0.27, 7.0), white)
	_box(self, "AirportPedestrianWalkway", Vector3(34, 0.08, 2.0), AIRPORT_CENTER + Vector3(-23, 0.24, 13.0), concrete)
	for i in range(7):
		_box(self, "ApronStandLine", Vector3(0.14, 0.025, 8), AIRPORT_CENTER + Vector3(-39 + i * 6.1, 0.25, 16), yellow)
	_box(self, "TerminalMain", Vector3(39, 5.2, 8), AIRPORT_CENTER + Vector3(-23, 2.8, 29), terminal)
	_box(self, "TerminalGlassFront", Vector3(35, 3.2, 0.12), AIRPORT_CENTER + Vector3(-23, 3.0, 24.9), glass)
	_box(self, "TerminalRoofCanopy", Vector3(42, 0.45, 10), AIRPORT_CENTER + Vector3(-23, 5.55, 28), dark)
	_add_facility_light("AirportTerminalNightLighting", AIRPORT_CENTER + Vector3(-23, 7.0, 21), Color("#B9DFFF"), 1.15, 34.0)
	for i in range(8):
		_box(self, "TerminalMullion", Vector3(0.12, 3.1, 0.18), AIRPORT_CENTER + Vector3(-39 + i * 4.55, 3.0, 24.75), white)
	for i in range(3):
		var bridge_x := -35.0 + float(i) * 12.0
		_box(self, "AirportJetBridge", Vector3(2.4, 2.2, 11.0), AIRPORT_CENTER + Vector3(bridge_x, 3.0, 19.4), glass)
		_box(self, "AirportJetBridgeCollar", Vector3(3.2, 2.6, 1.0), AIRPORT_CENTER + Vector3(bridge_x, 3.0, 24.5), dark)
		_cylinder(self, "AirportJetBridgeSupport", 0.16, 2.0, AIRPORT_CENTER + Vector3(bridge_x, 1.7, 16.0), dark, 8)
	for i in range(4):
		_box(self, "AirportTerminalRoofVent", Vector3(2.0, 0.8, 1.5), AIRPORT_CENTER + Vector3(-37.0 + float(i) * 9.0, 6.15, 27.0), dark)

	_box(self, "AirportConcourse", Vector3(20, 3.5, 5), AIRPORT_CENTER + Vector3(-8, 2.1, 17), terminal)
	# Compact control tower with glazed cab, mast and antenna.
	_box(self, "ControlTowerShaft", Vector3(3.2, 12, 3.2), AIRPORT_CENTER + Vector3(27, 6.2, 24), concrete)
	_box(self, "ControlTowerCab", Vector3(6.4, 2.4, 6.4), AIRPORT_CENTER + Vector3(27, 13.4, 24), glass)
	_box(self, "ControlTowerRoof", Vector3(7.0, 0.35, 7.0), AIRPORT_CENTER + Vector3(27, 14.8, 24), dark)
	_cylinder(self, "ControlTowerAntenna", 0.10, 2.5, AIRPORT_CENTER + Vector3(27, 16.2, 24), dark, 8)
	# Two hangars and their open dark portals.
	for h in range(2):
		var hx := 31.0 + h * 13.0
		_box(self, "AircraftHangar", Vector3(11, 6.2, 12), AIRPORT_CENTER + Vector3(hx, 3.2, 4), terminal)
		_box(self, "HangarDoor", Vector3(0.14, 4.8, 8.5), AIRPORT_CENTER + Vector3(hx - 5.58, 2.7, 4), dark)
	# One passenger airliner follows a closed, continuous take-off/circuit/landing path.
	_make_airliner("PassengerAircraft", AIRPORT_CENTER + Vector3(-47, 0.95, -20), 1.0, 0.0)
	# Runway edge lights, taxiway lamps and service vehicles.
	for x in range(-48, 49, 8):
		for z in [-32.0, -8.0]:
			_sphere(self, "RunwayEdgeLight", 0.19, AIRPORT_CENTER + Vector3(x, 0.35, z), _mat(Color("#DDEEFF"), 0.2, 0.0, Color("#B8D9FF")))
	for i in range(4):
		_box(self, "AirportServiceVan", Vector3(2.2, 1.25, 1.15), AIRPORT_CENTER + Vector3(-35 + i * 7, 0.95, 10), white)
		_box(self, "VanWindow", Vector3(1.2, 0.55, 0.05), AIRPORT_CENTER + Vector3(-35 + i * 7, 1.2, 9.4), glass)


	# Premium terminal detailing: recessed glazing, structural portal frames,
	# roof plant, apron guidance and low-cost static lighting fixtures.
	var frame := _mat(Color("#65747D"), 0.38, 0.68)
	var roof_light := _mat(Color("#DDE8E8"), 0.34, 0.22, Color("#B8D7E8"))
	for i in range(7):
		var x := -40.0 + float(i) * 5.4
		_box(self, "AirportTerminalFacadePier", Vector3(0.24, 4.9, 0.34), AIRPORT_CENTER + Vector3(x, 2.85, 24.55), frame)
		_box(self, "AirportTerminalGlazingBay", Vector3(4.7, 2.75, 0.055), AIRPORT_CENTER + Vector3(x + 2.55, 3.0, 24.82), glass)
	for i in range(9):
		var x := -43.0 + float(i) * 5.0
		_box(self, "AirportRoofRafter", Vector3(0.16, 0.18, 8.6), AIRPORT_CENTER + Vector3(x, 5.82, 28.0), frame, Vector3(0.0, 0.0, 0.025))
	for i in range(4):
		_box(self, "AirportTerminalRooftopPlant", Vector3(2.4, 0.72, 1.65), AIRPORT_CENTER + Vector3(-37.0 + i * 8.5, 6.1, 28.0), dark)
	for i in range(5):
		_box(self, "AirportApronGuidanceStripe", Vector3(0.13, 0.025, 5.8), AIRPORT_CENTER + Vector3(-39.0 + i * 8.0, 0.255, 17.2), yellow)
	for x in [-48.0, -4.0, 39.0]:
		_cylinder(self, "AirportApronLightMast", 0.09, 5.0, AIRPORT_CENTER + Vector3(x, 2.6, 8.0), frame, 8)
		_box(self, "AirportApronLightHead", Vector3(0.9, 0.18, 0.55), AIRPORT_CENTER + Vector3(x, 5.15, 8.0), roof_light)
	for i in range(4):
		_box(self, "AirportTaxiwaySign", Vector3(1.35, 0.72, 0.12), AIRPORT_CENTER + Vector3(-47.0 + i * 29.0, 1.15, -4.0), _mat(Color("#315B45"), 0.65))
	# High-contrast terminal identity is legible from the normal gameplay camera.
	_add_pixel_sign(self, "AirportTerminalIdentity", "INTERNATIONAL AIRPORT", AIRPORT_CENTER + Vector3(-23.0, 4.15, 24.68), PI, 0.16, Color("#243E50"), Color("#F7FAFC"))
	_add_pixel_sign(self, "AirportTerminalIdentityRear", "INTERNATIONAL AIRPORT", AIRPORT_CENTER + Vector3(-23.0, 4.15, 33.25), 0.0, 0.16, Color("#243E50"), Color("#F7FAFC"))

	# Identity panels on the terminal end elevations remain readable when the
	# city camera approaches from either side of the runway.
	_add_pixel_sign(self, "AirportTerminalIdentityLeft", "AIRPORT", AIRPORT_CENTER + Vector3(-42.72, 4.15, 29.0), -PI * 0.5, 0.16, Color("#243E50"), Color("#F7FAFC"))
	_add_pixel_sign(self, "AirportTerminalIdentityRight", "AIRPORT", AIRPORT_CENTER + Vector3(-3.28, 4.15, 29.0), PI * 0.5, 0.16, Color("#243E50"), Color("#F7FAFC"))
	# End-wall glazing keeps the terminal architectural from oblique camera angles.
	for side in [-1.0, 1.0]:
		for i in range(3):
			_box(self, "AirportTerminalEndWindow", Vector3(0.06, 1.55, 1.65), AIRPORT_CENTER + Vector3(-23.0 + side * 19.42, 3.1, 21.5 + i * 2.0), glass)
	_box(self, "AirportTowerRoofWarningBand", Vector3(7.05, 0.22, 7.05), AIRPORT_CENTER + Vector3(27.0, 14.72, 24.0), yellow)

	# Control-cab framing gives the tower a readable aviation silhouette.
	for x in [-2.7, 2.7]:
		_box(self, "AirportTowerCabFrame", Vector3(0.16, 2.35, 6.35), AIRPORT_CENTER + Vector3(27.0 + x, 13.4, 24.0), frame)
	for z in [21.0, 27.0]:
		_box(self, "AirportTowerCabBand", Vector3(6.3, 0.14, 0.14), AIRPORT_CENTER + Vector3(27.0, 13.4, z), frame)

func _make_airliner(label: String, start: Vector3, direction: float, phase: float) -> void:
	var aircraft := Node3D.new()
	aircraft.name = label
	aircraft.position = start
	aircraft.scale = Vector3.ONE * 0.65
	add_child(aircraft)
	var fuselage := _mat(Color("#F2F1E9"), 0.36)
	var wing := _mat(Color("#D5DCE0"), 0.42, 0.18)
	var navy := _mat(Color("#153B5A"), 0.4)
	var window := _mat(Color("#4F9FC1"), 0.22, 0.25)
	_sphere(aircraft, "Fuselage", 1.0, Vector3.ZERO, fuselage, Vector3(5.5, 0.72, 0.72))
	_sphere(aircraft, "Nose", 0.6, Vector3(5.0, 0, 0), fuselage, Vector3(1.15, 0.62, 0.62))
	_box(aircraft, "MainWing", Vector3(3.8, 0.18, 13.0), Vector3(0.2, -0.02, 0), wing, Vector3(0, 0, -0.035))
	_box(aircraft, "Tailplane", Vector3(1.8, 0.13, 4.6), Vector3(-4.0, 0.55, 0), wing)
	_box(aircraft, "VerticalFin", Vector3(1.7, 1.9, 0.18), Vector3(-4.2, 1.15, 0), navy)
	for side in [-1.0, 1.0]:
		_box(aircraft, "EngineNacelle", Vector3(1.7, 0.78, 1.05), Vector3(0.0, -0.55, side * 3.2), navy)
		_cylinder(aircraft, "EngineIntake", 0.34, 0.08, Vector3(0.9, -0.55, side * 3.2), window, 16).rotation.z = PI * 0.5
	for i in range(18):
		_sphere(aircraft, "PassengerWindow", 0.105, Vector3(-3.8 + i * 0.43, 0.31, -0.68), window, Vector3(1.0, 0.55, 0.5))
	var wheels: Array[MeshInstance3D] = []
	_box(aircraft, "NoseGearStrut", Vector3(0.16, 0.9, 0.16), Vector3(3.0, -0.43, 0), wing)
	for side in [-1.0, 1.0]:
		_box(aircraft, "MainGearStrut", Vector3(0.18, 0.8, 0.18), Vector3(-0.2, -0.42, side * 3.4), wing)
	var nose_wheel := _cylinder(aircraft, "NoseWheel", 0.22, 0.22, Vector3(3.0, -0.85, 0), navy, 12)
	nose_wheel.rotation.x = PI * 0.5
	wheels.append(nose_wheel)
	for side in [-1.0, 1.0]:
		var main_wheel := _cylinder(aircraft, "MainWheel", 0.25, 0.22, Vector3(-0.2, -0.8, side * 3.4), navy, 12)
		main_wheel.rotation.x = PI * 0.5
		wheels.append(main_wheel)
	_aircraft.append({"node": aircraft, "phase": 0.0, "elapsed": 0.0, "wait": 0.0, "curve": _make_flight_route(), "wheels": wheels, "last_yaw": 0.0})

func _make_flight_route() -> Curve3D:
	var route := Curve3D.new()
	route.bake_interval = 1.5
	var points := [
		Vector3(-245, 0.95, -25), Vector3(-215, 0.95, -25), Vector3(-180, 0.95, -25),
		Vector3(-148, 0.95, -25), Vector3(-132, 13, -38), Vector3(-112, 42, -82),
		Vector3(-82, 72, -145), Vector3(0, 86, -220), Vector3(145, 84, -175),
		Vector3(245, 78, -25), Vector3(185, 82, 145), Vector3(35, 88, 225),
		Vector3(-125, 82, 190), Vector3(-235, 62, 80), Vector3(-220, 38, 5),
		Vector3(-185, 14, -25), Vector3(-132, 7, -25), Vector3(-148, 0.95, -25), Vector3(-180, 0.95, -25),
		Vector3(-215, 0.95, -25), Vector3(-245, 0.95, -25),
		# Taxi off the west runway end, loop around the marked holding pad, and
		# return to the runway threshold facing the takeoff direction.
		Vector3(-248, 0.95, -31), Vector3(-245, 0.95, -37), Vector3(-232, 0.95, -37),
		Vector3(-225, 0.95, -31), Vector3(-225, 0.95, -25), Vector3(-235, 0.95, -25),
		Vector3(-248, 0.95, -25), Vector3(-245, 0.95, -25)
	]
	for index in range(points.size()):
		var previous: Vector3 = points[maxi(index - 1, 0)]
		var current: Vector3 = points[index]
		var following: Vector3 = points[mini(index + 1, points.size() - 1)]
		var in_handle := (previous - current) * 0.22
		var out_handle := (following - current) * 0.22
		route.add_point(current, in_handle, out_handle)
	return route

func _animate_aircraft(delta: float) -> void:
	for item in _aircraft:
		var plane: Node3D = item.node
		if float(item.wait) > 0.0:
			item.wait = maxf(0.0, float(item.wait) - delta)
			continue
		var route: Curve3D = item.curve
		var route_length := route.get_baked_length()
		var duration := 82.0
		item.elapsed = minf(float(item.elapsed) + delta, duration)
		var progress := clampf(float(item.elapsed) / duration, 0.0, 1.0)
		# Ease the first runway segment into acceleration and preserve a smooth
		# continuous curve through climb, a full city circuit and final approach.
		var eased_progress := progress
		if progress < 0.075:
			eased_progress = 0.075 * pow(progress / 0.075, 1.55)
		var distance := eased_progress * route_length
		var position := route.sample_baked(distance, true)
		var tangent := route.sample_baked(distance + 1.2, true) - route.sample_baked(maxf(0.0, distance - 1.2), true)
		if tangent.length_squared() < 0.001:
			tangent = Vector3.RIGHT
		tangent = tangent.normalized()
		plane.position = position
		var yaw := atan2(-tangent.z, tangent.x)
		var horizontal_speed := Vector2(tangent.x, tangent.z).length()
		var pitch := atan2(tangent.y, maxf(horizontal_speed, 0.001))
		var previous_tangent := route.sample_baked(maxf(0.0, distance - 7.0), true)
		var next_tangent := route.sample_baked(minf(route_length, distance + 7.0), true)
		var incoming := (position - previous_tangent).normalized()
		var outgoing := (next_tangent - position).normalized()
		var turn_cross := incoming.x * outgoing.z - incoming.z * outgoing.x
		var turn_angle := atan2(turn_cross, clampf(incoming.dot(outgoing), -1.0, 1.0))
		var bank := clampf(-turn_angle * 1.6, -0.38, 0.38)
		plane.rotation = Vector3(bank, yaw, pitch)
		var ground_factor := clampf(1.0 - smoothstep(0.0, 0.11, progress) + smoothstep(0.94, 1.0, progress), 0.0, 1.0)
		for wheel in item.wheels:
			wheel.rotation.z = float(item.elapsed) * (2.8 * ground_factor)
		if progress >= 1.0:
			plane.position = Vector3(-245.0, 0.95, -25.0)
			plane.rotation = Vector3.ZERO
			item.elapsed = 0.0
			item.wait = 20.0
func _build_space_center() -> void:
	var concrete := _mat(Color("#AEB5B5"), 0.88)
	var white := _mat(Color("#CFD5D3"), 0.62)
	var steel := _mat(Color("#59666D"), 0.42, 0.72)
	var glass := _mat(Color("#75AFC8"), 0.25, 0.2)
	var dark := _mat(Color("#28333C"), 0.78)
	var orange := _mat(Color("#D97835"), 0.62)
	_ground("NASAResearchCampus", SPACE_CENTER, Vector2(55, 58), Color("#707C77"))
	_box(self, "NASAAssemblyBuilding", Vector3(19, 17, 16), SPACE_CENTER + Vector3(12, 8.5, -12), white)
	_box(self, "AssemblyBuildingRoof", Vector3(20, 0.8, 17), SPACE_CENTER + Vector3(12, 17.4, -12), steel)
	for i in range(5):
		_box(self, "AssemblyFacadeBay", Vector3(0.12, 15, 2.6), SPACE_CENTER + Vector3(2.35 + i * 4.7, 8.5, -20.1), glass)
	for i in range(9):
		_box(self, "NASAVerticalFacadeRib", Vector3(0.22, 16.0, 0.28), SPACE_CENTER + Vector3(2.2 + float(i) * 2.25, 8.5, -20.35), steel)
	for y in [4.0, 8.0, 12.0, 16.0]:
		_box(self, "NASAAssemblyFacadeBelt", Vector3(19.2, 0.16, 0.24), SPACE_CENTER + Vector3(12.0, y, -20.35), steel)
	_box(self, "NASAServiceControlWing", Vector3(13.0, 7.0, 10.0), SPACE_CENTER + Vector3(18.0, 3.6, -1.0), concrete)
	_box(self, "NASAControlGlassFront", Vector3(11.0, 3.0, 0.12), SPACE_CENTER + Vector3(18.0, 4.2, -6.1), glass)
	for i in range(5):
		_box(self, "NASAControlWindowMullion", Vector3(0.12, 2.8, 0.16), SPACE_CENTER + Vector3(13.0 + float(i) * 2.5, 4.2, -6.2), steel)

	_box(self, "NASAHighBayDoor", Vector3(0.18, 13, 7), SPACE_CENTER + Vector3(2.3, 7.3, -12), dark)
	# Launch pad and flame trench.
	_cylinder(self, "LaunchPadFoundation", 10.5, 0.55, SPACE_CENTER + Vector3(-12, 0.3, 12), concrete, 32)
	_cylinder(self, "LaunchDeck", 7.5, 0.3, SPACE_CENTER + Vector3(-12, 0.72, 12), white, 32)
	_add_facility_light("NASALaunchPadNightLighting", SPACE_CENTER + Vector3(-12, 8.0, 12), Color("#FFD7A1"), 1.25, 30.0)
	_box(self, "FlameTrench", Vector3(4.0, 0.25, 19), SPACE_CENTER + Vector3(-12, 0.42, 23), dark)
	# Shuttle stack: external tank, orbiter fuselage, delta wings and boosters.
	var stack := Node3D.new()
	stack.name = "NASAReusableShuttleStack"
	stack.position = SPACE_CENTER + Vector3(-12, 11.0, 12)
	stack.scale = Vector3.ONE * 1.22
	add_child(stack)
	_cylinder(stack, "ExternalFuelTank", 1.05, 16.0, Vector3(0, 0, 0), orange, 20)
	_cylinder(stack, "SolidRocketBoosterLeft", 0.56, 15.0, Vector3(-1.55, -0.3, 0), white, 16)
	_cylinder(stack, "SolidRocketBoosterRight", 0.56, 15.0, Vector3(1.55, -0.3, 0), white, 16)
	_box(stack, "OrbiterFuselage", Vector3(2.2, 11.0, 2.2), Vector3(0, 1.2, -1.3), white)
	_box(stack, "OrbiterDeltaWing", Vector3(6.2, 0.28, 4.0), Vector3(0, -2.0, -1.5), white, Vector3(0.12, 0, 0))
	_box(stack, "OrbiterTail", Vector3(0.3, 2.8, 1.6), Vector3(0, 6.5, -1.2), white)
	_box(stack, "ShuttleCockpit", Vector3(1.5, 1.5, 1.1), Vector3(0, 6.0, -2.0), glass)
	_sphere(stack, "ShuttleNoseCone", 0.55, Vector3(0, 7.1, -2.0), white, Vector3(1.0, 1.6, 1.0))
	for side in [-1.0, 1.0]:
		_cylinder(stack, "ShuttleMainEngineBell", 0.52, 1.4, Vector3(side * 0.48, -5.7, -1.2), dark, 16)
		_cylinder(stack, "ShuttleOMSModule", 0.34, 1.1, Vector3(side * 0.72, -4.7, -1.4), steel, 12)
	_box(stack, "ShuttleWingLeadingEdge", Vector3(5.8, 0.22, 0.42), Vector3(0, -1.82, -3.2), steel)

	# Launch service gantry, arms, cross-bracing and lightning mast.
	_box(self, "LaunchTowerFrame", Vector3(1.0, 24, 1.0), SPACE_CENTER + Vector3(-3.0, 12.5, 12), steel)
	_box(self, "LaunchTowerRearLeg", Vector3(0.9, 24, 0.9), SPACE_CENTER + Vector3(-20.0, 12.5, 12), steel)
	for y in range(4, 24, 4):
		_box(self, "GantryPlatform", Vector3(18, 0.32, 1.2), SPACE_CENTER + Vector3(-11.5, float(y), 12), steel)
		_box(self, "GantryCrossBrace", Vector3(0.22, 5.0, 0.22), SPACE_CENTER + Vector3(-11.5, float(y) + 2.0, 12), orange, Vector3(0, 0, 0.65))
	_cylinder(self, "LightningMast", 0.08, 6.0, SPACE_CENTER + Vector3(-3, 27, 12), steel, 8)
	# Visitor parking and a marked service road link the visitor center to the pad.
	_box(self, "NASAParkingSurface", Vector3(21, 0.08, 8), SPACE_CENTER + Vector3(15, 0.24, 29), concrete)
	for i in range(6):
		_box(self, "NASAParkingDivider", Vector3(0.12, 0.025, 6.4), SPACE_CENTER + Vector3(6.5 + float(i) * 3.2, 0.29, 29), white)
	_box(self, "NASASiteAccessRoad", Vector3(3.2, 0.08, 30), SPACE_CENTER + Vector3(15, 0.20, 0), dark)
	_box(self, "NASAVisitorCenter", Vector3(18, 4.2, 8), SPACE_CENTER + Vector3(15, 2.2, 19), white)
	_box(self, "VisitorCenterGlass", Vector3(16, 2.4, 0.1), SPACE_CENTER + Vector3(15, 2.4, 14.9), glass)
	# NASA insignia as simple blue disc and white orbit/star geometry.
	_cylinder(self, "NASAInsigniaDisc", 1.65, 0.14, SPACE_CENTER + Vector3(22.0, 10.5, -20.2), _mat(Color("#174B86")), 24).rotation.x = PI * 0.5
	_box(self, "NASAInsigniaOrbit", Vector3(0.1, 0.12, 2.6), SPACE_CENTER + Vector3(22.0, 10.5, -20.3), white, Vector3(0, 0, 0.6))



	# Primary NASA identity on the visible high-bay elevation, with a larger
	# insignia disc and a separate title line for distant camera readability.
	_cylinder(self, "NASAPrimaryInsigniaDisc", 2.05, 0.16, SPACE_CENTER + Vector3(12.0, 10.4, -20.32), _mat(Color("#174B86"), 0.42), 32).rotation.x = PI * 0.5
	_box(self, "NASAPrimaryInsigniaOrbit", Vector3(0.12, 0.14, 3.3), SPACE_CENTER + Vector3(12.0, 10.4, -20.43), white, Vector3(0.0, 0.0, 0.55))
	_add_pixel_sign(self, "NASASpaceCenterIdentity", "NASA", SPACE_CENTER + Vector3(12.0, 14.2, -20.48), PI, 0.32, Color("#174B86"), Color("#FFFFFF"))
	_add_pixel_sign(self, "NASASpaceCenterSubtitle", "SPACE CENTER", SPACE_CENTER + Vector3(12.0, 7.1, -20.48), PI, 0.18, Color("#243E50"), Color("#F1F5F7"))
	_add_pixel_sign(self, "NASASpaceCenterIdentityRear", "NASA", SPACE_CENTER + Vector3(12.0, 14.2, -3.55), 0.0, 0.32, Color("#174B86"), Color("#FFFFFF"))
	_add_pixel_sign(self, "NASASpaceCenterSubtitleRear", "SPACE CENTER", SPACE_CENTER + Vector3(12.0, 7.1, -3.55), 0.0, 0.18, Color("#243E50"), Color("#F1F5F7"))


	# Side-elevation identity plates cover the oblique high-bay camera approach.
	_add_pixel_sign(self, "NASASpaceCenterIdentityLeft", "NASA", SPACE_CENTER + Vector3(2.72, 14.2, -12.0), -PI * 0.5, 0.32, Color("#174B86"), Color("#FFFFFF"))
	_add_pixel_sign(self, "NASASpaceCenterIdentityRight", "NASA", SPACE_CENTER + Vector3(21.28, 14.2, -12.0), PI * 0.5, 0.32, Color("#174B86"), Color("#FFFFFF"))
	# Aerospace campus: roof plant, mission telemetry, tracking antennas and
	# service infrastructure. All details remain inside the existing footprint.
	var nasa_steel := _mat(Color("#53636D"), 0.42, 0.72)
	var nasa_white := _mat(Color("#E2E5E1"), 0.62)
	var nasa_glass := _mat(Color("#3D718C"), 0.2, 0.28)
	for i in range(5):
		_box(self, "NASARoofMechanicalUnit", Vector3(2.2, 1.0, 1.7), SPACE_CENTER + Vector3(4.0 + i * 3.2, 18.0, -12.0), nasa_steel)
	for i in range(4):
		_box(self, "NASAHangarServiceDoorRib", Vector3(0.16, 12.2, 0.18), SPACE_CENTER + Vector3(2.4, 7.3, -15.0 + i * 1.8), nasa_steel)
	_box(self, "NASAMissionOperationsWing", Vector3(12.0, 6.5, 9.0), SPACE_CENTER + Vector3(-7.0, 3.45, -14.0), concrete)
	_box(self, "NASAMissionControlGlazing", Vector3(11.5, 2.7, 0.12), SPACE_CENTER + Vector3(-7.0, 4.0, -9.42), nasa_glass)
	for i in range(5):
		_box(self, "NASAMissionControlMullion", Vector3(0.12, 2.6, 0.15), SPACE_CENTER + Vector3(-11.4 + i * 2.2, 4.0, -9.5), nasa_steel)
	# Satellite tracking dishes: tilted shallow bowls, pedestals and feed arms.
	for dish in range(2):
		var dx := -19.0 + float(dish) * 9.0
		var dz := -12.0 + float(dish) * 7.0
		_cylinder(self, "NASATrackingDishPedestal", 0.32, 2.1, SPACE_CENTER + Vector3(dx, 1.35, dz), nasa_steel, 12)
		var bowl := _sphere(self, "NASATrackingDishReflector", 2.15, SPACE_CENTER + Vector3(dx, 3.0, dz), nasa_white, Vector3(1.0, 0.22, 1.0))
		bowl.rotation.x = -0.42
		_cylinder(self, "NASATrackingDishFeed", 0.075, 2.5, SPACE_CENTER + Vector3(dx, 4.0, dz - 0.55), nasa_steel, 8)
		_sphere(self, "NASATrackingDishReceiver", 0.22, SPACE_CENTER + Vector3(dx, 5.15, dz - 1.0), orange)
	# Compact radome and instrument masts on the visitor/operations side.
	_cylinder(self, "NASARadomeBase", 1.8, 0.45, SPACE_CENTER + Vector3(23.0, 0.45, 5.0), nasa_steel, 20)
	_sphere(self, "NASARadome", 1.65, SPACE_CENTER + Vector3(23.0, 2.0, 5.0), nasa_white, Vector3(1.0, 0.95, 1.0))
	for x in [20.0, 26.0]:
		_cylinder(self, "NASATelemetryMast", 0.075, 5.0, SPACE_CENTER + Vector3(x, 2.7, 10.0), nasa_steel, 8)
		_sphere(self, "NASATelemetryBeacon", 0.16, SPACE_CENTER + Vector3(x, 5.25, 10.0), _mat(Color("#E7B85A"), 0.3, 0.0, Color("#E7B85A")))
	# Rooftop service pipes and loading-bay frames add scale to the high-bay.
	for i in range(3):
		_box(self, "NASARoofServicePipe", Vector3(0.18, 0.18, 12.0), SPACE_CENTER + Vector3(5.0 + i * 5.0, 18.0, -11.0), nasa_steel)
	for x in [-5.0, 5.0]:
		_box(self, "NASALoadingBayColumn", Vector3(0.32, 8.0, 0.32), SPACE_CENTER + Vector3(x, 4.2, -3.0), nasa_steel)

func _build_military_base() -> void:
	var sand := _mat(Color("#958D76"), 0.95)
	var concrete := _mat(Color("#777F7A"), 0.9)
	var olive := _mat(Color("#59664C"), 0.82)
	var khaki := _mat(Color("#C1B58F"), 0.88)
	var brass := _mat(Color("#C7A34B"), 0.36, 0.72)
	var white := _mat(Color("#F1EDE0"), 0.78)
	_ground("MilitaryParadeGround", BASE_CENTER, Vector2(54, 46), Color("#756F5F"))
	_box(self, "ParadeSquare", Vector3(30, 0.14, 28), BASE_CENTER + Vector3(0, 0.18, 0), concrete)
	_add_facility_light("MilitaryParadeNightLighting", BASE_CENTER + Vector3(0, 9.0, 0), Color("#E6D6B2"), 1.0, 32.0)
	_box(self, "MilitaryBarracks", Vector3(22, 4.8, 8), BASE_CENTER + Vector3(0, 2.5, -23), sand)
	_box(self, "BarracksRoof", Vector3(23, 0.6, 9), BASE_CENTER + Vector3(0, 5.2, -23), olive)
	_box(self, "BarracksEntrance", Vector3(3, 3.3, 0.18), BASE_CENTER + Vector3(0, 1.9, -18.85), khaki)
	for i in range(6):
		var window_x := -9.0 + float(i) * 3.6
		_box(self, "MilitaryBarracksWindowFrame", Vector3(1.35, 1.25, 0.18), BASE_CENTER + Vector3(window_x, 3.0, -18.82), olive)
		_box(self, "MilitaryBarracksWindowGlass", Vector3(1.08, 0.98, 0.08), BASE_CENTER + Vector3(window_x, 3.0, -18.70), _mat(Color("#7FA5A6"), 0.24, 0.18))
	for i in range(4):
		_box(self, "MilitaryBarracksRoofVent", Vector3(1.4, 0.8, 1.2), BASE_CENTER + Vector3(-8.0 + float(i) * 5.3, 5.9, -23.0), olive)
	# Elevated watchtower with glazed observation cabin and radio mast.
	for x_side in [-1.0, 1.0]:
		for z_side in [-1.0, 1.0]:
			_box(self, "MilitaryWatchtowerLeg", Vector3(0.38, 7.2, 0.38), BASE_CENTER + Vector3(20.0 + x_side * 2.0, 3.7, 15.0 + z_side * 2.0), olive)
	_box(self, "MilitaryWatchtowerCabin", Vector3(5.0, 2.8, 5.0), BASE_CENTER + Vector3(20.0, 8.7, 15.0), khaki)
	_box(self, "MilitaryWatchtowerGlazing", Vector3(4.5, 1.7, 0.12), BASE_CENTER + Vector3(20.0, 8.8, 12.42), _mat(Color("#6F9798"), 0.24, 0.18))
	_box(self, "MilitaryWatchtowerRoof", Vector3(5.6, 0.45, 5.6), BASE_CENTER + Vector3(20.0, 10.35, 15.0), olive)
	_cylinder(self, "MilitaryWatchtowerAntenna", 0.08, 2.4, BASE_CENTER + Vector3(20.0, 11.8, 15.0), brass, 8)

	# Guarded vehicle entrance, service parking and painted parade-square markings.
	_box(self, "MilitaryVehicleParking", Vector3(22, 0.08, 8), BASE_CENTER + Vector3(12, 0.22, -17), concrete)
	for i in range(6):
		_box(self, "MilitaryParkingDivider", Vector3(0.12, 0.025, 6.4), BASE_CENTER + Vector3(3.0 + float(i) * 3.2, 0.27, -17), white)
	for x in [-8.0, 8.0]:
		_box(self, "MilitaryGatePost", Vector3(0.8, 3.2, 0.8), BASE_CENTER + Vector3(x, 1.7, -22.5), khaki)
	_box(self, "MilitaryGateHeader", Vector3(17, 0.55, 0.8), BASE_CENTER + Vector3(0, 3.2, -22.5), brass)
	for x in [-12.0, -6.0, 0.0, 6.0, 12.0]:
		_box(self, "ParadeGroundLaneMarking", Vector3(0.16, 0.025, 24), BASE_CENTER + Vector3(x, 0.28, 0), white)
	# Flagpole, finial, halyard and a procedural waving cloth mesh.
	_cylinder(self, "NationalFlagPole", 0.22, 17.0, BASE_CENTER + Vector3(0, 8.7, 0), brass, 16)
	_sphere(self, "FlagpoleFinial", 0.35, BASE_CENTER + Vector3(0, 17.35, 0), brass)
	_flag_mesh = MeshInstance3D.new()
	_flag_mesh.name = "CeremonialFlagCloth"
	_flag_mesh.position = BASE_CENTER + Vector3(0.18, 15.8, 0)
	_flag_mesh.mesh = _make_flag_mesh()
	_flag_mesh.material_override = _make_flag_material()
	add_child(_flag_mesh)
	# Three saluting soldiers face the flag at attention.
	for i in range(5):
		_make_soldier("SalutingSoldier_%d" % i, BASE_CENTER + Vector3(-8.0 + i * 4.0, 0.18, 8), olive, khaki, brass, true)
	# Guard posts, low perimeter wall and orderly lights.
	for side in [-1.0, 1.0]:
		_box(self, "MilitaryPerimeterWall", Vector3(0.7, 1.2, 40), BASE_CENTER + Vector3(side * 26, 0.65, 0), sand)
		for z in range(-16, 17, 8):
			_cylinder(self, "ParadeGroundLamp", 0.12, 3.5, BASE_CENTER + Vector3(side * 22, 1.9, float(z)), brass, 8)


	# Military installation detailing: command wing, vehicle hangar, gate
	# inspection booth, wall piers and restrained service-yard markings.
	var military_steel := _mat(Color("#465247"), 0.52, 0.42)
	var military_glass := _mat(Color("#667F7C"), 0.28, 0.18)
	_box(self, "MilitaryCommandBuilding", Vector3(13.0, 5.2, 7.0), BASE_CENTER + Vector3(-17.0, 2.7, 18.0), khaki)
	_box(self, "MilitaryCommandRoof", Vector3(13.6, 0.45, 7.6), BASE_CENTER + Vector3(-17.0, 5.5, 18.0), olive)
	for i in range(4):
		_box(self, "MilitaryCommandWindow", Vector3(1.8, 1.35, 0.1), BASE_CENTER + Vector3(-21.5 + i * 3.0, 3.2, 21.58), military_glass)
	_box(self, "MilitaryVehicleHangar", Vector3(10.0, 5.4, 8.0), BASE_CENTER + Vector3(13.0, 2.8, -24.0), sand)
	_box(self, "MilitaryHangarRoof", Vector3(10.8, 0.45, 8.8), BASE_CENTER + Vector3(13.0, 5.65, -23.0), military_steel)
	_box(self, "MilitaryHangarDoor", Vector3(0.12, 4.2, 6.8), BASE_CENTER + Vector3(7.92, 2.5, -24.0), military_steel)
	for x in [-8.0, 8.0]:
		_box(self, "MilitaryGateInspectionBooth", Vector3(3.0, 3.2, 3.0), BASE_CENTER + Vector3(x, 1.7, -20.0), khaki)
		_box(self, "MilitaryGateBoothWindow", Vector3(2.3, 1.2, 0.08), BASE_CENTER + Vector3(x, 2.0, -18.43), military_glass)
	for side in [-1.0, 1.0]:
		for z in [-18.0, -6.0, 6.0, 18.0]:
			_box(self, "MilitaryPerimeterWallPier", Vector3(0.95, 1.65, 1.0), BASE_CENTER + Vector3(side * 26.0, 0.85, z), sand)
	for i in range(4):
		_box(self, "MilitaryServiceYardMarking", Vector3(5.2, 0.025, 0.12), BASE_CENTER + Vector3(12.0, 0.29, -12.0 + i * 2.0), white)
	# Command building is placed on the forward campus edge so its entrance,
	# windows and identification are visible from the parade-ground camera.
	_add_pixel_sign(self, "MilitaryCommandIdentity", "MILITARY COMMAND", BASE_CENTER + Vector3(-17.0, 4.15, 21.62), 0.0, 0.12, Color("#354534"), Color("#F5F0DC"))
	_add_pixel_sign(self, "MilitaryCommandIdentityRear", "MILITARY COMMAND", BASE_CENTER + Vector3(-17.0, 4.15, 14.38), PI, 0.12, Color("#354534"), Color("#F5F0DC"))


	_add_pixel_sign(self, "MilitaryCommandIdentityLeft", "COMMAND", BASE_CENTER + Vector3(-23.72, 4.15, 18.0), -PI * 0.5, 0.12, Color("#354534"), Color("#F5F0DC"))
	_add_pixel_sign(self, "MilitaryCommandIdentityRight", "COMMAND", BASE_CENTER + Vector3(-10.28, 4.15, 18.0), PI * 0.5, 0.12, Color("#354534"), Color("#F5F0DC"))
	# Flagpole hardware: halyard, cleat and reinforced cloth attachment edge.
	_cylinder(self, "FlagpoleHalyard", 0.035, 14.0, BASE_CENTER + Vector3(0.28, 9.0, 0.0), military_steel, 6)
	_box(self, "FlagpoleHalyardCleat", Vector3(0.12, 0.48, 0.12), BASE_CENTER + Vector3(0.26, 2.0, 0.0), brass)

func _make_flag_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 20
	var cols := 32
	for y in range(rows + 1):
		for x in range(cols + 1):
			var u := float(x) / float(cols)
			var v := float(y) / float(rows)
			st.set_uv(Vector2(u, v))
			# Dense, evenly spaced cloth grid gives the wind shader enough vertices
			# for smooth folds without a high draw-call or texture-memory cost.
			st.add_vertex(Vector3(u * 5.0, -v * 2.8, 0.0))
	for y in range(rows):
		for x in range(cols):
			var a := y * (cols + 1) + x
			var b := a + cols + 1
			st.add_index(a); st.add_index(a + 1); st.add_index(b)
			st.add_index(a + 1); st.add_index(b + 1); st.add_index(b)
	st.generate_normals()
	return st.commit()

func _make_flag_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
uniform vec4 flag_tint : source_color = vec4(0.09, 0.29, 0.47, 1.0);
uniform float wind_speed = 1.0;
uniform float wind_strength = 1.0;
void vertex() {
	float x = UV.x;
	float y = UV.y;
	float phase = TIME * wind_speed;
	float envelope = x * x;
	float broad_fold = sin(x * 5.8 - phase * 1.1 + y * 1.3) + 0.18 * sin(x * 2.7 + phase * 0.4);
	float fine_fold = sin(x * 12.0 - phase * 1.8 + y * 2.4);
	float gust = 0.78 + 0.22 * sin(phase * 0.31 + 0.7);
	VERTEX.z += (broad_fold * 0.58 + fine_fold * 0.12) * envelope * gust * wind_strength;
	VERTEX.y += (sin(x * 5.4 - phase * 1.2 + y * 0.8) * 0.16
		+ cos(x * 12.0 - phase * 1.8) * 0.025) * envelope * wind_strength;
}
void fragment() {
	float weave_a = sin(UV.x * 620.0) * sin(UV.y * 420.0);
	float weave_b = sin(UV.x * 310.0 + UV.y * 9.0);
	float fabric = 0.975 + weave_a * 0.008 + weave_b * 0.006;
	float edge_fade = smoothstep(0.0, 0.018, UV.x) * (1.0 - smoothstep(0.985, 1.0, UV.x));
	float hem = max(max(1.0 - smoothstep(0.0, 0.03, UV.x), smoothstep(0.97, 1.0, UV.x)),
		max(1.0 - smoothstep(0.0, 0.03, UV.y), smoothstep(0.97, 1.0, UV.y)));
	vec3 hem_color = vec3(0.72, 0.60, 0.34);
	ALBEDO = mix(flag_tint.rgb * fabric * (0.985 + 0.015 * edge_fade), hem_color, hem * 0.82);
	ROUGHNESS = 0.92;
	METALLIC = 0.0;
	SPECULAR = 0.18;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material

func _make_soldier(label: String, origin: Vector3, uniform: Material, cloth: Material, trim: Material, salute: bool) -> Node3D:
	var person := Node3D.new()
	person.name = label
	person.position = origin
	add_child(person)
	_cylinder(person, "Boots", 0.34, 0.18, Vector3(0, 0.1, 0), uniform, 8)
	_box(person, "LegLeft", Vector3(0.24, 0.9, 0.34), Vector3(-0.16, 0.62, 0), uniform)
	_box(person, "LegRight", Vector3(0.24, 0.9, 0.34), Vector3(0.16, 0.62, 0), uniform)
	_box(person, "Torso", Vector3(0.72, 0.95, 0.44), Vector3(0, 1.55, 0), cloth)
	_sphere(person, "Head", 0.32, Vector3(0, 2.28, 0), _mat(Color("#C99A78")))
	_cylinder(person, "Helmet", 0.37, 0.22, Vector3(0, 2.52, 0), uniform, 12)
	_box(person, "Belt", Vector3(0.75, 0.12, 0.47), Vector3(0, 1.35, 0), trim)
	var arm := _box(person, "SalutingArm", Vector3(0.19, 0.78, 0.2), Vector3(0.34, 1.82, 0), cloth)
	arm.rotation.z = -0.85 if salute else 0.0
	_box(person, "LeftArm", Vector3(0.19, 0.8, 0.2), Vector3(-0.38, 1.72, 0), cloth)
	_box(person, "RifleSilhouette", Vector3(0.12, 1.1, 0.12), Vector3(-0.48, 1.55, -0.22), uniform)
	return person

func _build_people() -> void:
	# Airport passengers and ground crew move along the terminal and apron.
	for i in range(10):
		var person := _make_walker("AirportPedestrian_%02d" % i, AIRPORT_CENTER + Vector3(-39.0 + fposmod(float(i) * 7.7, 36.0), 0.18, 23.0 + fposmod(float(i) * 3.9, 7.0)), i)
		_walkers.append(person)
	for i in range(8):
		var person := _make_walker("SpaceCenterVisitor_%02d" % i, SPACE_CENTER + Vector3(9.0 + fposmod(float(i) * 4.4, 16.0), 0.18, 22.0 + fposmod(float(i) * 2.7, 6.0)), i + 12)
		_walkers.append(person)
	for i in range(3):
		var person := _make_walker("NASAEngineer_%02d" % i, SPACE_CENTER + Vector3(10.0 + i * 2.2, 0.18, -1.0), i + 22)
		_walkers.append(person)
	# A compact six-person marching detail moves in formation across the parade square.
	var uniform := _mat(Color("#59664C"), 0.82)
	var khaki := _mat(Color("#C1B58F"), 0.88)
	var brass := _mat(Color("#C7A34B"), 0.36, 0.72)
	for i in range(3):
		var origin := BASE_CENTER + Vector3(-7.0 + float(i) * 7.0, 0.18, 14.0)
		var soldier := _make_soldier("MarchingSoldier_%02d" % i, origin, uniform, khaki, brass, false)
		_walkers.append({"node": soldier, "origin": origin, "phase": float(i) * 0.42, "radius": 3.2, "march": true})

func _make_walker(label: String, origin: Vector3, seed: int) -> Dictionary:
	var p := Node3D.new()
	p.name = label
	p.position = origin
	add_child(p)
	var palette := [_mat(Color("#365B75")), _mat(Color("#A85C36")), _mat(Color("#4D6752")), _mat(Color("#D2B47B"))]
	var shirt: Material = palette[seed % palette.size()]
	_box(p, "Body", Vector3(0.38, 0.68, 0.24), Vector3(0, 1.0, 0), shirt)
	_sphere(p, "Head", 0.19, Vector3(0, 1.53, 0), _mat(Color("#C99A78")))
	_box(p, "LegLeft", Vector3(0.14, 0.55, 0.17), Vector3(-0.11, 0.39, 0), _mat(Color("#313D48")))
	_box(p, "LegRight", Vector3(0.14, 0.55, 0.17), Vector3(0.11, 0.39, 0), _mat(Color("#313D48")))
	return {"node": p, "origin": origin, "phase": float(seed) * 0.63, "radius": 1.5 + float(seed % 3)}

func _animate_people(delta: float) -> void:
	for item in _walkers:
		var p: Node3D = item.node
		var phase := float(item.phase) + delta * (0.48 if str(p.name).begins_with("Airport") else 0.34)
		item.phase = phase
		var origin: Vector3 = item.origin
		var radius := float(item.radius)
		if bool(item.get("march", false)):
			p.position = origin + Vector3(sin(phase * 0.35) * 0.8, 0.0, sin(phase * 0.55) * radius)
			p.rotation.y = 0.12 * sin(phase * 0.35)
			var stride := sin(phase * 3.4) * 0.48
			var left_leg := p.get_node("LegLeft") as MeshInstance3D
			var right_leg := p.get_node("LegRight") as MeshInstance3D
			var right_arm := p.get_node("SalutingArm") as MeshInstance3D
			var left_arm := p.get_node("LeftArm") as MeshInstance3D
			left_leg.rotation.x = stride
			right_leg.rotation.x = -stride
			right_arm.rotation.z = sin(phase * 3.4) * 0.18
			left_arm.rotation.z = -sin(phase * 3.4) * 0.18
		else:
			p.position = origin + Vector3(sin(phase) * radius, 0.0, cos(phase * 0.73) * radius * 0.55)
			p.rotation.y = atan2(cos(phase * 0.73), cos(phase))

