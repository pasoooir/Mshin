extends Node3D
class_name AirportDistrict

## Compact coastal international airport replacing the prebuilt tower showcase.
## All visible assets are lightweight procedural 3D meshes for Godot 4.3 GL Compatibility.

const AIRPORT_CENTER := Vector3(-164.0, 0.0, 4.0)
const FOOTPRINT := Vector2(90.0, 124.0)
const RUNWAY_CENTER := Vector3(-190.0, 0.0, 4.0)
const TERMINAL_CENTER := Vector3(-137.0, 0.0, 4.0)

var _materials: Dictionary = {}

static func build(parent: Node3D) -> Node3D:
	var existing := parent.get_node_or_null("AirportDistrict") as Node3D
	if existing != null:
		return existing
	var airport := AirportDistrict.new()
	airport.name = "AirportDistrict"
	parent.add_child(airport)
	return airport

func _ready() -> void:
	_create_materials()
	_build_airfield()
	_build_runway_markings()
	_build_taxiways()
	_build_terminal()
	_build_control_tower()
	_build_aircraft()
	_build_apron_vehicles()
	_build_airfield_lighting()
	_build_perimeter()
	_build_shuttle_spaceport()

func _mat(key: String) -> Material:
	return _materials[key] as Material

func _create_materials() -> void:
	var colors := {
		"asphalt": Color("#343D43"), "concrete": Color("#858D91"),
		"apron": Color("#697579"), "line": Color("#F2F0DF"),
		"yellow": Color("#F3C64D"), "glass": Color("#65B9D2"),
		"wall": Color("#B9C6CC"), "roof": Color("#71838B"),
		"roof_glass": Color("#3E879F"), "trim": Color("#526A75"), "navy": Color("#244E70"),
		"dark": Color("#26333B"), "blue": Color("#2879A8"),
		"white": Color("#F4F4EF"), "red": Color("#C94D43"),
		"green": Color("#4D9A70"), "light": Color("#FFF2C4"),
		"metal": Color("#66737A"), "tarmac_edge": Color("#BAC2C1"),
		"space_navy": Color("#102B45"), "space_blue": Color("#1675B9"),
		"space_white": Color("#E8EEF2"), "space_silver": Color("#9BAAB5"),
		"space_orange": Color("#E97832"), "space_glass": Color("#42A6C8"),
		"space_gold": Color("#E4B85A"), "space_dark": Color("#17232E")
	}
	for key in colors:
		var material := StandardMaterial3D.new()
		material.albedo_color = colors[key]
		material.roughness = 0.82 if key not in ["glass", "metal"] else 0.38
		material.metallic = 0.24 if key == "metal" else 0.0
		if key == "glass":
			material.metallic = 0.18
			material.roughness = 0.22
		_materials[key] = material

func _box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, material: Material, rotation_y: float = 0.0) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = pos
	instance.rotation.y = rotation_y
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance

func _cylinder(parent: Node3D, node_name: String, radius: float, height: float, pos: Vector3, material: Material, radial: int = 12) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = radial
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance

func _build_airfield() -> void:
	_box(self, "AirportGroundApron", Vector3(88.0, 0.12, 122.0), AIRPORT_CENTER + Vector3(0.0, 0.025, 0.0), _mat("apron"))
	_box(self, "MainRunway", Vector3(20.0, 0.16, 120.0), RUNWAY_CENTER + Vector3(0.0, 0.11, 0.0), _mat("asphalt"))
	_box(self, "RunwayShoulderWest", Vector3(2.0, 0.17, 120.0), RUNWAY_CENTER + Vector3(-11.0, 0.105, 0.0), _mat("tarmac_edge"))
	_box(self, "RunwayShoulderEast", Vector3(2.0, 0.17, 120.0), RUNWAY_CENTER + Vector3(11.0, 0.105, 0.0), _mat("tarmac_edge"))
	_box(self, "TerminalApron", Vector3(38.0, 0.14, 76.0), Vector3(-160.0, 0.12, 4.0), _mat("concrete"))
	_box(self, "ServiceRoad", Vector3(8.0, 0.10, 112.0), Vector3(-122.0, 0.09, 4.0), _mat("asphalt"))

func _build_runway_markings() -> void:
	for end_sign in [-1.0, 1.0]:
		var end_z: float = RUNWAY_CENTER.z + float(end_sign) * 49.0
		for stripe in range(6):
			var x := RUNWAY_CENTER.x - 7.5 + float(stripe) * 3.0
			_box(self, "Threshold_%s_%02d" % [str(end_sign), stripe], Vector3(1.05, 0.025, 7.0), Vector3(x, 0.205, end_z), _mat("line"))
		_box(self, "RunwayNumberBar_%s" % str(end_sign), Vector3(8.0, 0.026, 0.42), Vector3(RUNWAY_CENTER.x, 0.207, end_z - end_sign * 8.0), _mat("line"))
	for dash in range(17):
		var z := RUNWAY_CENTER.z - 43.0 + float(dash) * 5.4
		_box(self, "RunwayCenterDash_%02d" % dash, Vector3(0.42, 0.027, 2.8), Vector3(RUNWAY_CENTER.x, 0.211, z), _mat("line"))
	for side in [-1.0, 1.0]:
		_box(self, "RunwayEdgeLine_%s" % str(side), Vector3(0.22, 0.03, 112.0), Vector3(RUNWAY_CENTER.x + side * 8.4, 0.212, 4.0), _mat("line"))

