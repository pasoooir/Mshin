extends Control

func _is_admin_session() -> bool:
	var account_manager := get_node_or_null("/root/PlayerAccountManager")
	return account_manager != null and account_manager.get("is_admin") == true
const Icons = preload("res://scripts/ui/Icons.gd")
const NO_TILE := Vector2i(999, 999)
const COMPACT_LAYOUT_MAX_WIDTH := 720.0
const PANEL_MAX_WIDTH := 820.0
const PANEL_MAX_HEIGHT := 500.0
const MOBILE_LANDSCAPE_MAX_WIDTH := 580.0
const MOBILE_LANDSCAPE_MAX_HEIGHT := 340.0
const MOBILE_PORTRAIT_MAX_WIDTH := 430.0
const MOBILE_PORTRAIT_MAX_HEIGHT := 440.0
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
var _selected_plot_refresh_scheduled := false

static func is_compact_viewport(viewport_size: Vector2) -> bool:
	return minf(viewport_size.x, viewport_size.y) < 600.0 or viewport_size.x < COMPACT_LAYOUT_MAX_WIDTH

static func get_panel_bounds(viewport_size: Vector2) -> Vector2:
	var compact := is_compact_viewport(viewport_size)
	if not compact:
		return Vector2(minf(viewport_size.x - 48.0, PANEL_MAX_WIDTH), minf(viewport_size.y - 56.0, PANEL_MAX_HEIGHT))
	if viewport_size.x >= viewport_size.y:
		return Vector2(minf(viewport_size.x - 24.0, MOBILE_LANDSCAPE_MAX_WIDTH), minf(viewport_size.y - 16.0, MOBILE_LANDSCAPE_MAX_HEIGHT))
	return Vector2(minf(viewport_size.x - 24.0, MOBILE_PORTRAIT_MAX_WIDTH), minf(viewport_size.y - 24.0, MOBILE_PORTRAIT_MAX_HEIGHT))

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 180
	if not StorageManager.storage_changed.is_connected(_on_storage_changed): StorageManager.storage_changed.connect(_on_storage_changed)
	if not GameManager.level_changed.is_connected(_on_level_changed): GameManager.level_changed.connect(_on_level_changed)
	if not EconomyManager.sim_cash_changed.is_connected(_on_sim_cash_changed): EconomyManager.sim_cash_changed.connect(_on_sim_cash_changed)
	if not LandExpansionManager.land_changed.is_connected(_on_land_changed): LandExpansionManager.land_changed.connect(_on_land_changed)
	if not get_viewport().size_changed.is_connected(_on_viewport_size_changed): get_viewport().size_changed.connect(_on_viewport_size_changed)
	hide()

func open_panel(tile: Vector2i = NO_TILE) -> void:
	selected_tile = NO_TILE
	_rebuild_panel()
	# Populate all selected-plot data and create its world highlight before the
	# dialog becomes visible, avoiding the blank first-frame panel.
	if tile != NO_TILE and LandExpansionManager.get_tile_state(tile) in ["available", "level_locked"]:
		_select_tile(tile)
	else:
		_set_world_expansion_preview(true)
	show()
	if not _is_admin_session() and GameManager.level < LandExpansionManager.MIN_EXPANSION_LEVEL:
		advisor_requested.emit("City Land Expansion", "Land expansion unlocks at Mayor Level %d. Your current Level is %d." % [LandExpansionManager.MIN_EXPANSION_LEVEL, GameManager.level], "Earn XP to reach Level %d." % LandExpansionManager.MIN_EXPANSION_LEVEL)

func _set_world_expansion_preview(active: bool) -> void:
	var world := get_tree().root.get_node_or_null("Main/World/WorldPresentation")
	if not is_instance_valid(world):
		return
	# The ownership/availability mesh is already built during world startup.
	# Rebuilding every parcel just to select a directly tapped tile caused
	# multi-second stalls on mobile. A selected plot gets its own lightweight
	# highlight; only the empty toolbar picker needs the global amber preview.
	if world.has_method("set_expansion_preview_visible") and (not active or selected_tile == NO_TILE):
		world.set_expansion_preview_visible(active and selected_tile == NO_TILE)
	if world.has_method("set_selected_expansion_tile"):
		world.set_selected_expansion_tile(selected_tile if active else NO_TILE)

func _close_panel() -> void:
	_set_world_expansion_preview(false)
	selected_tile = NO_TILE
	hide()

