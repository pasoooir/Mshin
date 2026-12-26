extends Control
## Persistent building-state notifications. Each entry is derived from the
## building's persisted production/upgrade state; no duplicate save state exists.
const Icons = preload("res://scripts/ui/Icons.gd")
const NotificationData = preload("res://scripts/ui/BuildingNotification.gd")
const NotificationVisualScript = preload("res://scripts/ui/NotificationVisual.gd")
const WorldNotificationAnchorScript = preload("res://scripts/ui/BuildingNotificationAnchor.gd")

const REFRESH_INTERVAL := 0.35
const PRODUCT_BUTTON_SIZE := Vector2(82.0, 76.0)
const BUTTON_GAP := 8.0
const MAX_NOTIFICATIONS_PER_BUILDING := 2

var _refresh_elapsed := 0.0
var _entries: Dictionary = {}
var _world_anchors: Dictionary = {}
var _hud: Node
var _building_alerts_enabled := true
var _residential_focus_mode := false

func _ready() -> void:
	var preferences := ConfigFile.new()
	if preferences.load("user://notification_preferences.cfg") == OK:
		_building_alerts_enabled = bool(preferences.get_value("notifications", "building_alerts", true))
	name = "BuildingNotificationLayer"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	if StorageManager.has_signal("storage_changed") and not StorageManager.storage_changed.is_connected(_on_storage_changed):
		StorageManager.storage_changed.connect(_on_storage_changed)
	if StorageManager.has_signal("capacity_changed") and not StorageManager.capacity_changed.is_connected(_on_storage_changed):
		StorageManager.capacity_changed.connect(_on_storage_changed)
	if not BuildManager.building_placed.is_connected(_on_city_building_changed):
		BuildManager.building_placed.connect(_on_city_building_changed)
	if not BuildManager.building_removed.is_connected(_on_city_building_removed):
		BuildManager.building_removed.connect(_on_city_building_removed)
	if not BuildManager.construction_finished.is_connected(_on_city_building_changed):
		BuildManager.construction_finished.connect(_on_city_building_changed)

func _on_storage_changed(_unused = null) -> void:
	call_deferred("refresh_now")

func _on_production_slots_changed() -> void:
	call_deferred("refresh_now")

func _on_city_building_changed(_unused = null) -> void:
	call_deferred("refresh_now")

func _on_city_building_removed(_building_id: String) -> void:
	call_deferred("refresh_now")

func _on_building_upgrade_changed(_new_stage: int) -> void:
	call_deferred("refresh_now")

func configure(hud: Node) -> void:
	_hud = hud

func set_building_alerts_enabled(enabled: bool) -> void:
	_building_alerts_enabled = enabled
	# Residential upgrade markers are essential world state, not optional
	# production alerts; keep them visible even when optional alerts are disabled.
	refresh_now()

func are_building_alerts_enabled() -> bool:
	return _building_alerts_enabled

func set_residential_focus_mode(enabled: bool) -> void:
	_residential_focus_mode = enabled
	for entry in _entries.values():
		var button: Control = entry.get("button")
		if is_instance_valid(button):
			button.visible = not enabled
	for anchor in _world_anchors.values():
		if is_instance_valid(anchor):
			anchor.visible = not enabled
	if not enabled:
		refresh_now()

func _clear_notification_entries() -> void:
	for entry in _entries.values():
		var button: Control = entry.get("button")
		if is_instance_valid(button):
			button.queue_free()
	_entries.clear()
	for anchor in _world_anchors.values():
		if is_instance_valid(anchor):
			anchor.queue_free()
	_world_anchors.clear()

func refresh_now() -> void:
	_sync_notifications()
	_update_positions()

func _process(delta: float) -> void:
	_refresh_elapsed += delta
	if _refresh_elapsed >= REFRESH_INTERVAL:
		_refresh_elapsed = 0.0
		_sync_notifications()
	_update_positions()

