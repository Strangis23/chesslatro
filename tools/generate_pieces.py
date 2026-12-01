"""
Generates 12 high-resolution Staunton chess piece PNG sprites (White & Black)
using Blender 5.2.2 in headless mode (Cycles CPU, transparent background).

Run via:
  /run/media/system/Games/Apps/blender-5.2.2-linux-x64/blender --background --python tools/generate_pieces.py
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_DIR = os.path.dirname(SCRIPT_DIR)
OUT_DIR = os.path.join(PROJECT_DIR, "assets", "pieces")
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def set_smooth(obj):
    if obj.type != "MESH":
        return
    mesh = obj.data
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()


def create_lathe_mesh(name, profile_rz, segments=48):
    """Create a revolved mesh around Z from a list of (radius, z) points."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)

    bm = bmesh.new()
    rings = []
    for r, z in profile_rz:
        if r <= 1e-4:
            v = bm.verts.new((0.0, 0.0, z))
            rings.append([v])
        else:
            ring = []
            for i in range(segments):
                ang = (2.0 * math.pi * i) / segments
                ring.append(bm.verts.new((r * math.cos(ang), r * math.sin(ang), z)))
            rings.append(ring)

    bm.verts.ensure_lookup_table()

    for idx in range(len(rings) - 1):
        r0 = rings[idx]
        r1 = rings[idx + 1]
        if len(r0) == 1 and len(r1) == 1:
            continue
        elif len(r0) == 1:
            v0 = r0[0]
            for i in range(segments):
                v1 = r1[i]
                v2 = r1[(i + 1) % segments]
                bm.faces.new((v0, v2, v1))
        elif len(r1) == 1:
            v1 = r1[0]
            for i in range(segments):
                v0 = r0[i]
                v2 = r0[(i + 1) % segments]
                bm.faces.new((v0, v2, v1))
        else:
            for i in range(segments):
                ni = (i + 1) % segments
                bm.faces.new((r0[i], r0[ni], r1[ni], r1[i]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    set_smooth(obj)
    return obj


def join_objects(name, objs):
    if not objs:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    res = bpy.context.view_layer.objects.active
    res.name = name
    return res


def add_uv_sphere(name, radius, loc, segments=32, rings=20):
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=segments, ring_count=rings, radius=radius, location=loc
    )
    obj = bpy.context.active_object
    obj.name = name
    set_smooth(obj)
    return obj


def add_box(name, size, loc, bevel=0.015):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (size[0], size[1], size[2])
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0.0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 3
        bpy.ops.object.modifier_apply(modifier=mod.name)
    set_smooth(obj)
    return obj


def add_cylinder(name, radius, depth, loc, vertices=36):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices, radius=radius, depth=depth, location=loc
    )
    obj = bpy.context.active_object
    obj.name = name
    set_smooth(obj)
    return obj


