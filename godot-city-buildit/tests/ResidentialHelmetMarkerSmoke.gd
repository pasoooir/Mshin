extends SceneTree

const NOTIFICATION_LAYER_PATH := "res://scripts/ui/BuildingNotificationLayer.gd"
const GAMEPLAY_SMOKE_PATH := "res://tests/GameplaySmoke.gd"

func _initialize() -> void:
	var notification_source := _read_source(NOTIFICATION_LAYER_PATH)
	var gameplay_source := _read_source(GAMEPLAY_SMOKE_PATH)
	if notification_source.is_empty() or gameplay_source.is_empty():
		quit(1)
		return

	var required_notification_contracts := [
		'var button_size := Vector2(42.0, 42.0) if is_upgrade else PRODUCT_BUTTON_SIZE',
		'helmet.name = "UpgradeHelmetArtwork"',
		'helmet.texture = load("res://assets/icons/hard_hat_3d.png") as Texture2D',
		'helmet.size = Vector2(26.25, 26.25)',
		'ready_badge.name = "UpgradeReadyBadge"',
		'badge_style.bg_color = Color("#20B86B")',
		'badge_style.set_border_width_all(2)',
		'badge_style.shadow_size = 5',
		'checkmark.text = "✓"',
		'_set_upgrade_ready_badge(button, bool(data.get("stock_ready", false)))',
		'badge.visible = ready'
	]
	for contract in required_notification_contracts:
		if not notification_source.contains(contract):
			push_error("[ResidentialHelmetMarkerSmoke] Missing notification contract: " + contract)
			quit(1)
			return

	var required_gameplay_contracts := [
		'var marker_helmet := marker_button.get_node_or_null("UpgradeHelmetArtwork") as TextureRect',
		'marker_helmet.size == Vector2(26.25, 26.25)',
		'var marker_ready_badge := marker_button.get_node_or_null("UpgradeReadyBadge") as Panel',
		'marker_ready_badge.visible',
		'not marker_ready_badge.visible',
		'var next_stage_ready_badge := next_stage_button.get_node_or_null("UpgradeReadyBadge") as Panel'
	]
	for contract in required_gameplay_contracts:
		if not gameplay_source.contains(contract):
			push_error("[ResidentialHelmetMarkerSmoke] Missing live gameplay regression assertion: " + contract)
			quit(1)
			return

	print("[ResidentialHelmetMarkerSmoke] PASS")
	quit(0)


func _read_source(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("[ResidentialHelmetMarkerSmoke] Cannot open " + path)
		return ""
	var source := file.get_as_text()
	file.close()
	return source