func _on_storage_changed() -> void:
	_schedule_selected_plot_refresh()
func _on_sim_cash_changed(_new_amount: int) -> void:
	_schedule_selected_plot_refresh()

func _schedule_selected_plot_refresh() -> void:
	if not is_visible_in_tree() or selected_tile == NO_TILE or _selected_plot_refresh_scheduled:
		return
	_selected_plot_refresh_scheduled = true
	call_deferred("_refresh_selected_plot_after_signals")

func _refresh_selected_plot_after_signals() -> void:
	_selected_plot_refresh_scheduled = false
	if is_visible_in_tree() and selected_tile != NO_TILE:
		_select_tile(selected_tile, false)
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
		_set_world_expansion_preview(false)

func _rebuild_panel() -> void:
	_last_layout_compact = is_compact_viewport(get_viewport_rect().size)
	for child in get_children(): child.free()
	var compact := _last_layout_compact
	var shade := ColorRect.new()
	shade.name = "LandExpansionBackdrop"
	shade.color = Color(0.015, 0.025, 0.035, 0.70)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	var panel := PanelContainer.new()
	panel.name = "LandExpansionDialog"
	var viewport_size := get_viewport_rect().size
	var panel_bounds := get_panel_bounds(viewport_size)
	var panel_width := panel_bounds.x
	var panel_height := panel_bounds.y
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -panel_width * 0.5
	panel.offset_right = panel_width * 0.5
	panel.offset_top = -panel_height * 0.5
	panel.offset_bottom = panel_height * 0.5
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#F2F8FC")
	style.border_color = Color("#D9E8EF")
	style.set_border_width_all(2)
	style.set_corner_radius_all(24)
	style.shadow_color = Color(0.0, 0.02, 0.05, 0.42)
	style.shadow_size = 18
	style.content_margin_left = 14 if compact else 24
	style.content_margin_right = 14 if compact else 24
	style.content_margin_top = 10 if compact else 16
	style.content_margin_bottom = 10 if compact else 16
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 5 if compact else 11)
	panel.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := Label.new()
	title.text = "EXPAND CITY AREA"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 19 if compact else 25)
	title.add_theme_color_override("font_color", Color("#7398AD"))
	header.add_child(title)
	var close := Button.new()
	close.text = "×"
	close.custom_minimum_size = Vector2(38, 34) if compact else Vector2(44, 42)
	close.add_theme_font_size_override("font_size", 26 if compact else 30)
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
	requirements_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	requirements_row.add_theme_constant_override("separation", 10 if compact else 24)
	layout.add_child(requirements_row)
	status_label = Label.new()
	status_label.name = "ExpansionStatus"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 10 if compact and viewport_size.x >= viewport_size.y else (12 if compact else 15))
	status_label.add_theme_color_override("font_color", Color("#405B6C"))
	layout.add_child(status_label)
	wallet_button = Button.new()
	wallet_button.name = "OpenExpansionWallet"
	wallet_button.text = "GET MISSING PARTS  ·  SIMCASH"
	wallet_button.custom_minimum_size.y = 32 if compact else 48
	wallet_button.add_theme_font_size_override("font_size", 12 if compact else 16)
	wallet_button.pressed.connect(_open_wallet)
	layout.add_child(wallet_button)
	confirm_button = Button.new()
	confirm_button.name = "ConfirmLandExpansion"
	confirm_button.text = "✓   EXPAND"
	confirm_button.custom_minimum_size.y = 38 if compact else 58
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
	# Render the inventory row on the first frame after a plot is selected.
	requirements_row.show()
	requirement_label.show()
	wallet_button.hide()
	var cost: Dictionary = LandExpansionManager.get_tile_cost(tile)
	selection_label.text = "PLOT  %d, %d     ·     %d m²" % [tile.x, tile.y, LandExpansionManager.get_tile_area_square_meters()]
	requirement_label.text = "BULLDOZER PARTS  ·  IN STORAGE / REQUIRED"
	for child in requirements_row.get_children(): child.free()
	var all_items_ready := true
	for item_id in LandExpansionManager.EXPANSION_ITEM_IDS:
		var required := int(cost[item_id])
		var owned := StorageManager.get_count(str(item_id))
		var group := VBoxContainer.new()
		group.name = "ExpansionRequirement_%s" % str(item_id)
		group.alignment = BoxContainer.ALIGNMENT_CENTER
		group.add_theme_constant_override("separation", 3)
		var item_icon := Icons.make_item_icon("special", str(item_id), Vector2(64, 64) if _last_layout_compact and get_viewport_rect().size.x >= get_viewport_rect().size.y else (Vector2(84, 84) if _last_layout_compact else Vector2(128, 128)))
		item_icon.name = "ExpansionPartIcon"
		group.add_child(item_icon)
		var count := Label.new()
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count.text = "%d/%d" % [mini(owned, required), required]
		count.add_theme_font_size_override("font_size", 14 if _last_layout_compact else 19)
		count.add_theme_color_override("font_color", Color("#17364A") if owned >= required else Color("#C45D58"))
		group.add_child(count)
		var check := Label.new()
		check.name = "RequirementCheck"
		check.text = "✓" if owned >= required else "+"
		check.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		check.add_theme_font_size_override("font_size", 23 if _last_layout_compact else 27)
		check.add_theme_color_override("font_color", Color("#66B83F") if owned >= required else Color("#D59A2A"))
		group.add_child(check)
		if owned < required and not _is_admin_session() and GameManager.level >= LandExpansionManager.MIN_EXPANSION_LEVEL:
			var buy_one := Button.new()
			buy_one.name = "BuyMissing_%s" % str(item_id)
			buy_one.text = "+ 24"
			buy_one.tooltip_text = "Buy one %s for 24 SimCash" % str(item_id).replace("_", " ")
			buy_one.custom_minimum_size = Vector2(64, 26) if _last_layout_compact else Vector2(76, 34)
			buy_one.add_theme_font_size_override("font_size", 12 if _last_layout_compact else 14)
			buy_one.pressed.connect(_buy_missing_part.bind(str(item_id)))
			group.add_child(buy_one)
		requirements_row.add_child(group)
		all_items_ready = _is_admin_session() or (all_items_ready and owned >= required)
	var error := LandExpansionManager.get_tile_error(tile)
	if error.is_empty():
		status_label.text = "All parts ready. You can expand this land."
	elif error.begins_with("Reach Mayor Level"):
		status_label.text = error
	else:
		status_label.text = "Get missing parts with SimCash or through Global Trade."
	if notify_advisor and error.begins_with("Reach Mayor Level"):
		advisor_requested.emit("Land plot (%d, %d)" % [tile.x, tile.y], error, "Earn XP to reach Mayor Level %d." % LandExpansionManager.MIN_EXPANSION_LEVEL)
	wallet_button.visible = not _is_admin_session() and not all_items_ready and GameManager.level >= LandExpansionManager.MIN_EXPANSION_LEVEL and EconomyManager.sim_cash < SIMCASH_ITEM_PRICE
	status_label.visible = not wallet_button.visible
	wallet_button.text = "ADD SIMCASH  ·  BALANCE %d" % EconomyManager.sim_cash
	confirm_button.disabled = selected_tile == Vector2i(999, 999)
	confirm_button.disabled = confirm_button.disabled or not LandExpansionManager.can_expand_tile(selected_tile)
	_set_world_expansion_preview(true)

