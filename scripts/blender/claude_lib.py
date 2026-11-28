# Shared helpers for building / baking / exporting Megadig assets.
# Usage inside Blender: exec(open(LIB, encoding="utf-8").read())
import bpy, bmesh, math, os, random
from mathutils import Vector, Matrix, Euler

PROJ = r"C:\Users\pgrga\OneDrive\Документы\StreamGameJam"
OUT = os.path.join(PROJ, "assets", "models")
PREV = os.path.join(PROJ, "_previews")
COPY_PATH = r"C:\Users\pgrga\OneDrive\Документы\StreamGj_claude.blend"
USER_SCENE = bpy.data.scenes["Scene"]
WORK_NAME = "claude_work"


# ---------------------------------------------------------------- scenes / collections
def work_scene():
    ws = bpy.data.scenes.get(WORK_NAME)
    if ws is None:
        ws = bpy.data.scenes.new(WORK_NAME)
        ws.render.engine = "BLENDER_EEVEE"
        ws.render.resolution_x = 512
        ws.render.resolution_y = 512
        ws.render.resolution_percentage = 100
        ws.render.image_settings.file_format = "PNG"
        w = bpy.data.worlds.new("claude_world")
        w.use_nodes = True
        bg = w.node_tree.nodes.get("Background")
        bg.inputs[0].default_value = (0.32, 0.34, 0.38, 1)
        bg.inputs[1].default_value = 1.0
        ws.world = w
        ws.view_settings.view_transform = "Standard"
    if "claude_rig" not in bpy.data.collections:
        rig = bpy.data.collections.new("claude_rig")
        ws.collection.children.link(rig)
        cam_d = bpy.data.cameras.new("claude_cam")
        cam_d.lens = 50
        cam = bpy.data.objects.new("claude_cam", cam_d)
        rig.objects.link(cam)
        ws.camera = cam
        sun_d = bpy.data.lights.new("claude_sun", "SUN")
        sun_d.energy = 3.5
        sun = bpy.data.objects.new("claude_sun", sun_d)
        sun.rotation_euler = Euler((math.radians(50), math.radians(10), math.radians(-35)))
        rig.objects.link(sun)
        fill_d = bpy.data.lights.new("claude_fill", "SUN")
        fill_d.energy = 1.0
        fill = bpy.data.objects.new("claude_fill", fill_d)
        fill.rotation_euler = Euler((math.radians(60), 0, math.radians(150)))
        rig.objects.link(fill)
    return ws


def assets_root():
    c = bpy.data.collections.get("claude_assets")
    if c is None:
        c = bpy.data.collections.new("claude_assets")
        USER_SCENE.collection.children.link(c)
    ws = work_scene()
    if c.name not in ws.collection.children:
        ws.collection.children.link(c)
    return c


def asset_col(name, reset=True):
    """Sub-collection of claude_assets. reset=True removes ONLY objects previously created by Claude in it."""
    root = assets_root()
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        root.children.link(c)
    elif reset:
        for o in list(c.all_objects):
            if o.get("claude"):
                bpy.data.objects.remove(o, do_unlink=True)
        for me in list(bpy.data.meshes):
            if me.users == 0 and me.name.split(".")[0] == name:
                bpy.data.meshes.remove(me)
        for m in list(bpy.data.materials):
            if m.users == 0 and m.get("claude"):
                bpy.data.materials.remove(m)
    return c


def tag(o, col):
    o["claude"] = 1
    for c in list(o.users_collection):
        c.objects.unlink(o)
    col.objects.link(o)
    return o


def isolate(colname):
    """In the work scene show only claude_rig + given asset sub-collection."""
    ws = work_scene()
    vl = ws.view_layers[0]
    root_lc = vl.layer_collection.children.get("claude_assets")
    if root_lc:
        root_lc.exclude = False
        for lc in root_lc.children:
            lc.exclude = (lc.name != colname)
    return ws


