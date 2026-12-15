import bpy
import os
import sys

source = os.path.abspath("godot-city-buildit/assets/3d/cars/Low_Poly_City_Cars.fbx")
target = os.path.abspath("godot-city-buildit/assets/3d/cars/Low_Poly_City_Cars.glb")

if not os.path.isfile(source):
    raise RuntimeError("Source FBX is missing: " + source)

bpy.ops.wm.read_factory_settings(use_empty=True)
# Blender 5 removed the legacy use_custom_normals operator property.
# Let the importer preserve FBX normals using its supported defaults.
# Blender 5 FBX importer no longer exposes legacy orientation flags.
# Blender 5's FBX importer expects the file-browser collection even in
# background execution. Supplying directory/files avoids the missing
# ImportFBX.files attribute triggered by filepath-only invocation.
bpy.ops.import_scene.fbx(
    "EXEC_DEFAULT",
    filepath=source,
    directory=os.path.dirname(source) + os.sep,
    files=[{"name": os.path.basename(source)}],
)

# FBX packs may contain unnamed helper nodes and non-rendering lights.
# Keep the hierarchy and all mesh objects; normalize names and remove only lights/cameras.
mesh_objects = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
if not mesh_objects:
    raise RuntimeError("FBX import produced no mesh objects.")

for index, obj in enumerate(list(bpy.context.scene.objects), start=1):
    if not obj.name or not obj.name.strip():
        obj.name = "ImportedNode_%03d" % index

for obj in list(bpy.context.scene.objects):
    if obj.type in {"LIGHT", "CAMERA"}:
        bpy.data.objects.remove(obj, do_unlink=True)

# Preserve all mesh parts and their parent transforms. The game selects one
# complete vehicle mesh template from this imported asset pack at runtime.
bpy.ops.object.select_all(action="DESELECT")
for obj in mesh_objects:
    if obj.name in bpy.context.scene.objects:
        obj.select_set(True)
bpy.context.view_layer.objects.active = mesh_objects[0]

os.makedirs(os.path.dirname(target), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=target,
    export_format="GLB",
    use_selection=False,
    export_apply=True,
    export_materials="EXPORT",
    export_cameras=False,
    export_lights=False,
    export_yup=True,
)

if not os.path.isfile(target) or os.path.getsize(target) < 1024:
    raise RuntimeError("GLB export failed or produced an implausibly small file.")

# Re-import the exported GLB in a clean scene and verify that geometry survived.
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=target)
glb_meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
if not glb_meshes:
    raise RuntimeError("Exported GLB contains no mesh objects.")

print("FBX_TO_GLB_PASS source_meshes=%d exported_meshes=%d bytes=%d" % (
    len(mesh_objects), len(glb_meshes), os.path.getsize(target)
))

# Trigger conversion workflow after the workflow definition is present on this branch.