func _sync_notifications() -> void:
	var candidates: Dictionary = {}
	for building in BuildManager.buildings.values():
		# BuildManager normally stores Building nodes, but integration tests and
		# migration tools may temporarily register lightweight Node3D fixtures.
		# Ignore those instead of reading Building-only properties on them.
		if not is_instance_valid(building) or not building is Building or str(building.status) != "completed":
			continue
		var building_id := str(building.building_id)
		if str(building.definition.get("category", "")) == "residential":
			if not building.upgraded.is_connected(_on_building_upgrade_changed):
				building.upgraded.connect(_on_building_upgrade_changed)
			building._check_upgrade_ready()
		var component = building.production_component
		if _building_alerts_enabled and is_instance_valid(component):
			if component.has_signal("slots_changed") and not component.slots_changed.is_connected(_on_production_slots_changed):
				component.slots_changed.connect(_on_production_slots_changed)
			component.refresh_slots()
			var groups := get_ready_product_groups(component)
			for item_id in groups:
				var can_store := StorageManager.can_add(str(item_id), 1)
				var kind := "product" if can_store else "storage_full"
				var key := _entry_key(building_id, kind, str(item_id))
				candidates[key] = _make_entry(building, kind, str(item_id), groups[item_id])
			if groups.is_empty() and _component_has_no_orders(component) and BuildManager.is_building_operational(building):
				var missing := _find_missing_material_recipe(component)
				if not missing.is_empty():
					var key := _entry_key(building_id, "needs_materials", str(missing.item_id))
					candidates[key] = _make_entry(building, "needs_materials", str(missing.item_id), [], str(missing.get("missing_text", "")))
				else:
					var key := _entry_key(building_id, "idle", "")
					candidates[key] = _make_entry(building, "idle", "", [])
		if building.has_method("has_residential_upgrade_path") and building.has_residential_upgrade_path():
			var upgrade_key := _entry_key(building_id, "upgrade", "")
			var upgrade_entry := _make_entry(building, "upgrade", "", [])
			upgrade_entry["stock_ready"] = building.has_residential_upgrade_materials()
			candidates[upgrade_key] = upgrade_entry

	var wanted := _limit_per_building(candidates, MAX_NOTIFICATIONS_PER_BUILDING)
	for key in _entries.keys():
		if not wanted.has(key):
			var old_button: Control = _entries[key].get("button")
			if is_instance_valid(old_button):
				old_button.queue_free()
			_entries.erase(key)

	for key in wanted:
		var data: Dictionary = wanted[key]
		if not _entries.has(key) or not is_instance_valid(_entries[key].get("button")):
			var button := _create_button(data)
			add_child(button)
			_entries[key] = {"button": button}
		var entry: Dictionary = _entries[key]
		entry["building"] = data.building
		# Mesh bounds are traversed only during the low-frequency sync, not every frame.
		entry["roof_anchor"] = _get_roof_anchor(data.building)
		entry["kind"] = data.kind
		entry["item_id"] = data.item_id
		entry["slots"] = data.slots
		entry["missing_text"] = data.get("missing_text", "")
		entry["stock_ready"] = bool(data.get("stock_ready", false))
		_entries[key] = entry
		var button: BaseButton = entry.button
		button.visible = not _residential_focus_mode
		match str(data.kind):
			"product":
				button.tooltip_text = "Tap to collect %s" % _item_name(str(data.item_id))
				button.modulate = Color.WHITE
			"storage_full":
				button.tooltip_text = "Storage full — free space, then tap to collect"
				button.modulate = Color(1.0, 0.72, 0.68, 1.0)
			"needs_materials":
				button.tooltip_text = str(data.get("missing_text", "Missing materials — tap to view requirements"))
			"idle":
				button.tooltip_text = "Building is idle — tap to open production"
			"upgrade":
				button.tooltip_text = "Upgrade materials are ready — tap to view requirements" if bool(data.get("stock_ready", false)) else "Tap to view upgrade requirements"
				_set_upgrade_ready_badge(button, bool(data.get("stock_ready", false)))
		var count_label := button.get_node_or_null("Count")
		if count_label is Label:
			count_label.text = "×%d" % data.slots.size()
	_sync_world_anchors(wanted)