func _build_taxiways() -> void:
	# Two broad connectors join the runway to the terminal apron.
	for end_sign in [-1.0, 1.0]:
		var z: float = float(end_sign) * 31.0
		_box(self, "TaxiwayConnector_%s" % str(end_sign), Vector3(30.0, 0.13, 9.0), Vector3(-174.0, 0.17, z), _mat("asphalt"))
		_box(self, "TaxiwayCenter_%s" % str(end_sign), Vector3(27.0, 0.025, 0.22), Vector3(-174.0, 0.245, z), _mat("yellow"))
	for gate in range(3):
		var z := -22.0 + float(gate) * 22.0
		_box(self, "GateLead_%02d" % gate, Vector3(13.0, 0.025, 0.22), Vector3(-151.0, 0.245, z), _mat("yellow"))
		_box(self, "GateStopBar_%02d" % gate, Vector3(0.22, 0.026, 8.0), Vector3(-144.5, 0.246, z), _mat("line"))

func _build_terminal() -> void:
	# Long glazed concourse with a taller central check-in hall and two wings.
	_box(self, "TerminalMainVolume", Vector3(31.0, 7.2, 60.0), TERMINAL_CENTER + Vector3(0.0, 3.65, 0.0), _mat("wall"))
	_box(self, "TerminalRoof", Vector3(33.0, 0.9, 62.0), TERMINAL_CENTER + Vector3(0.0, 7.55, 0.0), _mat("roof"))
	_box(self, "TerminalGlassFacade", Vector3(0.34, 4.7, 54.0), Vector3(-153.35, 3.45, 4.0), _mat("glass"))
	_box(self, "TerminalUpperGlassBand", Vector3(0.36, 1.0, 56.0), Vector3(-153.4, 6.25, 4.0), _mat("glass"))
	_box(self, "TerminalCheckInHall", Vector3(25.0, 10.0, 25.0), Vector3(-131.0, 5.0, -13.0), _mat("wall"))
	_box(self, "CheckInHallRoof", Vector3(27.0, 0.8, 27.0), Vector3(-131.0, 10.4, -13.0), _mat("roof"))
	_box(self, "TerminalArrivalsWing", Vector3(23.0, 5.2, 21.0), Vector3(-131.0, 2.7, 35.0), _mat("wall"))
	_box(self, "ArrivalsWingRoof", Vector3(24.0, 0.65, 22.0), Vector3(-131.0, 5.6, 35.0), _mat("roof"))
	for panel in range(8):
		var z := -21.0 + float(panel) * 7.0
		_box(self, "ConcourseWindow_%02d" % panel, Vector3(0.12, 3.5, 4.8), Vector3(-153.12, 3.6, z), _mat("blue"))
	for gate in range(3):
		var z := -22.0 + float(gate) * 22.0
		_box(self, "GateJetBridge_%02d" % gate, Vector3(7.5, 1.6, 2.2), Vector3(-157.2, 4.0, z), _mat("wall"))
		_box(self, "JetBridgeWindow_%02d" % gate, Vector3(7.0, 0.55, 1.4), Vector3(-157.2, 4.15, z), _mat("glass"))
		_box(self, "GatePylon_%02d" % gate, Vector3(1.2, 3.8, 1.2), Vector3(-160.5, 1.9, z), _mat("metal"))
	# Airside canopy and curbside passenger entrance.
	_box(self, "PassengerDropoffCanopy", Vector3(18.0, 0.55, 7.0), Vector3(-128.0, 5.3, -13.0), _mat("roof"))
	for column in range(5):
		_box(self, "DropoffColumn_%02d" % column, Vector3(0.65, 5.0, 0.65), Vector3(-128.0, 2.5, -25.0 + float(column) * 6.0), _mat("metal"))
	_box(self, "AirportSignPanel", Vector3(0.28, 1.8, 11.0), Vector3(-119.5, 8.0, -13.0), _mat("blue"))
	_build_terminal_roof_details()
	_build_terminal_frontage()
	_build_landside_curb_and_parking()
	_build_terminal_facade_detail()