func _buy_missing_part(item_id: String) -> void:
	if selected_tile == NO_TILE or (not _is_admin_session() and GameManager.level < LandExpansionManager.MIN_EXPANSION_LEVEL):
		return
	var cost: Dictionary = LandExpansionManager.get_tile_cost(selected_tile)
	var required := int(cost.get(item_id, 0))
	var owned := StorageManager.get_count(item_id)
	if required <= owned:
		_select_tile(selected_tile, false)
		return
	var result: Dictionary = EconomyManager.buy_special_item_with_simcash(item_id, SIMCASH_ITEM_PRICE, LandExpansionManager.MIN_EXPANSION_LEVEL)
	if not bool(result.get("success", false)):
		var reason := "Unable to purchase this part."
		match str(result.get("reason", "")):
			"insufficient_simcash":
				reason = "Not enough SimCash. Open the wallet using the + button."
			"warehouse_capacity":
				reason = "City Storage is full. Free one slot before purchasing."
			"item_locked":
				reason = "Reach Mayor Level %d to purchase expansion parts." % LandExpansionManager.MIN_EXPANSION_LEVEL
		advisor_requested.emit("Bulldozer part", reason, "Resolve the requirement and try again.")
		return
	_select_tile(selected_tile, false)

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
	_set_world_expansion_preview(false)
	status_label.text = "LAND EXPANDED SUCCESSFULLY"
	confirm_button.disabled = true