func _sync_world_anchors(wanted: Dictionary) -> void:
	var grouped: Dictionary = {}
	for data_variant in wanted.values():
		var data: Dictionary = data_variant
		var building = data.get("building")
		if not is_instance_valid(building):
			continue
		var kind := str(data.get("kind", "idle"))
		# Residential upgrade markers are rendered by the screen-space tap target
		# below; do not create a second overlapping Sprite3D hardhat.
		if kind == "upgrade":
			continue
		var building_id := str(building.building_id)
		if not grouped.has(building_id):
			grouped[building_id] = []
		var notification = NotificationData.new(building_id, _notification_type(kind), str(data.get("item_id", "")), data.get("slots", []).size(), str(data.get("missing_text", "")))
		notification.priority = int(data.get("priority", 0))
		notification.detail = ("stock_ready" if bool(data.get("stock_ready", false)) else "missing_materials") if kind == "upgrade" else str(data.get("missing_text", ""))
		grouped[building_id].append(notification)
	for existing_id in _world_anchors.keys():
		if not grouped.has(str(existing_id)):
			var stale = _world_anchors[existing_id]
			if is_instance_valid(stale):
				stale.queue_free()
			_world_anchors.erase(existing_id)
	for building_id in grouped:
		var building = BuildManager.buildings.get(str(building_id))
		if not is_instance_valid(building):
			continue
		var anchor = _world_anchors.get(str(building_id))
		if not is_instance_valid(anchor):
			anchor = WorldNotificationAnchorScript.new()
			anchor.name = "WorldNotificationAnchor"
			building.add_child(anchor)
			anchor.notification_pressed.connect(_on_world_notification_pressed)
			_world_anchors[str(building_id)] = anchor
		var roof_anchor := _get_roof_anchor(building)
		anchor.set_anchor_position(Vector3(0.0, roof_anchor.y - building.global_position.y + 1.15, 0.0))
		anchor.set_notifications(grouped[building_id])
		anchor.visible = not _residential_focus_mode

func _on_world_notification_pressed(notification) -> void:
	if notification == null:
		return
	var building_id := str(notification.building_id)
	var item_id := str(notification.item_id)
	match int(notification.type):
		NotificationData.Type.PRODUCTION_READY, NotificationData.Type.STORAGE_FULL:
			_on_product_pressed(building_id, item_id)
		NotificationData.Type.UPGRADE_READY:
			_on_upgrade_pressed(building_id)
		_:
			_on_building_attention_pressed(building_id)

func _notification_type(kind: String) -> int:
	match kind:
		"product": return NotificationData.Type.PRODUCTION_READY
		"storage_full": return NotificationData.Type.STORAGE_FULL
		"upgrade": return NotificationData.Type.UPGRADE_READY
		"needs_materials": return NotificationData.Type.NEEDS_MATERIALS
		_: return NotificationData.Type.IDLE

func _make_entry(building: Node, kind: String, item_id: String, slots: Array, missing_text: String = "") -> Dictionary:
	return {
		"building": building,
		"kind": kind,
		"item_id": item_id,
		"slots": slots.duplicate(),
		"missing_text": missing_text,
		"priority": get_notification_priority(kind)
	}

func _component_has_no_orders(component: Node) -> bool:
	for slot_index in range(component.get_slot_count()):
		if not component.get_slot(slot_index).is_empty():
			return false
	return true

func _find_missing_material_recipe(component: Node) -> Dictionary:
	if bool(component.is_factory):
		return {}
	for item_id_variant in ProductionManager.crafted_items.keys():
		var item_id := str(item_id_variant)
		var definition: Dictionary = ProductionManager.crafted_items[item_id]
		if str(definition.get("store", "")) != str(component.shop_id):
			continue
		if int(definition.get("level", 1)) > GameManager.level:
			continue
		if not ProductionManager.get_recipe_lock_reason(item_id, int(component.store_star_level)).is_empty():
			continue
		var recipe := ProductionManager.get_recipe(item_id)
		var inputs: Dictionary = recipe.get("inputs", recipe.get("requires", {}))
		if inputs.is_empty() or StorageManager.has_items(inputs):
			continue
		var missing_text := ProductionManager.get_missing_inputs_text(item_id)
		return {"item_id": item_id, "missing_text": missing_text}
	return {}

func _limit_per_building(candidates: Dictionary, maximum: int) -> Dictionary:
	var grouped: Dictionary = {}
	for key in candidates:
		var data: Dictionary = candidates[key]
		var building_id := str(data.building.building_id)
		if not grouped.has(building_id):
			grouped[building_id] = []
		var list: Array = grouped[building_id]
		list.append({"key": key, "priority": int(data.priority)})
		grouped[building_id] = list
	var selected: Dictionary = {}
	for building_id in grouped:
		var list: Array = grouped[building_id]
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a.priority) == int(b.priority):
				return str(a.key) < str(b.key)
			return int(a.priority) > int(b.priority)
		)
		for index in range(mini(maximum, list.size())):
			var key := str(list[index].key)
			selected[key] = candidates[key]
	return selected

static func get_notification_priority(kind: String) -> int:
	match kind:
		"product": return NotificationData.Type.PRODUCTION_READY
		"storage_full": return NotificationData.Type.STORAGE_FULL
		"upgrade": return NotificationData.Type.UPGRADE_READY
		"needs_materials": return NotificationData.Type.NEEDS_MATERIALS
		"idle": return NotificationData.Type.IDLE
	return 0