func _build_terminal_roof_details() -> void:
	# Break up the oversized roof silhouette with visible glass skylights,
	# structural ribs and a contrasting perimeter fascia.
	for panel in range(5):
		var x := -149.0 + float(panel) * 6.2
		_box(self, "TerminalRoofSkylight_%02d" % panel, Vector3(2.5, 0.16, 46.0), Vector3(x, 8.08, 4.0), _mat("roof_glass"))
		_box(self, "TerminalRoofRib_%02d" % panel, Vector3(0.22, 0.20, 58.0), Vector3(x + 1.45, 8.12, 4.0), _mat("trim"))
	for side in [-1.0, 1.0]:
		_box(self, "TerminalRoofEdgeTrim_%s" % str(side), Vector3(0.55, 0.28, 61.0), Vector3(-137.0 + side * 16.3, 8.05, 4.0), _mat("trim"))
	_box(self, "TerminalRoofCentralCanopy", Vector3(20.0, 0.28, 4.2), Vector3(-137.0, 8.18, -13.0), _mat("navy"))
	_box(self, "TerminalRoofCanopyGlass", Vector3(18.5, 0.10, 2.8), Vector3(-137.0, 8.38, -13.0), _mat("roof_glass"))
	var sign := Label3D.new()
	sign.name = "AirportNameSign"
	sign.text = "MSHIN INTERNATIONAL"
	sign.font_size = 48
	sign.pixel_size = 0.012
	sign.modulate = Color("#F7FAFC")
	sign.outline_size = 8
	sign.outline_modulate = Color("#17394F")
	sign.position = Vector3(-118.1, 8.2, -13.0)
	sign.rotation.y = -PI * 0.5
	add_child(sign)


func _build_terminal_frontage() -> void:
	# A glazed landside elevation makes the terminal read as an airport,
	# rather than a plain rectangular building, from the gameplay camera.
	_box(self, "TerminalLandsideGlassBand", Vector3(0.22, 3.8, 18.0), Vector3(-118.36, 3.1, -13.0), _mat("glass"))
	_box(self, "TerminalLandsideCanopy", Vector3(5.8, 0.38, 21.0), Vector3(-116.0, 5.2, -13.0), _mat("navy"))
	for column in range(6):
		var z := -22.0 + float(column) * 3.6
		_box(self, "TerminalLandsideMullion_%02d" % column, Vector3(0.28, 4.1, 0.20), Vector3(-118.20, 3.1, z), _mat("trim"))
	for gate in range(3):
		var gate_label := Label3D.new()
		gate_label.name = "AirportGateLabel_%02d" % gate
		gate_label.text = "GATE %02d" % (gate + 1)
		gate_label.font_size = 28
		gate_label.pixel_size = 0.009
		gate_label.modulate = Color("#FFF4CF")
		gate_label.outline_size = 5
		gate_label.outline_modulate = Color("#17394F")
		gate_label.position = Vector3(-160.2, 5.2, -22.0 + float(gate) * 22.0)
		gate_label.rotation.y = PI * 0.5
		add_child(gate_label)


func _build_control_tower() -> void:
	var tower_x := -145.0
	var tower_z := 48.0
	_box(self, "AirTrafficControlShaft", Vector3(3.2, 12.0, 3.2), Vector3(tower_x, 6.0, tower_z), _mat("wall"))
	_box(self, "ControlTowerObservationCab", Vector3(6.6, 3.0, 6.6), Vector3(tower_x, 13.2, tower_z), _mat("glass"))
	_box(self, "ControlTowerRoof", Vector3(7.0, 0.55, 7.0), Vector3(tower_x, 15.0, tower_z), _mat("roof"))
	_box(self, "ControlTowerSolarCanopy", Vector3(7.6, 0.18, 7.6), Vector3(tower_x, 15.42, tower_z), _mat("blue"))
	_cylinder(self, "ControlTowerBeacon", 0.34, 0.8, Vector3(tower_x, 16.0, tower_z), _mat("red"), 10)
	for unit in range(4):
		var x := -144.0 + float(unit % 2) * 9.0
		var z := -5.0 + float(unit / 2) * 12.0
		_box(self, "TerminalRooftopHVAC_%02d" % unit, Vector3(3.2, 1.1, 2.8), Vector3(x, 8.55, z), _mat("metal"))

func _build_aircraft() -> void:
	_build_aircraft_model("PassengerJet_A", Vector3(-168.0, 0.95, -22.0), 0.0, 1.0)
	_build_aircraft_model("PassengerJet_B", Vector3(-168.0, 0.78, 20.0), 0.0, 0.78)

