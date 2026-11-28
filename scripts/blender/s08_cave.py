D = r"C:\Users\pgrga\OneDrive\Документы\StreamGameJam\scripts\blender"
exec(open(D + r"\claude_lib.py", encoding="utf-8").read())
exec(open(D + r"\claude_props.py", encoding="utf-8").read())

NAME = "cave_mouth"
ANCHOR = Vector((66.0, 12.0, 0.0))
rnd = random.Random(21)

PROFILE = [(-2.0, -0.3), (2.0, -0.3), (2.1, 1.8), (2.0, 3.4), (1.45, 4.15), (0.0, 4.6), (-1.45, 4.15), (-2.0, 3.4), (-2.1, 1.8)]
RING_Y = [-1.0, 0.5, 1.8, 3.0, 4.0]
DEPTH = 4.0


def tunnel_mat():
    m = bpy.data.materials.new("cave_tunnel")
    m.use_nodes = True
    m["claude"] = 1
    nt = m.node_tree
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sp = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sp.inputs[0])
    n = noise(nt, 3.0, 4.0, tc=tc)
    mx = nt.nodes.new("ShaderNodeMath"); mx.operation = "MULTIPLY_ADD"
    nt.links.new(n, mx.inputs[0]); mx.inputs[1].default_value = 0.25
    nt.links.new(sp.outputs["Y"], mx.inputs[2])
    mr = nt.nodes.new("ShaderNodeMapRange")
    nt.links.new(mx.outputs[0], mr.inputs["Value"])
    mr.inputs["From Min"].default_value = 0.0; mr.inputs["From Max"].default_value = 3.8
    col = ramp(nt, mr.outputs[0], [(0.0, (0.14, 0.12, 0.10)), (0.5, (0.05, 0.045, 0.04)), (1.0, (0.0, 0.0, 0.0))])
    nt.links.new(col, nt.nodes["Principled BSDF"].inputs["Base Color"])
    return m


