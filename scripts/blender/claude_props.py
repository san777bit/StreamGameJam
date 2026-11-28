# Prop builders (cots, furniture, lantern, crates). exec after claude_lib.py.
import colorsys


def lum(c):
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


def tint_mat(m, dark, light):
    """Recolour all colour ramps of a procedural material between dark and light."""
    for n in m.node_tree.nodes:
        if n.type == "VALTORGB":
            for e in n.color_ramp.elements:
                l = min(1.0, lum(e.color) ** 0.8 * 1.15)
                e.color = (*(dark[i] + (light[i] - dark[i]) * l for i in range(3)), 1)
        elif n.type == "BSDF_PRINCIPLED":
            pass


def hue_shift(m, hue=0.5, sat=1.0, val=1.0):
    nt = m.node_tree
    bsdf = [n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"][0]
    inp = bsdf.inputs["Base Color"]
    hs = nt.nodes.new("ShaderNodeHueSaturation")
    hs.inputs["Hue"].default_value = hue
    hs.inputs["Saturation"].default_value = sat
    hs.inputs["Value"].default_value = val
    if inp.links:
        src = inp.links[0].from_socket
        nt.links.new(src, hs.inputs["Color"])
    else:
        hs.inputs["Color"].default_value = inp.default_value
    nt.links.new(hs.outputs["Color"], inp)


def M_wood(name="wood", tone=1.0):
    # calm low-contrast wood (no wave bands): soft stretched noise in warm browns
    return mat_noise(name, [(0.3, (0.26 * tone, 0.16 * tone, 0.085 * tone)), (0.55, (0.31 * tone, 0.195 * tone, 0.105 * tone)),
                            (0.75, (0.35 * tone, 0.22 * tone, 0.12 * tone))],
                     scale=7, detail=2)


def M_canvas(name, rgb, var=0.08):
    r, g, b = rgb
    return mat_noise(name, [(0.3, (r * (1 - var), g * (1 - var), b * (1 - var))), (0.7, (r * (1 + var), g * (1 + var), b * (1 + var)))],
                     scale=14, detail=3)


def M_metal(name="metal", rgb=(0.17, 0.17, 0.18)):
    return mat_noise(name, [(0.3, rgb), (0.7, tuple(c * 1.6 for c in rgb))], scale=9, detail=3, rough=0.6)


def lamp_obj(col, name, height, origin="bottom"):
    """Duplicate user's lamp scaled to `height` (m). Glass material flagged glow. Returns (obj, flame_local_center)."""
    o = dup_user("lamp", col, name)
    o.parent = None
    S = Matrix.Diagonal((*o.scale, 1.0))
    o.data.transform(S)
    o.scale = (1, 1, 1)
    o.rotation_euler = (0, 0, 0)
    o.location = (0, 0, 0)
    vs = [v.co for v in o.data.vertices]
    zmin, zmax = min(v.z for v in vs), max(v.z for v in vs)
    cx = (min(v.x for v in vs) + max(v.x for v in vs)) / 2
    cy = (min(v.y for v in vs) + max(v.y for v in vs)) / 2
    f = height / (zmax - zmin)
    zref = zmin if origin == "bottom" else zmax
    o.data.transform(Matrix.Scale(f, 4) @ Matrix.Translation((-cx, -cy, -zref)))
    gi = [i for i, m in enumerate(o.data.materials) if m and m.get("src") == "Material.003"]
    pts = []
    for i in gi:
        o.data.materials[i]["glow"] = 1
        for p in o.data.polygons:
            if p.material_index == i:
                pts += [o.data.vertices[v].co.copy() for v in p.vertices]
    flame = sum(pts, Vector()) / max(1, len(pts))
    return o, flame


def add_empty(name, col, loc, size=0.1, kind="PLAIN_AXES"):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = kind
    e.empty_display_size = size
    tag(e, col)
    e.location = loc
    return e


def torus(name, col, R, r, seg=8, rseg=4, loc=(0, 0, 0), rot=(0, 0, 0), mat=None):
    bm = bmesh.new()
    ring = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        c = Vector((math.cos(a) * R, math.sin(a) * R, 0))
        n = Vector((math.cos(a), math.sin(a), 0))
        row = []
        for j in range(rseg):
            b = 2 * math.pi * j / rseg + math.pi / 4
            row.append(bm.verts.new(c + n * (math.cos(b) * r) + Vector((0, 0, math.sin(b) * r))))
        ring.append(row)
    for i in range(seg):
        for j in range(rseg):
            bm.faces.new([ring[i][j], ring[(i + 1) % seg][j], ring[(i + 1) % seg][(j + 1) % rseg], ring[i][(j + 1) % rseg]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = bm_obj(name, col, bm, mat)
    o.location = loc
    o.rotation_euler = rot
    return o


def lump(name, col, size, loc, mat, cuts=2, jit=0.02, seed=1, rot=(0, 0, 0)):
    rnd = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        v.co += Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * jit
    o = bm_obj(name, col, bm, mat)
    o.location = loc
    o.rotation_euler = rot
    return o


def finish(col, parts, name, anchor, size=256, rough=0.85, double_sided=False, extra=(), island_margin=0.02, ground=False):
    """join parts -> one mesh, bake, move to anchor. returns mesh object."""
    obj = join(parts, name)
    if ground:
        zm = min(v.co.z for v in obj.data.vertices)
        obj.data.transform(Matrix.Translation((0, 0, -zm)))
    bpy.context.view_layer.update()
    bake([obj], name, size=size, rough=rough, double_sided=double_sided, island_margin=island_margin)
    obj.location = anchor
    return obj


# ------------------------------------------------------------------ cots
def build_cot(col, variant):
    mats = {}
    frame = M_wood("cot_frame", 0.8)
    canvas = M_canvas("cot_canvas", (0.36, 0.33, 0.22))
    metal = M_metal("cot_metal")
    parts = []
    L, W, H = 2.0, 0.75, 0.30
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(box("leg", col, (0.05, 0.05, 0.3), (sx * (L / 2 - 0.12), sy * (W / 2 - 0.05), 0.15), mat=frame))
    for sy in (-1, 1):
        parts.append(box("rail", col, (L, 0.05, 0.05), (0, sy * (W / 2 - 0.03), 0.285), mat=frame))
    parts.append(box("bed", col, (L - 0.04, W - 0.06, 0.03), (0, 0, 0.30), mat=canvas))
    # user's sleepplace as the sleeping bag
    bag = dup_user("sleepplace", col, "cot_bag")
    bag.parent = None
    bag.data.transform(Matrix.Diagonal((*bag.scale, 1.0)))
    bag.scale = (1, 1, 1)
    bag.location = (0, 0, 0)
    vs = [v.co for v in bag.data.vertices]
    bx0, bx1 = min(v.x for v in vs), max(v.x for v in vs)
    by0, by1 = min(v.y for v in vs), max(v.y for v in vs)
    bz0, bz1 = min(v.z for v in vs), max(v.z for v in vs)
    sxs, sys_, szs = 1.9 / (bx1 - bx0), 0.66 / (by1 - by0), 0.13 / (bz1 - bz0)
    bag.data.transform(Matrix.Translation((0, 0, 0.315 + 0.065)) @ Matrix.Diagonal((sxs, sys_, szs, 1.0))
                       @ Matrix.Translation((-(bx0 + bx1) / 2, -(by0 + by1) / 2, -(bz0 + bz1) / 2)))
    for i, m in enumerate(bag.data.materials):
        bag.data.materials[i] = m
    parts.append(bag)
    if variant == "b":
        for m in bag.data.materials:
            if m.get("src") == "Material.008":
                hue_shift(m, 0.87, 1.1, 1.0)
        pillow = ico("pillow", col, 1.0, 1, (0.82, 0, 0.50), mat=M_canvas("cot_pillow", (0.85, 0.82, 0.72), 0.04), jitter=0.04, scale=(0.20, 0.30, 0.07), seed=4)
        parts.append(pillow)
    if variant == "c":
        for m in bag.data.materials:
            if m.get("src") == "Material.008":
                hue_shift(m, 0.10, 0.9, 0.85)
        # crumpled blanket at the foot
        blk = M_canvas("cot_blanket", (0.55, 0.28, 0.12), 0.18)
        parts.append(lump("blanket_a", col, (0.62, 0.60, 0.14), (-0.62, 0.0, 0.50), blk, cuts=1, jit=0.04, seed=7))
        parts.append(box("blanket_b", col, (0.45, 0.55, 0.10), (-0.60, 0.04, 0.60), mat=blk, rot=(0.05, 0.08, 0.3)))
        bagm = M_canvas("cot_smallbag", (0.30, 0.34, 0.18), 0.12)
        parts.append(box("pack", col, (0.30, 0.20, 0.24), (-0.55, 0.0, 0.78), mat=bagm, rot=(0, 0, 0.35)))
        parts.append(box("pack_strap", col, (0.04, 0.22, 0.25), (-0.55, 0.0, 0.78), mat=M_metal("cot_strap", (0.06, 0.05, 0.04)), rot=(0, 0, 0.35)))
    return parts


# ------------------------------------------------------------------ furniture
def build_table(col):
    wood = M_wood("tbl_wood", 1.0)
    dark = M_wood("tbl_leg", 0.6)
    metal = M_metal("tbl_metal")
    parts = [box("top", col, (0.80, 0.60, 0.03), (0, 0, 0.685), mat=wood)]
    for sy in (-1, 1):
        parts.append(box("rail", col, (0.72, 0.03, 0.05), (0, sy * 0.25, 0.64), mat=dark))
    for sx in (-1, 1):
        for sgn in (-1, 1):
            parts.append(box("leg", col, (0.035, 0.035, 0.72), (sx * 0.33, sgn * 0.0, 0.34), rot=(sgn * 0.0, 0, 0), mat=dark))
    # replace straight legs with X-fold: rebuild
    for p in parts[-4:]:
        bpy.data.objects.remove(p, do_unlink=True)
    parts = parts[:-4]
    for sx in (-1, 1):
        for sgn in (-1, 1):
            ang = sgn * 0.20
            parts.append(box("legx", col, (0.035, 0.035, 0.74), (sx * 0.33, 0, 0.35), rot=(ang, 0, 0), mat=dark))
        parts.append(box("bolt", col, (0.05, 0.05, 0.04), (sx * 0.33, 0, 0.35), mat=metal))
        parts.append(box("brace", col, (0.03, 0.50, 0.03), (sx * 0.33, 0, 0.13), mat=dark))
    return parts


def build_chair(col):
    wood = M_wood("chr_wood", 0.9)
    canvas = M_canvas("chr_canvas", (0.30, 0.38, 0.25))
    metal = M_metal("chr_metal")
    parts = []
    for sx in (-1, 1):
        x = sx * 0.22
        parts.append(box("backleg", col, (0.035, 0.035, 0.86), (x, 0.20, 0.43), rot=(-0.10, 0, 0), mat=wood))
        parts.append(box("frontleg", col, (0.035, 0.035, 0.50), (x, -0.20, 0.25), mat=wood))
        parts.append(box("xleg", col, (0.03, 0.03, 0.62), (x, 0.0, 0.25), rot=(0.55, 0, 0), mat=wood))
        parts.append(box("arm", col, (0.04, 0.46, 0.03), (x, -0.0, 0.62), mat=wood))
        parts.append(box("armpost", col, (0.03, 0.03, 0.20), (x, -0.20, 0.52), mat=wood))
    parts.append(box("seat", col, (0.44, 0.40, 0.025), (0, -0.0, 0.46), mat=canvas))
    parts.append(box("back", col, (0.44, 0.02, 0.32), (0, 0.215, 0.70), rot=(-0.10, 0, 0), mat=canvas))
    parts.append(box("rod", col, (0.44, 0.025, 0.025), (0, -0.2, 0.46), mat=metal))
    return parts


def build_book(col):
    cover = M_canvas("bk_cover", (0.22, 0.10, 0.07), 0.15)
    paper = mat_noise("bk_paper", [(0.3, (0.80, 0.74, 0.58)), (0.7, (0.88, 0.83, 0.68))], scale=12, detail=2,
                      wave=dict(scale=70, distortion=0.5, detail=0, dir="Y"))
    # lined pages: wave bands -> ramp already; keep subtle
    pencil = mat_flat("bk_pencil", (0.85, 0.62, 0.05), 0.5)
    lead = mat_flat("bk_lead", (0.05, 0.05, 0.05), 0.5)
    parts = [box("cover", col, (0.30, 0.225, 0.008), (0, 0, 0.004), mat=cover)]
    for sx in (-1, 1):
        parts.append(box("pages", col, (0.145, 0.21, 0.016), (sx * 0.0735, 0, 0.016), rot=(0, sx * 0.04, 0), mat=paper))
    parts.append(box("spine", col, (0.012, 0.225, 0.012), (0, 0, 0.006), mat=cover))
    pe = cyl("pencil", col, 0.0045, 0.0045, 0.17, 6, (0.04, -0.03, 0.036), (0, math.pi / 2, 0.5), pencil, base_at_zero=False)
    tip = cyl("ptip", col, 0.0045, 0.001, 0.02, 6, (0.04 + 0.095 * math.cos(0.5), -0.03 + 0.095 * math.sin(0.5), 0.036), (0, math.pi / 2, 0.5), lead, base_at_zero=False)
    parts += [pe, tip]
    return parts


def build_hanging_lantern(col):
    """origin at top hook point; hangs down."""
    lamp, flame = lamp_obj(col, "hl_lamp", 0.35, origin="top")
    lamp.data.transform(Matrix.Translation((0, 0, -0.14)))
    flame = flame + Vector((0, 0, -0.14))
    metal = M_metal("hl_chain", (0.10, 0.10, 0.11))
    parts = [lamp]
    parts.append(torus("hook", col, 0.03, 0.007, 8, 4, (0, 0, -0.03), (math.pi / 2, 0, 0), metal))
    parts.append(torus("link1", col, 0.022, 0.006, 6, 4, (0, 0, -0.075), (0, math.pi / 2, 0), metal))
    parts.append(torus("link2", col, 0.022, 0.006, 6, 4, (0, 0, -0.113), (math.pi / 2, 0, 0), metal))
    return parts, flame


RESULTS = {}


def run_asset(name, build, anchor, size=256, view=(0.8, -1.3, 0.6), rough=0.85, double_sided=False, margin=1.15, preview=True, ground=False):
    """build(col) -> parts or (parts, extra) ; extra = callable(col, obj) returning list of empties (positions local)."""
    with InWork():
        col = asset_col(name)
        isolate(name)
        r = build(col)
        extra = None
        if isinstance(r, tuple):
            r, extra = r
        obj = finish(col, r, name, Vector(anchor), size=size, rough=rough, double_sided=double_sided, ground=ground)
        empties = []
        if extra:
            empties = extra(col, obj)
        bpy.context.view_layer.update()
        info = report([obj])
        info["empties"] = [e.name for e in empties]
        export_glb([obj] + empties, name + ".glb", Vector(anchor))
        if preview:
            render_preview(name, name + "_preview.png", objs=[obj], view=view, margin=margin)
        RESULTS[name] = info
        return info


# ------------------------------------------------------------------ crates / barrels
def place(parts, xf):
    for o in parts:
        o.matrix_basis = xf @ o.matrix_basis
    return parts


def plank_crate(col, s, xf, tone=1.0, stencil=False, seed=0):
    rnd = random.Random(seed)
    pl = M_wood("crate_plank", tone)
    core = M_wood("crate_core", 0.45)
    metal = M_metal("crate_metal", (0.13, 0.13, 0.14))
    paint = mat_flat("crate_paint", (0.75, 0.72, 0.62), 0.9)
    parts = [box("core", col, (s - 0.06, s - 0.06, s - 0.04), (0, 0, s / 2), mat=core)]
    h = s / 3.0
    for (nx, ny) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        for k in range(3):
            z = h * (k + 0.5)
            hh = h * 0.93
            if nx:
                parts.append(box("pl", col, (0.04, s - 0.01 - rnd.uniform(0, 0.02), hh), (nx * (s / 2 - 0.02), 0, z), mat=pl))
            else:
                parts.append(box("pl", col, (s - 0.09 - rnd.uniform(0, 0.02), 0.04, hh), (0, ny * (s / 2 - 0.02), z), mat=pl))
    for k in range(3):
        parts.append(box("tp", col, (h * 0.93, s - 0.01, 0.04), (-s / 2 + h * (k + 0.5), 0, s - 0.02), mat=pl))
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(box("cs", col, (0.03, 0.03, s + 0.004), (sx * (s / 2 + 0.002), sy * (s / 2 + 0.002), s / 2), mat=metal))
            parts.append(box("cp", col, (0.13, 0.13, 0.012), (sx * (s / 2 - 0.075), sy * (s / 2 - 0.075), s + 0.006), mat=metal))
    if stencil:
        y = -s / 2 - 0.002
        parts.append(cyl("st_o", col, s * 0.17, s * 0.17, 0.006, 12, (0, y, s * 0.5), (math.pi / 2, 0, 0), paint, base_at_zero=False))
        parts.append(cyl("st_i", col, s * 0.115, s * 0.115, 0.009, 12, (0, y - 0.0015, s * 0.5), (math.pi / 2, 0, 0), core, base_at_zero=False))
        parts.append(box("st_b", col, (s * 0.52, 0.008, s * 0.045), (0, y - 0.001, s * 0.5), mat=paint))
    return place(parts, xf)


def barrel(col, r, hgt, xf):
    wood = M_wood("barrel_wood", 0.8)
    metal = M_metal("barrel_hoop", (0.14, 0.13, 0.12))
    prof = [(0.82, 0.0), (0.96, 0.22), (1.0, 0.5), (0.96, 0.78), (0.82, 1.0)]
    seg = 10
    bm = bmesh.new()
    rings = []
    for pr, pz in prof:
        rings.append([bm.verts.new((math.cos(2 * math.pi * i / seg) * r * pr, math.sin(2 * math.pi * i / seg) * r * pr, pz * hgt)) for i in range(seg)])
    for k in range(len(prof) - 1):
        for i in range(seg):
            bm.faces.new([rings[k][i], rings[k][(i + 1) % seg], rings[k + 1][(i + 1) % seg], rings[k + 1][i]])
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    b = bm_obj("barrel", col, bm, wood)
    parts = [b]
    for pz, pr in ((0.2, 0.95), (0.8, 0.95)):
        parts.append(cyl("hoop", col, r * pr * 1.02, r * pr * 1.02, 0.05, seg, (0, 0, pz * hgt - 0.025), mat=metal))
    return place(parts, xf)


def rope_coil(col, xf, R=0.2, r=0.028, turns=3):
    rope = mat_noise("rope_m", [(0.3, (0.38, 0.30, 0.17)), (0.7, (0.55, 0.45, 0.27))], scale=30, detail=2)
    parts = [torus("rope", col, R - 0.004 * k, r, 10, 4, (0, 0, r + 2 * r * 0.85 * k), mat=rope) for k in range(turns)]
    parts.append(torus("rope_end", col, 0.03, r * 0.8, 6, 4, (R + 0.04, 0, r), mat=rope))
    return place(parts, xf)


def lamp_on(col, name, height, loc, with_light=True):
    lamp, flame = lamp_obj(col, name, height, origin="bottom")
    lamp.location = loc
    return lamp, Vector(loc) + flame