func _build_aircraft_model(node_name: String, origin: Vector3, heading: float, scale_factor: float) -> void:
	var plane := Node3D.new()
	plane.name = node_name
	plane.position = origin
	plane.rotation.y = heading
	plane.scale = Vector3.ONE * scale_factor
	add_child(plane)
	var fuselage := _cylinder(plane, "Fuselage", 0.68, 13.5, Vector3(0.0, 0.0, 0.0), _mat("white"), 16)
	fuselage.rotation.x = PI * 0.5
	_box(plane, "MainWing", Vector3(17.0, 0.28, 3.4), Vector3(0.0, -0.02, 0.4), _mat("white"))
	_box(plane, "FuselageNavyLivery", Vector3(0.30, 0.16, 10.8), Vector3(0.0, 0.55, -0.05), _mat("navy"))
	_box(plane, "WingTipAccent_Left", Vector3(0.18, 0.12, 2.4), Vector3(-8.2, 0.18, 0.4), _mat("red"))
	_box(plane, "WingTipAccent_Right", Vector3(0.18, 0.12, 2.4), Vector3(8.2, 0.18, 0.4), _mat("green"))
	_box(plane, "Tailplane", Vector3(6.0, 0.22, 1.8), Vector3(0.0, 0.25, 5.2), _mat("white"))
	_box(plane, "VerticalFin", Vector3(0.32, 2.0, 2.3), Vector3(0.0, 1.0, 5.3), _mat("white"))
	for side in [-1.0, 1.0]:
		var engine := _cylinder(plane, "Engine_%s" % str(side), 0.52, 2.4, Vector3(side * 4.2, -0.55, 0.5), _mat("metal"), 12)
		engine.rotation.x = PI * 0.5
		_box(plane, "EnginePylon_%s" % str(side), Vector3(0.28, 0.75, 1.2), Vector3(side * 4.2, -0.35, 0.5), _mat("metal"))
	_box(plane, "CockpitGlass", Vector3(0.82, 0.38, 1.35), Vector3(0.0, 0.2, -6.25), _mat("blue"))
	for gear_side in [-1.0, 1.0]:
		var main_wheel := _cylinder(plane, "MainLandingGear_%s" % str(gear_side), 0.24, 0.16, Vector3(gear_side * 0.92, -0.52, 2.8), _mat("dark"), 10)
		main_wheel.rotation.z = PI * 0.5
	var nose_wheel := _cylinder(plane, "NoseLandingGear", 0.20, 0.14, Vector3(0.0, -0.52, -5.2), _mat("dark"), 10)
	nose_wheel.rotation.z = PI * 0.5
	for window in range(10):
		for side in [-1.0, 1.0]:
			var cabin_window := _cylinder(plane, "CabinWindow_%d_%s" % [window, str(side)], 0.075, 0.045, Vector3(side * 0.66, 0.2, -4.4 + float(window) * 0.85), _mat("blue"), 8)
			cabin_window.rotation.z = PI * 0.5

func _build_apron_vehicles() -> void:
	# Apron stand markings and numbered parking stops clarify the gate layout.
	for stand in range(3):
		var z := -22.0 + float(stand) * 22.0
		_box(self, "AircraftStandCenterline_%02d" % stand, Vector3(0.18, 0.025, 14.0), Vector3(-169.0, 0.255, z), _mat("yellow"))
		_box(self, "AircraftStandStop_%02d" % stand, Vector3(7.5, 0.025, 0.18), Vector3(-169.0, 0.255, z - 7.0), _mat("line"))
	for vehicle_index in range(5):
		var z := -31.0 + float(vehicle_index) * 15.0
		var vehicle_x := -148.0 if vehicle_index % 2 == 0 else -143.0
		_box(self, "ApronServiceVan_%02d" % vehicle_index, Vector3(2.0, 1.25, 4.2), Vector3(vehicle_x, 0.9, z), _mat("white"))
		_box(self, "ApronVanWindow_%02d" % vehicle_index, Vector3(2.04, 0.48, 1.55), Vector3(vehicle_x, 1.35, z - 0.65), _mat("blue"))
	for baggage in range(3):
		_box(self, "BaggageCart_%02d" % baggage, Vector3(1.5, 0.75, 2.4), Vector3(-182.0, 0.62, -18.0 + float(baggage) * 7.0), _mat("yellow"))
	for bus_index in range(2):
		_box(self, "AirportShuttle_%02d" % bus_index, Vector3(2.2, 1.8, 6.5), Vector3(-119.0, 1.0, 23.0 + float(bus_index) * 9.0), _mat("yellow"))
		_box(self, "ShuttleWindows_%02d" % bus_index, Vector3(2.24, 0.72, 5.6), Vector3(-119.0, 1.45, 23.0 + float(bus_index) * 9.0), _mat("blue"))

func _build_airfield_lighting() -> void:
	for side in [-1.0, 1.0]:
		for index in range(16):
			var z := -55.0 + float(index) * 7.3
			_cylinder(self, "RunwayEdgeLight_%s_%02d" % [str(side), index], 0.13, 0.32, Vector3(RUNWAY_CENTER.x + side * 9.5, 0.34, z), _mat("light"), 8)
	for gate in range(3):
		_cylinder(self, "ApronGateBeacon_%02d" % gate, 0.18, 0.7, Vector3(-170.0, 0.55, -22.0 + float(gate) * 22.0), _mat("yellow"), 8)

