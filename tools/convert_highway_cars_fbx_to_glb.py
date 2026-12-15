import argparse
import os
import struct
import sys

import bpy


def parse_arguments():
    argv = sys.argv
    argv = argv[argv.index("--") + 1:] if "--" in argv else []
    parser = argparse.ArgumentParser(description="Convert the Mshin highway car FBX pack to a validated GLB.")
    parser.add_argument("--source", required=True, help="Path to the source FBX file.")
    parser.add_argument("--target", required=True, help="Destination GLB path.")
    return parser.parse_args(argv)


def validate_glb_header(path):
    with open(path, "rb") as handle:
        header = handle.read(12)
    if len(header) != 12:
        raise RuntimeError("GLB header is truncated.")
    magic, version, declared_length = struct.unpack("<4sII", header)
    actual_length = os.path.getsize(path)
    if magic != b"glTF":
        raise RuntimeError("Output does not have the GLB magic signature.")
    if version != 2:
        raise RuntimeError("Output is not glTF 2.0 binary.")
    if declared_length != actual_length:
        raise RuntimeError(
            "GLB declared length (%d) does not match file size (%d)." %
            (declared_length, actual_length)
        )


def collect_meshes():
    return [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]


def validate_mesh_objects(meshes, stage):
    if not meshes:
        raise RuntimeError("%s contains no mesh objects." % stage)
    for obj in meshes:
        if len(obj.data.vertices) == 0 or len(obj.data.polygons) == 0:
            raise RuntimeError("%s contains empty mesh geometry: %s" % (stage, obj.name))
        # Thin planar parts (glass, plates, mirrors) legitimately have one
        # near-zero axis. Reject only point/line-like bounds, not valid planes.
        nonzero_axes = sum(1 for dimension in obj.dimensions if float(dimension) > 0.0001)
        if nonzero_axes < 2:
            raise RuntimeError("%s contains point/line-like mesh bounds: %s" % (stage, obj.name))


def main():
    args = parse_arguments()
    source = os.path.abspath(args.source)
    target = os.path.abspath(args.target)

    if bpy.app.version[:2] != (4, 2):
        raise RuntimeError(
            "This conversion is pinned to Blender 4.2 LTS; found %s." %
            bpy.app.version_string
        )
    if not os.path.isfile(source) or os.path.getsize(source) < 1024:
        raise RuntimeError("Source FBX is missing or unexpectedly small: " + source)
    with open(source, "rb") as handle:
        if not handle.read(18).startswith(b"Kaydara FBX Binary"):
            raise RuntimeError("Source is not a binary FBX file: " + source)
    if not hasattr(bpy.ops.import_scene, "fbx"):
        raise RuntimeError("The Blender FBX importer operator is unavailable.")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=source)

    source_meshes = collect_meshes()
    validate_mesh_objects(source_meshes, "FBX import")
    source_mesh_count = len(source_meshes)
    source_vertex_count = sum(len(obj.data.vertices) for obj in source_meshes)
    source_polygon_count = sum(len(obj.data.polygons) for obj in source_meshes)
    source_material_count = len({
        slot.material.name
        for obj in source_meshes
        for slot in obj.material_slots
        if slot.material is not None
    })

    # Assign deterministic names so exported nodes are identifiable and stable.
    for index, obj in enumerate(source_meshes, start=1):
        obj.name = "HighwayCarMesh_%03d" % index
        obj.data.name = "HighwayCarGeometry_%03d" % index

    # Cameras and lights are editor helpers, not part of the vehicle geometry.
    for obj in list(bpy.context.scene.objects):
        if obj.type in {"LIGHT", "CAMERA"}:
            bpy.data.objects.remove(obj, do_unlink=True)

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
    validate_glb_header(target)

    # Re-open the exact bytes that will be committed and compare the scene contract.
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=target)
    exported_meshes = collect_meshes()
    validate_mesh_objects(exported_meshes, "GLB re-import")

    if len(exported_meshes) != source_mesh_count:
        raise RuntimeError(
            "Mesh count changed during conversion: FBX=%d GLB=%d." %
            (source_mesh_count, len(exported_meshes))
        )

    exported_names = {obj.name for obj in exported_meshes}
    expected_names = {"HighwayCarMesh_%03d" % i for i in range(1, source_mesh_count + 1)}
    if not expected_names.issubset(exported_names):
        raise RuntimeError("One or more named FBX mesh nodes were lost during GLB export.")

    exported_vertex_count = sum(len(obj.data.vertices) for obj in exported_meshes)
    exported_polygon_count = sum(len(obj.data.polygons) for obj in exported_meshes)
    exported_material_count = len({
        slot.material.name
        for obj in exported_meshes
        for slot in obj.material_slots
        if slot.material is not None
    })
    if source_material_count and not exported_material_count:
        raise RuntimeError("FBX materials were present but no materials survived GLB conversion.")

    print(
        "FBX_TO_GLB_PASS blender=%s meshes=%d/%d vertices=%d/%d "
        "polygons=%d/%d materials=%d/%d bytes=%d" % (
            bpy.app.version_string,
            source_mesh_count,
            len(exported_meshes),
            source_vertex_count,
            exported_vertex_count,
            source_polygon_count,
            exported_polygon_count,
            source_material_count,
            exported_material_count,
            os.path.getsize(target),
        )
    )


if __name__ == "__main__":
    main()
