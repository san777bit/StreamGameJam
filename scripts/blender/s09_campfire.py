D = r"C:\Users\pgrga\OneDrive\Документы\StreamGameJam\scripts\blender"
exec(open(D + r"\claude_lib.py", encoding="utf-8").read())
exec(open(D + r"\claude_props.py", encoding="utf-8").read())
# Campfire (stone ring, teepee logs, ash bed with embers, tripod + pot) and log seats.
# Game-size meters, origin = fire center on the ground, Z up in Blender.


def M_bark(name, tone=1.0):
    return mat_noise(name, [(0.35, (0.06 * tone, 0.04 * tone, 0.028 * tone)), (0.65, (0.13 * tone, 0.085 * tone, 0.05 * tone))], scale=9, detail=3, rough=0.95)


def M_end(name):
    m = mat_noise(name, [(0.2, (0.42, 0.3, 0.17)), (0.55, (0.56, 0.42, 0.25)), (0.85, (0.62, 0.48, 0.3))],
                  wave=dict(scale=6, distortion=1.2, detail=1, dir="X", type="RINGS"), rough=0.9)
    # rings around the log axis: wave RINGS uses distance from origin in object space
    return m


def M_char(name):
    return mat_noise(name, [(0.3, (0.025, 0.02, 0.02)), (0.7, (0.09, 0.07, 0.06))], scale=12, detail=2, rough=1.0)


def M_stone(name, tone=1.0):
    return mat_noise(name, [(0.3, (0.16 * tone, 0.155 * tone, 0.15 * tone)), (0.7, (0.32 * tone, 0.3 * tone, 0.28 * tone))], scale=4, detail=4, rough=0.95)


def M_ash(name):
    return mat_noise(name, [(0.3, (0.05, 0.045, 0.04)), (0.6, (0.16, 0.15, 0.14)), (0.8, (0.25, 0.24, 0.22))], scale=6, detail=4, rough=1.0)


def M_ember(name):
    m = mat_flat(name, (1.0, 0.45, 0.1), 0.6)
    m["glow"] = 1
    return m


def log(name, col, p0, p1, r, seg, bark, end, char=None, char_from=1.0):
    """Cylinder between p0 and p1, bark sides, end-grain caps. Optional charred tip from char_from (0..1)."""
    p0, p1 = Vector(p0), Vector(p1)
    ax = p1 - p0
    L = ax.length
    bm = bmesh.new()
    rings = []
    steps = [0.0, 1.0] if char is None else [0.0, char_from, 1.0]
    rnd = random.Random(hash(name) & 0xffff)
    jit = [1 + rnd.uniform(-0.12, 0.12) for _ in range(seg)]
    for t in steps:
        rings.append([bm.verts.new((math.cos(2 * math.pi * k / seg) * r * jit[k], math.sin(2 * math.pi * k / seg) * r * jit[k], t * L)) for k in range(seg)])
    for i in range(len(rings) - 1):
        for k in range(seg):
            n = (k + 1) % seg
            f = bm.faces.new([rings[i][k], rings[i][n], rings[i + 1][n], rings[i + 1][k]])
            f.material_index = 2 if (char is not None and i == len(rings) - 2) else 0
    c0 = bm.faces.new(rings[0][::-1])
    c1 = bm.faces.new(rings[-1])
    c0.material_index = 1
    c1.material_index = 2 if char is not None else 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = bm_obj(name, col, bm, bark)
    o.data.materials.append(end)
    o.data.materials.append(char if char is not None else end)
    q = Vector((0, 0, 1)).rotation_difference(ax.normalized())
    o.data.transform(Matrix.Translation(p0) @ q.to_matrix().to_4x4())
    return o


def stone(name, col, loc, size, seed, mat):
    o = ico(name, col, 1.0, 2, (0, 0, 0), mat=mat, jitter=0.07, scale=size, seed=seed)
    zmin = min(v.co.z for v in o.data.vertices)
    for v in o.data.vertices:
        if v.co.z < zmin + 0.25 * size[2]:
            v.co.z = zmin + 0.25 * size[2]
    o.data.transform(Matrix.Translation((0, 0, -(zmin + 0.25 * size[2]))))
    o.location = loc
    o.rotation_euler = (0, 0, random.Random(seed).uniform(0, 6.28))
    return o


