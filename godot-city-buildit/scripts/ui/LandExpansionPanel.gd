extends Control
const Icons = preload("res://scripts/ui/Icons.gd")
const NO_TILE := Vector2i(999, 999)
const COMPACT_LAYOUT_MAX_WIDTH := 720.0
const SIMCASH_ITEM_PRICE := 24
signal advisor_requested(item_title: String, reason: String, next_step: String)
var selected_tile := NO_TILE
var requirement_label: Label
var confirm_button: Button
var selection_label: Label
var status_label: Label
var requirements_row: HBoxContainer
var wallet_button: Button
var _last_layout_compact := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 180
	if not StorageManager.storage_changed.is_connected(_on_storage_changed): StorageManager.storage_changed.connect(_on_storage_changed)
	if not GameManager.level_changed.is_connected(_on_level_changed): GameManager.level_changed.connect(_on_level_changed)
	if not LandExpansionManager.land_changed.is_connected(_on_land_changed): LandExpansionManager.land_changed.connect(_on_land_changed)
	if not get_viewport().size_changed.is_connected(_on_viewport_size_changed): get_viewport().size_changed.connect(_on_viewport_size_changed)
	hide()

func open_panel(tile: Vector2i = NO_TILE) -> void:
	selected_tile = NO_TILE
	_rebuild_panel()
	show()
	_set_world_expansion_preview(true)
	if tile != NO_TILE and LandExpansionManager.get_tile_state(tile) in ["available", "level_locked"]:
		_select_tile(tile)
	if GameManager.level < LandExpansionManager.MIN_EXPANSION_LEVEL:
		advisor_requested.emit("City Land Expansion", "Land expansion unlocks at Mayor Level %d. Your current Level is %d." % [LandExpansionManager.MIN_EXPANSION_LEVEL, GameManager.level], "Earn XP to reach Level %d." % LandExpansionManager.MIN_EXPANSION_LEVEL)

func _set_world_expansion_preview(active: bool) -> void:
	var world := get_tree().root.get_node_or_null("Main/World/WorldPresentation")
	if is_instance_valid(world) and world.has_method("set_expansion_preview_visible"): world.set_expansion_preview_visible(active)
	if is_instance_valid(world) and world.has_method("set_selected_expansion_tile"): world.set_selected_expansion_tile(selected_tile if active else NO_TILE)

func _close_panel() -> void:
	_set_world_expansion_preview(false)
	selected_tile = NO_TILE
	hide()

func _on_storage_changed() -> void:
	if is_visible_in_tree() and selected_tile != NO_TILE: _select_tile(selected_tile, false)
func _on_level_changed(_level: int) -> void:
	if is_visible_in_tree(): _rebuild_preserving_selection()
func _on_land_changed() -> void:
	if is_visible_in_tree(): _rebuild_preserving_selection()
func _on_viewport_size_changed() -> void:
	if is_visible_in_tree(): call_deferred("_rebuild_preserving_selection")

func _rebuild_preserving_selection() -> void:
	var previous := selected_tile
	_rebuild_panel()
	if previous != NO_TILE and LandExpansionManager.get_tile_state(previous) in ["available", "level_locked"]:
		_select_tile(previous, false)
	else:
		selected_tile = NO_TILE
		_set_world_expansion_preview(true)

func _rebuild_panel() -> void:
	_last_layout_compact = get_viewport_rect().size.x < COMPACT_LAYOUT_MAX_WIDTH
	for child in get_children(): child.queue_free()
	var compact := _last_layout_compact
	var shade := ColorRect.new()
	shade.name = "LandExpansionBackdrop"
	shade.color = Color(0.015, 0.025, 0.035, 0.70)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	var panel := PanelContainer.new()
	panel.name = "LandExpansionDialog"
	panel.anchor_left = 0.06
	panel.anchor_right = 0.94
	panel.anchor_top = 0.18 if compact else 0.20
	panel.anchor_bottom = 0.84 if compact else 0.82
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#F2F8FC")
	style.border_color = Color("#D9E8EF")
	style.set_border_width_all(2)
	style.set_corner_radius_all(24)
	style.shadow_color = Color(0.0, 0.02, 0.05, 0.42)
	style.shadow_size = 18
	style.content_margin_left = 18 if compact else 30
	style.content_margin_right = 18 if compact else 30
	style.content_margin_top = 14 if compact else 22
	style.content_margin_bottom = 16 if compact else 22
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10 if compact else 16)
	panel.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := Label.new()
	title.text = "EXPAND CITY AREA"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22 if compact else 30)
	title.add_theme_color_override("font_color", Color("#7398AD"))
	header.add_child(title)
	var close := Button.new()
	close.text = "×"
	close.custom_minimum_size = Vector2(44, 42)
	close.add_theme_font_size_override("font_size", 30)
	close.pressed.connect(_close_panel)
	header.add_child(close)
	selection_label = Label.new()
	selection_label.name = "ExpansionSelection"
	selection_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	selection_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	selection_label.add_theme_font_size_override("font_size", 15 if compact else 18)
	selection_label.add_theme_color_override("font_color", Color("#34566A"))
	layout.add_child(selection_label)
	requirement_label = Label.new()
	requirement_label.name = "ExpansionRequirements"
	requirement_label.text = "Collect the three bulldozer parts to unlock this plot."
	requirement_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	requirement_label.add_theme_font_size_override("font_size", 13 if compact else 15)
	requirement_label.add_theme_color_override("font_color", Color("#526D7D"))
	layout.add_child(requirement_label)
	requirements_row = HBoxContainer.new()
	requirements_row.name = "ExpansionItemInventory"
	requirements_row.alignment = BoxContainer.ALIGNMENT_CENTER
	requirements_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	requirements_row.add_theme_constant_override("separation", 12 if compact else 28)
	layout.add_child(requirements_row)
	status_label = Label.new()
	status_label.name = "ExpansionStatus"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 13 if compact else 15)
	status_label.add_theme_color_override("font_color", Color("#405B6C"))
	layout.add_child(status_label)
	wallet_button = Button.new()
	wallet_button.name = "OpenExpansionWallet"
	wallet_button.text = "GET MISSING PARTS  ·  SIMCASH"
	wallet_button.custom_minimum_size.y = 42 if compact else 48
	wallet_button.add_theme_font_size_override("font_size", 14 if compact else 16)
	wallet_button.pressed.connect(_open_wallet)
	layout.add_child(wallet_button)
	confirm_button = Button.new()
	confirm_button.name = "ConfirmLandExpansion"
	confirm_button.text = "✓   EXPAND"
	confirm_button.custom_minimum_size.y = 50 if compact else 58
	confirm_button.add_theme_font_size_override("font_size", 18 if compact else 21)
	confirm_button.pressed.connect(_confirm_expansion)
	layout.add_child(confirm_button)
	_refresh_empty_state()