class InWork:
    """Context manager: temporarily make claude_work the window scene."""
    def __enter__(self):
        self.win = bpy.context.window
        self.prev = self.win.scene
        self.win.scene = work_scene()
        return self.win.scene

    def __exit__(self, *a):
        try:
            if bpy.context.object and bpy.context.object.mode != "OBJECT":
                bpy.ops.object.mode_set(mode="OBJECT")
        except Exception:
            pass
        self.win.scene = self.prev
        return False


# ---------------------------------------------------------------- duplication of user objects
def dup_user(name, col, newname, keep_mods=None):
    """Full copy (new object, mesh and material copies) of a user object."""
    src = bpy.data.objects[name]
    o = src.copy()
    o.data = src.data.copy()
    o.name = newname
    o.data.name = newname
    o.parent = None
    for m in list(o.modifiers):
        if keep_mods is None or m.type not in keep_mods:
            o.modifiers.remove(m)
    for i, s in enumerate(o.material_slots):
        if s.material:
            mc = s.material.copy()
            mc["claude"] = 1
            mc["src"] = s.material.name
            mc.name = newname + "_" + s.material.name
            if s.link == "OBJECT":
                s.material = mc
            else:
                o.data.materials[i] = mc
    o.animation_data_clear()
    tag(o, col)
    return o


def apply_mods(o):
    dg = bpy.context.evaluated_depsgraph_get()
    oe = o.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(oe, preserve_all_data_layers=True, depsgraph=dg)
    old = o.data
    for m in list(o.modifiers):
        o.modifiers.remove(m)
    o.data = me
    me.name = old.name
    if old.users == 0:
        bpy.data.meshes.remove(old)


def apply_xform(o, loc=False):
    mw = o.matrix_basis.copy()
    if loc:
        o.data.transform(mw)
        o.matrix_basis = Matrix.Identity(4)
    else:
        l, r, s = mw.decompose()
        m = Matrix.LocRotScale(None, r, s)
        o.data.transform(m)
        o.matrix_basis = Matrix.Translation(l)


def set_origin(o, world_pt):
    """Move object origin to world_pt without moving geometry (object has no parent)."""
    mw = o.matrix_world.copy()
    local = mw.inverted() @ Vector(world_pt)
    o.data.transform(Matrix.Translation(-local))
    o.matrix_world = mw @ Matrix.Translation(local)


