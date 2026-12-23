"""Turn the downloaded Sketchfab cars into game cars.

    blender -b --python tools/import_cars.py [-- name ...]
    blender -b --python tools/import_cars.py -- --preview DIR

The downloads come in every size and angle, mostly with the wheels merged into
larger meshes. Each one is aligned, scaled to its real length, has its wheels
cut out, and is simplified. Writes assets/processed/vehicles/<name>.glb and
data/vehicles.json (the measurements and handling the game reads).
Front of a car is Blender -Y, which becomes +Z in Godot.
"""
import json
import math
import re
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "assets" / "incoming" / "cars"
OUT = ROOT / "assets" / "processed" / "vehicles"
BODY_TRIANGLES = 45000
WHEEL_TRIANGLES = 2500
TEXTURE = 512

# mass kg, engine N, top speed km/h, brake, steering lock, tank L, L per minute
CLASSES = {
    "saloon": (1500, 5000, 180, 32, 0.55, 60, 2.6),
    "sports": (1300, 6200, 235, 40, 0.52, 60, 3.6),
    "suv": (2100, 6400, 170, 44, 0.54, 80, 3.6),
    "pickup": (2200, 6800, 160, 46, 0.52, 90, 4.0),
    "van": (2300, 6000, 140, 46, 0.55, 85, 3.8),
}


def load(name: str) -> list:
    """The car's meshes in world space, without rigs or helper shapes."""
    bpy.ops.wm.read_homefile(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(SOURCE / f"{name}.glb"))
    helpers = {bone.custom_shape for o in bpy.context.scene.objects if o.type == "ARMATURE"
               for bone in o.pose.bones if bone.custom_shape}
    depsgraph = bpy.context.evaluated_depsgraph_get()
    baked = []
    for obj in list(bpy.context.scene.objects):
        if obj.type != "MESH" or obj in helpers or obj.name.startswith("Icosphere"):
            continue
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph), depsgraph=depsgraph)
        mesh.transform(obj.matrix_world)
        if obj.matrix_world.determinant() < 0:
            mesh.flip_normals()
        if mesh.polygons:
            baked.append((obj.name, mesh))
    for obj in list(bpy.context.scene.objects):
        bpy.data.objects.remove(obj)
    objects = []
    for label, mesh in baked:
        obj = bpy.data.objects.new(label, mesh)
        bpy.context.scene.collection.objects.link(obj)
        objects.append(obj)
    return objects


def transform(objects: list, matrix: Matrix) -> None:
    for obj in objects:
        obj.data.transform(matrix)


def bounds(objects: list):
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for obj in objects:
        for v in obj.data.vertices:
            lo = Vector(map(min, lo, v.co))
            hi = Vector(map(max, hi, v.co))
    return lo, hi


