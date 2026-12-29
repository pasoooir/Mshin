extends Node3D
class_name HighwayLandmarkDistrict

## Compact, fully procedural transport, spaceflight and ceremonial campuses.
## All geometry is generated from native Godot meshes; no external tower asset.
const DISTRICT_CENTER := Vector3(-164.0, 0.0, 4.0)
const AIRPORT_CENTER := Vector3(-198.0, 0.0, -30.0)
const SPACE_CENTER := Vector3(-150.0, 0.0, 42.0)
const BASE_CENTER := Vector3(-150.0, 0.0, -68.0)

var _aircraft: Array[Dictionary] = []
var _walkers: Array[Dictionary] = []
var _flag_mesh: MeshInstance3D
var _flag_phase := 0.0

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

func _process(delta: float) -> void:
	_flag_phase += delta * 2.1
	_animate_aircraft(delta)
	_animate_people(delta)
	_animate_flag()

func _mat(color: Color, roughness: float = 0.8, metallic: float = 0.0, emission: Color = Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 0.65
	return m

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
	_ground("AirportApron", AIRPORT_CENTER + Vector3(0, 0, 0), Vector2(106, 68), Color("#89928B"))
	_box(self, "PassengerRunway", Vector3(100, 0.12, 13), AIRPORT_CENTER + Vector3(0, 0.19, -20), asphalt)
	_box(self, "RunwayCenterline", Vector3(92, 0.018, 0.22), AIRPORT_CENTER + Vector3(0, 0.26, -20), white)
	for end_x in [-47.0, 47.0]:
		_box(self, "RunwayThreshold", Vector3(1.6, 0.025, 9.5), AIRPORT_CENTER + Vector3(end_x, 0.27, -20), white)
		for stripe in range(6):
			_box(self, "ThresholdStripe", Vector3(0.65, 0.028, 0.8), AIRPORT_CENTER + Vector3(end_x * 0.92, 0.28, -24.2 + stripe * 1.65), white)
	_box(self, "Taxiway", Vector3(70, 0.10, 7), AIRPORT_CENTER + Vector3(4, 0.18, 1), asphalt)
	_box(self, "Apron", Vector3(46, 0.10, 22), AIRPORT_CENTER + Vector3(-20, 0.18, 15), concrete)
	for i in range(7):
		_box(self, "ApronStandLine", Vector3(0.14, 0.025, 8), AIRPORT_CENTER + Vector3(-39 + i * 6.1, 0.25, 16), yellow)
	_box(self, "TerminalMain", Vector3(39, 5.2, 8), AIRPORT_CENTER + Vector3(-23, 2.8, 29), terminal)
	_box(self, "TerminalGlassFront", Vector3(35, 3.2, 0.12), AIRPORT_CENTER + Vector3(-23, 3.0, 24.9), glass)
	_box(self, "TerminalRoofCanopy", Vector3(42, 0.45, 10), AIRPORT_CENTER + Vector3(-23, 5.55, 28), dark)
	for i in range(8):
		_box(self, "TerminalMullion", Vector3(0.12, 3.1, 0.18), AIRPORT_CENTER + Vector3(-39 + i * 4.55, 3.0, 24.75), white)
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
	# Passenger jets: landing rolls east, departing aircraft accelerates west.
	_make_airliner("LandingPassengerJet", AIRPORT_CENTER + Vector3(-47, 2.0, -20), 1.0, 0.0)
	_make_airliner("DepartingPassengerJet", AIRPORT_CENTER + Vector3(47, 2.0, -20), -1.0, 0.0)
	# Runway edge lights, taxiway lamps and service vehicles.
	for x in range(-48, 49, 8):
		for z in [-27.8, -12.2]:
			_sphere(self, "RunwayEdgeLight", 0.19, AIRPORT_CENTER + Vector3(x, 0.35, z), _mat(Color("#DDEEFF"), 0.2, 0.0, Color("#B8D9FF")))
	for i in range(4):
		_box(self, "AirportServiceVan", Vector3(2.2, 1.25, 1.15), AIRPORT_CENTER + Vector3(-35 + i * 7, 0.95, 10), white)
		_box(self, "VanWindow", Vector3(1.2, 0.55, 0.05), AIRPORT_CENTER + Vector3(-35 + i * 7, 1.2, 9.4), glass)

func _make_airliner(label: String, start: Vector3, direction: float, phase: float) -> void:
	var aircraft := Node3D.new()
	aircraft.name = label
	aircraft.position = start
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
	_box(aircraft, "EngineLeft", Vector3(1.6, 0.72, 1.05), Vector3(0.0, -0.55, -3.2), navy)
	_box(aircraft, "EngineRight", Vector3(1.6, 0.72, 1.05), Vector3(0.0, -0.55, 3.2), navy)
	for i in range(12):
		_sphere(aircraft, "PassengerWindow", 0.11, Vector3(-2.8 + i * 0.52, 0.31, -0.68), window, Vector3(1.0, 0.55, 0.5))
	_sphere(aircraft, "LandingGearNose", 0.22, Vector3(3.0, -0.85, 0), navy, Vector3(0.8, 1.2, 0.8))
	for side in [-1.0, 1.0]:
		_cylinder(aircraft, "MainLandingGear", 0.22, 0.22, Vector3(-0.2, -0.8, side * 3.4), navy, 10).rotation.x = PI * 0.5
	_aircraft.append({"node": aircraft, "direction": direction, "phase": phase, "speed": 0.0})

func _animate_aircraft(delta: float) -> void:
	for item in _aircraft:
		var plane: Node3D = item.node
		var phase := fposmod(float(item.phase) + delta * (0.055 if item.direction > 0 else 0.075), 1.0)
		item.phase = phase
		var x := lerpf(-47.0, 47.0, phase) if item.direction > 0 else lerpf(47.0, -47.0, phase)
		var altitude := 2.0
		if item.direction < 0:
			# Take-off rotation and climb as the departing aircraft crosses the far threshold.
			var climb := smoothstep(0.76, 0.99, phase)
			altitude += climb * 9.0
			plane.rotation.z = -climb * 0.10
		else:
			# A descending approach settles onto the runway, then rolls out.
			var flare := 1.0 - smoothstep(0.0, 0.28, phase)
			altitude += flare * 7.0
			plane.rotation.z = flare * 0.045
		plane.position = AIRPORT_CENTER + Vector3(x, altitude, -20)
		plane.rotation.y = 0.0 if item.direction > 0 else PI

func _build_space_center() -> void:
	var concrete := _mat(Color("#AEB5B5"), 0.88)
	var white := _mat(Color("#E5E8E5"), 0.62)
	var steel := _mat(Color("#59666D"), 0.42, 0.72)
	var glass := _mat(Color("#75AFC8"), 0.25, 0.2)
	var dark := _mat(Color("#28333C"), 0.78)
	var orange := _mat(Color("#D97835"), 0.62)
	_ground("NASAResearchCampus", SPACE_CENTER, Vector2(55, 58), Color("#A2A9A0"))
	_box(self, "NASAAssemblyBuilding", Vector3(19, 17, 16), SPACE_CENTER + Vector3(12, 8.5, -12), white)
	_box(self, "AssemblyBuildingRoof", Vector3(20, 0.8, 17), SPACE_CENTER + Vector3(12, 17.4, -12), steel)
	for i in range(5):
		_box(self, "AssemblyFacadeBay", Vector3(0.12, 15, 2.6), SPACE_CENTER + Vector3(2.35 + i * 4.7, 8.5, -20.1), glass)
	_box(self, "NASAHighBayDoor", Vector3(0.18, 13, 7), SPACE_CENTER + Vector3(2.3, 7.3, -12), dark)
	# Launch pad and flame trench.
	_cylinder(self, "LaunchPadFoundation", 10.5, 0.55, SPACE_CENTER + Vector3(-12, 0.3, 12), concrete, 32)
	_cylinder(self, "LaunchDeck", 7.5, 0.3, SPACE_CENTER + Vector3(-12, 0.72, 12), white, 32)
	_box(self, "FlameTrench", Vector3(4.0, 0.25, 19), SPACE_CENTER + Vector3(-12, 0.42, 23), dark)
	# Shuttle stack: external tank, orbiter fuselage, delta wings and boosters.
	var stack := Node3D.new()
	stack.name = "NASAReusableShuttleStack"
	stack.position = SPACE_CENTER + Vector3(-12, 11.0, 12)
	add_child(stack)
	_cylinder(stack, "ExternalFuelTank", 1.05, 16.0, Vector3(0, 0, 0), orange, 20)
	_cylinder(stack, "SolidRocketBoosterLeft", 0.56, 15.0, Vector3(-1.55, -0.3, 0), white, 16)
	_cylinder(stack, "SolidRocketBoosterRight", 0.56, 15.0, Vector3(1.55, -0.3, 0), white, 16)
	_box(stack, "OrbiterFuselage", Vector3(2.2, 11.0, 2.2), Vector3(0, 1.2, -1.3), white)
	_box(stack, "OrbiterDeltaWing", Vector3(6.2, 0.28, 4.0), Vector3(0, -2.0, -1.5), white, Vector3(0.12, 0, 0))
	_box(stack, "OrbiterTail", Vector3(0.3, 2.8, 1.6), Vector3(0, 6.5, -1.2), white)
	_box(stack, "ShuttleCockpit", Vector3(1.5, 1.5, 1.1), Vector3(0, 6.0, -2.0), glass)
	# Launch service gantry, arms, cross-bracing and lightning mast.
	_box(self, "LaunchTowerFrame", Vector3(1.0, 24, 1.0), SPACE_CENTER + Vector3(-3.0, 12.5, 12), steel)
	_box(self, "LaunchTowerRearLeg", Vector3(0.9, 24, 0.9), SPACE_CENTER + Vector3(-20.0, 12.5, 12), steel)
	for y in range(4, 24, 4):
		_box(self, "GantryPlatform", Vector3(18, 0.32, 1.2), SPACE_CENTER + Vector3(-11.5, float(y), 12), steel)
		_box(self, "GantryCrossBrace", Vector3(0.22, 5.0, 0.22), SPACE_CENTER + Vector3(-11.5, float(y) + 2.0, 12), orange, Vector3(0, 0, 0.65))
	_cylinder(self, "LightningMast", 0.08, 6.0, SPACE_CENTER + Vector3(-3, 27, 12), steel, 8)
	_box(self, "NASAVisitorCenter", Vector3(18, 4.2, 8), SPACE_CENTER + Vector3(15, 2.2, 19), white)
	_box(self, "VisitorCenterGlass", Vector3(16, 2.4, 0.1), SPACE_CENTER + Vector3(15, 2.4, 14.9), glass)
	# NASA insignia as simple blue disc and white orbit/star geometry.
	_cylinder(self, "NASAInsigniaDisc", 1.65, 0.14, SPACE_CENTER + Vector3(22.0, 10.5, -20.2), _mat(Color("#174B86")), 24).rotation.x = PI * 0.5
	_box(self, "NASAInsigniaOrbit", Vector3(0.1, 0.12, 2.6), SPACE_CENTER + Vector3(22.0, 10.5, -20.3), white, Vector3(0, 0, 0.6))

func _build_military_base() -> void:
	var sand := _mat(Color("#B7B09B"), 0.95)
	var concrete := _mat(Color("#777F7A"), 0.9)
	var olive := _mat(Color("#59664C"), 0.82)
	var khaki := _mat(Color("#C1B58F"), 0.88)
	var brass := _mat(Color("#C7A34B"), 0.36, 0.72)
	var red := _mat(Color("#174B78"), 0.78)
	var white := _mat(Color("#F1EDE0"), 0.78)
	_ground("MilitaryParadeGround", BASE_CENTER, Vector2(54, 46), Color("#A6A08E"))
	_box(self, "ParadeSquare", Vector3(30, 0.14, 28), BASE_CENTER + Vector3(0, 0.18, 0), concrete)
	_box(self, "MilitaryBarracks", Vector3(22, 4.8, 8), BASE_CENTER + Vector3(0, 2.5, -23), sand)
	_box(self, "BarracksRoof", Vector3(23, 0.6, 9), BASE_CENTER + Vector3(0, 5.2, -23), olive)
	_box(self, "BarracksEntrance", Vector3(3, 3.3, 0.18), BASE_CENTER + Vector3(0, 1.9, -18.85), khaki)
	# Flagpole, finial, halyard and a procedural waving cloth mesh.
	_cylinder(self, "NationalFlagPole", 0.22, 17.0, BASE_CENTER + Vector3(0, 8.7, 0), brass, 16)
	_sphere(self, "FlagpoleFinial", 0.35, BASE_CENTER + Vector3(0, 17.35, 0), brass)
	_flag_mesh = MeshInstance3D.new()
	_flag_mesh.name = "CeremonialFlagCloth"
	_flag_mesh.position = BASE_CENTER + Vector3(0.18, 15.8, 0)
	_flag_mesh.mesh = _make_flag_mesh()
	_flag_mesh.material_override = red
	add_child(_flag_mesh)
	# Three saluting soldiers face the flag at attention.
	for i in range(3):
		_make_soldier("SalutingSoldier_%d" % i, BASE_CENTER + Vector3(-4.2 + i * 4.2, 0.18, 8), olive, khaki, brass, true)
	# Guard posts, low perimeter wall and orderly lights.
	for side in [-1.0, 1.0]:
		_box(self, "MilitaryPerimeterWall", Vector3(0.7, 1.2, 40), BASE_CENTER + Vector3(side * 26, 0.65, 0), sand)
		for z in range(-16, 17, 8):
			_cylinder(self, "ParadeGroundLamp", 0.12, 3.5, BASE_CENTER + Vector3(side * 22, 1.9, float(z)), brass, 8)

func _make_flag_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 8
	var cols := 14
	for y in range(rows + 1):
		for x in range(cols + 1):
			var u := float(x) / float(cols)
			var v := float(y) / float(rows)
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(u * 5.0, -v * 2.8, 0.24 * sin(u * PI * 2.0 + _flag_phase) * u))
	for y in range(rows):
		for x in range(cols):
			var a := y * (cols + 1) + x
			var b := a + cols + 1
			st.add_index(a); st.add_index(a + 1); st.add_index(b)
			st.add_index(a + 1); st.add_index(b + 1); st.add_index(b)
	st.generate_normals()
	return st.commit()