func _build_perimeter() -> void:
	var edge := _mat("line")
	for side in [-1.0, 1.0]:
		_box(self, "AirportPerimeterEdge_%s" % str(side), Vector3(0.28, 0.08, 120.0), Vector3(AIRPORT_CENTER.x + side * 43.0, 0.12, AIRPORT_CENTER.z), edge)
	for end_sign in [-1.0, 1.0]:
		_box(self, "AirportPerimeterEnd_%s" % str(end_sign), Vector3(86.0, 0.08, 0.28), Vector3(AIRPORT_CENTER.x, 0.12, AIRPORT_CENTER.z + end_sign * 60.0), edge)


func _build_landside_curb_and_parking() -> void:
	# A legible passenger forecourt with drop-off lanes and marked parking bays.
	_box(self, "AirportForecourtPaving", Vector3(19.0, 0.12, 48.0), Vector3(-107.0, 0.10, 4.0), _mat("concrete"))
	_box(self, "ForecourtDriveLane", Vector3(6.0, 0.14, 48.0), Vector3(-117.0, 0.16, 4.0), _mat("asphalt"))
	_box(self, "ForecourtCurb", Vector3(0.42, 0.32, 48.0), Vector3(-113.6, 0.22, 4.0), _mat("line"))
	for bay in range(8):
		var z := -17.5 + float(bay) * 5.0
		_box(self, "ParkingBayDivider_%02d" % bay, Vector3(0.12, 0.025, 4.2), Vector3(-101.0, 0.19, z), _mat("line"))
	for row in [-1.0, 1.0]:
		_box(self, "ParkingRowEdge_%s" % str(row), Vector3(0.16, 0.025, 43.0), Vector3(-96.8, 0.19, 4.0 + row * 22.0), _mat("line"))
	for island in range(4):
		var z := -18.0 + float(island) * 14.0
		_box(self, "ForecourtPlanter_%02d" % island, Vector3(2.2, 0.38, 3.2), Vector3(-94.0, 0.28, z), _mat("green"))
		_cylinder(self, "ForecourtTreeTrunk_%02d" % island, 0.22, 2.2, Vector3(-94.0, 1.45, z), _mat("trim"), 8)
		var crown := MeshInstance3D.new()
		crown.name = "ForecourtTreeCrown_%02d" % island
		var crown_mesh := SphereMesh.new()
		crown_mesh.radius = 1.15
		crown_mesh.height = 2.3
		crown.mesh = crown_mesh
		crown.position = Vector3(-94.0, 2.8, z)
		crown.material_override = _mat("green")
		crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(crown)
	_box(self, "AirportForecourtWayfinding", Vector3(0.35, 3.2, 1.0), Vector3(-116.0, 1.8, -24.0), _mat("navy"))
	_box(self, "AirportForecourtSignFace", Vector3(0.12, 1.1, 2.8), Vector3(-115.78, 2.6, -24.0), _mat("yellow"))


func _build_terminal_facade_detail() -> void:
	# Repeated structural bays, deep glazing and a strong entrance frame
	# make the terminal readable at the normal isometric gameplay distance.
	for bay in range(10):
		var z := -22.0 + float(bay) * 5.0
		_box(self, "TerminalFacadeMullion_%02d" % bay, Vector3(0.20, 4.8, 0.24), Vector3(-153.0, 3.5, z), _mat("trim"))
		_box(self, "TerminalFacadeWindow_%02d" % bay, Vector3(0.10, 3.6, 4.3), Vector3(-152.82, 3.6, z + 2.35), _mat("blue"))
	_box(self, "TerminalEntrancePortalTop", Vector3(0.7, 0.55, 15.0), Vector3(-118.0, 5.5, -13.0), _mat("yellow"))
	for side in [-1.0, 1.0]:
		_box(self, "TerminalEntrancePortalPost_%s" % str(side), Vector3(0.7, 5.0, 0.7), Vector3(-118.0, 2.8, -13.0 + side * 7.5), _mat("navy"))
	for level in range(3):
		_box(self, "CheckInHallHorizontalBand_%02d" % level, Vector3(0.18, 0.22, 23.0), Vector3(-118.25, 2.0 + float(level) * 2.8, -13.0), _mat("trim"))


