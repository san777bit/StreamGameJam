D = r"C:\Users\pgrga\OneDrive\Документы\StreamGameJam\scripts\blender"
exec(open(D + r"\claude_lib.py", encoding="utf-8").read())
exec(open(D + r"\claude_props.py", encoding="utf-8").read())

W, L, H = 4.2, 5.4, 2.6
EAVE_N, EAVE_Z = 0.62, 2.2
DOOR_W, DOOR_H = 1.4, 2.0
ANCHOR = Vector((40.0, 12.0, 0.0))


def build_tent(col):
    o = dup_user("camp.004", col, "tent_shell")
    o.parent = None
    o.data.transform(o.matrix_world)
    o.matrix_world = Matrix.Identity(4)
    vs = [v.co for v in o.data.vertices]
    x0, x1 = min(v.x for v in vs), max(v.x for v in vs)
    y0, y1 = min(v.y for v in vs), max(v.y for v in vs)
    z0, z1 = min(v.z for v in vs), max(v.z for v in vs)
    for v in o.data.vertices:
        p = v.co
        h = (p.z - z0) / (z1 - z0)
        if h <= EAVE_N:
            zz = h / EAVE_N * EAVE_Z
        else:
            zz = EAVE_Z + (h - EAVE_N) / (1 - EAVE_N) * (H - EAVE_Z)
        v.co = Vector(((p.x - (x0 + x1) / 2) / (x1 - x0) * W, (p.y - (y0 + y1) / 2) / (y1 - y0) * L, zz))
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    kill = [f for f in bm.faces if f.normal.z < -0.5 and f.calc_center_median().z < 0.3]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    flat(o)
    sol = o.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.06
    sol.offset = -1.0
    sol.use_even_offset = True
    bpy.context.view_layer.update()
    apply_mods(o)
    # door cutter through the front wall (-Y)
    cut = box("door_cut", col, (DOOR_W, 1.6, DOOR_H + 0.4), (0, -L / 2 + 0.2, (DOOR_H - 0.4) / 2 - 0.0), mat=None)
    cut.location.z = DOOR_H / 2 - 0.2
    # cutter must span z from -0.2 to DOOR_H
    cut.scale = (1, 1, 1)
    bpy.context.view_layer.update()
    bl = o.modifiers.new("Door", "BOOLEAN")
    bl.operation = "DIFFERENCE"
    bl.object = cut
    bl.solver = "EXACT"
    bpy.context.view_layer.update()
    apply_mods(o)
    bpy.data.objects.remove(cut, do_unlink=True)
    flat(o)
    return [o]


out = {}
r = run_asset("tent", build_tent, tuple(ANCHOR), size=512, view=(0.9, -1.3, 0.5), margin=1.1, double_sided=False)
out["tent"] = r
# probe: ceiling height + clear opening using raycast
with InWork():
    t = bpy.data.objects["tent"]
    dg = bpy.context.evaluated_depsgraph_get()
    probes = {}
    for (x, y) in [(0, 0), (-1.0, 0.8), (-1.3, 1.0), (-0.9, 0.6), (1.5, 1.2), (0, -2.0), (0, -2.6)]:
        orig = ANCHOR + Vector((x, y, 3.5))
        ok, loc, n, idx, ob, mx = bpy.context.scene.ray_cast(dg, orig, Vector((0, 0, -1)), distance=6)
        probes["%g,%g" % (x, y)] = round(loc.z, 3) if ok else None
    # walk-through test: rays across door opening at several heights from outside
    holes = {}
    for z in (0.1, 0.9, 1.8, 1.95):
        for x in (-0.65, 0.0, 0.65):
            orig = ANCHOR + Vector((x, -L / 2 - 2, z))
            ok, loc, n, idx, ob, mx = bpy.context.scene.ray_cast(dg, orig, Vector((0, 1, 0)), distance=6)
            holes["%g,%g" % (x, z)] = round((loc - ANCHOR).y, 2) if ok else None
    out["ceiling"] = probes
    out["door_rays"] = holes
checkpoint()
result = out