def apply_boolean_diff(target, cutter):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = target
    target.select_set(True)
    mod = target.modifiers.new("BoolDiff", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.object = cutter
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(cutter, do_unlink=True)


# --- Piece Builders ---

def build_pawn():
    profile = [
        (0.0, 0.0),
        (0.46, 0.0),
        (0.48, 0.06),
        (0.45, 0.13),
        (0.39, 0.17),
        (0.42, 0.22),
        (0.35, 0.27),
        (0.27, 0.38),
        (0.21, 0.56),
        (0.18, 0.72),
        (0.28, 0.77),
        (0.30, 0.81),
        (0.24, 0.85),
        (0.17, 0.88),
        (0.17, 0.92),
        (0.0, 0.92),
    ]
    body = create_lathe_mesh("PawnBody", profile)
    head = add_uv_sphere("PawnHead", 0.27, (0.0, 0.0, 1.13))
    return join_objects("Pawn", [body, head])


def build_rook():
    profile = [
        (0.0, 0.0),
        (0.50, 0.0),
        (0.52, 0.07),
        (0.48, 0.15),
        (0.41, 0.20),
        (0.44, 0.26),
        (0.36, 0.32),
        (0.31, 0.52),
        (0.27, 0.86),
        (0.29, 0.96),
        (0.39, 1.04),
        (0.43, 1.12),
        (0.43, 1.40),
        (0.26, 1.40),
        (0.26, 1.24),
        (0.0, 1.24),
    ]
    body = create_lathe_mesh("RookBody", profile)
    # Cut 6 clean crenelations around the turret crown
    num_notches = 6
    for i in range(num_notches):
        ang = (2.0 * math.pi * i) / num_notches + math.pi / 6.0
        cutter = add_box(f"Notch_{i}", (0.16, 0.95, 0.24), (0.0, 0.0, 1.37), bevel=0.0)
        cutter.rotation_euler = (0.0, 0.0, ang)
        apply_boolean_diff(body, cutter)
    set_smooth(body)
    return body


def build_bishop():
    profile = [
        (0.0, 0.0),
        (0.50, 0.0),
        (0.52, 0.07),
        (0.48, 0.15),
        (0.41, 0.20),
        (0.44, 0.26),
        (0.35, 0.32),
        (0.28, 0.50),
        (0.22, 0.82),
        (0.19, 0.98),
        (0.32, 1.04),
        (0.34, 1.09),
        (0.24, 1.14),
        # Mitre bulb
        (0.29, 1.22),
        (0.34, 1.35),
        (0.32, 1.49),
        (0.22, 1.62),
        (0.10, 1.72),
        (0.0, 1.75),
    ]
    body = create_lathe_mesh("BishopBody", profile)
    # Classic diagonal mitre slot carved cleanly on the front-right of the bulb
    cutter = add_box("MitreSlot", (0.55, 0.90, 0.085), (0.20, -0.05, 1.48), bevel=0.0)
    cutter.rotation_euler = (0.0, math.radians(-42.0), 0.0)
    apply_boolean_diff(body, cutter)
    set_smooth(body)
    finial = add_uv_sphere("BishopFinial", 0.095, (0.0, 0.0, 1.81))
    return join_objects("Bishop", [body, finial])


def build_queen():
    profile = [
        (0.0, 0.0),
        (0.54, 0.0),
        (0.56, 0.08),
        (0.52, 0.16),
        (0.44, 0.22),
        (0.47, 0.28),
        (0.37, 0.35),
        (0.30, 0.56),
        (0.23, 0.94),
        (0.21, 1.15),
        (0.36, 1.22),
        (0.39, 1.28),
        (0.29, 1.34),
        (0.34, 1.44),
        (0.44, 1.66),
        (0.36, 1.66),
        (0.26, 1.48),
        (0.0, 1.48),
    ]
    body = create_lathe_mesh("QueenBody", profile)
    parts = [body]

    # Coronet points + pearls around the crown
    num_points = 8
    for i in range(num_points):
        ang = (2.0 * math.pi * i) / num_points
        r_tip = 0.42
        x = r_tip * math.cos(ang)
        y = r_tip * math.sin(ang)
        # Tapered spike
        bpy.ops.mesh.primitive_cone_add(
            vertices=16, radius1=0.085, radius2=0.025, depth=0.22,
            location=(x * 0.93, y * 0.93, 1.68)
        )
        spike = bpy.context.active_object
        spike.rotation_euler = (
            math.sin(ang) * math.radians(-16.0),
            math.cos(ang) * math.radians(16.0),
            0.0,
        )
        set_smooth(spike)
        parts.append(spike)
        pearl = add_uv_sphere(f"QueenPearl_{i}", 0.06, (x * 1.03, y * 1.03, 1.81), segments=20, rings=14)
        parts.append(pearl)

    dome = add_uv_sphere("QueenDome", 0.24, (0.0, 0.0, 1.56))
    dome.scale = (1.0, 1.0, 0.85)
    bpy.ops.object.transform_apply(scale=True)
    finial = add_uv_sphere("QueenFinial", 0.10, (0.0, 0.0, 1.85))
    parts.extend([dome, finial])
    return join_objects("Queen", parts)


def build_king():
    profile = [
        (0.0, 0.0),
        (0.56, 0.0),
        (0.58, 0.08),
        (0.54, 0.17),
        (0.46, 0.23),
        (0.49, 0.29),
        (0.38, 0.36),
        (0.31, 0.58),
        (0.24, 0.98),
        (0.22, 1.22),
        (0.38, 1.29),
        (0.41, 1.36),
        (0.31, 1.42),
        (0.36, 1.54),
        (0.43, 1.72),
        (0.35, 1.80),
        (0.18, 1.84),
        (0.0, 1.84),
    ]
    body = create_lathe_mesh("KingBody", profile)
    # Iconic cross finial (offset Y thickness slightly so no coplanar overlap)
    v_bar = add_box("KingCrossV", (0.12, 0.12, 0.42), (0.0, 0.0, 2.04), bevel=0.022)
    h_bar = add_box("KingCrossH", (0.36, 0.10, 0.12), (0.0, 0.0, 2.09), bevel=0.020)
    return join_objects("King", [body, v_bar, h_bar])


def build_knight():
    # Turned base
    base_profile = [
        (0.0, 0.0),
        (0.52, 0.0),
        (0.54, 0.08),
        (0.50, 0.16),
        (0.42, 0.22),
        (0.45, 0.28),
        (0.37, 0.35),
        (0.32, 0.44),
        (0.0, 0.44),
    ]
    base = create_lathe_mesh("KnightBase", base_profile)

    # Classic Staunton horse-head profile in XZ plane (facing -X, left)
    pts_2d = [
        (-0.30, 0.40),   # front chest base
        (-0.32, 0.62),   # lower chest
        (-0.20, 0.86),   # throat curve
        (-0.12, 1.02),   # under jaw
        (-0.28, 0.94),   # chin / lower lip
        (-0.46, 0.92),   # mouth bottom
        (-0.54, 1.04),   # nose tip
        (-0.49, 1.18),   # upper snout
        (-0.30, 1.36),   # bridge of nose
        (-0.18, 1.52),   # forehead
        (-0.10, 1.72),   # ear tip
        (0.03, 1.58),    # behind ear
        (0.20, 1.60),    # top crest of mane
        (0.38, 1.44),    # upper mane curve
        (0.46, 1.18),    # mid mane
        (0.47, 0.88),    # lower mane
        (0.42, 0.60),    # back neck
        (0.33, 0.40),    # back base
    ]

    curve_data = bpy.data.curves.new("KnightHeadCurve", type="CURVE")
    curve_data.dimensions = "2D"
    curve_data.fill_mode = "BOTH"
    curve_data.extrude = 0.17
    curve_data.bevel_depth = 0.06
    curve_data.bevel_resolution = 6

    spline = curve_data.splines.new("NURBS")
    spline.points.add(len(pts_2d) - 1)
    for i, (x, z) in enumerate(pts_2d):
        spline.points[i].co = (x, z, 0.0, 1.0)
    spline.use_cyclic_u = True
    spline.order_u = 3
    spline.resolution_u = 20

    head_obj = bpy.data.objects.new("KnightHead", curve_data)
    bpy.context.collection.objects.link(head_obj)
    # Rotate from XY plane into XZ plane so Z is up and -X is facing left
    head_obj.rotation_euler = (math.radians(90.0), 0.0, 0.0)

    bpy.ops.object.select_all(action="DESELECT")
    head_obj.select_set(True)
    bpy.context.view_layer.objects.active = head_obj
    bpy.ops.object.convert(target="MESH")
    head_mesh = bpy.context.active_object
    bpy.ops.object.transform_apply(rotation=True)
    set_smooth(head_mesh)

    # Clean raised sculptural eye & brow detail (no boolean shading artifacts)
    eye_l = add_uv_sphere("EyeL", 0.048, (-0.19, -0.22, 1.38), segments=18, rings=12)
    eye_r = add_uv_sphere("EyeR", 0.048, (-0.19, 0.22, 1.38), segments=18, rings=12)
    nostril_l = add_uv_sphere("NostrilL", 0.032, (-0.43, -0.21, 1.08), segments=14, rings=10)
    nostril_r = add_uv_sphere("NostrilR", 0.032, (-0.43, 0.21, 1.08), segments=14, rings=10)
    return join_objects("Knight", [base, head_mesh, eye_l, eye_r, nostril_l, nostril_r])


# --- Materials & Studio Setup ---

def create_piece_material(is_white):
    name = "WhiteIvory" if is_white else "BlackObsidian"
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")

    # Subtle Fresnel rim darkening for White (crisp contour on light squares)
    # and subtle cool sheen lift for Black (readable silhouette on dark squares)
    layer_weight = nt.nodes.new("ShaderNodeLayerWeight")
    layer_weight.inputs["Blend"].default_value = 0.35

    mix_col = nt.nodes.new("ShaderNodeMix")
    mix_col.data_type = "RGBA"

    if is_white:
        mix_col.inputs["A"].default_value = (0.95, 0.91, 0.82, 1.0)  # warm ivory
        mix_col.inputs["B"].default_value = (0.42, 0.34, 0.25, 1.0)  # subtle warm bronze rim
        bsdf.inputs["Roughness"].default_value = 0.28
        bsdf.inputs["Coat Weight"].default_value = 0.25
        bsdf.inputs["Coat Roughness"].default_value = 0.14
    else:
        mix_col.inputs["A"].default_value = (0.012, 0.014, 0.020, 1.0)  # rich deep ebony
        mix_col.inputs["B"].default_value = (0.09, 0.11, 0.15, 1.0)     # crisp dark-slate rim
        bsdf.inputs["Roughness"].default_value = 0.28
        bsdf.inputs["Coat Weight"].default_value = 0.22
        bsdf.inputs["Coat Roughness"].default_value = 0.15

    nt.links.new(layer_weight.outputs["Facing"], mix_col.inputs["Factor"])
    nt.links.new(mix_col.outputs["Result"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def setup_render_and_studio():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 36
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 256
    scene.render.resolution_y = 256
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.film_transparent = True

    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.15

    # Subtle low-key studio world so ebony stays truly dark and dramatic
    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.20, 0.22, 0.25, 1.0)
        bg.inputs[1].default_value = 0.40

    # Orthographic camera looking slightly downward from front (-Y)
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.65
    cam = bpy.data.objects.new("Cam", cam_data)
    bpy.context.collection.objects.link(cam)
    cam.location = (0.0, -5.0, 1.85)
    direction = Vector((0.0, 0.0, 1.02)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam

    # 3-point studio lighting
    def add_area(name, loc, target, energy, size, color):
        ldata = bpy.data.lights.new(name, type="AREA")
        ldata.energy = energy
        ldata.size = size
        ldata.color = color
        lobj = bpy.data.objects.new(name, ldata)
        bpy.context.collection.objects.link(lobj)
        lobj.location = loc
        d = Vector(target) - Vector(loc)
        lobj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()

    # Key light (top-left front)
    add_area("KeyLight", (-3.2, -3.5, 4.2), (0.0, 0.0, 0.9), 260.0, 3.0, (1.0, 0.96, 0.90))
    # Fill light (right front)
    add_area("FillLight", (3.6, -2.6, 2.2), (0.0, 0.0, 0.9), 115.0, 3.8, (0.86, 0.92, 1.0))
    # Rim light (top-back right for sharp silhouette separation)
    add_area("RimLight", (2.2, 3.4, 3.8), (0.0, 0.0, 1.0), 340.0, 2.6, (0.95, 0.97, 1.0))
    # Second subtle rim on left back
    add_area("RimLightL", (-2.6, 3.0, 2.8), (0.0, 0.0, 1.0), 210.0, 2.4, (1.0, 0.95, 0.90))


def add_subtle_outline_and_shadow(png_path, is_white):
    """Add a clean, crisp 2px silhouette outline & subtle drop shadow using Blender's image buffer."""
    import numpy as np

    img = bpy.data.images.load(png_path, check_existing=False)
    w, h = img.size
    arr = np.array(img.pixels[:], dtype=np.float32).reshape((h, w, 4))
    bpy.data.images.remove(img)

    alpha = arr[:, :, 3]

    # Compute 2px dilated alpha for crisp outline
    dilated = alpha.copy()
    for dy in (-2, -1, 0, 1, 2):
        for dx in (-2, -1, 0, 1, 2):
            if dx * dx + dy * dy <= 5:
                shifted = np.roll(np.roll(alpha, dy, axis=0), dx, axis=1)
                dilated = np.maximum(dilated, shifted)

    # Subtle downward soft shadow (offset down by 5px in image Y-up coords => roll -5)
    shadow = np.roll(alpha, -6, axis=0)
    # Box blur shadow 3 times
    for _ in range(4):
        s = shadow.copy()
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                s += np.roll(np.roll(shadow, dy, axis=0), dx, axis=1)
        shadow = s / 10.0
    shadow = np.clip(shadow * 0.42, 0.0, 1.0)

    # Compose: shadow -> outline -> piece
    out = np.zeros_like(arr)
    # Shadow layer (dark charcoal)
    out[:, :, 0:3] = 0.03
    out[:, :, 3] = shadow

    # Outline layer
    outline_mask = np.clip(dilated - alpha, 0.0, 1.0)
    if is_white:
        outline_col = np.array([0.14, 0.11, 0.09], dtype=np.float32)
        outline_a = outline_mask * 0.82
    else:
        # Subtle warm-ivory/silver thin hairline so black pieces pop on very dark squares too
        outline_col = np.array([0.82, 0.85, 0.90], dtype=np.float32)
        outline_a = outline_mask * 0.36

    # Alpha-over outline onto shadow
    inv_oa = 1.0 - outline_a
    new_a = outline_a + out[:, :, 3] * inv_oa
    safe_a = np.maximum(new_a, 1e-6)
    for c in range(3):
        out[:, :, c] = (outline_col[c] * outline_a + out[:, :, c] * out[:, :, 3] * inv_oa) / safe_a
    out[:, :, 3] = new_a

    # Alpha-over original piece onto (shadow + outline)
    pa = alpha
    inv_pa = 1.0 - pa
    final_a = pa + out[:, :, 3] * inv_pa
    safe_fa = np.maximum(final_a, 1e-6)
    for c in range(3):
        out[:, :, c] = (arr[:, :, c] * pa + out[:, :, c] * out[:, :, 3] * inv_pa) / safe_fa
    out[:, :, 3] = final_a

    # Save back via Blender image
    res_img = bpy.data.images.new("Result", width=w, height=h, alpha=True)
    res_img.pixels.foreach_set(out.ravel())
    res_img.filepath_raw = png_path
    res_img.file_format = "PNG"
    res_img.save()
    bpy.data.images.remove(res_img)


def main():
    clear_scene()
    setup_render_and_studio()

    mat_white = create_piece_material(True)
    mat_black = create_piece_material(False)

    builders = {
        "pawn": build_pawn,
        "rook": build_rook,
        "knight": build_knight,
        "bishop": build_bishop,
        "queen": build_queen,
        "king": build_king,
    }

    for piece_name, builder in builders.items():
        obj = builder()
        # Normalize base to z = 0
        min_z = min((obj.matrix_world @ Vector(v.co)).z for v in obj.data.vertices)
        obj.location.z -= min_z

        for color_key, mat, is_white in [
            ("w", mat_white, True),
            ("b", mat_black, False),
        ]:
            obj.data.materials.clear()
            obj.data.materials.append(mat)

            out_path = os.path.join(OUT_DIR, f"{color_key}_{piece_name}.png")
            bpy.context.scene.render.filepath = out_path
            bpy.ops.render.render(write_still=True)
            add_subtle_outline_and_shadow(out_path, is_white)
            print(f"Rendered: {out_path}")

        bpy.data.objects.remove(obj, do_unlink=True)

    print("All 12 chess piece sprites generated successfully!")


if __name__ == "__main__":
    main()