# Commercial spaceflight campus: a fictional NASA-program contractor facility.
# It is visually adjacent to the airport but uses original, non-official branding.
func _build_shuttle_spaceport() -> void:
	var campus := Node3D.new()
	campus.name = "ShuttleSpaceport"
	add_child(campus)
	_box(campus, "SpaceportApron", Vector3(82.0, 0.18, 96.0), Vector3(-48.0, 0.08, 4.0), _mat("space_navy"))
	_box(campus, "SpaceportPerimeterWest", Vector3(0.42, 0.24, 96.0), Vector3(-89.0, 0.18, 4.0), _mat("space_silver"))
	_box(campus, "SpaceportPerimeterEast", Vector3(0.42, 0.24, 96.0), Vector3(-7.0, 0.18, 4.0), _mat("space_silver"))
	_box(campus, "SpaceportAccessRoad", Vector3(8.0, 0.12, 26.0), Vector3(-94.0, 0.13, 4.0), _mat("asphalt"))
	_box(campus, "SpaceportRoadCenterline", Vector3(0.22, 0.025, 24.0), Vector3(-94.0, 0.205, 4.0), _mat("yellow"))
	_box(campus, "SpaceportApronCenterStripe", Vector3(0.24, 0.03, 68.0), Vector3(-48.0, 0.205, 4.0), _mat("space_gold"))
	_box(campus, "SpaceportApronLaunchAxis", Vector3(54.0, 0.03, 0.24), Vector3(-48.0, 0.21, 25.0), _mat("space_gold"))
	_build_vehicle_assembly_building(campus)
	_build_mission_control(campus)
	_build_shuttle_launch_pad(campus)
	_build_spaceport_ground_equipment(campus)
	_build_spaceport_lighting(campus)


func _build_vehicle_assembly_building(parent: Node3D) -> void:
	# High-bay assembly hall with a monumental portal, glazed office wing and ribs.
	_box(parent, "VehicleAssemblyHall", Vector3(24.0, 24.0, 31.0), Vector3(-63.0, 12.2, -20.0), _mat("space_silver"))
	_box(parent, "AssemblyHallDarkFacade", Vector3(24.3, 18.5, 0.42), Vector3(-63.0, 11.8, -4.25), _mat("space_navy"))
	_box(parent, "AssemblyHallRoof", Vector3(25.0, 1.0, 32.0), Vector3(-63.0, 24.9, -20.0), _mat("space_dark"))
	_box(parent, "AssemblyHallFrontPortal", Vector3(16.0, 19.0, 0.7), Vector3(-63.0, 10.0, -3.85), _mat("space_blue"))
	_box(parent, "AssemblyHallDoor", Vector3(13.5, 16.5, 0.35), Vector3(-63.0, 8.7, -3.45), _mat("space_dark"))
	_box(parent, "AssemblyHallPortalHeader", Vector3(18.0, 1.1, 0.9), Vector3(-63.0, 20.0, -3.8), _mat("space_gold"))
	_box(parent, "AssemblyHallBasePlinth", Vector3(25.0, 0.8, 32.0), Vector3(-63.0, 0.55, -20.0), _mat("space_dark"))
	for rib in range(7):
		var x := -74.0 + float(rib) * 3.65
		_box(parent, "AssemblyHallFacadeRib_%02d" % rib, Vector3(0.34, 22.0, 0.72), Vector3(x, 12.2, -3.85), _mat("space_silver"))
	for panel in range(5):
		var x := -72.0 + float(panel) * 4.5
		_box(parent, "AssemblyHallRoofLight_%02d" % panel, Vector3(2.1, 0.18, 27.0), Vector3(x, 25.55, -20.0), _mat("space_glass"))
	for floor in range(4):
		_box(parent, "AssemblyHallSideCladding_%02d" % floor, Vector3(0.22, 3.2, 28.0), Vector3(-50.85, 3.0 + float(floor) * 5.6, -20.0), _mat("space_blue"))
	for bay in range(3):
		_box(parent, "AssemblyHallServiceWindow_%02d" % bay, Vector3(0.16, 2.4, 6.0), Vector3(-50.65, 5.0 + float(bay) * 5.0, -20.0), _mat("space_glass"))
	_box(parent, "AssemblyHallOfficeWing", Vector3(22.0, 8.0, 12.0), Vector3(-43.0, 4.2, -10.0), _mat("space_blue"))
	_box(parent, "AssemblyOfficeGlazing", Vector3(0.2, 5.4, 10.0), Vector3(-31.85, 4.5, -10.0), _mat("space_glass"))
	for floor in range(3):
		_box(parent, "AssemblyOfficeFloorBand_%02d" % floor, Vector3(0.25, 0.18, 10.0), Vector3(-31.7, 2.0 + float(floor) * 2.1, -10.0), _mat("space_silver"))
	_add_spaceport_sign(parent, "AssemblyHallSign", "ORBITAL VEHICLE ASSEMBLY", Vector3(-62.0, 21.8, -3.2), 28)


