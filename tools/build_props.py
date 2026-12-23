"""Prepare every object that furnishes the city.

    blender -b --python tools/build_props.py [-- name ...]

Two sources, one output (assets/processed/props/<name>.glb, a single mesh with
its origin at the bottom centre, front toward Blender -Y which is +Z in Godot):
photo-scanned CC0 models simplified to a triangle budget (data/props.json), and
objects modelled here that no free library has (tools/prop_models.py).
"""
import importlib.util
import json
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "processed" / "props"
SCANS = ROOT / "assets" / "third_party" / "props"


def join_all(name: str):
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = obj.data.name = name
    for other in list(bpy.context.scene.objects):
        if other != obj:
            bpy.data.objects.remove(other)
    return obj


def ground(obj) -> None:
    """Origin at the bottom centre."""
    corners = [Vector(c) for c in obj.bound_box]
    low = Vector((min(c[i] for c in corners) for i in range(3)))
    high = Vector((max(c[i] for c in corners) for i in range(3)))
    obj.data.transform(Matrix.Translation((-(low.x + high.x) / 2, -(low.y + high.y) / 2, -low.z)))


def keep_one(obj) -> None:
    """Some scans hold two variants side by side: keep the -X one."""
    xs = [v.co.x for v in obj.data.vertices]
    middle = (min(xs) + max(xs)) / 2
    work = bmesh.new()
    work.from_mesh(obj.data)
    bmesh.ops.delete(work, geom=[v for v in work.verts if v.co.x > middle], context="VERTS")
    work.to_mesh(obj.data)
    work.free()


def triangles(obj) -> int:
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def simplify(obj, target: int) -> None:
    if obj.data.shape_keys:
        obj.shape_key_clear()
    for _attempt in range(3):
        count = triangles(obj)
        if count <= target * 1.15:
            return
        modifier = obj.modifiers.new("simplify", "DECIMATE")
        modifier.ratio = target / count
        modifier.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=modifier.name)
        # Scans split at every UV seam; welding lets the next pass go further.
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=0.0005)
        bpy.ops.object.mode_set(mode="OBJECT")


def export(obj, name: str) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_apply=True,
                              export_image_format="JPEG", export_jpeg_quality=88)
    print(f"PROP {name}: {triangles(obj)} triangles")


def scan(name: str, spec: dict) -> None:
    bpy.ops.wm.read_homefile(use_empty=True)
    source = SCANS / name / f"{name}.gltf"
    if not source.exists():
        print(f"PROP {name}: not downloaded, skipped")
        return
    bpy.ops.import_scene.gltf(filepath=str(source))
    obj = join_all(name)
    if spec.get("half"):
        keep_one(obj)
    simplify(obj, spec["tris"])
    limit = spec["texture"]
    for image in bpy.data.images:
        if image.size[0] > limit:
            image.scale(limit, int(image.size[1] * limit / image.size[0]))
            image.pack()
    # Scans come off-centre; modelled objects keep the origin they were built around.
    ground(obj)
    export(obj, name)


def main() -> None:
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    module_spec = importlib.util.spec_from_file_location("prop_models", ROOT / "tools" / "prop_models.py")
    models = importlib.util.module_from_spec(module_spec)
    module_spec.loader.exec_module(models)
    for name, spec in json.loads((ROOT / "data" / "props.json").read_text()).items():
        if not wanted or name in wanted:
            scan(name, spec)
    for name, build in models.MODELS.items():
        if not wanted or name in wanted:
            bpy.ops.wm.read_homefile(use_empty=True)
            build()
            export(join_all(name), name)


if __name__ == "__main__":
    main()