def build_campfire(col):
    rnd = random.Random(7)
    bark, end, char = M_bark("cf_bark"), M_end("cf_end"), M_char("cf_char")
    stones = [M_stone("cf_stone_a", 0.55), M_stone("cf_stone_b", 0.45)]
    parts = []
    # stone ring
    n = 13
    for i in range(n):
        a = 2 * math.pi * i / n + rnd.uniform(-0.08, 0.08)
        R = 0.95 + rnd.uniform(-0.05, 0.06)
        s = rnd.uniform(0.15, 0.21)
        parts.append(stone("st%d" % i, col, (math.cos(a) * R, math.sin(a) * R, 0), (s * 1.25, s, s * 0.85), 100 + i, stones[i % 2]))
    # ash bed with embers
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, cap_tris=True, segments=14, radius=0.82)
    for v in bm.verts:
        d = v.co.length
        v.co.z = 0.04 * (1 - d / 0.82) + rnd.uniform(-0.008, 0.008)
    parts.append(bm_obj("ash", col, bm, M_ash("cf_ash")))
    ember = M_ember("cf_ember")
    for i in range(9):
        a, d = rnd.uniform(0, 6.28), rnd.uniform(0.05, 0.45)
        parts.append(ico("em%d" % i, col, rnd.uniform(0.04, 0.07), 1, (math.cos(a) * d, math.sin(a) * d, 0.04), mat=ember, jitter=0.3, scale=(1.3, 1, 0.5), seed=200 + i))
    # teepee of logs, charred at the top
    for i in range(7):
        a = 2 * math.pi * i / 7 + rnd.uniform(-0.15, 0.15)
        rb = 0.5 + rnd.uniform(-0.05, 0.05)
        top = Vector((math.cos(a + 2.6) * 0.05, math.sin(a + 2.6) * 0.05, 0.78 + rnd.uniform(-0.06, 0.06)))
        parts.append(log("tp%d" % i, col, (math.cos(a) * rb, math.sin(a) * rb, 0.03), top, rnd.uniform(0.05, 0.07), 6, bark, end, char, 0.55))
    # two burnt logs lying in the ash
    parts.append(log("lay0", col, (-0.55, -0.2, 0.07), (0.45, 0.25, 0.08), 0.075, 6, bark, end, char, 0.45))
    parts.append(log("lay1", col, (0.5, -0.45, 0.07), (-0.2, 0.5, 0.07), 0.065, 6, bark, end, char, 0.4))
    # tripod + pot (legs outside the stones)
    iron = M_metal("cf_iron", (0.06, 0.06, 0.065))
    apex = Vector((0, 0, 1.75))
    for i in range(3):
        a = 2 * math.pi * i / 3 + 0.4
        parts.append(log("leg%d" % i, col, (math.cos(a) * 1.25, math.sin(a) * 1.25, 0), apex + Vector((math.cos(a), math.sin(a), 0)) * 0.05, 0.03, 5, bark, end))
    parts.append(cyl("chain", col, 0.012, 0.012, 0.55, 4, (0, 0, 1.15), mat=iron))
    pot = cyl("pot", col, 0.2, 0.24, 0.26, 10, (0, 0, 0.9), mat=iron)
    parts.append(pot)
    parts.append(cyl("pot_rim", col, 0.25, 0.25, 0.03, 10, (0, 0, 1.15), mat=iron))
    return parts


def build_log_seat(col, length=2.2, r=0.22, seed=1):
    bark, end = M_bark("ls_bark", 1.0 + 0.1 * seed), M_end("ls_end")
    o = log("seat", col, (-length / 2, 0, r * 0.92), (length / 2, 0, r * 0.92), r, 9, bark, end)
    # flatten the top a little (sitting surface) and the bottom (stable on the ground)
    for v in o.data.vertices:
        if v.co.z > r * 1.62:
            v.co.z = r * 1.62
        if v.co.z < 0.0:
            v.co.z = 0.0
    parts = [o]
    rnd = random.Random(seed)
    # a short stub of a cut branch
    parts.append(log("stub", col, (rnd.uniform(-0.6, 0.6), 0.0, r * 1.2), (rnd.uniform(-0.6, 0.6), -r * 1.4, r * 1.5), 0.045, 5, bark, end))
    return parts


def build_stump(col):
    bark, end = M_bark("sp_bark", 0.9), M_end("sp_end")
    return [log("stump", col, (0, 0, 0), (0, 0, 0.48), 0.3, 9, bark, end)]


out = {}
out["campfire"] = run_asset("campfire", build_campfire, (80, 0, 0), size=512, view=(0.9, -1.2, 0.8), margin=1.1)
out["log_seat_a"] = run_asset("log_seat_a", lambda c: build_log_seat(c, 2.2, 0.22, 1), (86, 0, 0), size=256, view=(0.6, -1.3, 0.6))
out["log_seat_b"] = run_asset("log_seat_b", lambda c: build_log_seat(c, 1.7, 0.2, 2), (90, 0, 0), size=256, view=(0.6, -1.3, 0.6))
out["stump"] = run_asset("stump", build_stump, (94, 0, 0), size=256, view=(0.8, -1.3, 0.8))
checkpoint()
result = out
