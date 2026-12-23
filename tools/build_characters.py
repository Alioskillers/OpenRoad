"""Build rigged, animated humans with MPFB (MakeHuman) and export them as GLB.

Run: blender -b --python tools/build_characters.py -- [character ids...]
Needs the MPFB extension and tools/fetch_assets.py to have run.

Animations come from Quaternius' Universal Animation Library and are retargeted
onto the MakeHuman "game_engine" skeleton.
"""
import importlib
import importlib.util
import shutil
import sys
import zipfile
from pathlib import Path

import bmesh
import bpy
from mathutils.bvhtree import BVHTree
from mathutils import Quaternion, Vector

ROOT = Path(__file__).resolve().parent.parent
DOWNLOADS = ROOT / "assets" / "downloads"
OUT = ROOT / "assets" / "processed" / "characters"
MH = DOWNLOADS / "mh"
UAL = DOWNLOADS / "ual"

# Name fragments of the clothing meshes that hide skin.
GARMENTS = ("polo", "cargo", "suit", "shirt", "pants", "jeans")

CHARACTERS = {
    # James is modelled on the user's MetaHuman "Mason": broad full face, wide
    # nose, full lips, stubble, heavy build.
    "james": {
        "macro": {"gender": 1.0, "age": 0.55, "muscle": 0.85, "weight": 0.66,
                  "proportions": 0.55, "height": 0.6},
        "race": {"caucasian": 0.8, "african": 0.05, "asian": 0.15},
        "skin": "young_caucasian_male",
        "hair": None,
        "eyes": "brownlight",
        "eye_shade": 0.68,
        "brows": False,  # they come from the reference picture
        "clothes": ["namuhekam_male_polo_shirt", "cortu_cargo_pants", "shoes04"],
        "shape": {
            "head/head-fat-incr": 0.35, "head/head-round": 0.1, "head/head-scale-horiz-incr": 0.35,
            "cheek/l-cheek-volume-incr": 0.2, "cheek/r-cheek-volume-incr": 0.2,
            "chin/chin-width-incr": 0.55, "chin/chin-bones-incr": 0.3,
            "neck/neck-scale-horiz-incr": 0.7, "neck/neck-scale-depth-incr": 0.4, "neck/neck-double-incr": 0.0,
            "nose/nose-scale-horiz-incr": 0.45, "nose/nose-nostrils-width-incr": 0.5,
            "nose/nose-width3-incr": 0.35,
            "mouth/mouth-lowerlip-volume-incr": 0.15,
        },
        "face_texture": "assets/incoming/mason/thumbnail_0.png",
        "reference": "assets/incoming/mason/reference.png",
    },
}

# Universal Animation Library bone -> MakeHuman game_engine bone
BONE_MAP = {
    "DEF-hips": "pelvis", "DEF-spine.001": "spine_01", "DEF-spine.002": "spine_02",
    "DEF-spine.003": "spine_03", "DEF-neck": "neck_01", "DEF-head": "head",
}
for side, s in (("L", "l"), ("R", "r")):
    BONE_MAP.update({
        f"DEF-shoulder.{side}": f"clavicle_{s}", f"DEF-upper_arm.{side}": f"upperarm_{s}",
        f"DEF-forearm.{side}": f"lowerarm_{s}", f"DEF-hand.{side}": f"hand_{s}",
        f"DEF-thigh.{side}": f"thigh_{s}", f"DEF-shin.{side}": f"calf_{s}",
        f"DEF-foot.{side}": f"foot_{s}", f"DEF-toe.{side}": f"ball_{s}",
    })
    for joint in (1, 2, 3):
        BONE_MAP[f"DEF-thumb.0{joint}.{side}"] = f"thumb_0{joint}_{s}"
        for finger in ("index", "middle", "ring", "pinky"):
            BONE_MAP[f"DEF-f_{finger}.0{joint}.{side}"] = f"{finger}_0{joint}_{s}"

