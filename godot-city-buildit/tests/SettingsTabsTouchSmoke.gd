extends SceneTree

const NativeUITouchRouter = preload("res://scripts/ui/NativeUITouchRouter.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var tabs := TabContainer.new()
	tabs.name = "SettingsTabsTouchSmoke"
	tabs.position = Vector2(80, 80)
	tabs.size = Vector2(720, 480)
	for title in ["City", "Sound", "Account", "More"]:
		var page := Control.new()
		page.name = title + "Page"
		tabs.add_child(page)
		tabs.set_tab_title(tabs.get_tab_count() - 1, title)
	root.add_child(tabs)
	await process_frame
	await process_frame

	var tab_bar := tabs.get_tab_bar()
	if not is_instance_valid(tab_bar) or tabs.get_tab_count() != 4:
		_fail("Settings must expose all four tabs.")
		return
	for index in range(4):
		var tab_rect := tab_bar.get_tab_rect(index)
		if tab_rect.size.x <= 0.0 or tab_rect.size.y <= 0.0:
			_fail("Tab %d has no hit area." % index)
			return
		var viewport_position: Vector2 = tab_bar.get_global_transform_with_canvas() * tab_rect.get_center()
		tabs.current_tab = (index + 1) % 4
		var activated := NativeUITouchRouter.activate_target(tab_bar, viewport_position, false)
		if not activated or tabs.current_tab != index:
			_fail("Native touch did not activate Settings tab %d (selected %d)." % [index, tabs.current_tab])
			return

	# A drag must never change tabs.
	tabs.current_tab = 0
	var drag_rect := tab_bar.get_tab_rect(3)
	var drag_position: Vector2 = tab_bar.get_global_transform_with_canvas() * drag_rect.get_center()
	if HUDScript.activate_native_ui_touch_target(tab_bar, drag_position, true) or tabs.current_tab != 0:
		_fail("Dragging across the tab bar unexpectedly changed the selected tab.")
		return

	# Disabled tabs must remain disabled under native touch.
	tabs.set_tab_disabled(2, true)
	var disabled_rect := tab_bar.get_tab_rect(2)
	var disabled_position: Vector2 = tab_bar.get_global_transform_with_canvas() * disabled_rect.get_center()
	if HUDScript.activate_native_ui_touch_target(tab_bar, disabled_position, false) or tabs.current_tab != 0:
		_fail("Native touch activated a disabled Settings tab.")
		return

	print("[SettingsTabsTouchSmoke] PASS — all four tabs activate on native touch; drags and disabled tabs are ignored.")
	tabs.queue_free()
	quit(0)

func _fail(message: String) -> void:
	push_error("[SettingsTabsTouchSmoke] " + message)
	quit(1)
