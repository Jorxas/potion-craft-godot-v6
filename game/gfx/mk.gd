class_name Mk
extends RefCounted
## Petite bibliothèque de construction : matériaux mis en cache, formes simples (boîte, cylindre, sphère,
## tore, tour de potier « lathe », octaèdre…), instances, volumes d'interaction (Area3D sur la couche 10)
## et colliders statiques. Tout est construit par le code (aucun modèle importé).

const LAYER_WORLD := 1             # couche 1 : monde statique (collisions du joueur)
const LAYER_VIEW := 1 << 8         # couche 9 : murs qui arrêtent la visée
const LAYER_INTER := 1 << 9        # couche 10 : volumes d'interaction
const LAYER_PLAYER := 1 << 19      # couche 20 : corps du joueur
const VIS_AVATAR := 1 << 10        # couche visuelle 11 : avatar visible seulement dans le miroir
const VIS_MIRROR := 1 << 11        # couche visuelle 12 : la glace du miroir (invisible pour la caméra du miroir)

static var _mats := {}
static var _proc := {}
static var _shader: Shader


static func mat(c: int, o: Dictionary = {}) -> StandardMaterial3D:
	var key := str(c) + JSON.stringify(o)
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = PC.col(c)
	m.roughness = o.get("rough", 0.65)
	m.metallic = o.get("metal", 0.0)
	if o.has("emissive"):
		m.emission_enabled = true
		m.emission = PC.col(o.emissive)
		m.emission_energy_multiplier = o.get("emi", 1.0)
	if o.has("alpha"):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = o.alpha
		if o.get("no_depth", false):
			m.no_depth_test = true
	if o.get("unshaded", false):
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if o.get("double", false):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if o.get("additive", false):
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if o.get("vcol", false):
		m.vertex_color_use_as_albedo = true
	if o.get("billboard", false):
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mats[key] = m
	return m


## Matériau unique (non partagé), pour les objets dont la couleur change (liquides, halos…)
static func umat(c: int, o: Dictionary = {}) -> StandardMaterial3D:
	return mat(c, o).duplicate()


## Matière procédurale (voir proc.gdshader) : 0 enduit, 1 planches, 2 pierre, 3 pavés, 4 tuiles, 5 herbe, 6 terre, 7 bois sombre, 8 tissu
static func proc(pattern: int, base: int = 0xffffff, scale := 1.0, rough := 0.85) -> ShaderMaterial:
	var key := "%d|%d|%f|%f" % [pattern, base, scale, rough]
	if _proc.has(key):
		return _proc[key]
	if _shader == null:
		_shader = load("res://game/gfx/proc.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("pattern", pattern)
	m.set_shader_parameter("base", PC.col(base))
	m.set_shader_parameter("scale", scale)
	m.set_shader_parameter("rough", rough)
	_proc[key] = m
	return m


# ------------------------------------------------------------------ Formes
static func box(x: float, y: float, z: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(x, y, z)
	return m


static func cyl(rt: float, rb: float, h: float, seg := 12, caps := true) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = rt
	m.bottom_radius = rb
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	m.cap_top = caps
	m.cap_bottom = caps
	return m


static func sph(r: float, seg := 12, rings := 8, hemi := false) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * (1.0 if hemi else 2.0)
	m.radial_segments = seg
	m.rings = rings
	m.is_hemisphere = hemi
	return m


static func torus(r: float, tube: float, rs := 16, ts := 8) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = r - tube
	m.outer_radius = r + tube
	m.rings = rs
	m.ring_segments = ts
	return m


static func cap(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = maxf(h, 2.0 * r + 0.001)
	m.radial_segments = 8
	m.rings = 3
	return m


static func cone(r: float, h: float, seg := 10) -> CylinderMesh:
	return cyl(0.0, r, h, seg)


static func octa(r: float) -> SphereMesh:
	return sph(r, 4, 2)


static func quad(w: float, h: float) -> QuadMesh:
	var m := QuadMesh.new()
	m.size = Vector2(w, h)
	return m


## Tour de potier : profil (rayon, hauteur) tourné autour de Y. Normales calculées, double face via le matériau.
static func lathe(pts: Array, seg := 18) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var n := pts.size()
	for i in range(seg + 1):
		var a := TAU * float(i) / seg
		var ca := cos(a)
		var sa := sin(a)
		for j in range(n):
			var p: Vector2 = pts[j]
			verts.append(Vector3(p.x * ca, p.y, p.x * sa))
			var pa: Vector2 = pts[maxi(0, j - 1)]
			var pb: Vector2 = pts[mini(n - 1, j + 1)]
			var d := pb - pa
			var nn := Vector2(d.y, -d.x).normalized()
			norms.append(Vector3(nn.x * ca, nn.y, nn.x * sa))
	for i in range(seg):
		for j in range(n - 1):
			var a0 := i * n + j
			var b0 := (i + 1) * n + j
			idx.append_array([a0, a0 + 1, b0, b0, a0 + 1, b0 + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func v2(list: Array) -> Array:
	var out := []
	for p in list:
		out.append(Vector2(p[0], p[1]))
	return out


# ------------------------------------------------------------------ Instances
static func mi(parent: Node, mesh: Mesh, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE, shadow := true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = material
	m.position = pos
	m.rotation = rot
	m.scale = scl
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if parent:
		parent.add_child(m)
	return m


static func node(parent: Node, pos := Vector3.ZERO, nm := "") -> Node3D:
	var n := Node3D.new()
	if nm != "":
		n.name = nm
	n.position = pos
	if parent:
		parent.add_child(n)
	return n


## Volume d'interaction : Area3D (couche 10) portant l'élément interactif en métadonnée « inter ».
static func proxy(parent: Node3D, shape: Shape3D, pos := Vector3.ZERO, rot := Vector3.ZERO) -> Area3D:
	var a := Area3D.new()
	a.collision_layer = LAYER_INTER
	a.collision_mask = 0
	a.monitoring = false
	a.monitorable = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	a.add_child(cs)
	a.position = pos
	a.rotation = rot
	parent.add_child(a)
	return a


static func box_shape(x: float, y: float, z: float) -> BoxShape3D:
	var s := BoxShape3D.new()
	s.size = Vector3(x, y, z)
	return s


static func cyl_shape(r: float, h: float) -> CylinderShape3D:
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	return s


static func sph_shape(r: float) -> SphereShape3D:
	var s := SphereShape3D.new()
	s.radius = r
	return s


## Collider statique en boîte (x0..x1, y0..y1, z0..z1)
static func solid(parent: Node, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, layers := LAYER_WORLD) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = layers
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = box_shape(absf(x1 - x0), absf(y1 - y0), absf(z1 - z0))
	b.add_child(cs)
	b.position = Vector3((x0 + x1) / 2.0, (y0 + y1) / 2.0, (z0 + z1) / 2.0)
	parent.add_child(b)
	return b


static func solid_cyl(parent: Node, x: float, z: float, r: float, h := 2.0, layers := LAYER_WORLD) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = layers
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = cyl_shape(r, h)
	b.add_child(cs)
	b.position = Vector3(x, h / 2.0, z)
	parent.add_child(b)
	return b


## Étiquette de texte 3D (bulles, prix)
static func label3d(parent: Node3D, text: String, pos: Vector3, size := 48, color := Color.WHITE, billboard := true) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.font_size = size
	l.pixel_size = 0.0025
	l.modulate = color
	l.outline_size = 10
	l.outline_modulate = Color(0.1, 0.07, 0.05, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	l.no_depth_test = false
	l.double_sided = true
	parent.add_child(l)
	return l