# Limbs whose rest direction differs between the two skeletons, with the child
# joint that defines that direction. Torso and feet keep their own rest pose.
ALIGN_CHILD = {}
for s in ("l", "r"):
    ALIGN_CHILD.update({
        f"upperarm_{s}": f"lowerarm_{s}", f"lowerarm_{s}": f"hand_{s}",
        f"hand_{s}": f"middle_01_{s}", f"thigh_{s}": f"calf_{s}", f"calf_{s}": f"foot_{s}",
    })
    for finger in ("thumb", "index", "middle", "ring", "pinky"):
        ALIGN_CHILD[f"{finger}_01_{s}"] = f"{finger}_02_{s}"
        ALIGN_CHILD[f"{finger}_02_{s}"] = f"{finger}_03_{s}"

CLIPS = {
    "Idle_Loop": "idle", "Walk_Loop": "walk", "Jog_Fwd_Loop": "run", "Sprint_Loop": "sprint",
    "Crouch_Idle_Loop": "crouch_idle", "Crouch_Fwd_Loop": "crouch_walk",
    "Jump_Start": "jump_start", "Jump_Loop": "jump_air", "Jump_Land": "jump_land",
    "Interact": "interact", "Idle_Talking_Loop": "talk", "Driving_Loop": "drive",
    "Sitting_Idle_Loop": "sit", "Fixing_Kneeling": "kneel_work", "PickUp_Table": "pick_up",
    "Pistol_Idle_Loop": "pistol_idle", "Pistol_Aim_Neutral": "pistol_aim",
    "Pistol_Shoot": "pistol_shoot", "Pistol_Reload": "pistol_reload",
    "Punch_Jab": "punch_jab", "Punch_Cross": "punch_cross", "Hit_Chest": "hit_chest",
    "Hit_Head": "hit_head", "Death01": "death", "Roll": "roll",
}


def mpfb_service(module: str, name: str):
    base = next(k for k in sys.modules if k.endswith(".mpfb") or k == "mpfb")
    return getattr(importlib.import_module(f"{base}.services.{module}"), name)


def load_tool(name: str):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def mpfb_targets() -> Path:
    base = next(k for k in sys.modules if k.endswith(".mpfb") or k == "mpfb")
    return Path(sys.modules[base].__file__).parent / "data" / "targets"


def unpack_sources() -> None:
    for pack in ("shirts01", "pants01"):
        with zipfile.ZipFile(DOWNLOADS / f"{pack}_cc0.zip") as z:
            z.extractall(MH)
    if not (MH / "skins").exists():
        with zipfile.ZipFile(DOWNLOADS / "makehuman_system_assets_cc0.zip") as z:
            z.extractall(MH)
    if not (UAL / "AnimationLibrary_Godot_Standard.glb").exists():
        UAL.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(DOWNLOADS / "universal_animation_library.zip") as z:
            for member in z.namelist():
                if member.endswith((".glb", "License.txt")):
                    (UAL / Path(member).name).write_bytes(z.read(member))


def build_human(spec: dict):
    humans = mpfb_service("humanservice", "HumanService")
    targets = mpfb_service("targetservice", "TargetService")

    macro = targets.get_default_macro_info_dict()
    macro.update(spec["macro"])
    macro["race"] = dict(spec["race"])
    base = humans.create_human(macro_detail_dict=macro, feet_on_ground=True)
    for target, weight in spec.get("shape", {}).items():
        targets.load_target(base, str(mpfb_targets() / f"{target}.target.gz"), weight=weight)
    rig = humans.add_builtin_rig(base, "game_engine")

    skin = MH / "skins" / spec["skin"] / f"{spec['skin']}.mhmat"
    humans.set_character_skin(str(skin), base, skin_type="GAMEENGINE", material_instances=False)

    def add(folder: str, name: str, kind: str, mhmat: str | None = None):
        mhclo = MH / folder / name / f"{name}.mhclo"
        part = humans.add_mhclo_asset(str(mhclo), base, asset_type=kind,
                                      material_type="GAMEENGINE", subdiv_levels=0)
        if mhmat:
            materials = mpfb_service("materialservice", "MaterialService")
            materials.delete_all_materials(part)
            materials.create_material_from_mhmat(mhmat, part) if hasattr(
                materials, "create_material_from_mhmat") else None
        return part

    eyes = add("eyes", "low-poly", "Eyes")
    _textured_material(eyes, "eyes", MH / "eyes" / "materials" / f"{spec['eyes']}_eye.png")
    _shade_texture(eyes, spec.get("eye_shade", 1.0))
    if spec["hair"]:
        add("hair", spec["hair"], "Hair")
    if spec.get("brows", True):
        add("eyebrows", "eyebrow001", "Eyebrows")
    add("eyelashes", "eyelashes01", "Eyelashes")
    for item in spec["clothes"]:
        add("clothes", item, "Clothes")
    return base, rig