func _build_mission_control(parent: Node3D) -> void:
	_box(parent, "MissionControlBuilding", Vector3(24.0, 8.0, 18.0), Vector3(-27.0, 4.1, -25.0), _mat("space_dark"))
	_box(parent, "MissionControlGlassFront", Vector3(0.24, 4.8, 16.0), Vector3(-14.85, 4.5, -25.0), _mat("space_glass"))
	_box(parent, "MissionControlRoof", Vector3(25.0, 0.8, 19.0), Vector3(-27.0, 8.5, -25.0), _mat("space_silver"))
	for bay in range(6):
		var z := -32.0 + float(bay) * 2.8
		_box(parent, "MissionControlWindowFrame_%02d" % bay, Vector3(0.30, 5.0, 0.18), Vector3(-14.65, 4.5, z), _mat("space_white"))
	_add_spaceport_sign(parent, "MissionControlSign", "MISSION CONTROL", Vector3(-14.4, 7.0, -25.0), 26)
	_box(parent, "MissionControlAntennaMast", Vector3(0.45, 7.0, 0.45), Vector3(-26.0, 12.0, -25.0), _mat("space_silver"))
	for dish in range(2):
		var dish_mesh := MeshInstance3D.new()
		dish_mesh.name = "MissionControlDish_%02d" % dish
		var sphere := SphereMesh.new()
		sphere.radius = 1.1
		sphere.height = 0.5
		dish_mesh.mesh = sphere
		dish_mesh.position = Vector3(-26.0 + float(dish) * 5.0, 15.0, -25.0)
		dish_mesh.material_override = _mat("space_white")
		dish_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(dish_mesh)


func _build_shuttle_launch_pad(parent: Node3D) -> void:
	var pad_center := Vector3(-25.0, 0.0, 27.0)
	_box(parent, "ShuttleLaunchPadFoundation", Vector3(30.0, 0.75, 30.0), pad_center + Vector3(0.0, 0.38, 0.0), _mat("space_silver"))
	_box(parent, "LaunchPadDeck", Vector3(26.0, 0.28, 26.0), pad_center + Vector3(0.0, 0.90, 0.0), _mat("space_dark"))
	_box(parent, "LaunchPadPerimeterStripe", Vector3(28.0, 0.12, 0.65), pad_center + Vector3(0.0, 0.98, -14.1), _mat("space_orange"))
	_box(parent, "LaunchPadBlastDeflector", Vector3(13.0, 0.65, 5.0), pad_center + Vector3(0.0, 1.12, 13.0), _mat("space_blue"))
	for side in [-1.0, 1.0]:
		_box(parent, "LaunchPadServiceTrench_%s" % str(side), Vector3(2.0, 0.8, 22.0), pad_center + Vector3(side * 10.0, 1.0, 0.0), _mat("space_blue"))
	_build_shuttle_stack(parent, pad_center + Vector3(0.0, 1.0, 0.0))
	# Four lightning towers and cross-braced service gantry.
	for side in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			var x: float = pad_center.x + float(side) * 13.0
			var z: float = pad_center.z + float(end) * 13.0
			_cylinder(parent, "LaunchPadLightningTower_%s_%s" % [str(side), str(end)], 0.22, 22.0, Vector3(x, 11.0, z), _mat("space_silver"), 8)
			_cylinder(parent, "LaunchPadBeacon_%s_%s" % [str(side), str(end)], 0.32, 0.65, Vector3(x, 22.3, z), _mat("space_orange"), 8)
	_box(parent, "LaunchPadServiceBridge", Vector3(9.0, 0.55, 1.2), pad_center + Vector3(-8.0, 10.0, 0.0), _mat("space_blue"))
	_box(parent, "LaunchPadServiceBridgeUpper", Vector3(8.0, 0.42, 1.0), pad_center + Vector3(-8.0, 15.0, 0.0), _mat("space_blue"))
	_add_spaceport_sign(parent, "LaunchPadIdentifier", "LAUNCH COMPLEX 01", Vector3(-26.0, 2.2, 39.0), 22)