def world_bbox(objs):
    pts = []
    for o in objs:
        if o.type == "MESH":
            pts += [o.matrix_world @ Vector(c) for c in o.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


def flat(o):
    for p in o.data.polygons:
        p.use_smooth = False
    for m in list(o.modifiers):
        if m.type == "NODES" and "Smooth" in m.name:
            o.modifiers.remove(m)


def tris(objs):
    n = 0
    dg = bpy.context.evaluated_depsgraph_get()
    for o in objs:
        if o.type != "MESH":
            continue
        me = o.evaluated_get(dg).data
        n += sum(len(p.vertices) - 2 for p in me.polygons)
    return n


# ---------------------------------------------------------------- mesh building
def mesh_obj(name, col, verts, faces, mat=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.validate()
    me.update()
    o = bpy.data.objects.new(name, me)
    tag(o, col)
    if mat:
        me.materials.append(mat)
    flat(o)
    return o


def bm_obj(name, col, bm, mat=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    tag(o, col)
    if mat:
        me.materials.append(mat)
    flat(o)
    return o


def box(name, col, size, loc=(0, 0, 0), rot=(0, 0, 0), mat=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    o = bm_obj(name, col, bm, mat)
    o.location = loc
    o.rotation_euler = rot
    return o


def cyl(name, col, r1, r2, depth, seg=8, loc=(0, 0, 0), rot=(0, 0, 0), mat=None, base_at_zero=True, cap=True):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=seg, radius1=r1, radius2=r2, depth=depth)
    if base_at_zero:
        bmesh.ops.translate(bm, vec=Vector((0, 0, depth / 2)), verts=bm.verts)
    o = bm_obj(name, col, bm, mat)
    o.location = loc
    o.rotation_euler = rot
    return o


def ico(name, col, r, subdiv=1, loc=(0, 0, 0), mat=None, jitter=0.0, scale=(1, 1, 1), seed=0):
    rnd = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=r)
    for v in bm.verts:
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
        if jitter:
            v.co += Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * jitter * r
    o = bm_obj(name, col, bm, mat)
    o.location = loc
    return o


def join(objs, name):
    objs = [o for o in objs if o.type == "MESH"]
    for o in objs:
        if o.modifiers:
            apply_mods(o)
        apply_xform(o, loc=True)
    base = objs[0]
    bm = bmesh.new()
    mats = []
    for o in objs:
        idxmap = []
        for s in o.data.materials:
            if s not in mats:
                mats.append(s)
            idxmap.append(mats.index(s))
        tmp = bmesh.new()
        tmp.from_mesh(o.data)
        for f in tmp.faces:
            f.material_index = idxmap[f.material_index] if idxmap else 0
        me_t = bpy.data.meshes.new("_tmpjoin")
        tmp.to_mesh(me_t)
        tmp.free()
        bm.from_mesh(me_t)
        bpy.data.meshes.remove(me_t)
    old = bpy.data.meshes.get(name)
    if old is not None and old.users == 0:
        bpy.data.meshes.remove(old)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    col = base.users_collection[0]
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    o = bpy.data.objects.new(name, me)
    tag(o, col)
    flat(o)
    return o


# ---------------------------------------------------------------- materials
def mat_noise(name, colors, scale=4.0, detail=3.0, coord="Object", rough=0.8, distortion=0.0, wave=None):
    """colors: list of (pos, (r,g,b)). Procedural noise ramp material (gets baked later)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    tc = nt.nodes.new("ShaderNodeTexCoord")
    if wave:
        tex = nt.nodes.new("ShaderNodeTexWave")
        tex.inputs["Scale"].default_value = wave.get("scale", 3)
        tex.inputs["Distortion"].default_value = wave.get("distortion", 4)
        tex.inputs["Detail"].default_value = wave.get("detail", 2)
        tex.wave_type = wave.get("type", "BANDS")
        tex.bands_direction = wave.get("dir", "Z")
        outsock = tex.outputs["Fac"]
    else:
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = scale
        tex.inputs["Detail"].default_value = detail
        tex.inputs["Distortion"].default_value = distortion
        outsock = tex.outputs["Fac"]
    nt.links.new(tc.outputs[coord], tex.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].position, els[0].color = colors[0][0], (*colors[0][1], 1)
    els[1].position, els[1].color = colors[-1][0], (*colors[-1][1], 1)
    for pos, c in colors[1:-1]:
        e = els.new(pos)
        e.color = (*c, 1)
    nt.links.new(outsock, ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    m["claude"] = 1
    return m


def mat_flat(name, rgb, rough=0.8):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*rgb, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = rough
    m["claude"] = 1
    return m


# ---------------------------------------------------------------- baking
def _prep_mat_for_bake(m, img):
    nt = m.node_tree
    for n in nt.nodes:
        if n.type == "BSDF_PRINCIPLED":
            for inp, val in (("Metallic", 0.0), ("Transmission Weight", 0.0), ("Alpha", 1.0), ("Coat Weight", 0.0)):
                s = n.inputs.get(inp)
                if s is not None:
                    for l in list(s.links):
                        nt.links.remove(l)
                    s.default_value = val
    node = nt.nodes.new("ShaderNodeTexImage")
    node.name = "claude_bake_target"
    node.image = img
    nt.nodes.active = node
    node.select = True


def mixc(nt, fac, a, b):
    """Colour mix node; fac/a/b are sockets or values."""
    n = nt.nodes.new("ShaderNodeMix")
    n.data_type = "RGBA"
    fi = n.inputs[0]
    ai = [s for s in n.inputs if s.name == "A" and s.type == "RGBA"][0]
    bi = [s for s in n.inputs if s.name == "B" and s.type == "RGBA"][0]
    for sock, v in ((fi, fac), (ai, a), (bi, b)):
        if isinstance(v, bpy.types.NodeSocket):
            nt.links.new(v, sock)
        else:
            sock.default_value = v if sock.type != "RGBA" else (*v[:3], 1)
    return [s for s in n.outputs if s.type == "RGBA"][0]


def ramp(nt, fac, stops, interp="LINEAR"):
    r = nt.nodes.new("ShaderNodeValToRGB")
    r.color_ramp.interpolation = interp
    els = r.color_ramp.elements
    els[0].position, els[0].color = stops[0][0], (*stops[0][1], 1)
    els[1].position, els[1].color = stops[-1][0], (*stops[-1][1], 1)
    for p, c in stops[1:-1]:
        e = els.new(p)
        e.color = (*c, 1)
    nt.links.new(fac, r.inputs["Fac"])
    return r.outputs["Color"]


def noise(nt, scale, detail=4.0, coord="Object", distortion=0.0, tc=None):
    tc = tc or nt.nodes.new("ShaderNodeTexCoord")
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Distortion"].default_value = distortion
    nt.links.new(tc.outputs[coord], n.inputs["Vector"])
    return n.outputs["Fac"]


def bake(objs, name, size=512, island_margin=0.02, keep_existing_uv=False, double_sided=False, rough=0.85):
    """Bake diffuse colour of all objs into one atlas, replace their materials by one baked material.
    Materials named in glow_names keep their own slot (lantern_glow) using the same atlas."""
    ws = bpy.context.scene
    objs = [o for o in objs if o.type == "MESH"]
    vl = bpy.context.view_layer
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        if not o.data.materials:
            o.data.materials.append(mat_flat(o.name + "_m", (0.5, 0.5, 0.5)))
        for i, mm in enumerate(o.data.materials):
            if mm is None:
                o.data.materials[i] = mat_flat(o.name + "_m%d" % i, (0.5, 0.5, 0.5))
        # make materials single-user per asset (they are already copies)
        if not keep_existing_uv:
            uv = o.data.uv_layers.new(name="bake")
            o.data.uv_layers.active = uv
        o.select_set(True)
    vl.objects.active = objs[0]
    if not keep_existing_uv:
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.reveal()
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=island_margin, area_weight=0.0)
        bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new(name + "_baked", size, size, alpha=False)
    img.generated_color = (0.5, 0.5, 0.5, 1)
    mats = []
    for o in objs:
        for mm in o.data.materials:
            if mm not in mats:
                mats.append(mm)
    for mm in mats:
        _prep_mat_for_bake(mm, img)
    prev_engine = ws.render.engine
    ws.render.engine = "CYCLES"
    ws.cycles.samples = 4
    ws.cycles.device = "CPU"
    ws.render.bake.margin = 4
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, margin=4, use_clear=True, target="IMAGE_TEXTURES")
    ws.render.engine = prev_engine
    bdir = os.path.join(OUT, "_baked")
    os.makedirs(bdir, exist_ok=True)
    gi = os.path.join(bdir, ".gdignore")
    if not os.path.exists(gi):
        open(gi, "w").close()
    path = os.path.join(bdir, name + "_albedo.png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    # baked material
    bm_ = bpy.data.materials.new(name + "_baked")
    bm_.use_nodes = True
    nt = bm_.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = img
    tn.interpolation = "Linear"
    nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    bm_["claude"] = 1
    bm_.use_backface_culling = not double_sided
    glow = None
    for o in objs:
        for i, mm in enumerate(o.data.materials):
            if mm.get("glow"):
                if glow is None:
                    glow = make_glow(img)
                o.data.materials[i] = glow
            else:
                o.data.materials[i] = bm_
        # keep only bake uv
        if not keep_existing_uv:
            for l in [l for l in o.data.uv_layers if l.name != "bake"]:
                o.data.uv_layers.remove(l)
            o.data.uv_layers["bake"].active_render = True
        # merge duplicate slots
        _dedupe_slots(o)
    return bm_, img


def _dedupe_slots(o):
    me = o.data
    uniq = []
    remap = []
    for m in me.materials:
        if m not in uniq:
            uniq.append(m)
        remap.append(uniq.index(m))
    if len(uniq) == len(me.materials):
        return
    newidx = [remap[p.material_index] for p in me.polygons]
    me.materials.clear()
    for m in uniq:
        me.materials.append(m)
    for p, i in zip(me.polygons, newidx):
        p.material_index = i


def make_glow(img=None, rgb=(1.0, 0.72, 0.35)):
    m = bpy.data.materials.new("lantern_glow")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.3
    if img is not None:
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = img
        nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Emission Color"].default_value = (*rgb, 1)
    bsdf.inputs["Emission Strength"].default_value = 2.0
    m["claude"] = 1
    m.use_backface_culling = True
    # exact name "lantern_glow" is enforced at export time (export_glb renames)
    return m


# ---------------------------------------------------------------- export / preview
def clear_selection():
    vl = bpy.context.view_layer
    root = vl.layer_collection.children.get("claude_assets")
    saved = {}
    if root:
        for lc in root.children:
            saved[lc.name] = lc.exclude
            lc.exclude = False
    for sc in bpy.data.scenes:
        for v in sc.view_layers:
            for o in v.objects:
                o.select_set(False, view_layer=v)
    if root:
        for lc in root.children:
            lc.exclude = saved[lc.name]


def export_glb(objs, fname, anchor=(0, 0, 0)):
    """objs: objects to export (meshes + empties). Top-level ones are shifted by -anchor during export."""
    a = Vector(anchor)
    tops = [o for o in objs if o.parent is None or o.parent not in objs]
    for o in tops:
        o.location -= a
    bpy.context.view_layer.update()
    clear_selection()
    for o in objs:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    # glow materials must be named exactly lantern_glow in the file
    renamed = []
    for o in objs:
        if o.type == "MESH":
            for m in o.data.materials:
                if m and m.name.startswith("lantern_glow") and m.name != "lantern_glow":
                    other = bpy.data.materials.get("lantern_glow")
                    if other:
                        other.name = "lantern_glow_swap"
                        renamed.append(other)
                    old = m.name
                    m.name = "lantern_glow"
                    renamed.append((m, old))
    path = os.path.join(OUT, fname)
    import re
    renames = []
    for o in objs:
        mm = re.match(r"^(.*)\.\d{3}$", o.name)
        if mm:
            base = mm.group(1)
            other = bpy.data.objects.get(base)
            if other is not None and other not in objs:
                renames.append((other, base))
                other.name = base + "__tmpx"
            renames.append((o, o.name))
            o.name = base
    for o in objs:
        if "claude" in o:
            del o["claude"]
    try:
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                                  export_apply=True, export_cameras=False, export_lights=False,
                                  export_extras=True, export_animations=False, export_image_format="AUTO",
                                  export_materials="EXPORT")
    finally:
        for o, n in reversed(renames):
            o.name = n
        for o in objs:
            o["claude"] = 1
        for o in tops:
            o.location += a
        bpy.context.view_layer.update()
    return path


def render_preview(colname, fname, objs=None, view=(1.0, -1.5, 0.75), margin=1.15, lens=50):
    ws = isolate(colname)
    cam = ws.camera
    if objs is None:
        objs = [o for o in bpy.data.collections[colname].all_objects if o.type == "MESH"]
    bpy.context.view_layer.update()
    mn, mx = world_bbox(objs)
    c = (mn + mx) / 2
    r = (mx - mn).length / 2
    cam.data.lens = lens
    fov = cam.data.angle
    d = r / math.sin(fov / 2) * margin
    v = Vector(view).normalized()
    cam.location = c + v * d
    cam.rotation_euler = (-v).to_track_quat("-Z", "Y").to_euler()
    cam.data.clip_end = d * 4
    ws.render.filepath = os.path.join(PREV, fname)
    ws.render.resolution_x = 512
    ws.render.resolution_y = 512
    ws.render.engine = "BLENDER_EEVEE"
    bpy.ops.render.render(write_still=True)
    return ws.render.filepath


def checkpoint():
    bpy.ops.wm.save_as_mainfile(filepath=COPY_PATH, copy=True)


def report(objs):
    mn, mx = world_bbox(objs)
    return {"size": [round(v, 3) for v in (mx - mn)], "min": [round(v, 3) for v in mn], "max": [round(v, 3) for v in mx], "tris": tris(objs)}
