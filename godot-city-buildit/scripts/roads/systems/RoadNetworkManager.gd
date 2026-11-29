extends Node
class_name RoadNetworkManager

## Runtime owner of the path graph. It tracks dirty render chunks without
## rebuilding unrelated geometry. Legacy grid APIs are provided separately
## by the compatibility facade during migration.

signal path_added(path_id: String)
signal path_changed(path_id: String)
signal path_removed(path_id: String)
signal network_replaced

const CHUNK_SIZE: float = 32.0

var _paths_by_id: Dictionary = {}
var _junctions_by_id: Dictionary = {}
var _chunk_path_ids: Dictionary = {}
var _path_chunks: Dictionary = {}
var _dirty_chunks: Dictionary = {}
var _legacy_cell_neighbors: Dictionary = {}


func find_path(path_id: String) -> RoadPathData:
	return _paths_by_id.get(path_id) as RoadPathData


func get_path_ids() -> Array[String]:
	var result: Array[String] = []
	for path_id in _paths_by_id.keys():
		result.append(str(path_id))
	result.sort()
	return result


func add_path(path: RoadPathData) -> bool:
	if path == null or not path.is_valid() or path.stable_id.strip_edges().is_empty():
		return false
	if _paths_by_id.has(path.stable_id):
		return false
	_paths_by_id[path.stable_id] = path.duplicate_path()
	_index_path_chunks(path.stable_id, _paths_by_id[path.stable_id])
	_rebuild_legacy_cell_index()
	path_added.emit(path.stable_id)
	return true


func update_path(path: RoadPathData) -> bool:
	if path == null or not path.is_valid() or not _paths_by_id.has(path.stable_id):
		return false
	_unindex_path_chunks(path.stable_id)
	_paths_by_id[path.stable_id] = path.duplicate_path()
	_index_path_chunks(path.stable_id, _paths_by_id[path.stable_id])
	_rebuild_legacy_cell_index()
	path_changed.emit(path.stable_id)
	return true


func remove_path(path_id: String) -> bool:
	if not _paths_by_id.has(path_id):
		return false
	_unindex_path_chunks(path_id)
	_paths_by_id.erase(path_id)
	_rebuild_legacy_cell_index()
	path_removed.emit(path_id)
	return true


func replace_network(network: RoadNetworkData) -> bool:
	if not RoadValidation.validate_network(network).is_empty():
		return false
	var next_paths: Dictionary = {}
	var next_junctions: Dictionary = {}
	for path in network.paths:
		next_paths[path.stable_id] = path.duplicate_path()
	for junction in network.junctions:
		next_junctions[junction.stable_id] = junction.duplicate(true)
	_paths_by_id = next_paths
	_junctions_by_id = next_junctions
	_chunk_path_ids.clear()
	_path_chunks.clear()
	_dirty_chunks.clear()
	for path_id in _paths_by_id.keys():
		_index_path_chunks(str(path_id), _paths_by_id[path_id])
	_rebuild_legacy_cell_index()
	network_replaced.emit()
	return true



func get_legacy_cell_neighbours(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var neighbours: Dictionary = _legacy_cell_neighbors.get(cell, {})
	for neighbour in neighbours.keys():
		var neighbour_cell: Vector2i = neighbour
		result.append(neighbour_cell)
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.x == b.x:
			return a.y < b.y
		return a.x < b.x
	)
	return result


