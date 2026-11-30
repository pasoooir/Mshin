extends RefCounted
class_name RoadMaterials

const ASPHALT_COLOR := Color("#555C59")


static func make_asphalt(source: Material = null) -> StandardMaterial3D:
	var material: StandardMaterial3D
	if source is StandardMaterial3D:
		material = (source as StandardMaterial3D).duplicate() as StandardMaterial3D
	else:
		material = StandardMaterial3D.new()
		material.albedo_color = ASPHALT_COLOR
	return configure_asphalt(material)


static func configure_asphalt(material: StandardMaterial3D) -> StandardMaterial3D:
	# Do not replace albedo_color here: a shared RoadSystem asphalt material
	# may already carry the authored asphalt texture and its calibrated tint.
	material.roughness = 0.97
	material.metallic = 0.0
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	return material


static func make_concrete() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#AEB5B2")
	material.roughness = 0.94
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func make_marking() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#E9ECE8")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