func _animate_flag() -> void:
	if _flag_mesh == null:
		return
	_flag_mesh.mesh = _make_flag_mesh()

func _make_soldier(label: String, origin: Vector3, uniform: Material, cloth: Material, trim: Material, salute: bool) -> void:
	var person := Node3D.new()
	person.name = label
	person.position = origin
	add_child(person)
	_cylinder(person, "Boots", 0.34, 0.18, Vector3(0, 0.1, 0), uniform, 8)
	_box(person, "Legs", Vector3(0.58, 0.9, 0.38), Vector3(0, 0.62, 0), uniform)
	_box(person, "Torso", Vector3(0.72, 0.95, 0.44), Vector3(0, 1.55, 0), cloth)
	_sphere(person, "Head", 0.32, Vector3(0, 2.28, 0), _mat(Color("#C99A78")))
	_cylinder(person, "Helmet", 0.37, 0.22, Vector3(0, 2.52, 0), uniform, 12)
	_box(person, "Belt", Vector3(0.75, 0.12, 0.47), Vector3(0, 1.35, 0), trim)
	var arm := _box(person, "SalutingArm", Vector3(0.19, 0.78, 0.2), Vector3(0.34, 1.82, 0), cloth)
	arm.rotation.z = -0.85 if salute else 0.0
	_box(person, "LeftArm", Vector3(0.19, 0.8, 0.2), Vector3(-0.38, 1.72, 0), cloth)
	_box(person, "RifleSilhouette", Vector3(0.12, 1.1, 0.12), Vector3(-0.48, 1.55, -0.22), uniform)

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
		p.position = origin + Vector3(sin(phase) * radius, 0.0, cos(phase * 0.73) * radius * 0.55)
		p.rotation.y = atan2(cos(phase * 0.73), cos(phase))

