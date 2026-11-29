extends RefCounted
class_name RoadSurfaceMaterial

# The motorway and every buildable city road share these exact locally
# generated seamless maps. Materials remain independent so each surface can
# choose its own UV density and tint without regenerating texture resources.
static var _shared_albedo_texture: ImageTexture
static var _shared_normal_texture: ImageTexture


static func create_asphalt_material() -> StandardMaterial3D:
	_ensure_shared_textures()
	var material := StandardMaterial3D.new()
	material.albedo_texture = _shared_albedo_texture
	material.normal_enabled = true
	material.normal_texture = _shared_normal_texture
	material.normal_scale = 0.055
	material.roughness = 0.88
	material.metallic = 0.0
	# All road classes are solid opaque geometry. Explicitly disable alpha
	# blending so the surface cannot disappear behind terrain in GL/WebGL.
	material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	material.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return material


static func _ensure_shared_textures() -> void:
	if _shared_albedo_texture != null and _shared_normal_texture != null:
		return
	const TEXTURE_SIZE := 256
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(TEXTURE_SIZE * TEXTURE_SIZE)
	for y in range(TEXTURE_SIZE):
		var angle_y := TAU * float(y) / float(TEXTURE_SIZE)
		for x in range(TEXTURE_SIZE):
			var angle_x := TAU * float(x) / float(TEXTURE_SIZE)
			var broad := sin(angle_x * 2.0 + cos(angle_y * 3.0)) * 0.55 + cos(angle_y * 2.0 - sin(angle_x * 3.0)) * 0.45
			var medium := sin(angle_x * 7.0 + angle_y * 5.0) * 0.5 + cos(angle_x * 11.0 - angle_y * 9.0) * 0.5
			var grain := sin(angle_x * 37.0 + angle_y * 29.0) * 0.5 + cos(angle_x * 53.0 - angle_y * 47.0) * 0.5
			var fine_grain := sin(angle_x * 83.0 + angle_y * 71.0) * 0.5 + cos(angle_x * 97.0 - angle_y * 89.0) * 0.5
			var aggregate_signal := sin(angle_x * 61.0 + cos(angle_y * 73.0)) * cos(angle_y * 67.0 - sin(angle_x * 59.0))
			var aggregate := 0.022 if aggregate_signal > 0.985 else (-0.022 if aggregate_signal < -0.985 else 0.0)
			var height_value := clampf(0.355 + broad * 0.014 + medium * 0.008 + grain * 0.004 + fine_grain * 0.002 + aggregate * 0.35, 0.30, 0.42)
			heights[y * TEXTURE_SIZE + x] = height_value
			image.set_pixel(x, y, Color(height_value * 0.92, height_value * 0.96, height_value * 1.02, 1.0))
	var normal_image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for y in range(TEXTURE_SIZE):
		for x in range(TEXTURE_SIZE):
			var left := heights[y * TEXTURE_SIZE + posmod(x - 1, TEXTURE_SIZE)]
			var right := heights[y * TEXTURE_SIZE + posmod(x + 1, TEXTURE_SIZE)]
			var up := heights[posmod(y - 1, TEXTURE_SIZE) * TEXTURE_SIZE + x]
			var down := heights[posmod(y + 1, TEXTURE_SIZE) * TEXTURE_SIZE + x]
			var dx := (right - left) * 4.0
			var dy := (down - up) * 4.0
			normal_image.set_pixel(x, y, Color(0.5 - dx, 0.5 - dy, 1.0, 1.0))
	image.generate_mipmaps()
	normal_image.generate_mipmaps()
	_shared_albedo_texture = ImageTexture.create_from_image(image)
	_shared_normal_texture = ImageTexture.create_from_image(normal_image)
