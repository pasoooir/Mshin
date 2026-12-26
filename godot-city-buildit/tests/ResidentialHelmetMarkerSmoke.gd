extends SceneTree

const NotificationLayerScript = preload("res://scripts/ui/BuildingNotificationLayer.gd")
const BuildingScript = preload("res://scripts/buildings/Building.gd")

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var layer = NotificationLayerScript.new()
	var building = BuildingScript.new()
	building.building_id = "helmet-marker-smoke-home"
	var marker := layer._create_button({
		"kind": "upgrade",
		"building": building,
		"stock_ready": false
	}) as TextureButton
	if marker == null:
		push_error("[ResidentialHelmetMarkerSmoke] Residential upgrade marker was not created.")
		quit(1)
		return
	root.add_child(marker)
	if marker.custom_minimum_size != Vector2(42.0, 42.0) or marker.size != Vector2(42.0, 42.0):
		push_error("[ResidentialHelmetMarkerSmoke] Marker must retain a 42px touch target.")
		quit(1)
		return
	var helmet := marker.get_node_or_null("UpgradeHelmetArtwork") as TextureRect
	if helmet == null or helmet.texture == null or helmet.size != Vector2(21.0, 21.0):
		push_error("[ResidentialHelmetMarkerSmoke] Helmet artwork must be visible at exactly 50% of its former size.")
		quit(1)
		return
	var badge := marker.get_node_or_null("UpgradeReadyBadge") as Panel
	var checkmark := marker.find_child("Checkmark", true, false) as Label
	if badge == null or checkmark == null or badge.visible or checkmark.text != "✓":
		push_error("[ResidentialHelmetMarkerSmoke] Ready check badge must exist but remain hidden while materials are missing.")
		quit(1)
		return
	var badge_style := badge.get_theme_stylebox("panel") as StyleBoxFlat
	if badge_style == null or badge_style.shadow_size < 1 or badge_style.border_color.a <= 0.0:
		push_error("[ResidentialHelmetMarkerSmoke] Ready badge must have a visible border and soft shadow.")
		quit(1)
		return
	layer._set_upgrade_ready_badge(marker, true)
	if not badge.visible:
		push_error("[ResidentialHelmetMarkerSmoke] Check badge did not appear when all upgrade materials became available.")
		quit(1)
		return
	layer._set_upgrade_ready_badge(marker, false)
	if badge.visible:
		push_error("[ResidentialHelmetMarkerSmoke] Check badge remained visible after upgrade materials became unavailable.")
		quit(1)
		return
	print("[ResidentialHelmetMarkerSmoke] PASS")
	marker.queue_free()
	building.free()
	layer.free()
	await process_frame
	quit(0)