func _build_shuttle_stack(parent: Node3D, origin: Vector3) -> void:
	var stack := Node3D.new()
	stack.name = "ReusableOrbiterStack"
	stack.position = origin
	parent.add_child(stack)
	# External tank and twin solid boosters create a recognizable shuttle stack silhouette.
	_cylinder(stack, "ExternalPropellantTank", 1.45, 18.5, Vector3(0.0, 10.4, 0.0), _mat("space_orange"), 20)
	_cylinder(stack, "TankNoseCap", 0.10, 2.2, Vector3(0.0, 20.75, 0.0), _mat("space_orange"), 16)
	_cylinder(stack, "TankAftSkirt", 1.52, 1.0, Vector3(0.0, 1.2, 0.0), _mat("space_dark"), 16)
	for side_index in range(2):
		var side: float = -1.0 if side_index == 0 else 1.0
		var booster_suffix := "Left" if side_index == 0 else "Right"
		_cylinder(stack, "SolidRocketBooster_%s" % booster_suffix, 0.88, 20.0, Vector3(side * 2.45, 10.0, 0.0), _mat("space_white"), 16)
		_cylinder(stack, "BoosterNose_%s" % booster_suffix, 0.10, 1.8, Vector3(side * 2.45, 20.9, 0.0), _mat("space_white"), 14)
		_cylinder(stack, "BoosterNozzle_%s" % booster_suffix, 0.58, 1.4, Vector3(side * 2.45, 0.45, 0.0), _mat("space_dark"), 14)
		_cylinder(stack, "BoosterBand_%s" % booster_suffix, 0.90, 0.38, Vector3(side * 2.45, 15.2, 0.0), _mat("space_blue"), 16)
	# Orbiter mounted alongside the tank, nose pointing toward the front of the pad.
	var orbiter := Node3D.new()
	orbiter.name = "ReusableOrbiter"
	orbiter.position = Vector3(1.15, 11.2, -0.15)
	stack.add_child(orbiter)
	_box(orbiter, "OrbiterFuselage", Vector3(1.9, 10.8, 1.7), Vector3(0.0, 0.0, 0.0), _mat("space_white"))
	_cylinder(orbiter, "OrbiterNoseCone", 0.82, 1.7, Vector3(0.0, 5.9, 0.0), _mat("space_white"), 12)
	_box(orbiter, "OrbiterDeltaWing", Vector3(12.2, 0.32, 4.8), Vector3(0.0, -0.55, 1.0), _mat("space_white"))
	_box(orbiter, "OrbiterBlackThermalBelly", Vector3(8.8, 0.16, 2.7), Vector3(0.0, -0.76, 0.55), _mat("space_dark"))
	_box(orbiter, "OrbiterCockpit", Vector3(1.5, 1.0, 1.25), Vector3(0.0, 4.3, -0.18), _mat("space_glass"))
	_box(orbiter, "OrbiterTailFin", Vector3(0.3, 2.6, 2.2), Vector3(0.0, -3.6, 1.4), _mat("space_white"))
	_box(orbiter, "OrbiterNoseMarking", Vector3(0.24, 3.0, 0.10), Vector3(0.0, 1.2, -0.88), _mat("space_blue"))
	for engine in range(3):
		_cylinder(orbiter, "OrbiterMainEngine_%02d" % engine, 0.38, 0.95, Vector3(-0.58 + float(engine) * 0.58, -5.15, 0.0), _mat("space_dark"), 14)
		_cylinder(orbiter, "OrbiterEngineBell_%02d" % engine, 0.30, 0.55, Vector3(-0.58 + float(engine) * 0.58, -5.85, 0.0), _mat("space_silver"), 14)


func _build_spaceport_ground_equipment(parent: Node3D) -> void:
	for vehicle in range(2):
		var z := 12.0 + float(vehicle) * 9.0
		_box(parent, "ShuttleTransporter_%02d" % vehicle, Vector3(4.0, 1.1, 7.0), Vector3(-48.0 + float(vehicle) * 8.0, 0.75, z), _mat("space_blue"))
		_box(parent, "TransporterCab_%02d" % vehicle, Vector3(3.2, 1.3, 2.0), Vector3(-48.0 + float(vehicle) * 8.0, 1.55, z - 2.2), _mat("space_glass"))
	for tank in range(3):
		_cylinder(parent, "CryogenicStorageTank_%02d" % tank, 1.6, 8.0, Vector3(-16.0, 4.0, 3.0 + float(tank) * 8.0), _mat("space_white"), 16)
		_cylinder(parent, "CryogenicTankCap_%02d" % tank, 1.62, 0.45, Vector3(-16.0, 8.2, 3.0 + float(tank) * 8.0), _mat("space_blue"), 16)
	for marker in range(8):
		var x := -79.0 + float(marker) * 8.5
		_cylinder(parent, "ApronEdgeBeacon_%02d" % marker, 0.16, 0.65, Vector3(x, 0.55, 47.0), _mat("space_orange"), 8)
	_box(parent, "NASAProgramPartnerPlaque", Vector3(0.25, 2.0, 12.0), Vector3(-30.0, 5.0, -14.0), _mat("space_blue"))
	_add_spaceport_sign(parent, "NASAProgramContractSign", "NASA COMMERCIAL PROGRAM CONTRACTOR", Vector3(-30.0, 3.8, -14.0), 15)
	_add_spaceport_sign(parent, "SpaceportIdentitySign", "ORBITAL FRONTIER SYSTEMS", Vector3(-30.0, 7.0, -14.0), 24)


func _build_spaceport_lighting(parent: Node3D) -> void:
	for index in range(10):
		var x := -80.0 + float(index) * 7.0
		_cylinder(parent, "SpaceportApronLight_%02d" % index, 0.12, 5.5, Vector3(x, 2.8, 48.0), _mat("space_white"), 8)
		_cylinder(parent, "SpaceportApronLamp_%02d" % index, 0.28, 0.35, Vector3(x, 5.7, 48.0), _mat("space_gold"), 8)


func _add_spaceport_sign(parent: Node3D, node_name: String, caption: String, position_3d: Vector3, font_size_value: int) -> void:
	var label := Label3D.new()
	label.name = node_name
	label.text = caption
	label.font_size = font_size_value
	label.pixel_size = 0.012
	label.modulate = Color("#F3F8FC")
	label.outline_size = 7
	label.outline_modulate = Color("#0B2034")
	label.position = position_3d
	label.rotation.y = -PI * 0.5
	parent.add_child(label)