func get_legacy_cell_connections(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for neighbour in get_legacy_cell_neighbours(cell):
		result.append(neighbour - cell)
	return result


func get_connected_legacy_cells(start_cell: Vector2i) -> Dictionary:
	var connected: Dictionary = {}
	if not _legacy_cell_neighbors.has(start_cell):
		return connected
	var pending: Array[Vector2i] = [start_cell]
	var cursor := 0
	while cursor < pending.size():
		var current := pending[cursor]
		cursor += 1
		if connected.has(current):
			continue
		connected[current] = true
		for neighbour in get_legacy_cell_neighbours(current):
			if not connected.has(neighbour):
				pending.append(neighbour)
	return connected


func _rebuild_legacy_cell_index() -> void:
	_legacy_cell_neighbors.clear()
	for path_variant in _paths_by_id.values():
		var path := path_variant as RoadPathData
		if path == null or path.source_legacy_cells.size() < 2:
			continue
		# source_legacy_cells follows the path's ordered centerline. Only
		# consecutive cells share a road segment; connecting every pair would
		# turn a curved/multi-knot path into a clique and invent shortcuts.
		for segment_index in range(path.source_legacy_cells.size() - 1):
			var first_cell: Vector2i = path.source_legacy_cells[segment_index]
			var second_cell: Vector2i = path.source_legacy_cells[segment_index + 1]
			if not _legacy_cell_neighbors.has(first_cell):
				_legacy_cell_neighbors[first_cell] = {}
			if not _legacy_cell_neighbors.has(second_cell):
				_legacy_cell_neighbors[second_cell] = {}
			_legacy_cell_neighbors[first_cell][second_cell] = true
			_legacy_cell_neighbors[second_cell][first_cell] = true


func get_paths_in_chunk(chunk: Vector2i) -> Array[String]:
	var result: Array[String] = []
	var ids: Dictionary = _chunk_path_ids.get(chunk, {})
	for path_id in ids.keys():
		result.append(str(path_id))
	result.sort()
	return result


func consume_dirty_chunks() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for chunk in _dirty_chunks.keys():
		result.append(chunk)
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.x == b.x:
			return a.y < b.y
		return a.x < b.x
	)
	_dirty_chunks.clear()
	return result


func get_chunk_count() -> int:
	return _chunk_path_ids.size()


func _index_path_chunks(path_id: String, path: RoadPathData) -> void:
	var chunks := _get_path_chunks(path)
	_path_chunks[path_id] = chunks
	for chunk in chunks:
		if not _chunk_path_ids.has(chunk):
			_chunk_path_ids[chunk] = {}
		_chunk_path_ids[chunk][path_id] = true
		_dirty_chunks[chunk] = true


func _unindex_path_chunks(path_id: String) -> void:
	var chunks: Array = _path_chunks.get(path_id, [])
	for chunk in chunks:
		if _chunk_path_ids.has(chunk):
			_chunk_path_ids[chunk].erase(path_id)
			if _chunk_path_ids[chunk].is_empty():
				_chunk_path_ids.erase(chunk)
		_dirty_chunks[chunk] = true
	_path_chunks.erase(path_id)


func _get_path_chunks(path: RoadPathData) -> Array[Vector2i]:
	var chunks: Dictionary = {}
	for index in range(path.centerline.size() - 1):
		var start_point: Vector3 = path.centerline[index]
		var end_point: Vector3 = path.centerline[index + 1]
		var half_width: float = maxf(path.widths[index], path.widths[index + 1]) * 0.5
		var min_x := floori((minf(start_point.x, end_point.x) - half_width) / CHUNK_SIZE)
		var max_x := floori((maxf(start_point.x, end_point.x) + half_width) / CHUNK_SIZE)
		var min_z := floori((minf(start_point.z, end_point.z) - half_width) / CHUNK_SIZE)
		var max_z := floori((maxf(start_point.z, end_point.z) + half_width) / CHUNK_SIZE)
		# Index the complete segment bounds, not only its control points; long
		# diagonals must dirty every crossed render chunk after an edit.
		for chunk_x in range(min_x, max_x + 1):
			for chunk_z in range(min_z, max_z + 1):
				chunks[Vector2i(chunk_x, chunk_z)] = true
	var result: Array[Vector2i] = []
	for chunk in chunks.keys():
		result.append(chunk)
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.x == b.x:
			return a.y < b.y
		return a.x < b.x
	)
	return result
