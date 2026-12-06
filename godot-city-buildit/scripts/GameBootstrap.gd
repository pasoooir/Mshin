extends Node3D

func _ready() -> void:
	_report_startup_stage(69, "آماده‌سازی سیستم‌های بازی", "مدیران اقتصاد، ساخت‌وساز، تولید، ترافیک و ذخیره‌سازی فعال می‌شوند.")
	call_deferred("_restore_city")

func _report_startup_stage(progress: float, title: String, description: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (typeof window.mshinSetLoadingStage === 'function') window.mshinSetLoadingStage(%s, %s, %s);" % [
			str(progress), JSON.stringify(title), JSON.stringify(description)
		])

func _restore_city() -> void:
	_report_startup_stage(97, "بازیابی شهر ذخیره‌شده", "اطلاعات شهر، جاده‌ها، ساختمان‌ها و وضعیت پیشرفت بازیکن بازیابی می‌شود.")
	var status = get_node_or_null("HUD/StatusLabel")
	var account_ready: bool = await PlayerAccountManager.bootstrap()
	if account_ready and PlayerAccountManager.is_authenticated() and status:
		status.text = "Welcome back, Mayor #%d" % PlayerAccountManager.player_id
	SaveManager.load_game()
	_report_startup_stage(98, "تکمیل اطلاعات شهر", "ذخیرهٔ محلی بارگذاری شد؛ مسیر دسترسی اولیه و وضعیت سیستم‌های شهر بررسی می‌شود.")
	var road_system = get_node_or_null("World/RoadSystem")

	# Keep the free starter road access, but never place a sample house.
	if road_system and road_system.roads.is_empty():
		road_system.seed_starter_access(true)
	if OS.has_feature("web"):
		var camera_rig := get_node_or_null("CameraRig")
		var world_presentation := get_node_or_null("World/WorldPresentation")
		print("[WebGLWorldBootstrapDiagnostic] road_system=%s road_tiles=%d render_chunks=%d camera=%s zoom=%.2f world_visible=%s" % [
			str(is_instance_valid(road_system)),
			road_system.roads.size() if is_instance_valid(road_system) else 0,
			road_system.get("_road_render_chunks").size() if is_instance_valid(road_system) else 0,
			str(camera_rig.global_position) if is_instance_valid(camera_rig) else "missing",
			float(camera_rig.get("current_zoom")) if is_instance_valid(camera_rig) else -1.0,
			str(world_presentation.is_visible_in_tree()) if is_instance_valid(world_presentation) else "missing"
		])
		if is_instance_valid(road_system):
			print("[WebGLWorldBootstrapDiagnostic] road_system_visible=%s transform=%s" % [str(road_system.is_visible_in_tree()), str(road_system.global_transform)])
			var road_chunks: Dictionary = road_system.get("_road_render_chunks")
			for chunk_key in road_chunks.keys():
				var chunk := road_chunks[chunk_key] as MeshInstance3D
				if is_instance_valid(chunk):
					var chunk_bounds := chunk.global_transform * chunk.get_aabb() if chunk.mesh != null else AABB()
					print("[WebGLWorldBootstrapDiagnostic] road_chunk=%s visible=%s layers=%d surfaces=%d position=%s bounds=%s" % [str(chunk.name), str(chunk.is_visible_in_tree()), chunk.layers, chunk.mesh.get_surface_count() if chunk.mesh != null else 0, str(chunk.global_position), str(chunk_bounds)])

	# Remove the old automatically-generated sample house from existing saves.
	# The previous bootstrap always tried (0, 1) first on a fresh starter road.
	var old_sample := BuildManager.building_at_cell(Vector2i(0, 1))
	var removed_old_sample := false
	if is_instance_valid(old_sample) and old_sample.building_type == "residential_1" and old_sample.grid_pos == Vector2i(0, 1):
		BuildManager.unregister_building(old_sample.building_id)
		old_sample.queue_free()
		removed_old_sample = true

	if removed_old_sample:
		SaveManager.save_game()

	SaveManager.persistence_ready = true
	_report_startup_stage(99, "آماده‌سازی رابط کاربری", "اطلاعات شهر و وضعیت آموزش اولیه برای نمایش آماده می‌شوند.")
	var tutorial_guide = get_tree().current_scene.get_node_or_null("TutorialGuide") if get_tree().current_scene else null
	var tutorial_is_active := is_instance_valid(tutorial_guide) and bool(tutorial_guide.get("tutorial_enabled")) and not bool(tutorial_guide.get("completed"))
	if status and not account_ready and not tutorial_is_active:
		status.text = "Your city is ready. Select Residential and place your first house beside a road."

	# Keep the Web loading splash visible until procedural world generation and
	# local save restoration have both completed. Native exports ignore this hook.
	var world_presentation := get_node_or_null("World/WorldPresentation")
	if is_instance_valid(world_presentation):
		if not bool(world_presentation.get("is_presentation_ready")):
			await world_presentation.presentation_ready
	_notify_web_startup_ready()

func _notify_web_startup_ready() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (typeof window.mshinSetLoadingStage === 'function') window.mshinSetLoadingStage(100, %s, %s); if (typeof window.mshinGameReady === 'function') window.mshinGameReady();" % [
			JSON.stringify("آمادهٔ ورود به شهر"),
			JSON.stringify("تمام منابع و مراحل ضروری بازی بارگذاری شدند؛ شهر شما آمادهٔ بازی است.")
		])
