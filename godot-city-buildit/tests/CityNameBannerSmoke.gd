extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not ResourceLoader.exists("res://assets/fonts/NotoNaskhArabic[wght].ttf"):
		push_error("[CityNameBannerSmoke] Bundled calligraphy font is missing.")
		quit(1)
		return
	var banner_script = load("res://scripts/ui/CityNameBanner.gd")
	if banner_script == null:
		push_error("[CityNameBannerSmoke] CityNameBanner script failed to load.")
		quit(1)
		return
	var banner = banner_script.new()
	root.add_child(banner)
	await process_frame
	banner.set_city_name("تهران ۱۴۰۵")
	var city_label := banner.get_node_or_null("CityNameValue") as Label
	if not banner.visible or not is_instance_valid(city_label) or city_label.text != "تهران ۱۴۰۵":
		push_error("[CityNameBannerSmoke] Registered Persian city name was not shown.")
		quit(1)
		return
	if city_label.get_theme_font("font").resource_path != "res://assets/fonts/NotoNaskhArabic[wght].ttf":
		push_error("[CityNameBannerSmoke] City name is not using the bundled Naskh calligraphy font.")
		quit(1)
		return
	if banner.custom_minimum_size.x < 300.0 or banner.custom_minimum_size.y < 64.0:
		push_error("[CityNameBannerSmoke] City banner minimum dimensions are not readable.")
		quit(1)
		return
	banner.set_city_name("   ")
	if not banner.visible or city_label.text != "no name":
		push_error("[CityNameBannerSmoke] Missing city names must keep the banner visible and show the no name fallback.")
		quit(1)
		return
	banner.set_city_name("Paris 2026")
	if not banner.visible or city_label.text != "Paris 2026":
		push_error("[CityNameBannerSmoke] Banner did not recover after the no-name fallback.")
		quit(1)
		return
	print("[CityNameBannerSmoke] PASS")
	quit(0)
