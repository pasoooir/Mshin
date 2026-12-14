extends SceneTree

const RoadSystemScript = preload("res://scripts/systems/RoadSystem.gd")

class FakeRoadSystem:
	extends Node
	var roads: Dictionary = {}
	var levels: Dictionary = {}
	var connectivity_queries := 0
	var connectivity_rebuilds := 0
	var gateway_cell := Vector2i.ZERO

	func restore_road(cell: Vector2i, level: int = 1) -> bool:
		roads[cell] = true
		if cell != gateway_cell:
			levels[cell] = level
		return true

	func restore_road_level(cell: Vector2i, level: int) -> void:
		levels[cell] = level

	func is_road_connected_to_gateway(_cell: Vector2i) -> bool:
		connectivity_queries += 1
		return false

	func get_gateway_connected_roads() -> Dictionary:
		connectivity_rebuilds += 1
		return roads


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var save_manager := root.get_node_or_null("SaveManager")
	if not is_instance_valid(save_manager):
		push_error("[SaveRestorePerformanceSmoke] SaveManager autoload is missing.")
		quit(1)
		return
	var fake := FakeRoadSystem.new()
	root.add_child(fake)
	var gateway: Vector2i = RoadSystemScript.GATEWAY_ROAD_CELL
	fake.gateway_cell = gateway
	var road_data: Array = [[gateway.x, gateway.y, 1]]
	var road_count := 3000
	# Deliberately store the road chain from Gateway outward. The old reverse
	# scan walked from the far end and repeatedly rebuilt connectivity for each
	# newly restored tile; the BFS implementation must still finish in one pass.
	for offset in range(1, road_count + 1):
		road_data.append([gateway.x + offset, gateway.y, 1 + (offset % 4)])

	var started_usec := Time.get_ticks_usec()
	var restored: bool = bool(save_manager.call("_restore_roads_from_snapshot", road_data, fake))
	var elapsed_ms := float(Time.get_ticks_usec() - started_usec) / 1000.0
	var expected_roads := road_count + 1
	if not restored:
		push_error("[SaveRestorePerformanceSmoke] Large connected road snapshot did not restore.")
		quit(1)
		return
	if fake.roads.size() != expected_roads or fake.levels.size() != road_count:
		push_error("[SaveRestorePerformanceSmoke] Restored road or level count changed.")
		quit(1)
		return
	if fake.connectivity_queries != 0 or fake.connectivity_rebuilds != 1:
		push_error("[SaveRestorePerformanceSmoke] Road restore must not recompute Gateway connectivity per tile.")
		quit(1)
		return
	if int(fake.levels.get(Vector2i(gateway.x + 1, gateway.y), 0)) != 2 or int(fake.levels.get(Vector2i(gateway.x + road_count, gateway.y), 0)) != 1 + (road_count % 4):
		push_error("[SaveRestorePerformanceSmoke] Saved road upgrade levels were not preserved.")
		quit(1)
		return

	# A Gateway-only save remains valid and still restores the permanent access tile.
	var gateway_only := FakeRoadSystem.new()
	gateway_only.gateway_cell = gateway
	root.add_child(gateway_only)
	if not bool(save_manager.call("_restore_roads_from_snapshot", [[gateway.x, gateway.y, 1]], gateway_only)) or gateway_only.roads.size() != 1:
		push_error("[SaveRestorePerformanceSmoke] Empty city snapshot did not preserve the permanent Gateway tile.")
		quit(1)
		return

	print("[SaveRestorePerformanceSmoke] PASS roads=%d connectivity_rebuilds=%d connectivity_queries=%d elapsed_ms=%.2f" % [expected_roads, fake.connectivity_rebuilds, fake.connectivity_queries, elapsed_ms])
	quit(0)