static func select_notification_kinds_by_priority(kinds: Array, maximum: int = 2) -> Array:
	var ordered := kinds.duplicate()
	ordered.sort_custom(func(a: String, b: String) -> bool:
		return get_notification_priority(a) > get_notification_priority(b)
	)
	return ordered.slice(0, mini(maximum, ordered.size()))

func _create_button(data: Dictionary) -> BaseButton:
	var kind := str(data.kind)
	var button: BaseButton
	var is_upgrade := kind == "upgrade"
	if is_upgrade:
		# Keep a generous 42px touch target while rendering the helmet artwork
		# at exactly half its former 42px on-screen size.
		var marker := TextureButton.new()
		marker.texture_normal = null
		marker.texture_hover = null
		marker.texture_pressed = null
		marker.texture_disabled = null
		marker.ignore_texture_size = true
		marker.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		button = marker
	else:
		button = NotificationVisualScript.new() as Button
	button.name = "BuildingNotice_%s_%s" % [str(data.building.building_id), kind]
	var button_size := Vector2(42.0, 42.0) if is_upgrade else PRODUCT_BUTTON_SIZE
	button.custom_minimum_size = button_size
	button.size = button_size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.z_index = 40
	if is_upgrade:
		var helmet := TextureRect.new()
		helmet.name = "UpgradeHelmetArtwork"
		helmet.texture = load("res://assets/icons/hard_hat_3d.png") as Texture2D
		helmet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		helmet.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		helmet.size = Vector2(21.0, 21.0)
		helmet.position = (button_size - helmet.size) * 0.5
		helmet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(helmet)
		var ready_badge := Panel.new()
		ready_badge.name = "UpgradeReadyBadge"
		ready_badge.position = Vector2(24.0, 2.0)
		ready_badge.size = Vector2(17.0, 17.0)
		ready_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge_style := StyleBoxFlat.new()
		badge_style.bg_color = Color("#20B86B")
		badge_style.border_color = Color("#F3FFF7")
		badge_style.set_border_width_all(1.5)
		badge_style.set_corner_radius_all(9)
		badge_style.shadow_color = Color(0.02, 0.12, 0.07, 0.58)
		badge_style.shadow_size = 5
		badge_style.shadow_offset = Vector2(0.0, 2.0)
		ready_badge.add_theme_stylebox_override("panel", badge_style)
		var checkmark := Label.new()
		checkmark.name = "Checkmark"
		checkmark.text = "✓"
		checkmark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		checkmark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		checkmark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		checkmark.add_theme_font_size_override("font_size", 12)
		checkmark.add_theme_color_override("font_color", Color.WHITE)
		checkmark.add_theme_color_override("font_shadow_color", Color("#145B39"))
		checkmark.add_theme_constant_override("shadow_offset_x", 1)
		checkmark.add_theme_constant_override("shadow_offset_y", 1)
		checkmark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ready_badge.add_child(checkmark)
		button.add_child(ready_badge)
		_set_upgrade_ready_badge(button, bool(data.get("stock_ready", false)))
	if not is_upgrade:
		var style := StyleBoxFlat.new()
		match kind:
			"storage_full": style.bg_color = Color("#FFE1DD")
			"needs_materials": style.bg_color = Color("#E7F0FF")
			"idle": style.bg_color = Color("#E8F4FF")
			_: style.bg_color = Color("#FFF7D8")
		style.border_color = Color("#E3B83E") if kind == "product" else Color("#7898B5")
		style.set_border_width_all(3)
		style.set_corner_radius_all(18)
		style.shadow_color = Color(0.02, 0.08, 0.12, 0.38)
		style.shadow_size = 9
		style.content_margin_left = 7
		style.content_margin_right = 7
		style.content_margin_top = 5
		style.content_margin_bottom = 5
		button.add_theme_stylebox_override("normal", style)
		var hover := style.duplicate() as StyleBoxFlat
		hover.bg_color = Color("#FFFFFF")
		button.add_theme_stylebox_override("hover", hover)

	if kind in ["product", "storage_full"]:
		var component = data.building.production_component
		var icon := Icons.make_item_icon("raw" if component.is_factory else "crafted", str(data.item_id), Vector2(52, 52))
		icon.name = "NotificationIcon"
		icon.size = Vector2(52, 52)
		icon.position = Vector2(15, 10)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(icon)
	elif kind in ["idle", "needs_materials"]:
		var label := Label.new()
		label.text = "Zzz" if kind == "idle" else "!"
		label.add_theme_font_size_override("font_size", 28)
		label.add_theme_color_override("font_color", Color("#36516E"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.position = Vector2(15, 10)
		label.size = Vector2(52, 52)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(label)

	if kind in ["product", "storage_full"]:
		var count := Label.new()
		count.name = "Count"
		count.text = "×%d" % data.slots.size()
		count.position = Vector2(42, 2)
		count.size = Vector2(36, 25)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count.add_theme_font_size_override("font_size", 17)
		count.add_theme_color_override("font_color", Color("#3C2C0B"))
		count.add_theme_color_override("font_shadow_color", Color("#FFFFFF"))
		count.add_theme_constant_override("shadow_offset_x", 1)
		count.add_theme_constant_override("shadow_offset_y", 1)
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(count)

	match kind:
		"product", "storage_full":
			button.tooltip_text = "Tap to collect %s" % _item_name(str(data.item_id))
			button.pressed.connect(_on_product_pressed.bind(str(data.building.building_id), str(data.item_id)))
		"upgrade":
			button.tooltip_text = "Tap to view upgrade requirements"
			button.pressed.connect(_on_upgrade_pressed.bind(str(data.building.building_id)))
		"needs_materials":
			button.tooltip_text = str(data.get("missing_text", "Missing materials — tap to view requirements"))
			button.pressed.connect(_on_building_attention_pressed.bind(str(data.building.building_id)))
		_:
			button.tooltip_text = "Building is idle — tap to open production"
			button.pressed.connect(_on_building_attention_pressed.bind(str(data.building.building_id)))
	return button

func _set_upgrade_ready_badge(button: Control, ready: bool) -> void:
	if not is_instance_valid(button):
		return
	var badge := button.get_node_or_null("UpgradeReadyBadge") as Control
	if is_instance_valid(badge):
		badge.visible = ready


func _update_positions() -> void:
	if _residential_focus_mode:
		for entry in _entries.values():
			var focused_button: Control = entry.get("button")
			if is_instance_valid(focused_button):
				focused_button.hide()
		for anchor in _world_anchors.values():
			if is_instance_valid(anchor):
				anchor.hide()
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		for entry in _entries.values():
			var button: Control = entry.get("button")
			if is_instance_valid(button):
				button.hide()
		return
	var grouped: Dictionary = {}
	for entry in _entries.values():
		var building = entry.get("building")
		var button: Control = entry.get("button")
		if not is_instance_valid(building) or not is_instance_valid(button):
			continue
		var building_id := str(building.building_id)
		if not grouped.has(building_id):
			grouped[building_id] = []
		var list: Array = grouped[building_id]
		list.append(entry)
		grouped[building_id] = list
	var viewport_size := get_viewport().get_visible_rect().size
	for building_id in grouped:
		var entries: Array = grouped[building_id]
		var building = entries[0].get("building")
		var cached_anchor: Variant = entries[0].get("roof_anchor", null)
		var anchor: Vector3 = cached_anchor if cached_anchor is Vector3 else _get_roof_anchor(building)
		if camera.is_position_behind(anchor):
			for entry in entries:
				entry.button.hide()
			continue
		var screen := camera.unproject_position(anchor)
		var button_sizes: Array[Vector2] = []
		var total_width := 0.0
		for index in range(entries.size()):
			var entry_kind := str(entries[index].get("kind", ""))
			var entry_size := Vector2(42.0, 42.0) if entry_kind == "upgrade" else PRODUCT_BUTTON_SIZE
			button_sizes.append(entry_size)
			total_width += entry_size.x
		if entries.size() > 1:
			total_width += float(entries.size() - 1) * BUTTON_GAP
		var cursor_x := screen.x - total_width * 0.5
		for index in range(entries.size()):
			var button: Control = entries[index].button
			var button_size: Vector2 = button_sizes[index]
			var x := clampf(cursor_x, 6.0, maxf(6.0, viewport_size.x - button_size.x - 6.0))
			var y := clampf(screen.y - button_size.y - 6.0, 6.0, maxf(6.0, viewport_size.y - button_size.y - 6.0))
			button.size = button_size
			if button.has_method("set_anchor_position"):
				button.call("set_anchor_position", Vector2(x, y))
			else:
				button.position = Vector2(x, y)
			if button.has_method("set_lod_distance"):
				button.call("set_lod_distance", camera.global_position.distance_to(anchor))
			button.show()
			cursor_x += button_size.x + BUTTON_GAP

func _get_roof_anchor(building: Node3D) -> Vector3:
	if not is_instance_valid(building):
		return Vector3.ZERO

	# Headless tests have no renderer-backed roof bounds. Return the same
	# deterministic fallback anchor without querying Mesh resources at all.
	if DisplayServer.get_name() == "headless":
		var headless_origin := building.global_position if building.is_inside_tree() else building.position
		return Vector3(headless_origin.x, headless_origin.y + 6.65 + float(building.get("upgrade_stage")) * 0.35, headless_origin.z)

	# GameplaySmoke deliberately creates temporary buildings outside the live
	# scene tree. global_position/global_transform are not valid until they are
	# attached, so use the authored local origin for those test-only objects.
	var building_origin := building.global_position if building.is_inside_tree() else building.position
	var roof_y := building_origin.y + 5.5 + float(building.get("upgrade_stage")) * 0.35

	# The dummy headless renderer does not provide mesh RIDs. Calling Mesh.get_aabb()
	# there forwards a null RID to mesh_get_surface_count and floods CI with engine
	# errors. Production rendering still measures the actual roof bounds.
	if DisplayServer.get_name() != "headless" and building.is_inside_tree():
		var mesh_root := building.get_node_or_null("MeshRoot")
		if is_instance_valid(mesh_root):
			for node in mesh_root.find_children("*", "MeshInstance3D", true, false):
				var mesh_instance := node as MeshInstance3D
				if not is_instance_valid(mesh_instance) or not mesh_instance.is_inside_tree():
					continue
				var mesh := mesh_instance.mesh
				if not is_instance_valid(mesh):
					continue
				var bounds: AABB = mesh_instance.global_transform * mesh.get_aabb()
				roof_y = maxf(roof_y, bounds.end.y)
	return Vector3(building_origin.x, roof_y + 1.15, building_origin.z)

func _on_product_pressed(building_id: String, item_id: String) -> void:
	var building = BuildManager.buildings.get(building_id)
	if not is_instance_valid(building) or not is_instance_valid(building.production_component):
		return
	var component = building.production_component
	var collected := 0
	var blocked := false
	for slot_index in range(component.get_slot_count()):
		var slot: Dictionary = component.get_slot(slot_index)
		if slot.is_empty() or not bool(slot.get("ready", false)) or str(slot.get("item_id", "")) != item_id:
			continue
		if component.collect(slot_index):
			collected += 1
		else:
			blocked = true
			break
	if is_instance_valid(_hud) and _hud.has_method("_on_building_notification_collected"):
		_hud.call("_on_building_notification_collected", building_id, item_id, collected, blocked)
	_sync_notifications()

func _on_upgrade_pressed(building_id: String) -> void:
	var building = BuildManager.buildings.get(building_id)
	if not is_instance_valid(building) or not is_instance_valid(_hud):
		return
	if str(building.definition.get("category", "")) == "residential":
		if not building.has_method("has_residential_upgrade_path") or not building.has_residential_upgrade_path():
			return
		if _hud.has_method("open_residential_panel"):
			_hud.call("open_residential_panel", building)
	elif bool(building.upgrade_ready) and _hud.has_method("open_building_upgrade_panel"):
		_hud.call("open_building_upgrade_panel", building)

func _on_building_attention_pressed(building_id: String) -> void:
	var building = BuildManager.buildings.get(building_id)
	if not is_instance_valid(building) or not is_instance_valid(_hud):
		return
	if is_instance_valid(building.production_component) and _hud.has_method("open_production_panel"):
		_hud.call("open_production_panel", building)

func _item_name(item_id: String) -> String:
	return str(ProductionManager.get_item_definition(item_id).get("name", item_id.capitalize()))

func _entry_key(building_id: String, kind: String, item_id: String) -> String:
	return "%s|%s|%s" % [building_id, kind, item_id]

static func get_ready_product_groups(component: Node) -> Dictionary:
	var groups: Dictionary = {}
	if not is_instance_valid(component):
		return groups
	for slot_index in range(component.get_slot_count()):
		var slot: Dictionary = component.get_slot(slot_index)
		if slot.is_empty() or not bool(slot.get("ready", false)):
			continue
		var item_id := str(slot.get("item_id", ""))
		if item_id.is_empty():
			continue
		if not groups.has(item_id):
			groups[item_id] = []
		var slots: Array = groups[item_id]
		slots.append(slot_index)
		groups[item_id] = slots
	return groups
