"""
Generates 5 sculpted 3D Chess Trophy sprites (Beginner, Intermediate, Advanced,
Master, Grand Master) + 1 Minor Boss Shield emblem (160x160 transparent PNGs)
using Blender 5.2.2 headless (Cycles CPU).
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_DIR = os.path.dirname(SCRIPT_DIR)
OUT_DIR = os.path.join(PROJECT_DIR, "assets", "trophies")
ICON_DIR = os.path.join(PROJECT_DIR, "assets", "icons")
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(ICON_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def set_smooth(obj):
    if obj.type != "MESH":
        return
    obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
    obj.data.update()


def create_lathe(name, profile_rz, segments=44, mat=None):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    rings = []
    for r, z in profile_rz:
        if r <= 1e-4:
            rings.append([bm.verts.new((0.0, 0.0, z))])
        else:
            ring = []
            for i in range(segments):
                ang = (2.0 * math.pi * i) / segments
                ring.append(bm.verts.new((r * math.cos(ang), r * math.sin(ang), z)))
            rings.append(ring)
    bm.verts.ensure_lookup_table()
    for idx in range(len(rings) - 1):
        r0, r1 = rings[idx], rings[idx + 1]
        if len(r0) == 1 and len(r1) == 1:
            continue
        elif len(r0) == 1:
            for i in range(segments):
                bm.faces.new((r0[0], r1[(i + 1) % segments], r1[i]))
        elif len(r1) == 1:
            for i in range(segments):
                bm.faces.new((r0[i], r0[(i + 1) % segments], r1[0]))
        else:
            for i in range(segments):
                ni = (i + 1) % segments
                bm.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    set_smooth(obj)
    if mat:
        obj.data.materials.append(mat)
    return obj


def make_mat(name, col, metallic=0.85, roughness=0.18, emit_col=None, emit_str=0.0):
    mat = bpy.data.materials.new(name)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*col, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Coat Weight"].default_value = 0.25
    if emit_col is not None and emit_str > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emit_col, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_str
    return mat


def add_handle(x_sign, z_mid, scale_r, mat):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=scale_r, minor_radius=0.055,
        major_segments=28, minor_segments=14,
        location=(x_sign * 0.46, 0.0, z_mid)
    )
    t = bpy.context.active_object
    t.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    t.scale = (0.78, 1.15, 1.0)
    bpy.ops.object.transform_apply(rotation=True, scale=True)
    set_smooth(t)
    t.data.materials.append(mat)
    return t


def setup_studio():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 160
    scene.render.resolution_y = 160
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.exposure = 0.22

    world = bpy.data.worlds.new("TrophyWorld")
    scene.world = world
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.28, 0.30, 0.36, 1.0)
        bg.inputs[1].default_value = 0.65

    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.65
    cam = bpy.data.objects.new("Cam", cam_data)
    bpy.context.collection.objects.link(cam)
    cam.location = (0.0, -5.0, 1.65)
    d = Vector((0.0, 0.0, 1.05)) - cam.location
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam

    def add_light(name, loc, energy, size, col):
        ld = bpy.data.lights.new(name, type="AREA")
        ld.energy = energy
        ld.size = size
        ld.color = col
        lo = bpy.data.objects.new(name, ld)
        bpy.context.collection.objects.link(lo)
        lo.location = loc
        dd = Vector((0, 0, 1.0)) - Vector(loc)
        lo.rotation_euler = dd.to_track_quat("-Z", "Y").to_euler()

    add_light("Key", (-3.0, -3.2, 4.2), 280.0, 3.0, (1.0, 0.96, 0.88))
    add_light("Fill", (3.2, -2.5, 2.5), 150.0, 3.5, (0.85, 0.92, 1.0))
    add_light("Rim", (0.0, 3.4, 3.6), 300.0, 2.8, (1.0, 0.98, 0.92))


def postprocess_outline_shadow(png_path):
    import numpy as np
    img = bpy.data.images.load(png_path, check_existing=False)
    w, h = img.size
    arr = np.array(img.pixels[:], dtype=np.float32).reshape((h, w, 4))
    bpy.data.images.remove(img)
    alpha = arr[:, :, 3]
    dil = alpha.copy()
    for dy in (-2, -1, 0, 1, 2):
        for dx in (-2, -1, 0, 1, 2):
            if dx * dx + dy * dy <= 5:
                dil = np.maximum(dil, np.roll(np.roll(alpha, dy, axis=0), dx, axis=1))
    mask = np.clip(dil - alpha, 0.0, 1.0)
    oa = mask * 0.82
    out = arr.copy()
    inv = 1.0 - alpha
    final_a = alpha + oa * inv
    safe = np.maximum(final_a, 1e-6)
    for c in range(3):
        out[:, :, c] = (arr[:, :, c] * alpha + 0.05 * oa * inv) / safe
    out[:, :, 3] = final_a
    res = bpy.data.images.new("Res", width=w, height=h, alpha=True)
    res.pixels.foreach_set(out.ravel())
    res.filepath_raw = png_path
    res.file_format = "PNG"
    res.save()
    bpy.data.images.remove(res)


def render_and_cleanup(out_path, objs):
    bpy.context.scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)
    postprocess_outline_shadow(out_path)
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    print(f"Rendered: {out_path}")


def build_pedestal(mat_base, mat_band):
    base = create_lathe("Pedestal", [
        (0.0, 0.0), (0.56, 0.0), (0.58, 0.08), (0.50, 0.12),
        (0.48, 0.34), (0.52, 0.38), (0.40, 0.42), (0.0, 0.42)
    ], mat=mat_base)
    bpy.ops.mesh.primitive_cylinder_add(vertices=36, radius=0.495, depth=0.12, location=(0, 0, 0.23))
    plaque = bpy.context.active_object
    set_smooth(plaque)
    plaque.data.materials.append(mat_band)
    return [base, plaque]


def build_cup(mat_cup, height_scale=1.0, width_scale=1.0, handles=True):
    profile = [
        (0.0, 0.42),
        (0.32 * width_scale, 0.42),
        (0.16 * width_scale, 0.56),
        (0.13 * width_scale, 0.78 * height_scale),
        (0.24 * width_scale, 0.88 * height_scale),
        (0.42 * width_scale, 1.12 * height_scale),
        (0.50 * width_scale, 1.48 * height_scale),
        (0.44 * width_scale, 1.48 * height_scale),
        (0.32 * width_scale, 1.10 * height_scale),
        (0.0, 1.04 * height_scale),
    ]
    cup = create_lathe("Cup", profile, mat=mat_cup)
    objs = [cup]
    if handles:
        objs.append(add_handle(-1.0, 1.20 * height_scale, 0.24 * width_scale, mat_cup))
        objs.append(add_handle(1.0, 1.20 * height_scale, 0.24 * width_scale, mat_cup))
    return objs


def main():
    clear_scene()
    setup_studio()

    m_obsidian = make_mat("Obsidian", (0.06, 0.07, 0.09), metallic=0.25, roughness=0.22)
    m_bronze = make_mat("Bronze", (0.78, 0.46, 0.22), metallic=0.84, roughness=0.24, emit_col=(0.8, 0.45, 0.2), emit_str=0.08)
    m_silver = make_mat("Silver", (0.82, 0.86, 0.93), metallic=0.90, roughness=0.16, emit_col=(0.8, 0.85, 0.95), emit_str=0.08)
    m_sapphire = make_mat("Sapphire", (0.20, 0.58, 0.98), metallic=0.72, roughness=0.15, emit_col=(0.2, 0.6, 1.0), emit_str=0.25)
    m_ruby = make_mat("Ruby", (0.94, 0.16, 0.28), metallic=0.75, roughness=0.14, emit_col=(0.95, 0.18, 0.28), emit_str=0.28)
    m_gold = make_mat("Gold", (1.0, 0.78, 0.18), metallic=0.92, roughness=0.14, emit_col=(1.0, 0.80, 0.20), emit_str=0.25)
    m_diamond = make_mat("Diamond", (0.72, 0.95, 1.0), metallic=0.25, roughness=0.06, emit_col=(0.75, 0.96, 1.0), emit_str=0.55)

    # 1. Beginner Trophy (Major Boss 1 — Bronze Cup + Pawn Sphere Finial)
    objs = build_pedestal(m_obsidian, m_bronze) + build_cup(m_bronze, height_scale=0.92, width_scale=0.88, handles=False)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.19, location=(0, 0, 1.54), segments=28, ring_count=18)
    top = bpy.context.active_object
    set_smooth(top)
    top.data.materials.append(m_bronze)
    objs.append(top)
    render_and_cleanup(os.path.join(OUT_DIR, "trophy_beginner.png"), objs)

    # 2. Intermediate Trophy (Major Boss 2 — Gleaming Silver Chalice with Handles)
    objs = build_pedestal(m_obsidian, m_silver) + build_cup(m_silver, height_scale=0.98, width_scale=0.95, handles=True)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.16, location=(0, 0, 1.66), segments=28, ring_count=18)
    top = bpy.context.active_object
    set_smooth(top)
    top.data.materials.append(m_silver)
    objs.append(top)
    render_and_cleanup(os.path.join(OUT_DIR, "trophy_intermediate.png"), objs)

    # 3. Advanced Trophy (Major Boss 4 — Sapphire & Gold Goblet with Mitre Spire)
    objs = build_pedestal(m_obsidian, m_gold) + build_cup(m_sapphire, height_scale=1.02, width_scale=1.0, handles=True)
    bpy.ops.mesh.primitive_cone_add(vertices=28, radius1=0.22, radius2=0.02, depth=0.42, location=(0, 0, 1.76))
    spire = bpy.context.active_object
    set_smooth(spire)
    spire.data.materials.append(m_gold)
    objs.append(spire)
    render_and_cleanup(os.path.join(OUT_DIR, "trophy_advanced.png"), objs)

    # 4. Master Trophy (Major Boss 6 — Crimson Ruby & Gold Rook-Crowned Cup)
    objs = build_pedestal(m_obsidian, m_gold) + build_cup(m_ruby, height_scale=1.05, width_scale=1.04, handles=True)
    turret = create_lathe("Turret", [
        (0.0, 1.54), (0.30, 1.54), (0.34, 1.82), (0.20, 1.82), (0.20, 1.68), (0.0, 1.68)
    ], mat=m_gold)
    objs.append(turret)
    render_and_cleanup(os.path.join(OUT_DIR, "trophy_master.png"), objs)

    # 5. Grand Master Trophy (Major Boss 8 — Radiant Gold & Diamond King Cross Championship Cup!)
    objs = build_pedestal(m_obsidian, m_diamond) + build_cup(m_gold, height_scale=1.06, width_scale=1.08, handles=True)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.22, location=(0, 0, 1.66), segments=28, ring_count=18)
    orb = bpy.context.active_object
    set_smooth(orb)
    orb.data.materials.append(m_diamond)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 1.98))
    cv = bpy.context.active_object
    cv.scale = (0.11, 0.11, 0.36)
    bpy.ops.object.transform_apply(scale=True)
    cv.data.materials.append(m_gold)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 2.02))
    ch = bpy.context.active_object
    ch.scale = (0.32, 0.09, 0.11)
    bpy.ops.object.transform_apply(scale=True)
    ch.data.materials.append(m_gold)
    objs.extend([orb, cv, ch])
    render_and_cleanup(os.path.join(OUT_DIR, "trophy_grandmaster.png"), objs)

    # 6. Minor Boss Emblem (Silver-Gold Shield + Star)
    bpy.context.scene.render.resolution_x = 128
    bpy.context.scene.render.resolution_y = 128
    cam = bpy.context.scene.camera
    cam.location = (0.0, -5.0, 1.05)
    d = Vector((0.0, 0.0, 1.05)) - cam.location
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = 2.2

    curve_data = bpy.data.curves.new("MBShield", type="CURVE")
    curve_data.dimensions = "2D"
    curve_data.fill_mode = "BOTH"
    curve_data.extrude = 0.18
    curve_data.bevel_depth = 0.05
    spline = curve_data.splines.new("POLY")
    pts = [(0.0, 1.88), (0.72, 1.58), (0.62, 0.85), (0.0, 0.22), (-0.62, 0.85), (-0.72, 1.58)]
    spline.points.add(len(pts) - 1)
    for i, (x, z) in enumerate(pts):
        spline.points[i].co = (x, z, 0.0, 1.0)
    spline.use_cyclic_u = True
    sh = bpy.data.objects.new("MinorBossShield", curve_data)
    bpy.context.collection.objects.link(sh)
    sh.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    bpy.ops.object.select_all(action="DESELECT")
    sh.select_set(True)
    bpy.context.view_layer.objects.active = sh
    bpy.ops.object.convert(target="MESH")
    sh = bpy.context.active_object
    set_smooth(sh)
    sh.data.materials.append(m_silver)

    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.24, location=(0.0, -0.18, 1.15), segments=24, ring_count=16)
    gem = bpy.context.active_object
    set_smooth(gem)
    gem.data.materials.append(m_gold)
    render_and_cleanup(os.path.join(ICON_DIR, "icon_minor_boss.png"), [sh, gem])

    print("All 5 Trophies + Minor Boss Emblem rendered!")


if __name__ == "__main__":
    main()
