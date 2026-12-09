class_name Batch
extends RefCounted
## Collecteur de géométries statiques par matériau, fusionnées en un seul maillage par matériau
## (beaucoup moins d'appels de dessin, important sur une puce graphique intégrée).
## La couleur de sommet teinte la matière procédurale.

var groups := {}


func _group(key: String, material: Material) -> Dictionary:
	if not groups.has(key):
		groups[key] = {"mat": material, "v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	return groups[key]


func add(key: String, material: Material, mesh: Mesh, xf: Transform3D, color := Color.WHITE) -> void:
	var g := _group(key, material)
	var nb := xf.basis.inverse().transposed()
	for s in range(mesh.get_surface_count()):
		var arr := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx = arr[Mesh.ARRAY_INDEX]
		var base: int = g.v.size()
		for k in range(verts.size()):
			g.v.append(xf * verts[k])
			g.n.append((nb * norms[k]).normalized() if k < norms.size() else Vector3.UP)
			g.c.append(color)
		if idx is PackedInt32Array and idx.size() > 0:
			for k in idx:
				g.i.append(base + k)
		else:
			for k in range(verts.size()):
				g.i.append(base + k)


func box(key: String, material: Material, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, color := Color.WHITE) -> void:
	var sx := absf(x1 - x0)
	var sy := absf(y1 - y0)
	var sz := absf(z1 - z0)
	add(key, material, _unit_box(), Transform3D(Basis.from_scale(Vector3(sx, sy, sz)), Vector3((x0 + x1) / 2.0, (y0 + y1) / 2.0, (z0 + z1) / 2.0)), color)


func mesh_at(key: String, material: Material, mesh: Mesh, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE, color := Color.WHITE) -> void:
	var b := Basis.from_euler(rot).scaled(scl)
	add(key, material, mesh, Transform3D(b, pos), color)


## Triangles libres (deux faces, normales calculées) : toits, pignons
func tris(key: String, material: Material, pts: Array, color := Color.WHITE) -> void:
	var g := _group(key, material)
	for t in range(0, pts.size(), 3):
		var a: Vector3 = pts[t]
		var b: Vector3 = pts[t + 1]
		var c: Vector3 = pts[t + 2]
		var nrm := (b - a).cross(c - a).normalized()
		var base: int = g.v.size()
		for p in [a, b, c]:
			g.v.append(p)
			g.n.append(-nrm)
			g.c.append(color)
		g.i.append_array([base, base + 1, base + 2])
		base = g.v.size()
		for p in [a, c, b]:
			g.v.append(p)
			g.n.append(nrm)
			g.c.append(color)
		g.i.append_array([base, base + 1, base + 2])


static var _ubox: BoxMesh
static func _unit_box() -> BoxMesh:
	if _ubox == null:
		_ubox = BoxMesh.new()
		_ubox.size = Vector3.ONE
	return _ubox


func build(parent: Node3D, shadows := true) -> Array:
	var out := []
	for key in groups:
		var g: Dictionary = groups[key]
		if g.v.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = g.v
		arr[Mesh.ARRAY_NORMAL] = g.n
		arr[Mesh.ARRAY_COLOR] = g.c
		arr[Mesh.ARRAY_INDEX] = g.i
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "batch_" + key
		mi.mesh = m
		mi.material_override = g.mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows and not key.begins_with("noshadow") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		out.append(mi)
	groups.clear()
	return out