def _textured_material(obj, name: str, texture: Path) -> None:
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    image = nodes.new("ShaderNodeTexImage")
    image.image = bpy.data.images.load(str(texture))
    shader = nodes["Principled BSDF"]
    shader.inputs["Roughness"].default_value = 0.15
    material.node_tree.links.new(image.outputs["Color"], shader.inputs["Base Color"])
    obj.data.materials.clear()
    obj.data.materials.append(material)


def _shade_texture(obj, amount: float) -> None:
    if amount == 1.0:
        return
    image = next(n.image for n in obj.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    pixels = list(image.pixels)
    for channel in range(3):
        pixels[channel::4] = [value * amount for value in pixels[channel::4]]
    image.pixels.foreach_set(pixels)
    image.pack()


def finish_meshes(rig) -> None:
    """Freeze the body shape and delete hidden geometry so it exports cleanly."""
    for obj in [o for o in bpy.data.objects if o.type == "MESH" and o.find_armature() == rig]:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        if obj.data.shape_keys:
            bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
        for modifier in list(obj.modifiers):
            if modifier.type == "ARMATURE":
                continue
            if modifier.type == "MASK":
                bpy.ops.object.modifier_apply(modifier=modifier.name)
            else:
                obj.modifiers.remove(modifier)


def apply_likeness(spec: dict, base, rig, skin_path: Path) -> None:
    """Copy a specific face, if its (private, untracked) source files are here."""
    texture = spec.get("face_texture")
    if not texture or not (ROOT / texture).exists():
        return
    tool = load_tool("skin_transfer")
    tool.transfer(base, ROOT / texture, skin_path)
    reference = ROOT / spec["reference"]
    if reference.exists():
        tool.reshape(base, rig.children)
        tool.project_reference(base, reference, skin_path)
    else:
        tool.soften_eyebrows(rig.children)


def strip_covered_skin(body, rig) -> None:
    """Delete skin lying under clothing, so it cannot poke through when bending."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    garments = [BVHTree.FromObject(o, depsgraph) for o in rig.children
                if o.type == "MESH" and o != body and any(item in o.name for item in GARMENTS)]
    work = bmesh.new()
    work.from_mesh(body.data)
    work.normal_update()
    covered = {v for v in work.verts
               if any(tree.ray_cast(v.co, v.normal, 0.04)[0] for tree in garments)}
    # Keep a rim of skin inside every opening (collar, sleeves).
    for _ring in range(2):
        covered = {v for v in covered if all(e.other_vert(v) in covered for e in v.link_edges)}
    bmesh.ops.delete(work, geom=[f for f in work.faces if all(v in covered for v in f.verts)],
                     context="FACES")
    work.to_mesh(body.data)
    work.free()


def import_animation_source():
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(UAL / "AnimationLibrary_Godot_Standard.glb"))
    added = [o for o in bpy.data.objects if o not in before]
    source = next(o for o in added if o.type == "ARMATURE")
    return source, added


def retarget(source, target) -> list:
    order = []

    def walk(bone):
        order.append(bone.name)
        for child in bone.children:
            walk(child)

    for bone in target.data.bones:
        if bone.parent is None:
            walk(bone)

    from_target = {t: s for s, t in BONE_MAP.items()
                   if s in source.data.bones and t in target.data.bones}
    s_rest = {n: b.matrix_local.to_quaternion() for n, b in source.data.bones.items()}
    t_rest = {n: b.matrix_local.to_quaternion() for n, b in target.data.bones.items()}

    def direction(armature, bone: str, child: str) -> Vector:
        return (armature.data.bones[child].head_local - armature.data.bones[bone].head_local).normalized()

    to_source = {t: s for t, s in from_target.items()}
    align = {}
    for t_name, s_name in from_target.items():
        child = ALIGN_CHILD.get(t_name)
        if child in to_source:
            align[t_name] = direction(target, t_name, child).rotation_difference(
                direction(source, s_name, to_source[child]))
        elif t_name.startswith(("thumb_03", "index_03", "middle_03", "ring_03", "pinky_03")):
            parent = target.data.bones[t_name].parent.name
            align[t_name] = align.get(parent, Quaternion())
        else:
            align[t_name] = Quaternion()

    hip_scale = target.data.bones["pelvis"].head_local.z / source.data.bones["DEF-hips"].head_local.z
    source.animation_data_create()
    target.animation_data_create()
    for pose_bone in target.pose.bones:
        pose_bone.rotation_mode = "QUATERNION"

    baked = []
    library = {a.name: a for a in bpy.data.actions}
    for source_name, clip_name in CLIPS.items():
        action = library[source_name]
        source.animation_data.action = action
        if action.slots:
            source.animation_data.action_slot = action.slots[0]
        out = bpy.data.actions.new(clip_name)
        target.animation_data.action = out
        first, last = (int(round(v)) for v in action.frame_range)
        previous = {}
        for frame in range(first, last + 1):
            bpy.context.scene.frame_set(frame)
            posed = {}
            for name in order:
                bone = target.data.bones[name]
                if bone.parent:
                    parent = bone.parent.name
                    carried = posed[parent] @ t_rest[parent].inverted() @ t_rest[name]
                else:
                    carried = t_rest[name].copy()
                s_name = from_target.get(name)
                if s_name is None:
                    posed[name] = carried
                    continue
                s_pose = source.pose.bones[s_name].matrix.to_quaternion()
                wanted = s_pose @ s_rest[s_name].inverted() @ align[name] @ t_rest[name]
                posed[name] = wanted
                basis = carried.inverted() @ wanted
                if name in previous:
                    basis.make_compatible(previous[name])
                previous[name] = basis
                pose_bone = target.pose.bones[name]
                pose_bone.rotation_quaternion = basis
                pose_bone.keyframe_insert("rotation_quaternion", frame=frame - first)
            moved = (source.pose.bones["DEF-hips"].matrix.translation
                     - source.data.bones["DEF-hips"].head_local) * hip_scale
            pelvis = target.pose.bones["pelvis"]
            pelvis.location = t_rest["pelvis"].inverted() @ moved
            pelvis.keyframe_insert("location", frame=frame - first)
        baked.append(out)
    target.animation_data.action = None
    for pose_bone in target.pose.bones:
        pose_bone.matrix_basis.identity()
    return baked


def export(rig, path: Path) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for obj in bpy.data.objects:
        if obj.type == "MESH" and obj.find_armature() == rig:
            obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", use_selection=True,
        export_animations=True, export_animation_mode="ACTIONS",
        export_image_format="AUTO", export_yup=True)


def main() -> None:
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    unpack_sources()
    for name in wanted or CHARACTERS:
        bpy.ops.wm.read_homefile(use_empty=True)
        _base, rig = build_human(CHARACTERS[name])
        finish_meshes(rig)
        texture = CHARACTERS[name].get("face_texture")
        apply_likeness(CHARACTERS[name], _base, rig, OUT / f"{name}_skin.png")
        strip_covered_skin(_base, rig)
        rig.name = "Rig"
        source, added = import_animation_source()
        baked = retarget(source, rig)
        for obj in added:
            bpy.data.objects.remove(obj, do_unlink=True)
        for action in list(bpy.data.actions):
            if action not in baked:
                bpy.data.actions.remove(action)
        for clip in baked:  # imported names may have forced a ".001" suffix
            clip.name = clip.name.split(".")[0]
        export(rig, OUT / f"{name}.glb")
        triangles = sum(sum(len(p.vertices) - 2 for p in o.data.polygons)
                        for o in bpy.data.objects if o.type == "MESH")
        print(f"BUILT {name}: {triangles} triangles, {len(baked)} clips")


if __name__ == "__main__":
    main()