def build_cave(col):
    rock = mat_noise("cave_rock", [(0.25, (0.075, 0.065, 0.058)), (0.5, (0.15, 0.13, 0.11)), (0.78, (0.24, 0.21, 0.17))],
                     scale=1.4, detail=7, rough=0.95)
    strata = mat_noise("cave_rock2", [(0.3, (0.09, 0.08, 0.07)), (0.7, (0.2, 0.18, 0.15))], wave=dict(scale=0.7, distortion=3, detail=2, dir="Z"), rough=0.95)
    tun = tunnel_mat()
    black = mat_flat("cave_black", (0.0, 0.0, 0.0), 1.0)
    wood = M_wood("cave_wood", 0.8)
    woodl = M_wood("cave_sign", 1.3)
    metal = M_metal("cave_metal")

    # ---- cliff block
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector((16, 6, 9)), verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector((0, 3, 4.5)), verts=bm.verts)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=5, use_grid_fill=True)
    for v in bm.verts:
        p = v.co
        k = 1.0 - 0.28 * (p.z / 9.0)  # taper
        p.x *= k
        j = Vector((rnd.uniform(-0.45, 0.45), rnd.uniform(-0.4, 0.4), rnd.uniform(-0.35, 0.55) * (p.z / 9.0 + 0.2)))
        if p.z < 0.05:
            j.z = 0
        if p.y > 5.9:
            j.y *= 0.3
        v.co = p + j
        if v.co.z < 0:
            v.co.z = 0
    cliff = bm_obj("cliff", col, bm, rock)
    # ---- tunnel cutter
    bm = bmesh.new()
    rings = []
    for yi, y in enumerate(RING_Y):
        ring = []
        for (x, z) in PROFILE:
            u = 0.0 if yi == 0 else rnd.uniform(0.0, 0.10 if yi < 4 else 0.03)
            if z < -0.2:
                zz, xx = z, x * (1 + u)
            else:
                dx, dz = x, z - 1.8
                xx, zz = x + dx * u, z + dz * u * 0.9
            ring.append(bm.verts.new((xx, y, zz)))
        rings.append(ring)
    n = len(PROFILE)
    for r in range(len(rings) - 1):
        for i in range(n):
            bm.faces.new([rings[r][i], rings[r][(i + 1) % n], rings[r + 1][(i + 1) % n], rings[r + 1][i]])
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    cut = bm_obj("tunnel_cut", col, bm, None)
    bpy.context.view_layer.update()
    mod = cliff.modifiers.new("cut", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.solver = "EXACT"
    mod.object = cut
    bpy.context.view_layer.update()
    apply_mods(cliff)
    bpy.data.objects.remove(cut, do_unlink=True)
    me = cliff.data
    me.materials.clear()
    me.materials.append(rock)
    me.materials.append(tun)
    me.materials.append(black)
    for p in me.polygons:
        c = p.center
        p.material_index = 0
        if -0.2 <= c.y <= DEPTH + 0.05 and abs(c.x) <= 2.4 and c.z <= 5.0 and c.y < 5.0:
            p.material_index = 1
            if c.y > DEPTH - 0.2 and p.normal.y < -0.7:
                p.material_index = 2
    flat(cliff)
    parts = [cliff]
    # tunnel floor
    parts.append(box("tfloor", col, (4.2, DEPTH + 0.2, 0.04), (0, DEPTH / 2 - 0.05, 0.02), mat=tun))
    # chunky boulders on the cliff to break the silhouette
    for i, (x, y, z, r) in enumerate([(-5.4, 1.6, 7.4, 1.9), (4.9, 2.2, 7.2, 1.8), (-2.6, 3.0, 8.0, 1.5), (2.0, 3.4, 8.3, 1.4),
                                     (-6.9, 0.8, 1.2, 1.3), (6.9, 0.8, 1.0, 1.2)]):
        parts.append(ico("boulder%d" % i, col, r, 1, (x, y, z), mat=strata, jitter=0.22, scale=(1, 0.9, 0.8), seed=40 + i))
    # base rocks / planks at the foot
    for i, (x, y, r) in enumerate([(-3.4, -1.3, 0.55), (-2.8, -1.9, 0.35), (4.3, -1.2, 0.5), (3.7, -1.9, 0.3), (-4.6, -0.6, 0.7)]):
        parts.append(ico("brk%d" % i, col, r, 1, (x, y, r * 0.45), mat=rock, jitter=0.2, scale=(1, 1, 0.65), seed=60 + i))
    for i, (x, y, rz) in enumerate([(-3.1, -0.8, 0.3), (-3.0, -0.95, 0.5), (-2.9, -1.2, 0.2)]):
        parts.append(box("plank%d" % i, col, (0.28, 1.5, 0.045), (x, y, 0.03 + 0.045 * i), rot=(0, 0, rz), mat=woodl))
    parts.append(box("plank_lean", col, (0.25, 0.05, 1.3), (3.4, -0.5, 0.62), rot=(0.18, 0, 0.1), mat=woodl))
    # timber support frame
    PY = -0.45
    for sx in (-1, 1):
        parts.append(box("post", col, (0.3, 0.3, 3.62), (sx * 1.92, PY, 1.81), mat=wood))
        parts.append(box("post_foot", col, (0.46, 0.46, 0.12), (sx * 1.92, PY, 0.06), mat=wood))
        parts.append(box("brace", col, (0.14, 0.14, 0.78), (sx * 1.62, PY - 0.02, 3.15), rot=(0, -sx * 0.80, 0), mat=wood))
        parts.append(box("bracket", col, (0.34, 0.34, 0.04), (sx * 1.92, PY, 3.52), mat=metal))
    parts.append(box("lintel", col, (4.6, 0.32, 0.34), (0, PY, 3.79), mat=wood))
    parts.append(box("lintel_cap", col, (4.85, 0.38, 0.1), (0, PY, 4.01), mat=wood))
    # sign post + blank board
    SX, SY = 3.55, -0.95
    parts.append(box("sign_post", col, (0.14, 0.14, 2.2), (SX, SY, 1.1), mat=wood))
    parts.append(box("sign_board", col, (1.3, 0.06, 0.75), (SX - 0.05, SY - 0.1, 1.72), mat=woodl))
    parts.append(box("sign_frame_t", col, (1.36, 0.08, 0.05), (SX - 0.05, SY - 0.1, 2.12), mat=wood))
    parts.append(box("sign_frame_b", col, (1.36, 0.08, 0.05), (SX - 0.05, SY - 0.1, 1.32), mat=wood))
    # hanging lantern on the lintel (hook at lintel underside)
    lp_parts, flame = build_hanging_lantern(col)
    for o in lp_parts:
        o.location += Vector((0, PY - 0.3, 3.62))
    parts += lp_parts
    for o in parts:
        if o.name.startswith(("boulder", "brk")):
            for v in o.data.vertices:
                if o.location.z + v.co.z < 0:
                    v.co.z = -o.location.z
    st["flame"] = flame + Vector((0, PY - 0.3, 3.62))
    st["sign_face"] = Vector((SX - 0.05, SY - 0.1 - 0.03, 1.72))
    return parts


st = {}


def cave_build(col):
    parts = build_cave(col)

    def extra(col, obj):
        return [add_empty("LightPoint", col, ANCHOR + st["flame"], 0.1),
                add_empty("TeleportPoint", col, ANCHOR + Vector((0, 1.5, 1.7)), 0.3, "SPHERE"),
                add_empty("SignPoint", col, ANCHOR + st["sign_face"], 0.15)]
    return parts, extra


out = {}
out["cave_mouth"] = run_asset(NAME, cave_build, tuple(ANCHOR), size=512, view=(0.5, -1.4, 0.35), margin=1.0, ground=False)
checkpoint()
result = out