def align(objects: list, length: float, flip: bool) -> None:
    """Long side along Y, real size, centred, tyres on z = 0."""
    points = [(v.co.x, v.co.y) for o in objects for v in o.data.vertices]
    step = max(1, len(points) // 20000)
    points = points[::step]

    def area(angle):
        c, s = math.cos(angle), math.sin(angle)
        xs = [x * c - y * s for x, y in points]
        ys = [x * s + y * c for x, y in points]
        return max(xs) - min(xs), max(ys) - min(ys)

    angles = [math.radians(a * 0.25) for a in range(-360, 360)]
    best = min(angles, key=lambda a: math.prod(area(a)))
    width, depth = area(best)
    if width > depth:
        best += math.pi / 2
    if flip:
        best += math.pi
    transform(objects, Matrix.Rotation(best, 4, "Z"))
    lo, hi = bounds(objects)
    scale = length / (hi.y - lo.y)
    transform(objects, Matrix.Scale(scale, 4) @ Matrix.Translation((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z)))


def tyre_pieces(objects: list) -> list:
    """(y, radius) of every connected piece shaped like a tyre on the road."""
    found = []
    for obj in objects:
        work = bmesh.new()
        work.from_mesh(obj.data)
        bmesh.ops.remove_doubles(work, verts=work.verts, dist=0.001)
        seen = set()
        for start in work.verts:
            if start in seen:
                continue
            seen.add(start)
            stack, piece = [start], []
            while stack:
                vert = stack.pop()
                piece.append(vert.co)
                for edge in vert.link_edges:
                    other = edge.other_vert(vert)
                    if other not in seen:
                        seen.add(other)
                        stack.append(other)
            zs = [p.z for p in piece]
            if min(zs) > 0.035 or len(piece) < 40:
                continue
            ys, xs = [p.y for p in piece], [p.x for p in piece]
            tall, long, deep = max(zs) - min(zs), max(ys) - min(ys), max(xs) - min(xs)
            if 0.55 < tall < 0.92 and abs(tall - long) < 0.05 and deep < 0.5:
                found.append(((max(ys) + min(ys)) / 2, max(zs) / 2))
        work.free()
    return found


def find_wheels(objects: list) -> dict:
    """Where each tyre touches the road, and how big it is."""
    contact = [v.co for o in objects for v in o.data.vertices if v.co.z < 0.035]
    wheels = {}
    sizes = tyre_pieces(objects)
    for end, front in (("f", -1), ("r", 1)):
        axle = [p for p in contact if p.y * front > 0.6]
        if not axle:
            raise ValueError("no tyres on the ground")
        y = (min(p.y for p in axle) + max(p.y for p in axle)) / 2
        track = sorted(abs(p.x) for p in axle)
        inner, outer = track[len(track) // 50], track[-1 - len(track) // 50]
        x = (inner + outer) / 2
        tyres = sorted(r for ty, r in sizes if abs(ty - y) < 0.12)
        if tyres:
            radius = tyres[-1]
        else:  # merged with the body: the most populated ring around the axle
            near = [(v.co.y - y, v.co.z) for o in objects for v in o.data.vertices
                    if abs(v.co.y - y) < 0.47 and v.co.z < 0.45 and abs(abs(v.co.x) - x) < 0.14]
            radius = max((step / 200 for step in range(60, 81)), key=lambda r: sum(
                1 for e, z in near if z < r and abs(math.hypot(e, z - r) - r) < 0.006))
        wheels[end] = (x, y, radius, inner - 0.09, outer + 0.07)
    radius = min(wheels["f"][2], wheels["r"][2])
    x = (wheels["f"][0] + wheels["r"][0]) / 2
    return {end: (x, wheels[end][1], radius, wheels[end][3], wheels[end][4]) for end in wheels}


def loose_pieces(mesh) -> list:
    """Vertex index lists of the connected pieces of a mesh."""
    parent = list(range(len(mesh.vertices)))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for edge in mesh.edges:
        a, b = edge.vertices
        parent[root(a)] = root(b)
    pieces = {}
    for i in range(len(parent)):
        pieces.setdefault(root(i), []).append(i)
    return list(pieces.values())


def cut_wheels(body, wheels: dict, paint) -> list:
    """Move everything inside each wheel's cylinder into its own object. Painted
    panels stay on the body, even where they skirt a wheel."""
    parts = []
    mesh = body.data
    taken = set()
    pieces = loose_pieces(mesh)
    for end in "fr":
        x, y, radius, inner, outer = wheels[end]
        for hand, side in (("l", 1), ("r", -1)):
            def within(v, reach):
                return inner < v.co.x * side < outer and math.hypot(v.co.y - y, v.co.z - radius) < radius * reach

            inside = [within(v, 1.035) for v in mesh.vertices]
            # A separate piece that fits the wheel entirely belongs to it, even
            # if it is a little bigger than the measured tyre.
            for piece in pieces:
                if all(within(mesh.vertices[i], 1.13) for i in piece):
                    for i in piece:
                        inside[i] = True
            materials = mesh.materials
            faces = {p.index for p in mesh.polygons if all(inside[i] for i in p.vertices)
                     and not (paint and materials and materials[p.material_index]
                              and paint.search(materials[p.material_index].name))}
            if not faces:
                raise ValueError(f"wheel {end}{hand} is empty")
            copy = mesh.copy()
            work = bmesh.new()
            work.from_mesh(copy)
            bmesh.ops.delete(work, geom=[f for f in work.faces if f.index not in faces], context="FACES")
            work.to_mesh(copy)
            work.free()
            copy.transform(Matrix.Translation((-side * x, -y, -radius)))
            obj = bpy.data.objects.new(f"wheel_{end}{hand}", copy)
            obj.location = (side * x, y, radius)
            bpy.context.scene.collection.objects.link(obj)
            parts.append(obj)
            taken |= faces
    work = bmesh.new()
    work.from_mesh(mesh)
    work.faces.ensure_lookup_table()
    bmesh.ops.delete(work, geom=[work.faces[i] for i in taken], context="FACES")
    work.to_mesh(mesh)
    work.free()
    return parts


def simplify(obj, budget: int) -> None:
    bpy.context.view_layer.objects.active = obj
    # Imported normals are wrong once the mesh is reduced; rebuild them after.
    if obj.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    work = bmesh.new()
    work.from_mesh(obj.data)
    bmesh.ops.remove_doubles(work, verts=work.verts, dist=0.0005)
    work.to_mesh(obj.data)
    work.free()
    for _pass in range(2):
        obj.data.calc_loop_triangles()
        count = len(obj.data.loop_triangles)
        if count <= budget * 1.15:
            break
        modifier = obj.modifiers.new("simplify", "DECIMATE")
        modifier.ratio = budget / count
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    obj.data.set_sharp_from_angle(angle=math.radians(35))


def measure(body, wheels: dict, kind: str, entry: dict) -> dict:
    points = [v.co for v in body.data.vertices]

    def quantile(values, q):
        values = sorted(values)
        return values[int(q * (len(values) - 1))]

    _x, front_y, radius, _inner, _outer = wheels["f"]
    rear_y = wheels["r"][1]
    height = quantile([p.z for p in points], 0.997)
    width = 2 * quantile([abs(p.x) for p in points], 0.97)
    between = [p.z for p in points if front_y + radius + 0.15 < p.y < rear_y - radius - 0.15]
    clearance = min(max(quantile(between, 0.02), 0.14), 0.4)
    mass, engine, top, brake, steer, tank, burn = CLASSES[kind]
    low = height < 1.3
    return {
        "name": entry["name"], "class": kind, "mass": mass, "engine": engine, "top_speed_kmh": top,
        "brake": brake, "steer": steer, "tank_litres": tank, "litres_per_minute": burn,
        "length": entry["length"], "width": round(width, 2), "height": round(height, 2),
        "clearance": round(clearance, 2), "wheel_radius": round(radius, 3),
        "seat_height": round(min(max(height - (1.2 if low else 1.3), 0.02), 0.65), 2),
        "seat_z": entry.get("seat_z", {"van": 1.0, "pickup": 0.3, "sports": -0.2}.get(kind, 0.0)),
        "driver_scale": 0.84 if low else 0.92,
    }


def build(name: str, entry: dict) -> dict:
    objects = load(name)
    align(objects, entry["length"], entry.get("flip", False))
    paint = re.compile(entry["paint"], re.I) if entry.get("paint") else None
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    body = objects[0]
    body.name = "body"
    wheels = find_wheels([body])
    parts = cut_wheels(body, wheels, paint)
    simplify(body, BODY_TRIANGLES)
    for part in parts:
        simplify(part, WHEEL_TRIANGLES)
    if paint:
        painted = [m for m in bpy.data.materials if paint.search(m.name)]
        if not painted:
            raise ValueError("paint material not found")
        for i, material in enumerate(painted):
            material.name = "paint" if i == 0 else f"paint.{i}"
    # Some downloads mark paint or glass as glowing, which blooms in daylight.
    for material in bpy.data.materials:
        if material.node_tree:
            for node in material.node_tree.nodes:
                if node.type == "BSDF_PRINCIPLED":
                    node.inputs["Emission Strength"].default_value = 0.0
    for image in bpy.data.images:
        longest = max(image.size)
        if longest > TEXTURE:
            image.scale(max(1, image.size[0] * TEXTURE // longest), max(1, image.size[1] * TEXTURE // longest))
            image.pack()
    # Godot reads suffixes such as "_col" in mesh names as import commands.
    for obj in [body, *parts]:
        obj.data.name = f"{obj.name}_mesh"
    spec = measure(body, wheels, entry["class"], entry)
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_apply=True)
    triangles = 0
    for obj in bpy.context.scene.objects:
        obj.data.calc_loop_triangles()
        triangles += len(obj.data.loop_triangles)
    print(f"BUILT {name}: {triangles} triangles, {len(body.data.materials)} materials, "
          f"{spec['width']} x {spec['height']} m, wheel {spec['wheel_radius']}, "
          f"axles {wheels['f'][1]:.2f}/{wheels['r'][1]:.2f}", flush=True)
    return spec


def preview(name: str, entry: dict, folder: Path) -> None:
    """A side view with the front on the left, and the materials, to set up data/cars.json."""
    objects = load(name)
    align(objects, entry["length"], entry.get("flip", False))
    camera = bpy.data.cameras.new("side")
    camera.type = "ORTHO"
    camera.ortho_scale = 6.2
    eye = bpy.data.objects.new("side", camera)
    eye.location = (20, 0, 1.1)
    eye.rotation_euler = (math.pi / 2, 0, math.pi / 2)
    scene = bpy.context.scene
    scene.collection.objects.link(eye)
    scene.camera = eye
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.color_type = "TEXTURE"
    scene.render.resolution_x, scene.render.resolution_y = 500, 200
    scene.render.filepath = str(folder / f"{name}.png")
    bpy.ops.render.render(write_still=True)
    count = {}
    for obj in objects:
        for polygon in obj.data.polygons:
            material = obj.data.materials[polygon.material_index] if obj.data.materials else None
            label = material.name if material else "-"
            count[label] = count.get(label, 0) + 1
    top = sorted(count.items(), key=lambda item: -item[1])[:14]
    print(f"MATERIALS {name}: " + ", ".join(f"{k}={v}" for k, v in top), flush=True)


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    folder = None
    if args[:1] == ["--preview"]:
        folder, args = Path(args[1]), args[2:]
    cars = json.loads((ROOT / "data" / "cars.json").read_text())
    specs_file = ROOT / "data" / "vehicles.json"
    specs = json.loads(specs_file.read_text()) if args else {}
    failed = []
    for name, entry in cars.items():
        if args and name not in args:
            continue
        try:
            if folder:
                preview(name, entry, folder)
            else:
                specs[name] = build(name, entry)
        except (ValueError, RuntimeError, OSError) as error:
            failed.append(f"{name}: {error}")
            print(f"FAILED {name}: {error}", flush=True)
    if not folder:
        specs_file.write_text(json.dumps({k: specs[k] for k in cars if k in specs}, indent="\t") + "\n")
    if failed:
        sys.exit("Failed:\n  " + "\n  ".join(failed))


if __name__ == "__main__":
    main()
