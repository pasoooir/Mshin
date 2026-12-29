extends SceneTree

const HUD_PATH := "res://scripts/ui/HUD.gd"
const BUILDING_PATH := "res://scripts/buildings/Building.gd"

func _initialize() -> void:
	var hud_file := FileAccess.open(HUD_PATH, FileAccess.READ)
	if hud_file == null:
		push_error("[ResidentialMaterialDragDropSmoke] Cannot open HUD.gd")
		quit(1)
		return
	var hud := hud_file.get_as_text()
	hud_file.close()

	var building_file := FileAccess.open(BUILDING_PATH, FileAccess.READ)
	if building_file == null:
		push_error("[ResidentialMaterialDragDropSmoke] Cannot open Building.gd")
		quit(1)
		return
	var building := building_file.get_as_text()
	building_file.close()

	var required_hud_contracts := [
		"ResidentialMaterialArtwork",
		"ResidentialMaterialIconShadow",
		"material_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST",
		"material_icon_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST",
		"material_icon_shadow.modulate = Color(0.005, 0.012, 0.022, 0.96)",
		"material_button.custom_minimum_size = Vector2(160.0, 152.0) * _ui_scale",
		"Vector2(100, 100) * _ui_scale",
		"maxi(22, _popup_font_size(20))",
		"maxi(20, _popup_font_size(18))",
		"material_name.add_theme_constant_override(\"outline_size\", 5)",
		"material_stock.add_theme_constant_override(\"outline_size\", 4)",
		"maxi(30, _popup_font_size(32))",
		"ResidentialMaterialDragPreview",
		"card.modulate.a = 0.0",
				"pointer - Vector2(_residential_drag_preview.size.x * 0.5, _residential_drag_preview.size.y + 28.0 * _ui_scale)",
		"residential_material_delivered",
		"if home.try_upgrade()",
		"func _finish_residential_material_delivery(home: Building)",
		"final_delivery_tween.tween_callback(_finish_residential_material_delivery.bind(home))",
		"upgrade.disabled = not all_materials_delivered",
		"DRAG MATERIALS TO HOME",
		"StorageManager.get_count(item_id) < int(card.get_meta(\"residential_required_amount\", 1))"
	]
	for contract in required_hud_contracts:
		if not hud.contains(contract):
			push_error("[ResidentialMaterialDragDropSmoke] Missing HUD contract: " + contract)
			quit(1)
			return
	if hud.contains("source.a * 0.62") or hud.contains("vec3(gray) * 0.72"):
		push_error("[ResidentialMaterialDragDropSmoke] Missing upgrade materials must retain full color and opacity.")
		quit(1)
		return

	var forbidden_hud_contracts := [
		"ResidentialMaterialDragTrail",
		"_residential_drag_trail",
		"delivered visually"
	]
	for contract in forbidden_hud_contracts:
		if hud.contains(contract):
			push_error("[ResidentialMaterialDragDropSmoke] Legacy drag behavior remains: " + contract)
			quit(1)
			return

	if not building.contains("StorageManager.remove_items_with_cost_batches(consumed_bom)"):
		push_error("[ResidentialMaterialDragDropSmoke] Residential upgrade must consume the complete BOM atomically.")
		quit(1)
		return

	print("[ResidentialMaterialDragDropSmoke] PASS")
	quit(0)
