class_name ModelLib
extends RefCounted
## Helpers for the user's Blender models in res://assets/models/*.glb.
## Every caller falls back to primitives when a model is missing, so the game runs without them.

const DIR := "res://assets/models/"
const GLOW_MAT := "lantern_glow"

static var _scene_cache: Dictionary = {}
static var _parts_cache: Dictionary = {}


static func has(model: String) -> bool:
	return ResourceLoader.exists(DIR + model + ".glb")


## New instance of the glb, or null.
static func instance(model: String) -> Node3D:
	if not has(model):
		return null
	if not _scene_cache.has(model):
		_scene_cache[model] = load(DIR + model + ".glb")
	return (_scene_cache[model] as PackedScene).instantiate() as Node3D


## All meshes of the glb with transforms relative to the glb root: [[Mesh, Transform3D], ...].
## Used for MultiMesh scattering (trees, grass, rocks).
static func mesh_parts(model: String) -> Array:
	if _parts_cache.has(model):
		return _parts_cache[model]
	var out: Array = []
	var root := instance(model)
	if root != null:
		_collect(root, Transform3D.IDENTITY, out)
		root.free()
	_parts_cache[model] = out
	return out


static func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	for c in n.get_children():
		if c is Node3D:
			var cx := xf * (c as Node3D).transform
			if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
				out.append([(c as MeshInstance3D).mesh, cx])
			_collect(c, cx, out)


## Local AABB of all meshes of an instantiated model (in the root's space).
static func bounds(root: Node3D) -> AABB:
	var out: Array = []
	_collect(root, Transform3D.IDENTITY, out)
	var box := AABB()
	var first := true
	for p in out:
		var b: AABB = (p[1] as Transform3D) * (p[0] as Mesh).get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


static func find(root: Node, node_name: String) -> Node3D:
	if root.name == node_name or str(root.name).begins_with(node_name + "_"):
		return root as Node3D
	for c in root.get_children():
		var r := find(c, node_name)
		if r != null:
			return r
	return null


## Transform of node relative to root (works before the model is in the tree).
static func rel_xf(root: Node3D, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


## Makes every surface whose material is named lantern_glow emissive.
static func make_glow(root: Node, color: Color, energy: float) -> void:
	for c in root.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(s)
				if m != null and m.resource_name.begins_with(GLOW_MAT):
					var g := StandardMaterial3D.new()
					g.albedo_color = color
					g.emission_enabled = true
					g.emission = color
					g.emission_energy_multiplier = energy
					mi.set_surface_override_material(s, g)
		make_glow(c, color, energy)


## One StaticBody3D with trimesh shapes of every mesh under root (walkable tents, cave mouth).
static func add_trimesh_collision(root: Node3D, skip_prefix: String = "") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "ModelCollision"
	var parts: Array = []
	_collect(root, Transform3D.IDENTITY, parts)
	for p in parts:
		var shape := (p[0] as Mesh).create_trimesh_shape()
		if shape == null:
			continue
		shape.backface_collision = true
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = p[1]
		body.add_child(cs)
	root.add_child(body)
	return body


## MultiMeshInstance3D per mesh part of the model, all sharing the same instance transforms.
static func scatter(parent: Node3D, model: String, xforms: Array[Transform3D], node_name: String, shadows: bool = true) -> bool:
	var parts := mesh_parts(model)
	if parts.is_empty() or xforms.is_empty():
		return false
	for p in parts:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = p[0]
		mm.instance_count = xforms.size()
		var local: Transform3D = p[1]
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i] * local)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = node_name
		mmi.multimesh = mm
		if not shadows:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)
	return true
