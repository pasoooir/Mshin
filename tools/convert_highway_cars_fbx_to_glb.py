import argparse
import json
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


def read_glb_json(path):
    actual_length = os.path.getsize(path)
    with open(path, "rb") as handle:
        header = handle.read(12)
        if len(header) != 12:
            raise RuntimeError("GLB header is truncated.")
        magic, version, declared_length = struct.unpack("<4sII", header)
        if magic != b"glTF":
            raise RuntimeError("Output does not have the GLB magic signature.")
        if version != 2:
            raise RuntimeError("Output is not glTF 2.0 binary.")
        if declared_length != actual_length:
            raise RuntimeError(
                "GLB declared length (%d) does not match file size (%d)." %
                (declared_length, actual_length)
            )

        json_payload = None
        chunk_index = 0
        while handle.tell() < actual_length:
            chunk_header = handle.read(8)
            if len(chunk_header) != 8:
                raise RuntimeError("GLB contains a truncated chunk header.")
            chunk_length, chunk_type = struct.unpack("<I4s", chunk_header)
            if chunk_length % 4 != 0:
                raise RuntimeError("GLB chunk length is not 4-byte aligned.")
            chunk_data = handle.read(chunk_length)
            if len(chunk_data) != chunk_length:
                raise RuntimeError("GLB contains a truncated chunk payload.")
            if chunk_index == 0 and chunk_type != b"JSON":
                raise RuntimeError("The first GLB chunk must be JSON.")
            if chunk_type == b"JSON":
                if json_payload is not None:
                    raise RuntimeError("GLB contains more than one JSON chunk.")
                json_payload = chunk_data
            chunk_index += 1

        if handle.tell() != actual_length:
            raise RuntimeError("GLB chunk table does not end at the declared file length.")

    if json_payload is None:
        raise RuntimeError("GLB has no JSON chunk.")
    try:
        document = json.loads(json_payload.decode("utf-8").rstrip(" \\t\\r\\n\\0"))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        raise RuntimeError("GLB JSON chunk is invalid: %s" % error)
    if document.get("asset", {}).get("version") != "2.0":
        raise RuntimeError("GLB JSON asset.version must be 2.0.")
    if not document.get("meshes"):
        raise RuntimeError("GLB JSON contains no mesh definitions.")
    return document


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


def count_materials(meshes):
    return len({
        slot.material.name
        for obj in meshes
        for slot in obj.material_slots
        if slot.material is not None
    })


def main():
    args = parse_arguments()
    source = os.path.abspath(args.source)
    target = os.path.abspath(args.target)

    if bpy.app.version != (4, 2, 5):
        raise RuntimeError(
            "This conversion requires exactly Blender 4.2.5 LTS; found %s." %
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
    source_polygon_counts = {}
    for index, obj in enumerate(source_meshes, start=1):
        stable_name = "HighwayCarMesh_%03d" % index
        source_polygon_counts[stable_name] = len(obj.data.polygons)
        obj.name = stable_name
        obj.data.name = "HighwayCarGeometry_%03d" % index

    source_vertex_count = sum(len(obj.data.vertices) for obj in source_meshes)
    source_polygon_count = sum(len(obj.data.polygons) for obj in source_meshes)
    source_material_count = count_materials(source_meshes)

    # Cameras and lights are editor helpers, not part of the vehicle geometry.
    for obj in list(bpy.context.scene.objects):
        if obj.type in {"LIGHT", "CAMERA"}:
            bpy.data.objects.remove(obj, do_unlink=True)

    target_directory = os.path.dirname(target)
    os.makedirs(target_directory or ".", exist_ok=True)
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
    glb_document = read_glb_json(target)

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

    exported_by_name = {obj.name: obj for obj in exported_meshes}
    expected_names = set(source_polygon_counts)
    if set(exported_by_name) != expected_names:
        missing = sorted(expected_names - set(exported_by_name))
        unexpected = sorted(set(exported_by_name) - expected_names)
        raise RuntimeError(
            "Mesh node names changed during conversion; missing=%s unexpected=%s." %
            (missing, unexpected)
        )

    for mesh_name, expected_polygons in source_polygon_counts.items():
        actual_polygons = len(exported_by_name[mesh_name].data.polygons)
        if actual_polygons != expected_polygons:
            raise RuntimeError(
                "Polygon count changed for %s: FBX=%d GLB=%d." %
                (mesh_name, expected_polygons, actual_polygons)
            )

    exported_vertex_count = sum(len(obj.data.vertices) for obj in exported_meshes)
    exported_polygon_count = sum(len(obj.data.polygons) for obj in exported_meshes)
    exported_material_count = count_materials(exported_meshes)
    if exported_polygon_count != source_polygon_count:
        raise RuntimeError(
            "Total polygon count changed: FBX=%d GLB=%d." %
            (source_polygon_count, exported_polygon_count)
        )
    if exported_material_count != source_material_count:
        raise RuntimeError(
            "Material count changed: FBX=%d GLB=%d." %
            (source_material_count, exported_material_count)
        )
    if len(glb_document.get("meshes", [])) != source_mesh_count:
        raise RuntimeError(
            "GLB JSON mesh definition count changed: FBX=%d GLB=%d." %
            (source_mesh_count, len(glb_document.get("meshes", [])))
        )

    print(
        "FBX_TO_GLB_PASS blender=%s meshes=%d/%d vertices=%d/%d "
        "polygons=%d/%d materials=%d/%d glb_json_meshes=%d bytes=%d" % (
            bpy.app.version_string,
            source_mesh_count,
            len(exported_meshes),
            source_vertex_count,
            exported_vertex_count,
            source_polygon_count,
            exported_polygon_count,
            source_material_count,
            exported_material_count,
            len(glb_document.get("meshes", [])),
            os.path.getsize(target),
        )
    )


if __name__ == "__main__":
    main()