func _refresh_empty_state() -> void:
	if selected_tile == NO_TILE:
		selection_label.text = "Tap a highlighted free plot on the map"
		status_label.text = "Select the exact land parcel you want to add to your city."
		requirements_row.hide()
		requirement_label.hide()
		wallet_button.hide()
		confirm_button.disabled = true
	else:
		requirements_row.show()
		requirement_label.show()

func _select_tile(tile: Vector2i, notify_advisor: bool = true) -> void:
	selected_tile = tile
	var cost: Dictionary = LandExpansionManager.get_tile_cost(tile)
	selection_label.text = "PLOT  %d, %d     ·     %d m²" % [tile.x, tile.y, LandExpansionManager.get_tile_area_square_meters()]
	requirement_label.text = "BULLDOZER PARTS  ·  IN STORAGE / REQUIRED"
	for child in requirements_row.get_children(): child.queue_free()
	var all_items_ready := true
	for item_id in LandExpansionManager.EXPANSION_ITEM_IDS:
		var required := int(cost[item_id])
		var owned := StorageManager.get_count(str(item_id))
		var group := VBoxContainer.new()
		group.name = "ExpansionRequirement_%s" % str(item_id)
		group.alignment = BoxContainer.ALIGNMENT_CENTER
		group.add_theme_constant_override("separation", 3)
		group.add_child(Icons.make_item_icon("special", str(item_id), Vector2(58, 58) if _last_layout_compact else Vector2(76, 76)))
		var count := Label.new()
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count.text = "%d/%d" % [mini(owned, required), required]
		count.add_theme_font_size_override("font_size", 16 if _last_layout_compact else 19)
		count.add_theme_color_override("font_color", Color("#17364A") if owned >= required else Color("#C45D58"))
		group.add_child(count)
		var check := Label.new()
		check.name = "RequirementCheck"
		check.text = "✓" if owned >= required else "＋"
		check.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		check.add_theme_font_size_override("font_size", 27)
		check.add_theme_color_override("font_color", Color("#66B83F") if owned >= required else Color("#D59A2A"))
		group.add_child(check)
		requirements_row.add_child(group)
		all_items_ready = all_items_ready and owned >= required
	var error := LandExpansionManager.get_tile_error(tile)
	if error.is_empty():
		status_label.text = "All parts ready. You can expand this land."
	elif error.begins_with("Reach Mayor Level"):
		status_label.text = error
	else:
		status_label.text = "Get missing parts with SimCash or through Global Trade."
	if notify_advisor and error.begins_with("Reach Mayor Level"):
		advisor_requested.emit("Land plot (%d, %d)" % [tile.x, tile.y], error, "Earn XP to reach Mayor Level %d." % LandExpansionManager.MIN_EXPANSION_LEVEL)
	wallet_button.visible = not all_items_ready and GameManager.level >= LandExpansionManager.MIN_EXPANSION_LEVEL
	wallet_button.text = "GET MISSING PARTS  ·  %d SIMCASH EACH  ·  BALANCE %d" % [SIMCASH_ITEM_PRICE, EconomyManager.sim_cash]
	confirm_button.disabled = selected_tile == Vector2i(999, 999)
	confirm_button.disabled = confirm_button.disabled or not LandExpansionManager.can_expand_tile(selected_tile)
	_set_world_expansion_preview(true)

func _open_wallet() -> void:
	var hud := get_parent()
	var currency_panels := hud.get_node_or_null("TopHUD/CurrencyPanels") if is_instance_valid(hud) else null
	if is_instance_valid(currency_panels) and currency_panels.has_method("open_store"):
		currency_panels.open_store()
	else:
		advisor_requested.emit("SimCash wallet", "The SimCash store is not available right now.", "Use the + button beside your SimCash balance.")

func _confirm_expansion() -> void:
	if selected_tile == NO_TILE or not LandExpansionManager.can_expand_tile(selected_tile): return
	var tile := selected_tile
	if not LandExpansionManager.expand_tile(tile):
		var reason := LandExpansionManager.get_tile_error(tile)
		advisor_requested.emit("Land plot (%d, %d)" % [tile.x, tile.y], reason if not reason.is_empty() else "The land transaction could not be completed.", "Check expansion parts and storage, then retry.")
		_select_tile(tile)
		return
	selected_tile = NO_TILE
	_rebuild_panel()
	_set_world_expansion_preview(true)
	status_label.text = "LAND EXPANDED SUCCESSFULLY"
	confirm_button.disabled = true
