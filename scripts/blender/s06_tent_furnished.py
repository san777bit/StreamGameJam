D = r"C:\Users\pgrga\OneDrive\Документы\StreamGameJam\scripts\blender"
exec(open(D + r"\claude_lib.py", encoding="utf-8").read())
exec(open(D + r"\claude_props.py", encoding="utf-8").read())

FA = Vector((52.0, 12.0, 0.0))
NAME = "tent_furnished"


def cp(src_name, col, xf, name):
    s = bpy.data.objects[src_name]
    # source anchor (object location) -> keep mesh, replace transform
    o = s.copy()
    o.name = name
    tag(o, col)
    o.matrix_world = Matrix.Translation(FA) @ xf
    return o


R = lambda a: Matrix.Rotation(a, 4, "Z")
T = Matrix.Translation
out = {}
with InWork():
    col = asset_col(NAME)
    isolate(NAME)
    objs = []
    tent = cp("tent", col, Matrix.Identity(4), "tent")
    objs.append(tent)
    objs.append(cp("cot_a", col, T((1.55, 1.3, 0)) @ R(math.radians(90)), "cot_a"))
    objs.append(cp("camp_table", col, T((-1.3, 1.0, 0)), "camp_table"))
    objs.append(cp("camp_chair", col, T((-1.3, 0.28, 0)) @ R(math.radians(180)), "camp_chair_1"))
    objs.append(cp("camp_chair", col, T((-1.3, 1.72, 0)), "camp_chair_2"))
    objs.append(cp("book", col, T((-1.3, 1.0, 0.70)) @ R(0.35), "book"))
    hook_z = 2.285
    objs.append(cp("hanging_lantern", col, T((-1.3, 1.0, hook_z)), "hanging_lantern"))
    # LightPoint relative to the hanging lantern's source LightPoint
    srcl = bpy.data.objects["LightPoint"]
    hl = bpy.data.objects["hanging_lantern"]
    rel = srcl.matrix_world.translation - hl.matrix_world.translation
    lp = add_empty("LightPoint", col, FA + Vector((-1.3, 1.0, hook_z)) + rel, 0.06)
    bpy.context.view_layer.update()
    mesh_objs = [o for o in objs]
    info = report(mesh_objs)
    info["tris"] = tris(mesh_objs)
    # previews
    render_preview(NAME, NAME + "_preview.png", objs=mesh_objs, view=(0.9, -1.3, 0.5), margin=1.1)
    tent.hide_render = True
    render_preview(NAME, NAME + "_interior_preview.png", objs=mesh_objs, view=(0.35, -0.55, 1.4), margin=1.05)
    tent.hide_render = False
    export_glb(objs + [lp], NAME + ".glb", FA)
    out = info
    checkpoint()
result = out
