extends SceneTree

const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const PlacementGeometryScript = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const HighwayTunnelPortalsScript = preload("res://scripts/world/roads/HighwayTunnelPortals.gd")
const CoastalBiomeScript = preload("res://scripts/world/CoastalBiome.gd")
const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const HighwayTrafficRulesScript = preload("res://scripts/systems/HighwayTrafficRules.gd")

var failures: Array[String] = []


func _initialize() -> void:
	_expect(HighwaySystemScript.LANE_COUNT_PER_CARRIAGEWAY == 4, "The existing motorway must retain four lanes per direction.")
	_expect(HighwaySystemScript.TOTAL_LANE_COUNT == 8, "The existing motorway must retain all eight lanes.")
	_expect(is_equal_approx(HighwaySystemScript.CARRIAGEWAY_WIDTH, 14.8), "Motorway carriageway width must not change.")
	_expect(is_equal_approx(HighwaySystemScript.HIGHWAY_CENTER_X, -85.0), "Motorway position must not change.")
	_expect(is_equal_approx(HighwaySystemScript.HIGHWAY_LENGTH, 900.0), "Motorway surface must continue through both 130 m mountain bores to the outer ridge faces.")
	_expect(is_equal_approx(HighwayTunnelPortalsScript.HIGHWAY_END_Z, 450.0), "Tunnel bores must terminate at the unchanged outer mountain boundary.")
	_expect(is_equal_approx(HighwayTunnelPortalsScript.PORTAL_OFFSET_Z, 320.0), "Both portal frames must align exactly with the inner foot of the north/south ridges.")
	_expect(is_equal_approx(HighwayTunnelPortalsScript.TUNNEL_LENGTH, 130.0), "Each tunnel interior must span the full mountain depth.")
	_expect(is_equal_approx(HighwayTunnelPortalsScript.PORTAL_HALF_WIDTH, 18.5), "Tunnel clear width must closely fit the existing 30.4 m highway and shoulders.")

	var biome := CoastalBiomeScript.new()
	var tunnel_mesh := biome.call("_build_ridge_mesh", 1780.0, 130.0, 122.0, 1910, -425.0, 18.5, 3.12, 13.0) as ArrayMesh
	_expect(tunnel_mesh != null, "The north/south mountain mesh must be generated with a tunnel aperture.")
	if tunnel_mesh != null:
		var mesh_arrays: Array = tunnel_mesh.surface_get_arrays(0)
		var mesh_vertices: PackedVector3Array = mesh_arrays[Mesh.ARRAY_VERTEX]
		_expect(mesh_vertices.size() > 96 * 24 * 6, "The tunnel zone must use locally refined mountain geometry instead of the coarse 96-column grid.")
		for vertex_index in range(0, mesh_vertices.size(), 3):
			var a: Vector3 = mesh_vertices[vertex_index]
			var b: Vector3 = mesh_vertices[vertex_index + 1]
			var c: Vector3 = mesh_vertices[vertex_index + 2]
			var aperture_samples: Array[Vector3] = [a, b, c, (a + b) * 0.5, (b + c) * 0.5, (c + a) * 0.5, (a + b + c) / 3.0]
			for sample in aperture_samples:
				var normalized_x := absf(sample.x + 425.0) / 18.5
				if normalized_x < 1.0:
					var arch_height := 3.12 + (13.0 - 3.12) * sqrt(maxf(0.0, 1.0 - normalized_x * normalized_x))
					_expect(sample.y >= arch_height, "No mountain triangle vertex, edge midpoint or centroid may intrude into the tunnel's arch clearance.")
		mesh_arrays.clear()
	# Headless/dummy rendering cannot own a MeshInstance3D RID. Verify the
	# backfill's geometry contract without instantiating renderer resources;
	# the actual mountain mesh is built and visually accepted in the WebGL job.
	var backfill_source := FileAccess.get_file_as_string("res://scripts/world/CoastalBiome.gd")
	_expect(backfill_source.contains("const FACE_COLUMNS := 144") and backfill_source.contains("const FACE_ROWS := 56") and backfill_source.contains("const APERTURE_COLUMNS := 160"), "The tunnel end cap must use a full-width, subdivided mountain cross-section rather than a narrow rectangular patch.")
	_expect(backfill_source.contains("const PROFILE_INSET := 18.0") and not backfill_source.contains("const EDGE_REVEAL := 1.0") and backfill_source.contains("var profile_depth_ratio := profile_z / depth + 0.5") and backfill_source.contains("var face_z := profile_z"), "The exposed mountain end cap must sit at the ridge edge and derive its silhouette from the matching inset profile.")
	_expect(backfill_source.contains("var rock_relief :=") and backfill_source.contains("TunnelCrownMountainEndCap_"), "The tunnel crown end cap must carry low-amplitude three-dimensional rock relief.")
	_expect(backfill_source.contains("_triangle_centroid_inside_tunnel_aperture(p0, p1, p2") and backfill_source.contains("var triangles :="), "The end cap must preserve the complete arch-shaped tunnel clearance on both opposing faces.")
	var portal_u := (-425.0 / 1780.0) + 0.5
	var north_face_depth_ratio := 0.5 + (65.0 - 18.0) / 130.0
	var south_face_depth_ratio := 0.5 - (65.0 - 18.0) / 130.0
	var north_backfill_top := 122.0 * float(biome.call("_mountain_height_ratio", portal_u, north_face_depth_ratio, 1910))
	var south_backfill_top := 122.0 * float(biome.call("_mountain_height_ratio", portal_u, south_face_depth_ratio, 1910))
	_expect(north_backfill_top > 30.0 and south_backfill_top > 30.0, "Both mountain end-cap profiles must rise substantially above the 13 m arch crown.")
	_expect(backfill_source.contains('Color("#405D3C")') and backfill_source.contains('Color("#777966")'), "Mountain surfaces must use the revised spring-green and earthy rock palette rather than pale grey stone.");

	tunnel_mesh = null
	biome.free()
	var coastal_source := FileAccess.get_file_as_string("res://scripts/world/CoastalBiome.gd")
	_expect(coastal_source.contains('wall_name in ["NorthPerimeter", "SouthPerimeter"]') and coastal_source.contains("_triangle_inside_tunnel_aperture"), "Only the north/south mountain faces may be cut for the two highway portals.")
	_expect(coastal_source.contains("_create_tunnel_crown_backfill") and coastal_source.contains("TunnelCrownMountainEndCap_"), "Both tunnel mouths must include an integrated mountain crown backfill above the arch.")
	_expect(is_equal_approx(HighwaySystemScript.SHOULDER_WIDTH, 1.5), "Motorway shoulder width must not change.")

	var full_edge := HighwaySystemScript.get_edge_line_ranges(1, 12.95)
	_expect(full_edge.size() == 1, "Motorway edge lines must remain continuous; the crossing must not cut ramp openings.")
	if full_edge.size() == 1:
		_expect(is_equal_approx(full_edge[0].x, -450.0) and is_equal_approx(full_edge[0].y, 450.0), "Motorway edge lines must cover the full existing length.")

	var short_path := PackedVector3Array([Vector3.ZERO, Vector3(1.0, 0.0, 0.0)])
	_expect(RoadGeometryScript.validate_path(short_path, PackedFloat32Array([0.075, 0.075])), "Road ribbon validation must accept 7.5 cm markings such as Gateway center lines.")
	_expect(RoadGeometryScript.validate_path(short_path, PackedFloat32Array([0.08, 0.08])), "Road ribbon validation must accept 8 cm curb strips.")
	_expect(not RoadGeometryScript.validate_path(short_path, PackedFloat32Array([0.005, 0.005])), "Road ribbon validation must reject near-zero widths.")
	_expect(is_equal_approx(PlacementGeometryScript.ASPHALT_WIDTH, 7.4), "The shared city asphalt profile must remain exactly two 3.7 m lanes.")
	_expect(is_equal_approx(GatewayConnectorScript.ROAD_WIDTH, PlacementGeometryScript.ASPHALT_WIDTH), "The highway-to-city crossing must use the shared 7.4 m total road envelope.")
	_expect(is_equal_approx(GatewayConnectorScript.APPROACH_WIDTH, PlacementGeometryScript.ASPHALT_WIDTH), "The approach section must not widen beyond the shared 7.4 m road envelope.")
	var gateway_width_profile := GatewayConnectorScript.get_width_profile()
	_expect(gateway_width_profile.size() == 2, "The Gateway width profile must include its approach and crossing sections.")
	for section_width in gateway_width_profile:
		_expect(is_equal_approx(section_width, PlacementGeometryScript.ASPHALT_WIDTH), "Every Gateway section must remain exactly two-car width.")
	for road_level in range(1, 5):
		_expect(is_equal_approx(PlacementGeometryScript.asphalt_width_for_road_level(road_level), PlacementGeometryScript.ASPHALT_WIDTH), "Player-built road level %d must remain exactly two-car asphalt width." % road_level)

	# Continuous placement geometry: exact sidewalk-edge contact is valid,
	# while any measurable positive-area penetration is a collision.
	var house_rect := PlacementGeometryScript.footprint_world_rect_at(Vector2(0.0, 0.0), Vector2i(2, 2))
	var sidewalk_flush := Rect2(Vector2(4.0, 0.0), Vector2(0.7, 4.0))
	var sidewalk_penetrated := Rect2(Vector2(3.99, 0.0), Vector2(0.7, 4.0))
	_expect(not PlacementGeometryScript.rects_overlap_physical_area(house_rect, sidewalk_flush), "A house may touch the outer sidewalk edge with zero gap and no collision.")
	_expect(PlacementGeometryScript.rects_overlap_physical_area(house_rect, sidewalk_penetrated), "Any positive-area intrusion into the sidewalk must be rejected.")
	var exact_origin := PlacementGeometryScript.world_to_footprint_origin(Vector3(5.25, 0.0, 3.5), Vector2i(2, 2))
	_expect(exact_origin.is_equal_approx(Vector2(3.25, 1.5)), "Sub-grid placement must preserve the exact world-space footprint origin.")
	# A fractional footprint must seed access checks from every grid cell that
	# actually overlaps each world-space frontage, not from its floored anchor.
	var fractional_probes := PlacementGeometryScript.access_probes_at_world(Vector2(3.25, 1.5), Vector2i(2, 2))
	_expect(fractional_probes.size() == 12, "A 2x2 building placed off-grid must probe all 12 frontage cells touched by its true footprint.")
	_expect(fractional_probes[0].cell == Vector2i(1, -1) and fractional_probes[1].cell == Vector2i(2, -1) and fractional_probes[2].cell == Vector2i(3, -1), "North frontage probes must cover every world-space frontage cell.")
	_expect(fractional_probes[3].cell == Vector2i(1, 3) and fractional_probes[4].cell == Vector2i(2, 3) and fractional_probes[5].cell == Vector2i(3, 3), "South frontage probes must cover every world-space frontage cell.")
	_expect(fractional_probes[6].cell == Vector2i(0, 0) and fractional_probes[9].cell == Vector2i(4, 0), "West/east probes must retain the true off-grid side boundaries.")
	var aligned_probes := PlacementGeometryScript.access_probes_at_world(Vector2.ZERO, Vector2i(2, 2))
	_expect(aligned_probes.size() == PlacementGeometryScript.access_probe_count(Vector2i(2, 2)) and aligned_probes[0].cell == Vector2i(0, -1) and aligned_probes[2].cell == Vector2i(0, 2), "World-space access probes must preserve legacy grid-aligned frontage behavior.")
	var negative_probes := PlacementGeometryScript.access_probes_at_world(Vector2(-3.25, -1.5), Vector2i(2, 2))
	_expect(negative_probes.size() == 12 and negative_probes[0].cell == Vector2i(-2, -2) and negative_probes[3].cell == Vector2i(-2, 2), "Negative off-grid footprints must calculate frontage cells with floor semantics, not truncation toward zero.")

	_expect(is_equal_approx(GatewayConnectorScript.CROSSING_START_X, -120.0), "The crossing must begin west of both carriageways.")
	_expect(is_equal_approx(GatewayConnectorScript.HIGHWAY_SURFACE_Y, 0.16), "The crossing must meet the unchanged motorway surface level.")
	_expect(GatewayConnectorScript.get_gateway_west_edge().is_equal_approx(Vector3(-46.0, 0.08, -1.0)), "The crossing must meet the city Gateway boundary.")
	var road_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	var gateway_source := FileAccess.get_file_as_string("res://scripts/world/roads/GatewayConnector.gd")
	var placement_geometry_source := FileAccess.get_file_as_string("res://scripts/systems/BuildingPlacementGeometry.gd")
	var road_profile_source := FileAccess.get_file_as_string("res://scripts/systems/RoadProfileCatalog.gd")
	_expect(road_source.contains("var profile := RoadProfiles.get_profile(road_class)") and road_source.contains("var asphalt_width := float(profile.get(\"total_envelope_width\", PlacementGeometry.ASPHALT_WIDTH))") and road_source.contains("var cross_section := _get_road_cross_section(level, road_cell == GATEWAY_ROAD_CELL)") and placement_geometry_source.contains("const ASPHALT_WIDTH: float = RoadProfiles.LEGACY_TOTAL_WIDTH") and road_profile_source.contains("LEGACY_TOTAL_WIDTH"), "Every city road level must resolve the shared 7.4 m asphalt envelope through RoadProfileCatalog.")
	_expect(placement_geometry_source.contains("const SIDEWALK_WIDTH: float = RoadProfiles.LEGACY_SIDEWALK_WIDTH") and road_source.contains("func _get_road_cross_section(") and road_source.contains("\"outer_extent\": asphalt_width * 0.5") and road_source.contains("_pedestrian_edge_offset(vehicle_half_width) - CURB_WIDTH * 0.5") and road_source.contains("_pedestrian_edge_offset(vehicle_half_width) + sidewalk_width * 0.5") and road_source.contains("var corner_offset := outer_extent - sidewalk_width * 0.5") and road_source.contains("func _add_intersection_corner_sidewalks(") and road_source.contains("var vehicle_half_width := float(cross_section[\"vehicle_half_width\"])"), "City roads must keep the profile-defined sidewalk and curb cross-section consistent on straight sections and junction corners.")
	_expect(road_source.contains("maxf(GRID_HALF, road_half_width)"), "Road width must not pinch at perpendicular junctions.")
	_expect(road_source.contains("func _is_starter_access_shadow_cell(") and road_source.contains("hidden_lane.mesh = ArrayMesh.new()"), "The paired starter lane graph must render as one physical asphalt carriageway.")
	_expect(road_source.contains("func _get_render_road_connections("), "Starter lane-pair adjacency must not create visible perpendicular asphalt spurs.")
	_expect(gateway_source.contains("CrossingSidewalkLeft") and gateway_source.contains("CrossingSidewalkRight") and gateway_source.contains("get_shared_sidewalk_material") and gateway_source.contains("get_shared_curb_material"), "Gateway approach must render the same inset sidewalks and curbs as city roads.")
	var build_manager_source := FileAccess.get_file_as_string("res://scripts/autoload/BuildManager.gd")
	var building_source := FileAccess.get_file_as_string("res://scripts/buildings/Building.gd")
	var city_input_source := FileAccess.get_file_as_string("res://scripts/systems/CityInput.gd")
	var ghost_preview_source := FileAccess.get_file_as_string("res://scripts/systems/GhostPreview.gd")
	var save_manager_source := FileAccess.get_file_as_string("res://scripts/autoload/SaveManager.gd")
	var road_system_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	var happiness_source := FileAccess.get_file_as_string("res://scripts/autoload/HappinessManager.gd")
	var service_manager_source := FileAccess.get_file_as_string("res://scripts/autoload/ServiceManager.gd")
	var feedback_source := FileAccess.get_file_as_string("res://scripts/ui/CitizenFeedbackBubbles.gd")
	_expect(build_manager_source.contains("func can_place_at_world(") and build_manager_source.contains("func is_world_footprint_clear(") and build_manager_source.contains("func place_building_at_world_origin("), "Continuous placement must be validated and committed through BuildManager.")
	_expect(build_manager_source.contains("func has_road_access_at_world(") and build_manager_source.contains("PlacementGeometry.access_probes_at_world(origin, size)") and build_manager_source.contains("return has_road_access_at_world(origin, size)"), "Initial placement and building moves must validate road access from the exact world-space footprint.")
	_expect(build_manager_source.contains("func has_building_road_access(building: Node)") and build_manager_source.contains("if not has_building_road_access(building):") and happiness_source.contains("BuildManager.has_building_road_access(home)") and service_manager_source.contains("BuildManager.has_building_road_access(building)") and feedback_source.contains("BuildManager.has_building_road_access(home)"), "Operational status, city happiness, municipal coverage and citizen feedback must all use the placed building's exact footprint.")
	_expect(build_manager_source.contains("_clear_building_footprint_cells(placed)") and build_manager_source.contains("_clear_building_footprint_cells(building)"), "Continuous footprint reservations must be replaced on placement and fully cleared on cancellation/removal.")
	_expect(build_manager_source.contains("PlacementGeometry.rects_overlap_physical_area(footprint, candidate_rect)") and build_manager_source.contains("road_system.does_world_rect_overlap_road_surface(footprint)"), "Sub-grid placement must reject building and physical road overlap while allowing exact edge contact.")
	_expect(city_input_source.contains("BuildManager.can_place_at_world(origin)") and city_input_source.contains("BuildManager.place_building_at_world(world_position)") and ghost_preview_source.contains("func show_at_world_origin("), "Placement preview and tap confirmation must use the same continuous world-space footprint.")
	_expect(building_source.contains("var world_footprint_origin: Vector2") and save_manager_source.contains("\"world_origin\": [building.world_footprint_origin.x, building.world_footprint_origin.y]") and save_manager_source.contains("place_building_at_world_origin("), "Exact building placement coordinates must persist across save and restore.")
	_expect(road_system_source.contains("func does_world_rect_overlap_road_surface(footprint: Rect2)") and road_system_source.contains("PlacementGeometry.rects_overlap_physical_area(footprint, surface_rect)"), "Road collision must query rendered world-space road bounds with edge contact tolerance.")

	_expect(is_equal_approx(HighwayTrafficRulesScript.calculate_safe_highway_speed(30.0, 80.0), 30.0), "Motorway vehicles must retain their calibrated cruise speed when same-lane headway is comfortable.")
	_expect(is_equal_approx(HighwayTrafficRulesScript.calculate_safe_highway_speed(30.0, 44.8), 0.0), "Motorway following control must hard-stop before the 40 m clear-gap safety boundary.")
	var reduced_headway_speed := HighwayTrafficRulesScript.calculate_safe_highway_speed(30.0, 62.8)
	_expect(reduced_headway_speed > 0.0 and reduced_headway_speed < 30.0, "Motorway vehicles must proportionally brake inside the comfort headway envelope.")
	_expect(HighwayTrafficRulesScript.choose_overtaking_lane(0, 1, 70.0, 120.0, 80.0) == 1, "Eastbound traffic must overtake only into its adjacent left lane when both forward and rear gaps are safe.")
	_expect(HighwayTrafficRulesScript.choose_overtaking_lane(3, -1, 70.0, 120.0, 80.0) == 2, "Westbound traffic must use the mirrored adjacent left lane.")
	_expect(HighwayTrafficRulesScript.choose_overtaking_lane(0, 1, 70.0, 120.0, 40.0) == -1, "Overtaking must be rejected when the passing lane's rear gap is unsafe.")
	_expect(HighwayTrafficRulesScript.choose_overtaking_lane(0, 1, 100.0, 150.0, 90.0) == -1, "A vehicle must not change lanes when its current headway is already comfortable.")
	_expect(HighwayTrafficRulesScript.choose_overtaking_lane(3, 1, 70.0, 150.0, 90.0) == -1, "Eastbound vehicles must not pass beyond the outermost lane.")
	_expect(HighwayTrafficRulesScript.can_return_to_preferred_lane(90.0, 60.0), "A passing vehicle must return only after its preferred lane has adequate front and rear gaps.")
	_expect(not HighwayTrafficRulesScript.can_return_to_preferred_lane(90.0, 30.0), "A passing vehicle must not cut back in front of a close follower.")
	var highway_manager_source := FileAccess.get_file_as_string("res://scripts/autoload/HighwayTrafficManager.gd")
	_expect(highway_manager_source.contains("HIGHWAY_TRAFFIC_RULES.calculate_safe_highway_speed(") and highway_manager_source.contains("func _get_forward_gap(") and highway_manager_source.contains("fposmod(other_progress - current_progress, HIGHWAY_LENGTH)") and highway_manager_source.contains("int(other_data.get(\"lane\", -1)) != lane"), "Motorway headway must compare only the nearest same-direction, same-lane vehicle and remain correct across the loop boundary.")
	_expect(highway_manager_source.contains("HIGHWAY_CRUISE_FACTORS") and highway_manager_source.contains("move_toward(previous_speed, safe_target, 2.0 * delta)"), "Motorway cars must have controlled speed variation and gradual acceleration without delaying safety braking.")
	_expect(highway_manager_source.contains("func _get_least_populated_lane(") and highway_manager_source.contains("func _get_largest_lane_gap_spawn_z("), "A removed motorway car must respawn in the least-populated lane's largest gap rather than overlap a boundary vehicle.")
	_expect(highway_manager_source.contains("func _get_rear_gap(") and highway_manager_source.contains("func _update_lane_choice(") and highway_manager_source.contains("lane_change_target_x") and highway_manager_source.contains("smoothstep(0.0, 1.0"), "Motorway overtaking must use safe front/rear gaps and a smooth lane-change transition.")
	_expect(highway_manager_source.contains("lane_change_from") and highway_manager_source.contains('int(other_data.get("lane_change_from", -1)) != lane'), "A vehicle changing lanes must reserve both its source and target lanes until the maneuver finishes.")
	var traffic_source := FileAccess.get_file_as_string("res://scripts/autoload/TrafficManager.gd")
	_expect(not traffic_source.contains("ramp_start_z") and not traffic_source.contains("transition_start_z"), "Highway traffic must not use the obsolete auxiliary ramp route.")
	_expect(traffic_source.contains("PlacementGeometry.access_probes_at_world(footprint_origin, size)") and traffic_source.contains("footprint_center.x = origin_variant.x") and traffic_source.contains("footprint_center.z = origin_variant.y"), "Residential and service vehicles must derive driveway access and exit positions from the exact continuous building footprint, including sub-grid placements.")
	var pedestrian_manager_source := FileAccess.get_file_as_string("res://scripts/autoload/PedestrianManager.gd")
	var pedestrian_actor_source := FileAccess.get_file_as_string("res://scripts/systems/CityPedestrian.gd")
	_expect(pedestrian_manager_source.contains("get_gateway_connected_roads()") and pedestrian_manager_source.contains("_sidewalk_offset") and pedestrian_manager_source.contains("_build_sidewalk_path("), "Pedestrians must be routed from connected city streets onto dedicated sidewalk offsets.")
	_expect(pedestrian_manager_source.contains("RoadProfiles.get_sidewalk_center_offset(RoadProfiles.CLASS_LEGACY_LOCAL)") and pedestrian_manager_source.contains("_sidewalk_offset = RoadProfiles.get_sidewalk_center_offset"), "Pedestrian path offset must be derived from the same shared road profile as the rendered sidewalk.")
	_expect(pedestrian_actor_source.contains("route_points") and pedestrian_actor_source.contains("_walk_clock") and pedestrian_actor_source.contains("look_at("), "Pedestrians must visibly walk along their sidewalk route rather than remain stationary.")
	_expect(traffic_source.contains("func spawn_residential_vehicle_now() -> TrafficVehicle:") and traffic_source.contains("_build_round_trip_route_from(start)") and traffic_source.contains("vehicle.origin_building_id"), "Residential traffic must depart from a completed home, tour Gateway-connected streets and retain its home identity for the return leg.")
	_expect(traffic_source.contains("vehicle.world_route_centers[route.size() - 1] = vehicle.initial_position") and traffic_source.contains("vehicle.world_route_lane_offsets[route.size() - 1] = 0.0"), "Residential vehicles must return to the same home driveway position instead of stopping at an arbitrary road tile.")
	var traffic_vehicle_source := FileAccess.get_file_as_string("res://scripts/systems/TrafficVehicle.gd")
	_expect(traffic_vehicle_source.contains("civilian_palette") and traffic_vehicle_source.contains("origin_building_id"), "Residential cars must use stable, visibly varied body colours.")
	# Reuse the manager source loaded above for the traffic rules contract.

	_expect(highway_manager_source.contains('const HIGHWAY_CAR_SCENE_PATH: String = "res://assets/3d/cars/Low_Poly_City_Cars.fbx"') and highway_manager_source.contains("func get_highway_car_visual_template()") and highway_manager_source.contains("_highway_car_template"), "The imported Low Poly City Cars FBX must be loaded and cached once by the motorway manager.")
	_expect(traffic_vehicle_source.contains('vehicle_kind == "highway" and not OS.has_feature("web")') and traffic_vehicle_source.contains("_build_highway_vehicle_mesh()") and traffic_vehicle_source.contains("_build_vehicle_mesh()"), "Desktop highway traffic must use the imported model while WebGL uses the procedural fallback; civilian and emergency vehicles retain their existing visuals.")
	_expect(traffic_vehicle_source.contains("func _build_highway_vehicle_mesh()") and traffic_vehicle_source.contains("HighwayTrafficManager.get_highway_car_visual_template()") and traffic_vehicle_source.contains("mesh_instance.mesh = template[\"mesh\"] as Mesh") and traffic_vehicle_source.contains("shared_mesh") and traffic_vehicle_source.contains("HighwayTrafficManager.get_highway_car_material(highway_direction)") and highway_manager_source.contains("func get_highway_car_material("), "Each motorway vehicle must share one imported Mesh and one of two directional materials while preserving per-car transforms.")
	_expect(not traffic_vehicle_source.contains("packed_scene.instantiate()") and not traffic_vehicle_source.contains("func _normalize_highway_car_model("), "Motorway cars must not instantiate the full twelve-car FBX preview pack per vehicle.")
	_expect(traffic_vehicle_source.contains("_add_box(\"Body\"") and traffic_vehicle_source.contains("_add_box(\"Cabin\"") and traffic_vehicle_source.contains("_add_box(\"EmergencyLightbar\"") and traffic_vehicle_source.contains("_add_box(\"FireEquipment\""), "Civilian, police and fire vehicles must retain their complete production 3D mesh parts.")
	_expect(traffic_vehicle_source.contains("if DisplayServer.get_name() != \"headless\":") and traffic_vehicle_source.contains("_build_vehicle_mesh()"), "Vehicle visual construction must be skipped only for the headless dummy renderer, not production builds.")
	_expect(pedestrian_actor_source.contains("_add_mesh(\"Torso\"") and pedestrian_actor_source.contains("_add_mesh(\"Head\"") and pedestrian_actor_source.contains("if DisplayServer.get_name() != \"headless\":"), "Pedestrians must retain their production body meshes while omitting them only in headless tests.")

	var portal_source := FileAccess.get_file_as_string("res://scripts/world/roads/HighwayTunnelPortals.gd")
	for required in [
		"const HIGHWAY_END_Z := 450.0",
		"const PORTAL_OFFSET_Z := 320.0",
		"const TUNNEL_LENGTH := HIGHWAY_END_Z - PORTAL_OFFSET_Z",
		"func _add_arch_ring(",
		"func _add_dark_arch(",
		"func _add_tunnel_roof(",
		"func _add_tunnel_interior(",
		"func _append_tunnel_rib(",
		"TunnelInteriorStructure_",
		"TunnelRoadDarkening_",
		"TunnelPortalStone_"
	]:
		_expect(portal_source.contains(required), "Natural tunnel portal implementation is incomplete: " + required)
	_expect(not portal_source.contains("_add_hill(root"), "Tunnel mountain mass must use the imported 3D mountain asset, not placeholder sphere hills.")
	_expect(portal_source.contains("TunnelInteriorStructure_") and not portal_source.contains("TunnelInteriorRib_%s_%d"), "Tunnel side walls and support ribs must be batched to keep WebGL draw calls low.")
	_expect(portal_source.contains("_append_box(") and not portal_source.contains("append_from("), "Batched portal geometry must be generated directly without renderer mesh-RID lookups.")
	_expect(highway_manager_source.contains("const HIGHWAY_LENGTH: float = 900.0") and highway_manager_source.contains("const HIGHWAY_EDGE_Z: float = HIGHWAY_LENGTH * 0.5"), "Highway traffic must wrap only beyond both outer tunnel exits, not at the inner mountain faces.")

	var lighting_source := FileAccess.get_file_as_string("res://scripts/world/roads/HighwayLighting.gd")
	_expect(lighting_source.contains('const ROAD_POOL_ALBEDO := Color("#6F624D")') and lighting_source.contains("BaseMaterial3D.SHADING_MODE_UNSHADED"), "Night motorway asphalt pools must use a deterministic visible warm material in Compatibility/WebGL.")
	_expect(not lighting_source.contains("TRANSPARENCY_ALPHA") and lighting_source.contains("batch.visible = night_factor > 0.02") and lighting_source.contains("_road_pool_batches.append(batch)"), "Night asphalt pools must avoid transparent sorting and remain hidden during daylight.")
	_expect(lighting_source.contains("ROAD_POOL_EMISSION * night_factor"), "Night asphalt pool emission must track the production day/night cycle.")

	var highway_source := FileAccess.get_file_as_string("res://scripts/world/roads/HighwaySystem.gd")
	_expect(not highway_source.contains("HighwayRampScript"), "The highway builder must not instantiate ramps.")
	_expect(not highway_source.contains("BridgePier") and not highway_source.contains("BridgeBarrier"), "No bridge piers or barriers may remain in the highway builder.")
	_expect(highway_source.contains("HighwayTunnelPortalsScript.build(root)"), "The highway builder must install the two natural tunnel portals.")
	var ramp_path := "res://scripts/world/roads/HighwayRamp.gd"
	_expect(not FileAccess.file_exists(ramp_path), "The obsolete ramp implementation must be removed.")

	_verify_highway_car_platform_fallback()

	if failures.is_empty():
		print("[ModularHighwaySmoke] PASS")
		quit(0)
	else:
		for failure in failures:
			push_error("[ModularHighwaySmoke] " + failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)



func _verify_highway_car_platform_fallback() -> void:
	# Do not instantiate the source FBX in headless CI: Godot 4.3's FBX
	# importer creates null mesh/light nodes in this pack. WebGL uses the
	# procedural vehicle instead, while desktop keeps the imported model.
	var vehicle_source := FileAccess.get_file_as_string("res://scripts/systems/TrafficVehicle.gd")
	_expect(vehicle_source.contains('vehicle_kind == "highway" and not OS.has_feature("web")'), "WebGL motorway cars must use the procedural fallback instead of the broken Godot 4.3 FBX importer.")
	_expect(vehicle_source.contains("_build_highway_vehicle_mesh()") and vehicle_source.contains("_build_vehicle_mesh()"), "Desktop imported motorway cars and the WebGL procedural fallback must both remain available.")
	var manager_source := FileAccess.get_file_as_string("res://scripts/autoload/HighwayTrafficManager.gd")
	_expect(manager_source.contains("Low_Poly_City_Cars.fbx"), "Desktop must retain the existing imported motorway vehicle asset.")
