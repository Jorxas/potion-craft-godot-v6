extends Node3D
## Objets manipulables et postes de la boutique (port de items.js, version 3) :
## registre des éléments interactifs, particules, modèles d'ingrédients selon leur état (entier, découpé,
## fragments, poudre), bouteilles (3 formes, bouchon amovible, niveau, inclusions), chaudron (chauffe, vanne),
## planche/couteau, mortier/pilon, coupelles, fontaine et cruche, armoire ouverte, caisse à bouteilles,
## rayon de vente (prix), râtelier, outils et leurs places, surfaces, volets, portes, grimoire, registre.
## v6 : une bouteille débouchée peut être versée dans le chaudron quand la recette demande cette potion.

const LIQ_Y := 1.0
const C_R := 0.42
const CRUSH_N := 6
const PMAX := 420

var inters: Array = []
var all: Array = []                 # Item
var CP := Vector3(0, 0, -5.8)
var CAULDRON_TOP := Vector3(0, LIQ_Y, -5.8)
var BOARD_TOP: Vector3
var MORTAR_TOP: Vector3
var CORK_TRAY: Vector3
var board_c: Slot
var mortar_c: Slot
var bowls: Array = []
var shelf_slots: Array = []
var rack_slots: Array = []
var rack_upper: Node3D
var shelf_g: Node3D
var stand_g: Node3D
var shutters: Array = []
var doors: Array = []
var front: Dictionary
var back: Dictionary
var tools := {}
var homes := {}
var jars: Array = []
var crate_display: Array = []
var seed_box: Node3D                ## v6.3 : coffret à graines près de la porte du jardin
var seed_display: Array = []        ## sachets visibles (un par espèce en stock)
var plaque: Node3D
var plaque_label: Label3D
var lever_arm: Node3D
var valve: Node3D
var flames: Node3D
var flame_ms: Array = []
var liquid: MeshInstance3D
var liq_mat: ShaderMaterial
var liq_col := Color(0.23, 0.44, 0.54)
var liq_ang := 0.0
var piece_float: Array = []
var bub_acc := 0.0
var pour := {"t": 0.0, "done": false}
var stir_st := {"ang": null, "show": 0.0, "last": {}}

# particules
var _pmm: MultiMesh
var _parts: Array = []
var _pnext := 0
var _palive := 0

var _glass: StandardMaterial3D
var _ing_mats := {}


func W():
	return PC.world


func say(text: String, kind := "info") -> void:
	PC.toast(text, kind)


# ------------------------------------------------------------------ Registre des éléments interactifs
func reg(e: Inter) -> Inter:
	tag(e)
	inters.append(e)
	return e


func tag(e: Inter) -> void:
	_tag_rec(e.node, e)


func _tag_rec(n: Node, e: Inter) -> void:
	if n is Area3D:
		n.set_meta("inter", e)
	for c in n.get_children():
		_tag_rec(c, e)


func unreg(e: Inter) -> void:
	inters.erase(e)
	if e:
		_forget.call_deferred(e)


## Un élément retiré ne sert plus : on lâche ses fonctions anonymes (qui le capturent souvent lui-même ou son
## objet) pour casser les cycles de références et libérer la mémoire. Différé : il peut être retiré par sa
## propre fonction de clic.
func _forget(e: Inter) -> void:
	if inters.has(e):
		return
	e.label_fn = Callable()
	e.click_fn = Callable()
	e.hold_fn = Callable()
	e.release_fn = Callable()
	e.enabled_fn = Callable()
	e.item = null
	e.npc = null


func inter(id: String, node: Node3D, reach: float, label_fn: Callable, click_fn: Callable, extra := {}) -> Inter:
	var e := Inter.new()
	e.id = id
	e.node = node
	e.reach = reach
	e.label_fn = label_fn
	e.click_fn = click_fn
	for k in extra:
		e.set(k, extra[k])
	return reg(e)


func find(id: String) -> Inter:
	for e in inters:
		if e.id == id:
			return e
	return null


func reparent_world(n: Node3D) -> void:
	if n.get_parent() == self:
		return
	var xf := n.global_transform
	if n.get_parent():
		n.get_parent().remove_child(n)
	add_child(n)
	n.global_transform = xf


# ------------------------------------------------------------------ Particules (tampon circulaire, nombre plafonné)
func _fx_init() -> void:
	_pmm = MultiMesh.new()
	_pmm.transform_format = MultiMesh.TRANSFORM_3D
	_pmm.use_colors = true
	_pmm.mesh = Mk.sph(1.0, 6, 4)
	_pmm.instance_count = PMAX
	for i in range(PMAX):
		_parts.append({"alive": false, "p": Vector3.ZERO, "v": Vector3.ZERO, "life": 0.0, "max": 1.0, "size": 0.01, "grav": 0.0})
		_pmm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		_pmm.set_instance_color(i, Color.WHITE)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _pmm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 1, 1, 0.85)
	mmi.material_override = m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-60, -5, -80), Vector3(120, 30, 120))
	add_child(mmi)


func fx_spawn(pos: Vector3, vel: Vector3, life: float, size: float, color, grav := 0.0) -> void:
	var pt: Dictionary = _parts[_pnext]
	pt.alive = true
	pt.p = pos
	pt.v = vel
	pt.life = 0.0
	pt.max = life
	pt.size = size
	pt.grav = grav
	_pmm.set_instance_color(_pnext, color if color is Color else PC.col(int(color)))
	_pnext = (_pnext + 1) % PMAX
	_palive = PMAX


func fx_burst(pos: Vector3, color, n: int, speed: float, life: float, grav := 0.0, size := 0.012) -> void:
	for i in range(n):
		var d := Vector3(randf() - 0.5, randf() - 0.2, randf() - 0.5).normalized() * speed * (0.4 + randf())
		fx_spawn(pos, d, life * (0.6 + randf() * 0.6), size * (0.6 + randf() * 0.8), color, grav)


func fx_sparkle(pos: Vector3, color, n := 20) -> void:
	fx_burst(pos, color, n, 0.6, 1.1, -0.15, 0.01)


func fx_clear() -> void:
	for p in _parts:
		p.alive = false
	_palive = PMAX


func fx_alive() -> int:
	var n := 0
	for p in _parts:
		if p.alive:
			n += 1
	return n


func _fx_update(dt: float) -> void:
	if _palive <= 0:
		return
	var alive := 0
	for i in range(PMAX):
		var pt: Dictionary = _parts[i]
		var s := 0.0
		if pt.alive:
			pt.life += dt
			if pt.life >= pt.max:
				pt.alive = false
			pt.v.y -= pt.grav * dt
			pt.p += pt.v * dt
			s = pt.size * (0.35 + 0.65 * (1.0 - pt.life / pt.max)) if pt.alive else 0.0
			alive += 1
		_pmm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), pt.p))
	_palive = alive if alive > 0 else 0


# ------------------------------------------------------------------ Modèles d'ingrédients selon l'état
func im(c: int, o := {}) -> StandardMaterial3D:
	return Mk.mat(c, o)


func _m(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	return Mk.mi(parent, mesh, mat, pos, rot, scl, false)


func ing_model(ing: String, state: String, prog := 0.0) -> Node3D:
	var g := Node3D.new()
	var d: Dictionary = Data.ING.get(ing, {"color": 0xaaaaaa})
	var c: int = d.color
	if state == "crushed":
		_m(g, Mk.cone(0.045, 0.03, 14), im(c, {"rough": 1.0, "emissive": c, "emi": 0.15}), Vector3(0, 0.015, 0))
		return g
	if state == "frag":
		for i in range(7):
			_m(g, Mk.octa(0.014 + randf() * 0.01), im(c, {"rough": 0.4, "emissive": c, "emi": 0.2}), Vector3((randf() - 0.5) * 0.06, 0.012, (randf() - 0.5) * 0.06), Vector3(randf() * 3, randf() * 3, 0))
		return g
	if state == "cut":
		if ing == "racine":
			for i in range(4):
				var ring := Node3D.new()
				var rs := [0.034, 0.026, 0.018, 0.01]
				for k in range(4):
					_m(ring, Mk.cyl(rs[k], rs[k], 0.012, 16), im(0xf6ecd0 if k % 2 else 0xd8c290), Vector3(0, 0.001 * k, 0))
				ring.position = Vector3(-0.05 + i * 0.034, 0.008, (i % 2) * 0.02)
				ring.rotation.z = 0.1 * i
				g.add_child(ring)
		elif ing == "champignon":
			for i in range(4):
				_m(g, Mk.cyl(0.035, 0.035, 0.008, 12), im(c, {"emissive": 0x401020}), Vector3(-0.045 + i * 0.03, 0.02, 0), Vector3(PI / 2, 0, 0), Vector3(1, 1, 0.5))
		elif ing == "piment":
			for i in range(5):
				var s := _m(g, Mk.cyl(0.018, 0.018, 0.01, 10), im(c, {"emissive": 0x4a1200}), Vector3(-0.05 + i * 0.025, 0.018, 0), Vector3(PI / 2, 0, 0))
				_m(s, Mk.cyl(0.01, 0.01, 0.011, 8), im(0xffd080))
		else:
			for i in range(5):
				_m(g, Mk.box(0.025, 0.012, 0.025), im(c), Vector3(-0.05 + i * 0.025, 0.006, (i % 2) * 0.015))
		return g
	var model: String = d.get("model", "")
	match model:
		"mushroom":
			_m(g, Mk.sph(0.05, 16, 8, true), im(c, {"emissive": 0x401020, "emi": 0.6}), Vector3(0, 0.05, 0))
			_m(g, Mk.cyl(0.018, 0.024, 0.055, 10), im(0xf4efe6), Vector3(0, 0.027, 0))
		"root":
			_m(g, Mk.sph(0.045, 14, 10), im(c), Vector3(0, 0.045, 0), Vector3.ZERO, Vector3(1, 1.15, 1))
			_m(g, Mk.cone(0.02, 0.06, 8), im(0x9ad070), Vector3(0, 0.12, 0))
			_m(g, Mk.cone(0.012, 0.05, 6), im(0xc8b080), Vector3(0, -0.005, 0), Vector3(PI, 0, 0))
		"pepper":
			_m(g, Mk.cap(0.02, 0.11), im(c, {"emissive": 0x4a1200}), Vector3(0, 0.025, 0), Vector3(0, 0, PI / 2))
			_m(g, Mk.cyl(0.006, 0.008, 0.025, 6), im(0x3fae6a), Vector3(0.065, 0.03, 0), Vector3(0, 0, PI / 2))
		"crystal":
			_m(g, Mk.octa(0.04), im(c, {"emissive": 0x2a6a8a, "rough": 0.15, "metal": 0.1}), Vector3(0, 0.06, 0), Vector3.ZERO, Vector3(1, 1.5 * (1.0 - prog * 0.12), 1))
		"shard":
			_m(g, Mk.octa(0.045), im(c, {"metal": 0.9, "rough": 0.08}), Vector3(0, 0.035, 0), Vector3.ZERO, Vector3(1, 1.3, 0.4))
		"moss":
			for i in range(5):
				_m(g, Mk.sph(0.025, 8, 6), im(c, {"rough": 1.0}), Vector3((randf() - 0.5) * 0.05, 0.018, (randf() - 0.5) * 0.05))
		"lichen":
			for i in range(6):
				_m(g, Mk.cyl(0.022, 0.026, 0.008, 9), im(c, {"rough": 1.0, "emissive": 0x2a3a10}), Vector3((randf() - 0.5) * 0.06, 0.008 + i * 0.004, (randf() - 0.5) * 0.06), Vector3(randf() * 0.5, 0, randf() * 0.5))
		"berry":
			for i in range(4):
				_m(g, Mk.sph(0.018, 10, 8), im(c, {"rough": 0.3, "emissive": 0x3a1a6a}), Vector3((i % 2) * 0.03 - 0.015, 0.02 + (0.025 if i > 1 else 0.0), 0.0 if i > 1 else 0.015))
		"mint":
			var lm := im(c, {"emissive": 0x4a2000 if c == 0xffa040 else 0x0c3a1a, "double": true})
			var rr := [-0.6, 0.6, 0.0]
			for i in range(3):
				_m(g, Mk.sph(0.035, 10, 8), lm, Vector3(sin(rr[i]) * 0.03, 0.03 + i * 0.012, 0), Vector3(0, 0, rr[i]), Vector3(1, 0.2, 0.55))
			_m(g, Mk.cyl(0.004, 0.004, 0.07, 5), im(0x3fae6a), Vector3(0, 0.035, 0))
		"feather":
			_m(g, Mk.sph(0.06, 10, 8), im(c, {"emissive": 0x1a5a5a, "double": true}), Vector3(0, 0.01, 0), Vector3.ZERO, Vector3(0.35, 0.05, 1.4))
			_m(g, Mk.cyl(0.003, 0.003, 0.17, 4), im(0xf0f0f0), Vector3(0, 0.012, 0), Vector3(PI / 2, 0, 0))
		"scale":
			_m(g, Mk.cyl(0.045, 0.045, 0.012, 6), im(c, {"metal": 0.6, "rough": 0.3, "emissive": 0x3a2000}), Vector3(0, 0.03, 0), Vector3(1.2, 0, 0))
		_:
			_m(g, Mk.sph(0.04, 10, 8), im(c), Vector3(0, 0.04, 0))
	return g


## Petit sachet de graines (couleur de l'espèce)
func seed_model(id: String) -> Node3D:
	var g := Node3D.new()
	var c: int = Data.ITEMS.get(id, {"color": 0xe8d8b0}).color
	_m(g, Mk.box(0.09, 0.12, 0.025), im(0xe8d8b0, {"rough": 1.0}), Vector3(0, 0.06, 0), Vector3(-0.2, 0, 0))
	_m(g, Mk.cyl(0.028, 0.028, 0.004, 12), im(c, {"emissive": c, "emi": 0.25}), Vector3(0, 0.065, 0.014), Vector3(PI / 2 - 0.2, 0, 0))
	return g


# ------------------------------------------------------------------ Objets (ingrédients, outils, bouteilles, graines)
const BOTTLE_SHAPES := {
	"round": {"pts": [[0, 0], [0.045, 0], [0.06, 0.02], [0.062, 0.065], [0.04, 0.1], [0.018, 0.115], [0.018, 0.16], [0.023, 0.165]], "neck": 0.115, "top": 0.165, "r": 0.018, "seg": 18},
	"square": {"pts": [[0, 0], [0.048, 0], [0.05, 0.005], [0.05, 0.11], [0.03, 0.13], [0.016, 0.14], [0.016, 0.175], [0.02, 0.18]], "neck": 0.13, "top": 0.18, "r": 0.016, "seg": 4},
	"tall": {"pts": [[0, 0], [0.032, 0], [0.036, 0.01], [0.036, 0.15], [0.026, 0.18], [0.013, 0.195], [0.013, 0.24], [0.017, 0.245]], "neck": 0.18, "top": 0.245, "r": 0.013, "seg": 18},
}
static var _bottle_meshes := {}


func _bottle_mesh(shape: String, liquid_part: bool) -> ArrayMesh:
	var key := shape + str(liquid_part)
	if _bottle_meshes.has(key):
		return _bottle_meshes[key]
	var B: Dictionary = BOTTLE_SHAPES[shape]
	var pts: Array = Mk.v2(B.pts)
	if liquid_part:
		var lp := []
		for i in range(pts.size() - 2):
			lp.append(Vector2(maxf(0.0, pts[i].x - 0.005), pts[i].y + 0.004))
		lp.append(Vector2(0, lp[lp.size() - 1].y))
		pts = lp
	var m := Mk.lathe(pts, B.seg)
	_bottle_meshes[key] = m
	return m


func build_bottle(shape: String, with_proxy := true) -> Node3D:
	var B: Dictionary = BOTTLE_SHAPES[shape]
	var g := Node3D.new()
	var rot := Vector3(0, PI / 4, 0) if B.seg == 4 else Vector3.ZERO
	_m(g, _bottle_mesh(shape, false), _glass, Vector3.ZERO, rot)
	_m(g, Mk.cyl(B.pts[1][0] * 0.98, B.pts[1][0] * 0.98, 0.006, B.seg), Mk.mat(0xc8d8f0, {"alpha": 0.6}), Vector3(0, 0.003, 0), rot)
	_m(g, Mk.torus(B.pts[B.pts.size() - 1][0], 0.004, 16, 6), Mk.mat(0xc8d8f0, {"alpha": 0.7}), Vector3(0, B.top, 0))
	var liq_g := Node3D.new()
	g.add_child(liq_g)
	var liq_m := StandardMaterial3D.new()
	liq_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	liq_m.albedo_color = Color(1, 1, 1, 0.88)
	liq_m.emission_enabled = true
	liq_m.roughness = 0.2
	liq_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m(liq_g, _bottle_mesh(shape, true), liq_m, Vector3.ZERO, rot)
	liq_g.visible = false
	var inc := Node3D.new()
	var inc_m := StandardMaterial3D.new()
	inc_m.emission_enabled = true
	inc_m.emission_energy_multiplier = 0.8
	for i in range(9):
		_m(inc, Mk.sph(0.004 + randf() * 0.004, 6, 4), inc_m, Vector3((randf() - 0.5) * 0.05 * (0.7 if shape == "tall" else 1.0), 0.015 + randf() * B.neck * 0.7, (randf() - 0.5) * 0.05 * (0.7 if shape == "tall" else 1.0)))
	liq_g.add_child(inc)
	var cork := _m(g, Mk.cyl(B.r * 1.15, B.r * 0.95, 0.035, 10), Mk.mat(0xa0703a, {"rough": 0.9}), Vector3(0, B.top + 0.01, 0))
	g.set_meta("parts", {"liq_g": liq_g, "liq_m": liq_m, "inc": inc, "inc_m": inc_m, "cork": cork, "B": B})
	if with_proxy:
		Mk.proxy(g, Mk.cyl_shape(0.07, B.top + 0.04), Vector3(0, B.top / 2.0, 0))
	return g


func refresh_bottle(it: Item) -> void:
	var P: Dictionary = it.parts
	var d := it.data
	P.cork.visible = d.get("corked", false)
	var has: bool = d.get("potion") != null and d.get("level", 0.0) > 0.001
	P.liq_g.visible = has
	if has:
		var pc: Color = PC.col(int(d.potion.color))
		P.liq_m.albedo_color = Color(pc.r, pc.g, pc.b, 0.88)
		P.liq_m.emission = pc
		P.liq_m.emission_energy_multiplier = 0.05 if d.potion.quality == "ruined" else 0.35
		P.liq_g.scale = Vector3(1, maxf(0.02, d.level), 1)
		var ic: Color = PC.col(int(d.potion.inclusion))
		P.inc_m.albedo_color = ic
		P.inc_m.emission = ic
		var k := 0
		for m in P.inc.get_children():
			m.visible = k < 5 or d.potion.quality == "perfect"
			k += 1


func tool_model(type: String) -> Node3D:
	var g := Node3D.new()
	match type:
		"knife":
			# v6.2 : lame vers l'avant (-z), manche vers la main (+z) — avant, la main tenait la lame
			_m(g, Mk.box(0.022, 0.004, 0.15), Mk.mat(0xd8dce4, {"metal": 0.85, "rough": 0.2}), Vector3(0, 0.012, -0.06))
			_m(g, Mk.box(0.026, 0.022, 0.1), Mk.mat(0x5a3a22), Vector3(0, 0.012, 0.06))
			Mk.proxy(g, Mk.box_shape(0.08, 0.06, 0.3), Vector3(0, 0.02, 0))
		"pestle":
			_m(g, Mk.cyl(0.018, 0.028, 0.18, 12), Mk.mat(0xb4aecb, {"rough": 0.9}), Vector3(0, 0.09, 0))
			_m(g, Mk.sph(0.028, 12, 8), Mk.mat(0xb4aecb, {"rough": 0.9}))
			Mk.proxy(g, Mk.cyl_shape(0.06, 0.24), Vector3(0, 0.09, 0))
		"spoon":
			_m(g, Mk.sph(0.035, 12, 6, true), Mk.mat(0xc79a5a, {"double": true}), Vector3(0, 0.035, 0), Vector3(PI, 0, 0))
			_m(g, Mk.cyl(0.01, 0.013, 0.62, 8), Mk.mat(0xc79a5a), Vector3(0, 0.35, 0))
			Mk.proxy(g, Mk.cyl_shape(0.06, 0.66), Vector3(0, 0.33, 0))
		"jug":
			_m(g, Mk.lathe(Mk.v2([[0, 0], [0.07, 0], [0.085, 0.04], [0.085, 0.13], [0.06, 0.19], [0.055, 0.21], [0.065, 0.225]]), 20), Mk.mat(0xb8643a, {"rough": 0.7, "double": true}))
			_m(g, Mk.torus(0.05, 0.012, 12, 6), Mk.mat(0xb8643a), Vector3(-0.085, 0.12, 0), Vector3(PI / 2, 0, 0))
			_m(g, Mk.cone(0.02, 0.04, 8), Mk.mat(0xb8643a), Vector3(0.07, 0.21, 0), Vector3(0, 0, -1.2))
			var water := _m(g, Mk.cyl(0.078, 0.078, 0.004, 18), Mk.mat(0x5aa8ff, {"emissive": 0x2a5a9a, "emi": 0.4}))
			water.name = "water"
			Mk.proxy(g, Mk.cyl_shape(0.1, 0.25), Vector3(0, 0.12, 0))
		"can":
			_m(g, Mk.cyl(0.1, 0.11, 0.2, 16), Mk.mat(0x5a8a6a, {"metal": 0.6, "rough": 0.4}), Vector3(0, 0.1, 0))
			_m(g, Mk.cyl(0.012, 0.02, 0.28, 8), Mk.mat(0x5a8a6a, {"metal": 0.6}), Vector3(0.16, 0.17, 0), Vector3(0, 0, -1.0))
			_m(g, Mk.torus(0.08, 0.01, 12, 6), Mk.mat(0x4a7a5a, {"metal": 0.6}), Vector3(0, 0.22, 0), Vector3(PI / 2, 0, 0))
			var cw := _m(g, Mk.cyl(0.095, 0.095, 0.004, 14), Mk.mat(0x5aa8ff, {"emissive": 0x2a5a9a, "emi": 0.4}), Vector3(0, 0.17, 0))
			cw.name = "water"
			Mk.proxy(g, Mk.cyl_shape(0.14, 0.3), Vector3(0, 0.12, 0))
	return g


func create(type: String, data := {}, pos = null) -> Item:
	var it := Item.new()
	it.id = PC.uid(type)
	it.type = type
	it.data = data
	var obj: Node3D
	if type == "ing":
		obj = Node3D.new()
		it.model = ing_model(data.ing, data.get("state", "whole"), data.get("prog", 0.0))
		obj.add_child(it.model)
		Mk.proxy(obj, Mk.sph_shape(0.08), Vector3(0, 0.04, 0))
	elif type == "seed":
		obj = Node3D.new()
		it.model = seed_model(data.id)
		obj.add_child(it.model)
		Mk.proxy(obj, Mk.sph_shape(0.08), Vector3(0, 0.05, 0))
	elif type == "bottle":
		obj = build_bottle(data.get("shape", "round"))
		it.parts = obj.get_meta("parts")
	else:
		obj = tool_model(type)
	it.obj = obj
	add_child(obj)
	if pos != null:
		obj.global_position = pos
	var e := Inter.new()
	e.id = it.id
	e.node = obj
	e.reach = 1.8
	e.item = it
	e.label_fn = func(held): return _item_label(it, held)
	e.click_fn = func(held): _item_click(it, held)
	it.entry = reg(e)
	all.append(it)
	if type == "bottle":
		refresh_bottle(it)
	if type == "jug" or type == "can":
		refresh_water(it)
	return it


func remove(it: Item) -> void:
	if it.dead:
		return
	if it.container:
		it.container.release(it)
	if PC.player and PC.player.held == it:
		PC.player.held = null
		PC.ev("held", {"it": null})
	unreg(it.entry)
	all.erase(it)
	it.dead = true
	if it.cork_mesh and is_instance_valid(it.cork_mesh):
		it.cork_mesh.queue_free()
		it.cork_mesh = null
	if is_instance_valid(it.obj):
		it.obj.queue_free()
	PC.ev("item:removed", {"it": it})


func rebuild_ing(it: Item) -> void:
	if it.model:
		it.model.queue_free()
	it.model = ing_model(it.data.ing, it.data.state, it.data.get("prog", 0.0))
	it.obj.add_child(it.model)


func place_world(it: Item, pos: Vector3, rot_y := 0.0) -> void:
	if it.holder == "player" and PC.player:
		PC.player.release(it)
	if it.container:
		it.container.release(it)
	it.holder = ""
	reparent_world(it.obj)
	it.obj.global_position = pos
	it.obj.rotation = Vector3(0, rot_y, 0)


func ing_name(it: Item) -> String:
	var st: String = it.data.get("state", "whole")
	var suffix := ""
	if st in ["cut", "crushed", "frag"]:
		suffix = " (" + PC.ts("state_" + st) + ")"
	return PC.item_name(it.data.ing) + suffix


func name_of(it: Item) -> String:
	match it.type:
		"ing":
			return ing_name(it)
		"seed":
			return PC.item_name(it.data.id)
		"bottle":
			var d := it.data
			var s := PC.ts("bottle_" + str(d.shape))
			s += " · " + (PC.potion_name(d.potion) if d.get("potion") != null else PC.ts("empty"))
			s += " · " + (PC.ts("corked") if d.get("corked", false) else PC.ts("open"))
			return s
		"jug":
			return PC.ts("tool_jug") + " (" + str(it.data.get("doses", 0)) + "/3)"
		"can":
			return PC.ts("tool_can") + " · " + (PC.ts("full") if it.data.get("water", 0) else PC.ts("empty"))
	return PC.ts("tool_" + it.type)


func _item_label(it: Item, held) -> String:
	if it.holder != "" and it.holder != "player":
		return PC.ts("lbl_cloneUses", {"n": name_of(it)}) if it.holder == "clone" else ""
	if it.reserved:
		return PC.ts("lbl_reserved")
	if held:
		if held == it:
			return ""
		if it.container and it.container.label_fn.is_valid():
			return str(it.container.label_fn.call(held))
		return ""
	if it.container and it.container.take_label_fn.is_valid():
		return str(it.container.take_label_fn.call(it))
	return PC.ts("lbl_take", {"n": name_of(it)})


func _item_click(it: Item, held) -> void:
	if it.holder != "" and it.holder != "player":
		if it.holder == "clone":
			say(PC.ts("cl_holdsTool"), "warn")
		return
	if it.reserved:
		say(PC.ts("lbl_reserved"), "warn")
		return
	if held:
		if it.container and it.container.click_fn.is_valid():
			it.container.click_fn.call(held)
		return
	if it.container and it.container.take_fn.is_valid():
		it.container.take_fn.call(it)
		return
	PC.player.take(it)


func refresh_water(j: Item) -> void:
	var w: Node3D = j.obj.get_node_or_null("water")
	if w == null:
		return
	if j.type == "jug":
		w.visible = j.data.get("doses", 0) > 0
		w.position.y = 0.04 + 0.05 * j.data.get("doses", 0)
	else:
		w.visible = j.data.get("water", 0) > 0


# ------------------------------------------------------------------ Construction
func build() -> void:
	_glass = Mk.mat(0xdde8ff, {"alpha": 0.3, "rough": 0.05, "metal": 0.1, "double": true})
	_fx_init()
	CP = W().CAULDRON
	CAULDRON_TOP = Vector3(CP.x, LIQ_Y, CP.z)
	_cauldron()
	_bench()
	_fountain()
	_cabinet()
	_crate()
	_seed_box()
	_shelf_and_rack()
	_tool_homes()
	_surfaces()
	_shop_fixtures()
	PC.on("craft:add", _on_craft_add)
	PC.on("craft:reset", func(_e): _clear_floaters())
	PC.on("craft:heat", _on_heat)
	PC.on("inv:changed", func(_e): refresh_stock_views())
	PC.on("lang", func(_e): refresh_stock_views())


# ------------------------------------------------------------------ Chaudron, flammes, vanne de vidange, levier de chauffe, support de cuillère
func _disk(r: float, seg := 40) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	v.append(Vector3.ZERO)
	n.append(Vector3.UP)
	uv.append(Vector2(0.5, 0.5))
	for i in range(seg + 1):
		var a := TAU * i / seg
		v.append(Vector3(cos(a) * r, 0, sin(a) * r))
		n.append(Vector3.UP)
		uv.append(Vector2(0.5 + cos(a) * 0.5, 0.5 + sin(a) * 0.5))
	for i in range(seg):
		idx.append_array([0, i + 2, i + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _cauldron() -> void:
	var cg := Mk.node(self, Vector3(CP.x, 0.36, CP.z), "Cauldron")
	var pts := Mk.v2([[0.05, 0.0], [0.25, 0.015], [0.42, 0.16], [0.48, 0.36], [0.47, 0.56], [0.43, 0.64], [0.46, 0.66], [0.47, 0.69]])
	Mk.mi(cg, Mk.lathe(pts, 40), Mk.mat(0x2f2a3a, {"metal": 0.65, "rough": 0.42, "double": true}))
	Mk.mi(cg, Mk.torus(0.465, 0.03, 40, 10), Mk.mat(0x4a4458, {"metal": 0.7, "rough": 0.3}), Vector3(0, 0.685, 0))
	for s in [-1, 1]:
		Mk.mi(cg, Mk.torus(0.07, 0.012, 14, 6), Mk.mat(0x4a4458, {"metal": 0.7}), Vector3(s * 0.49, 0.6, 0), Vector3(0, 0, PI / 2))
	liq_mat = ShaderMaterial.new()
	liq_mat.shader = load("res://game/gfx/liquid.gdshader")
	liquid = Mk.mi(cg, _disk(C_R), liq_mat, Vector3(0, LIQ_Y - 0.36, 0), Vector3.ZERO, Vector3.ONE, false)
	Mk.proxy(cg, Mk.cyl_shape(0.5, 0.75), Vector3(0, 0.36, 0))
	flames = Mk.node(self, Vector3(CP.x, 0.12, CP.z))
	for i in range(6):
		var a := i / 6.0 * TAU
		var f := Mk.mi(flames, Mk.cone(0.09, 0.32, 8), Mk.mat(0xffb454 if i % 2 else 0xff6a2a, {"unshaded": true, "alpha": 0.85}), Vector3(cos(a) * 0.22, 0.12, sin(a) * 0.22), Vector3.ZERO, Vector3.ONE, false)
		flame_ms.append(f)
	flames.visible = false
	var e := Inter.new()
	e.id = "cauldron"
	e.node = cg
	e.reach = 2.0
	e.kind = "cauldron"
	e.label_fn = _cauldron_label
	e.click_fn = _cauldron_click
	e.hold_fn = _cauldron_hold
	reg(e)
	# vanne de vidange
	valve = Mk.node(self, Vector3(CP.x, 0.55, CP.z + 0.52))
	Mk.mi(valve, Mk.torus(0.055, 0.012, 20, 8), Mk.mat(0xb02a3a, {"metal": 0.6, "rough": 0.35}), Vector3.ZERO, Vector3(PI / 2, 0, 0))
	Mk.mi(valve, Mk.box(0.11, 0.014, 0.014), Mk.mat(0xb02a3a))
	Mk.mi(valve, Mk.box(0.014, 0.11, 0.014), Mk.mat(0xb02a3a))
	Mk.proxy(valve, Mk.sph_shape(0.1))
	var vclick := func(_held):
		var had: bool = PC.craft.drain("player")
		valve.rotation.z += PI
		say(PC.ts("msg_drained") if had else PC.ts("msg_drainEmpty"), "info")
	inter("valve", valve, 1.9, func(_h): return PC.ts("lbl_valve"), vclick)
	# levier de chauffe
	var lever := Mk.node(self, Vector3(CP.x + 1.0, 0, CP.z + 0.4))
	Mk.mi(lever, Mk.box(0.12, 0.72, 0.12), Mk.mat(0x3a3040, {"metal": 0.5}), Vector3(0, 0.36, 0))
	lever_arm = Mk.node(lever, Vector3(0, 0.7, 0.05))
	Mk.mi(lever_arm, Mk.cyl(0.015, 0.015, 0.32, 8), Mk.mat(0x9a9ab8, {"metal": 0.7}), Vector3(0, 0.16, 0))
	Mk.mi(lever_arm, Mk.sph(0.045, 12, 8), Mk.mat(0xff6a2a, {"emissive": 0x401000}), Vector3(0, 0.32, 0))
	lever_arm.rotation.x = -0.6
	Mk.proxy(lever, Mk.box_shape(0.3, 1.2, 0.3), Vector3(0, 0.6, 0))
	var lclick := func(_held): PC.craft.set_heat(not PC.craft.heat, "player")
	inter("heatLever", lever, 2.0, func(_h): return PC.ts("lbl_heatOff") if PC.craft.heat else PC.ts("lbl_heatOn"), lclick)
	# support de la cuillère
	var stand := Mk.node(self, Vector3(CP.x + 0.85, 0, CP.z - 0.6))
	Mk.mi(stand, Mk.cyl(0.02, 0.03, 1.05, 8), Mk.mat(0x4a3020), Vector3(0, 0.52, 0))
	Mk.mi(stand, Mk.torus(0.03, 0.008, 10, 6), Mk.mat(0x9a9ab8, {"metal": 0.7}), Vector3(0.03, 1.0, 0))


func _on_heat(e: Dictionary) -> void:
	var to := 0.6 if e.on else -0.6
	var from := lever_arm.rotation.x
	var step := func(k: float) -> void: lever_arm.rotation.x = from + (to - from) * k
	PC.tween(0.3, step, null, "game")
	flames.visible = e.on


func _on_craft_add(e: Dictionary) -> void:
	var g := ing_model(e.ing, e.state)
	add_child(g)
	g.global_position = Vector3(CP.x + (randf() - 0.5) * 0.25, LIQ_Y + 0.01, CP.z + (randf() - 0.5) * 0.25)
	piece_float.append({"g": g, "t": 0.0, "life": 1.2 if e.state == "crushed" else 4.5, "ang": randf() * 6.0})
	fx_burst(Vector3(CP.x, LIQ_Y + 0.03, CP.z), Data.ING.get(e.ing, {"color": 0xffffff}).color, 14, 0.9, 0.6, 3.5, 0.012)


func _clear_floaters() -> void:
	for p in piece_float:
		if is_instance_valid(p.g):
			p.g.queue_free()
	piece_float.clear()


func _cauldron_label(held) -> String:
	var C: Craft = PC.craft
	if held == null:
		return PC.ts("lbl_cauldron") + (" · " + PC.ts("rec_" + str(C.recipe)) if C.recipe != null else "")
	match held.type:
		"ing":
			return PC.ts("lbl_addTo", {"n": ing_name(held)})
		"jug":
			return PC.ts("lbl_pourHold") if held.data.doses > 0 else PC.ts("lbl_jugEmpty")
		"spoon":
			return PC.ts("lbl_stirHold")
		"bottle":
			if held.data.get("corked", false):
				return PC.ts("lbl_corkedNo")
			if held.data.get("potion") != null:
				var p: Dictionary = held.data.potion
				var ck := C.peek_pour("potion:" + str(p.recipe if p.recipe != null else "ruined"), p.quality)
				return PC.ts("lbl_pourPotionHold", {"p": PC.potion_name(p)}) if ck.ok else PC.ts("lbl_notInCauldron")
			return PC.ts("lbl_fill")
	return ""


func _cauldron_click(held) -> void:
	var C: Craft = PC.craft
	if held == null:
		PC.ev("openBook", {"page": "recipe"})
		return
	if held.type == "ing":
		var r := C.add("player", held.data.ing, held.data.state)
		if not r.ok:
			say(r.text, "warn")
			PC.ev("reject", {})
			return
		PC.player.release(held)
		var from: Vector3 = held.obj.global_position
		reparent_world(held.obj)
		held.obj.global_position = from
		var done := func(): remove(held)
		PC.move_to(held.obj, CAULDRON_TOP, 0.3, done, 0.12)
		if r.get("ruined", false):
			say(PC.ts("ru_foreign", {"ing": PC.item_name(held.data.ing)}), "bad")
		return
	if held.type == "bottle":
		if held.data.get("corked", false):
			say(PC.ts("msg_corked"), "warn")
			PC.ev("reject", {})
			return
		if held.data.get("potion") != null:
			say(PC.ts("msg_holdToUse"), "info")
			return
		var r := C.bottle("player")
		if not r.ok:
			say(r.text, "warn")
			PC.ev("reject", {})
			return
		fill_bottle(held, r.potion)
		say(PC.ts("msg_bottled", {"n": PC.potion_name(r.potion)}), "bad" if r.potion.quality == "ruined" else "good")
		return
	if held.type in ["spoon", "jug"]:
		say(PC.ts("msg_holdToUse"), "info")


func fill_bottle(b: Item, potion: Dictionary) -> void:
	b.data.potion = potion
	b.data.level = 0.0
	refresh_bottle(b)
	b.just_filled = true
	PC.after(0.9, func(): b.just_filled = false, "game")
	var step := func(k: float) -> void:
		b.data.level = k
		refresh_bottle(b)
	PC.tween(0.8, step, null, "game")


func _cauldron_hold(held, dt: float, ctx: Dictionary) -> void:
	if held == null:
		return
	if held.type == "jug":
		pour_tick(held, dt, "cauldron", ctx)
	elif held.type == "spoon":
		stir_tick(held, dt, ctx)
	elif held.type == "bottle" and held.data.get("potion") != null and held.data.get("level", 0.0) > 0.01 and not held.just_filled:
		pour_tick(held, dt, "cauldron", ctx)


# ------------------------------------------------------------------ Versement (cruche ou bouteille) : ouverture, inclinaison, contenu, cible valide
func _has_liquid(held) -> bool:
	if held.type == "jug":
		return held.data.get("doses", 0) > 0
	return held.data.get("potion") != null and held.data.get("level", 0.0) > 0.01


func _liq_of(p: Dictionary) -> String:
	return "potion:" + (str(p.recipe) if p.recipe != null else "ruined")


func pour_tick(held, dt: float, target: String, ctx: Dictionary) -> void:
	if ctx.get("first", false):
		pour.t = 0.0
		pour.done = false
	if pour.done:
		return
	var first: bool = ctx.get("first", false)
	if held.type == "bottle" and held.data.get("corked", false):
		if first:
			say(PC.ts("msg_corked"), "warn")
			PC.ev("reject", {})
		pour.done = true
		return
	if not _has_liquid(held):
		if first:
			say(PC.ts("lbl_jugEmpty") if held.type == "jug" else PC.ts("msg_bottleEmpty"), "warn")
		pour.done = true
		return
	if target == "cauldron":
		var ck: Dictionary
		if held.type == "jug":
			ck = PC.craft.peek_pour("eau")
		else:
			ck = PC.craft.peek_pour(_liq_of(held.data.potion), held.data.potion.quality)
		if not ck.ok:
			if first:
				PC.craft.can_pour("eau" if held.type == "jug" else _liq_of(held.data.potion), "" if held.type == "jug" else held.data.potion.quality)
				say(ck.text, "warn")
				PC.ev("reject", {})
			pour.done = true
			return
	PC.player.tilt = 1.0
	pour.t += dt
	var mouth: Vector3 = PC.player.mouth_world()
	var col = 0x8fd0ff if held.type == "jug" else held.data.potion.color
	for i in range(3):
		fx_spawn(mouth, Vector3((randf() - 0.5) * 0.04, -0.3, (randf() - 0.5) * 0.04), 0.45, 0.011, col, 4.0)
	PC.ev("pouring", {"pos": mouth, "liquid": "water" if held.type == "jug" else "potion"})
	if held.type == "bottle":
		held.data.level = maxf(0.0, 1.0 - pour.t / 1.2)
		refresh_bottle(held)
	if pour.t >= 1.1:
		pour.done = true
		if held.type == "jug":
			held.data.doses -= 1
			refresh_water(held)
			PC.craft.pour("player", "eau")
			say(PC.ts("msg_poured"), "good")
		else:
			var pot: Dictionary = held.data.potion
			held.data.potion = null
			held.data.level = 0.0
			refresh_bottle(held)
			if target == "cauldron":
				var r: Dictionary = PC.craft.pour("player", _liq_of(pot), pot.quality)
				if r.ok:
					say(PC.ts("msg_potionPoured", {"p": PC.potion_name(pot)}), "good")
			else:
				PC.ev("potionPoured", {"potion": pot, "target": target, "ctx": ctx})


## Versement dans le vide : rien n'arrive à une cible, le liquide est perdu (visible)
func pour_spill(held, dt: float, first: bool) -> void:
	if first:
		pour.t = 0.0
		pour.done = false
	if pour.done:
		return
	if held.type == "bottle" and held.data.get("corked", false):
		if first:
			say(PC.ts("msg_corked"), "warn")
		pour.done = true
		return
	if not _has_liquid(held):
		pour.done = true
		return
	PC.player.tilt = 1.0
	pour.t += dt
	var mouth: Vector3 = PC.player.mouth_world()
	for i in range(3):
		fx_spawn(mouth, Vector3((randf() - 0.5) * 0.04, -0.3, (randf() - 0.5) * 0.04), 0.6, 0.011, 0x8fd0ff if held.type == "jug" else held.data.potion.color, 4.0)
	PC.ev("pouring", {"pos": mouth, "liquid": "spill"})
	if held.type == "bottle":
		held.data.level = maxf(0.0, 1.0 - pour.t / 1.2)
		refresh_bottle(held)
	if pour.t > 1.1:
		pour.done = true
		if held.type == "jug":
			held.data.doses -= 1
			refresh_water(held)
		else:
			held.data.potion = null
			held.data.level = 0.0
			refresh_bottle(held)
		say(PC.ts("msg_spilled"), "warn")


# ------------------------------------------------------------------ Mélange manuel (mouvement circulaire dans le chaudron)
func stir_tick(_held, dt: float, ctx: Dictionary) -> void:
	var tip: Vector3 = PC.player.spoon_tip
	var th := atan2(-(tip.z - CP.z), tip.x - CP.x)
	if ctx.get("first", false) or stir_st.ang == null:
		stir_st.ang = th
		return
	var d := PC.wrap_angle(th - float(stir_st.ang))
	stir_st.ang = th
	liq_ang += d
	if absf(d) < 1e-4:
		return
	var r: Dictionary = PC.craft.stir("player", d, dt)
	stir_st.last = r
	stir_st.show = 0.8
	PC.ev("stirring", {"actor": "player", "w": absf(d) / maxf(dt, 1e-3), "counted": r.counted, "reason": r.reason})
	if randf() < dt * 10.0:
		fx_spawn(Vector3(tip.x, LIQ_Y + 0.01, tip.z), Vector3(0, 0.15, 0), 0.5, 0.012, liq_col, 0.0)


func stir_release() -> void:
	stir_st.ang = null


# ------------------------------------------------------------------ Établi : planche + couteau, mortier + pilon, coupelles, plateau à bouchons
func _bench() -> void:
	var BT: float = W().BENCH_TOP
	Mk.mi(self, Mk.box(0.42, 0.025, 0.3), Mk.mat(0xc8a070, {"rough": 0.8}), Vector3(-3.3, BT + 0.012, -5.8))
	board_c = Slot.new(Vector3(-3.3, BT + 0.025, -5.8), {"kind": "board"})
	var mortar_g := Mk.node(self, Vector3(-2.4, BT, -5.8))
	Mk.mi(mortar_g, Mk.lathe(Mk.v2([[0, 0], [0.085, 0], [0.105, 0.03], [0.11, 0.08], [0.095, 0.085], [0.085, 0.04], [0, 0.034]]), 28), Mk.mat(0x8c86a8, {"rough": 0.95, "double": true}))
	Mk.proxy(mortar_g, Mk.cyl_shape(0.14, 0.14), Vector3(0, 0.06, 0))
	mortar_c = Slot.new(Vector3(-2.4, BT + 0.035, -5.8), {"kind": "mortar"})
	var board_g := Mk.node(self, Vector3(-3.3, BT + 0.012, -5.8))
	Mk.proxy(board_g, Mk.box_shape(0.46, 0.1, 0.34))
	homes.knife = {"pos": Vector3(-2.95, BT + 0.005, -5.95), "rot": 0.3}
	homes.pestle = {"pos": Vector3(-2.0, BT + 0.03, -5.95), "rot": 0.0, "lay": true}
	homes.spoon = {"pos": Vector3(CP.x + 0.88, 0.42, CP.z - 0.6), "rot": 0.0, "lean": true}
	homes.jug = {"pos": Vector3(W().FOUNTAIN.x + 0.15, 0.86, W().FOUNTAIN.z + 0.35), "rot": 0.0}
	BOARD_TOP = Vector3(-3.3, BT + 0.03, -5.8)
	MORTAR_TOP = Vector3(-2.4, BT + 0.06, -5.8)
	var bowl_pos := [Vector3(-3.55, BT, -5.47), Vector3(-3.0, BT, -5.47), Vector3(-2.45, BT, -5.47)]
	for i in range(3):
		var p: Vector3 = bowl_pos[i]
		var g := Mk.node(self, p)
		Mk.mi(g, Mk.lathe(Mk.v2([[0, 0.004], [0.05, 0], [0.085, 0.025], [0.095, 0.045], [0.088, 0.047], [0.078, 0.028], [0, 0.012]]), 24), Mk.mat([0xe8e0d0, 0xc8d8e8, 0xe8d0c0][i], {"rough": 0.5, "double": true}))
		Mk.proxy(g, Mk.cyl_shape(0.12, 0.1), Vector3(0, 0.03, 0))
		var c := Slot.new(p + Vector3(0, 0.014, 0), {"kind": "bowl"})
		c.node = g
		_bowl(c, i)
		bowls.append(c)
	Mk.mi(self, Mk.box(0.22, 0.02, 0.14), Mk.mat(0x7a5a3a), Vector3(-1.85, BT + 0.01, -5.5))
	CORK_TRAY = Vector3(-1.85, BT + 0.025, -5.5)
	board_c.label_fn = _board_label
	board_c.click_fn = _board_click
	board_c.take_label_fn = func(_it): return _board_label(null)
	board_c.take_fn = func(_it): _board_click(null)
	inter("board", board_g, 1.8, _board_label, _board_click)
	mortar_c.label_fn = _mortar_label
	mortar_c.click_fn = _mortar_click
	mortar_c.take_label_fn = func(_it): return _mortar_label(null)
	mortar_c.take_fn = func(_it): _mortar_click(null)
	inter("mortar", mortar_g, 1.8, _mortar_label, _mortar_click)


func _bowl(b: Slot, i: int) -> void:
	b.label_fn = func(held): return (PC.ts("lbl_occupied") if b.item else PC.ts("lbl_placeInBowl")) if held and held.type == "ing" else ""
	b.click_fn = func(held):
		if held and held.type == "ing":
			if b.item:
				say(PC.ts("lbl_occupied"), "warn")
				return
			b.put(held)
	b.take_label_fn = func(it): return PC.ts("lbl_take", {"n": ing_name(it)})
	b.take_fn = func(it): PC.player.take(it)
	var lab := func(held):
		if held:
			return b.label_fn.call(held)
		return b.take_label_fn.call(b.item) if b.item else PC.ts("lbl_bowl")
	var clk := func(held):
		if held:
			b.click_fn.call(held)
		elif b.item:
			b.take_fn.call(b.item)
	inter("bowl" + str(i), b.node, 1.8, lab, clk)


func _board_label(held) -> String:
	var it = board_c.item
	if held == null:
		if it:
			return PC.ts("lbl_take", {"n": ing_name(it)}) if it.data.state == "cut" or it.data.get("prog", 0) == 0 else PC.ts("lbl_needKnife")
		return PC.ts("lbl_board")
	if held.type == "ing":
		if it:
			return PC.ts("lbl_occupied")
		if not Data.ing_states(held.data.ing).has("cut"):
			return PC.ts("lbl_notCuttable")
		if held.data.state != "whole":
			return PC.ts("lbl_alreadyPrepared")
		return PC.ts("lbl_placeOnBoard")
	if held.type == "knife":
		if it == null:
			return PC.ts("lbl_boardEmpty")
		return PC.ts("lbl_alreadyCut") if it.data.state == "cut" else PC.ts("lbl_cut", {"k": it.data.get("prog", 0)})
	return ""


func _board_click(held) -> void:
	var it = board_c.item
	if held == null:
		if it:
			if it.data.get("prog", 0) > 0 and it.data.state != "cut":
				say(PC.ts("msg_finishCut"), "warn")
				return
			PC.player.take(it)
		else:
			say(PC.ts("lbl_board"), "info")
		return
	if held.type == "ing":
		if it:
			say(PC.ts("lbl_occupied"), "warn")
			return
		if not Data.ing_states(held.data.ing).has("cut"):
			say(PC.ts("msg_notCuttable", {"n": PC.item_name(held.data.ing)}), "warn")
			return
		if held.data.state != "whole":
			say(PC.ts("lbl_alreadyPrepared"), "warn")
			return
		held.data.prog = 0
		board_c.put(held)
		return
	if held.type == "knife":
		if it == null:
			say(PC.ts("lbl_boardEmpty"), "warn")
			return
		if it.data.state == "cut":
			say(PC.ts("lbl_alreadyCut"), "info")
			return
		cut_once(it, "player")


## Un coup de couteau (joueur, sort ou clone) : progression visible, découpe complète au 4e coup
func cut_once(it: Item, actor := "player") -> void:
	it.data.prog = it.data.get("prog", 0) + 1
	PC.ev("cut", {"ing": it.data.ing, "n": it.data.prog, "pos": board_c.pos})
	if actor == "player":
		PC.player.chop()
	fx_burst(board_c.pos + Vector3(0, 0.03, 0), Data.ING[it.data.ing].color, 6, 0.4, 0.4, 3.0, 0.008)
	if it.data.prog < 4:
		it.model.scale = Vector3(1.0 - it.data.prog * 0.08, 1, 1)
		var i := 0
		for m in it.model.get_children():
			m.position.x += (1 if i % 2 else -1) * 0.008
			i += 1
	else:
		it.data.state = "cut"
		rebuild_ing(it)
		if actor == "player":
			say(PC.ts("msg_cutDone", {"n": PC.item_name(it.data.ing)}), "good")
		PC.craft.prepared(it.data.ing, "cut", actor)
		PC.ev("prepDone", {"ing": it.data.ing, "state": "cut", "actor": actor})


func _mortar_label(held) -> String:
	var it = mortar_c.item
	if held == null:
		if it:
			return PC.ts("lbl_take", {"n": ing_name(it)}) if it.data.state == "crushed" or it.data.get("prog", 0) == 0 else PC.ts("lbl_needPestle")
		return PC.ts("lbl_mortar")
	if held.type == "ing":
		if it:
			return PC.ts("lbl_occupied")
		if not Data.ing_states(held.data.ing).has("crushed"):
			return PC.ts("lbl_notCrushable")
		if held.data.state != "whole":
			return PC.ts("lbl_alreadyPrepared")
		return PC.ts("lbl_placeInMortar")
	if held.type == "pestle":
		if it == null:
			return PC.ts("lbl_mortarEmpty")
		return PC.ts("lbl_alreadyCrushed") if it.data.state == "crushed" else PC.ts("lbl_crush", {"k": it.data.get("prog", 0), "n": CRUSH_N})
	return ""


func _mortar_click(held) -> void:
	var it = mortar_c.item
	if held == null:
		if it:
			if it.data.get("prog", 0) > 0 and it.data.state != "crushed":
				say(PC.ts("msg_finishCrush"), "warn")
				return
			PC.player.take(it)
		else:
			say(PC.ts("lbl_mortar"), "info")
		return
	if held.type == "ing":
		if it:
			say(PC.ts("lbl_occupied"), "warn")
			return
		if not Data.ing_states(held.data.ing).has("crushed"):
			say(PC.ts("msg_notCrushable", {"n": PC.item_name(held.data.ing)}), "warn")
			return
		if held.data.state != "whole":
			say(PC.ts("lbl_alreadyPrepared"), "warn")
			return
		held.data.prog = 0
		mortar_c.put(held)
		return
	if held.type == "pestle":
		if it == null:
			say(PC.ts("lbl_mortarEmpty"), "warn")
			return
		if it.data.state == "crushed":
			say(PC.ts("lbl_alreadyCrushed"), "info")
			return
		crush_once(it, "player")


func crush_once(it: Item, actor := "player") -> void:
	it.data.prog = it.data.get("prog", 0) + 1
	PC.ev("crush", {"ing": it.data.ing, "n": it.data.prog, "pos": mortar_c.pos})
	if actor == "player":
		PC.player.pound()
	fx_burst(mortar_c.pos + Vector3(0, 0.05, 0), Data.ING[it.data.ing].color, 8, 0.5, 0.4, 3.0, 0.008)
	if it.data.prog == CRUSH_N / 2:
		it.data.state = "frag"
		rebuild_ing(it)
		if actor == "player":
			say(PC.ts("msg_fragments"), "info")
	elif it.data.prog >= CRUSH_N:
		it.data.state = "crushed"
		rebuild_ing(it)
		if actor == "player":
			say(PC.ts("msg_crushDone", {"n": PC.item_name(it.data.ing)}), "good")
		PC.craft.prepared(it.data.ing, "crushed", actor)
		PC.ev("prepDone", {"ing": it.data.ing, "state": "crushed", "actor": actor})
	else:
		it.model.scale *= 0.93


# ------------------------------------------------------------------ Fontaine (eau de source gratuite)
var fill_t := 0.0
var SPOUT := Vector3.ZERO   # sortie du robinet de la fontaine (la carafe se place dessous)

func _fountain() -> void:
	var F: Vector3 = W().FOUNTAIN
	SPOUT = F + Vector3(0.2, 0.42, 0)
	var fg := Mk.node(self, F)
	Mk.mi(fg, Mk.cyl(0.01, 0.01, 0.25, 6), Mk.mat(0x9a9ab8, {"metal": 0.8}), Vector3(0.1, 0.5, 0), Vector3(0, 0, 1.3))
	Mk.mi(fg, Mk.cyl(0.22, 0.22, 0.01, 18), Mk.mat(0x5aa8ff, {"emissive": 0x1a4a8a, "emi": 0.4}), Vector3(0.05, -0.08, 0), Vector3.ZERO, Vector3.ONE, false)
	Mk.proxy(fg, Mk.box_shape(0.3, 0.6, 0.9), Vector3(-0.15, 0.15, 0))
	var drip := func(dt: float, _t: float) -> void:
		if randf() < dt * 8.0:
			fx_spawn(F + Vector3(0.2, 0.42, 0), Vector3(0.05, -0.4, 0), 0.4, 0.008, 0x9fd0ff, 2.0)
	W().anim.append(drip)
	var lab := func(held):
		if held and held.type == "jug":
			return PC.ts("lbl_jugFull") if held.data.doses >= 3 else PC.ts("lbl_fillJug")
		if held and held.type == "can":
			return PC.ts("lbl_fillCan")
		return PC.ts("lbl_fountain")
	var clk := func(held):
		if held and held.type == "jug":
			if held.data.doses >= 3:
				say(PC.ts("lbl_jugFull"), "info")
				return
			held.data.doses = 3
			PC.ev("fill", {"what": "jug", "pos": F})
			refresh_water(held)
			say(PC.ts("msg_jugFilled"), "good")
			return
		if held and held.type == "can":
			held.data.water = 1
			refresh_water(held)
			PC.ev("fill", {"what": "can", "pos": F})
			say(PC.ts("msg_canFilled"), "good")
			return
		say(PC.ts("msg_needJug"), "info")
	# maintenir sous le robinet : la carafe se remplit (filet d'eau visible) ; on ne renverse jamais ici
	var hold_fill := func(held, dt: float, ctx: Dictionary) -> void:
		if held == null or not (held.type in ["jug", "can"]):
			return
		var full: bool = held.data.get("doses", 0) >= 3 if held.type == "jug" else held.data.get("water", 0) >= 1
		if ctx.get("first", false):
			fill_t = 0.0
		if full:
			return
		fill_t += dt
		for i in range(2):
			fx_spawn(SPOUT + Vector3((randf() - 0.5) * 0.01, 0, (randf() - 0.5) * 0.01), Vector3(0, -0.9, 0), 0.35, 0.01, 0x8fd0ff, 3.0)
		PC.ev("pouring", {"pos": SPOUT, "liquid": "water"})
		if fill_t >= 0.6:
			clk.call(held)
	inter("fountain", fg, 1.9, lab, clk, {"hold_fn": hold_fill})


# ------------------------------------------------------------------ Armoire à ingrédients ouverte (stock visible : bocaux, niveau, étiquette)
func _cabinet() -> void:
	var CAB: Dictionary = W().CABINET
	var ids: Array = Data.ING_ORDER
	var jar_mat := Mk.mat(0xdde8ff, {"alpha": 0.28, "double": true})
	for i in range(ids.size()):
		var id: String = ids[i]
		var row := i / 4
		var col := i % 4
		var x: float = CAB.x0 + 0.42 + col * 0.8
		var y: float = CAB.rows[row]
		var z: float = CAB.z - 0.18
		var g := Mk.node(self, Vector3(x, y, z))
		Mk.mi(g, Mk.cyl(0.11, 0.11, 0.26, 16, false), jar_mat, Vector3(0, 0.13, 0), Vector3.ZERO, Vector3.ONE, false)
		Mk.mi(g, Mk.cyl(0.115, 0.115, 0.03, 16), Mk.mat(0x8a6a3a), Vector3(0, 0.27, 0))
		var c: int = Data.ING[id].color
		var fill := Mk.mi(g, Mk.cyl(0.1, 0.1, 1.0, 14), Mk.mat(c, {"emissive": c, "emi": 0.12}), Vector3(0, 0.01, 0), Vector3.ZERO, Vector3(1, 0.001, 1), false)
		# quelques morceaux visibles dans le bocal
		var bits := ing_model(id, "whole")
		bits.scale = Vector3.ONE * 1.3
		bits.position = Vector3(0, 0.02, 0)
		g.add_child(bits)
		Mk.mi(g, Mk.quad(0.3, 0.11), Mk.mat(0xf3e7c9, {"rough": 1.0}), Vector3(0, 0.06, 0.112), Vector3.ZERO, Vector3.ONE, false)
		var lbl := Mk.label3d(g, "", Vector3(0, 0.06, 0.116), 26, Color(0.23, 0.16, 0.13), false)
		lbl.outline_size = 0
		lbl.pixel_size = 0.0018
		Mk.proxy(g, Mk.box_shape(0.3, 0.34, 0.3), Vector3(0, 0.14, 0))
		var J := {"id": id, "g": g, "fill": fill, "lbl": lbl, "bits": bits}
		jars.append(J)
		var lab := func(held):
			var n: int = PC.G.stock.get(id, 0)
			if held and held.type == "ing":
				return PC.ts("lbl_putBack", {"n": PC.item_name(id)}) if held.data.ing == id and held.data.state == "whole" else ""
			if held:
				return ""
			return PC.ts("lbl_takeFromJar", {"n": PC.item_name(id), "k": n}) if n > 0 else PC.ts("lbl_jarEmpty", {"n": PC.item_name(id)})
		var clk := func(held):
			if held and held.type == "ing" and held.data.ing == id and held.data.state == "whole":
				PC.game.inv_add(id, 1, "return")
				PC.player.release(held)
				remove(held)
				return
			if held:
				return
			if PC.G.stock.get(id, 0) <= 0:
				say(PC.ts("msg_noStock", {"n": PC.item_name(id), "src": PC.source_hint(id)}), "warn")
				return
			PC.game.inv_take(id, 1)
			var it := create("ing", {"ing": id, "state": "whole", "prog": 0}, g.global_position + Vector3(0, 0.2, 0.1))
			PC.player.take(it)
		inter("jar_" + id, g, 2.9, lab, clk)   # v6.2 : atteignable depuis le devant de l'établi


func refresh_stock_views() -> void:
	if PC.G.is_empty():
		return
	for j in jars:
		var n: int = PC.G.stock.get(j.id, 0)
		var h := clampf(n * 0.04, 0.001, 0.24)
		j.fill.scale = Vector3(1, h, 1)
		j.fill.position.y = h / 2.0 + 0.005
		j.bits.visible = n > 0
		j.bits.position.y = h + 0.01
		var nm := PC.item_name(j.id)
		if nm.length() > 18:
			nm = nm.substr(0, 17) + "…"
		j.lbl.text = nm + "\n× " + str(n)
		j.lbl.modulate = Color(0.16, 0.42, 0.23) if n > 0 else Color(0.6, 0.23, 0.16)
	var nb: int = PC.G.stock.get("fiole", 0)
	for i in range(crate_display.size()):
		crate_display[i].visible = i < mini(6, nb)
	for m in seed_display:
		m.visible = PC.G.stock.get(m.get_meta("id"), 0) > 0
	for s in shelf_slots:
		draw_tag(s)
	if plaque:
		plaque.visible = PC.G.upgrades.get("ownership", false)
		plaque_label.text = PC.ts("plaque_owner") + "\n" + (PC.player_name() if PC.player_name() != "" else PC.ts("plaque_noname"))


# ------------------------------------------------------------------ Coffret à graines (v6.3)
## Les graines n'avaient pas de rangement visible : un coffret ouvert près de la porte du jardin montre un
## sachet par espèce en stock ; c'est là que les graines livrées s'envolent.
const SEED_BOX := Vector3(1.3, 0, -7.52)


func _seed_box() -> void:
	seed_box = Mk.node(self, SEED_BOX)
	var wood := Mk.mat(0x7a5232, {"rough": 0.85})
	var dark := Mk.mat(0x4a2e1c)
	Mk.mi(seed_box, Mk.box(0.44, 0.5, 0.3), wood, Vector3(0, 0.25, 0))                 # pied
	Mk.mi(seed_box, Mk.box(0.48, 0.04, 0.34), dark, Vector3(0, 0.52, 0))                # plateau
	for x in [-0.23, 0.23]:
		Mk.mi(seed_box, Mk.box(0.02, 0.1, 0.34), dark, Vector3(x, 0.59, 0))
	for z in [-0.16, 0.16]:
		Mk.mi(seed_box, Mk.box(0.48, 0.1, 0.02), dark, Vector3(0, 0.59, z))
	Mk.mi(seed_box, Mk.box(0.48, 0.02, 0.32), wood, Vector3(0, 0.79, -0.23), Vector3(1.2, 0, 0))   # couvercle ouvert, penché en arrière
	var ids := Data.ITEMS.keys().filter(func(k): return str(k).begins_with("graine_"))
	for i in range(ids.size()):
		var m := seed_model(ids[i])
		m.position = Vector3(-0.16 + (i % 4) * 0.105, 0.54, -0.06 + (i / 4) * 0.12)
		m.scale = Vector3.ONE * 0.8
		m.set_meta("id", ids[i])
		seed_box.add_child(m)
		seed_display.append(m)
	Mk.proxy(seed_box, Mk.box_shape(0.5, 0.7, 0.36), Vector3(0, 0.35, 0))
	var lab := func(_h):
		var n := 0
		for k in ids:
			n += PC.G.stock.get(k, 0)
		return PC.ts("lbl_seedBox", {"k": n})
	var clk := func(_h):
		var out := []
		for k in ids:
			if PC.G.stock.get(k, 0) > 0:
				out.append(PC.item_name(k) + " ×" + str(PC.G.stock[k]))
		say(PC.ts("msg_seedBox", {"n": ", ".join(PackedStringArray(out)) if not out.is_empty() else PC.ts("inv_empty")}), "info")
	inter("seedBox", seed_box, 2.2, lab, clk)


# ------------------------------------------------------------------ Caisse à bouteilles (trois formes)
func _crate() -> void:
	var cg := Mk.node(self, W().CRATE)
	Mk.mi(cg, Mk.box(0.9, 0.16, 0.5), Mk.mat(0x9a7048), Vector3(0, 0.08, 0))
	var shapes := ["round", "square", "tall"]
	for i in range(3):
		var sh: String = shapes[i]
		var g := Mk.node(cg, Vector3(-0.3 + i * 0.3, 0.16, 0))
		for k in range(2):
			var b := build_bottle(sh, false)
			b.position = Vector3(-0.06 + k * 0.12, 0, 0)
			g.add_child(b)
			crate_display.append(b)
		Mk.proxy(g, Mk.box_shape(0.28, 0.32, 0.45), Vector3(0, 0.12, 0))
		var lab := func(held):
			if held and held.type == "bottle":
				return PC.ts("lbl_returnBottle") if held.data.get("potion") == null else ""
			if held:
				return ""
			return PC.ts("lbl_takeBottle", {"n": PC.ts("bottle_" + sh), "k": PC.G.stock.get("fiole", 0)}) if PC.G.stock.get("fiole", 0) > 0 else PC.ts("lbl_noBottles")
		var clk := func(held):
			if held and held.type == "bottle" and held.data.get("potion") == null:
				PC.game.inv_add("fiole", 1, "return")
				PC.player.release(held)
				remove(held)
				say(PC.ts("msg_bottleReturned"), "info")
				return
			if held:
				return
			if PC.G.stock.get("fiole", 0) <= 0:
				say(PC.ts("lbl_noBottles") + " " + PC.ts("msg_buyBottles"), "warn")
				PC.ev("noBottles", {})
				return
			PC.game.inv_take("fiole", 1)
			var it := create("bottle", {"shape": sh, "corked": true, "potion": null, "level": 0.0}, g.global_position + Vector3(0, 0.25, 0))
			PC.player.take(it)
		inter("crate_" + sh, g, 1.8, lab, clk)


## Bouchon : retirer (posé sur le plateau) / remettre
func toggle_cork(it) -> bool:
	if it == null or it.type != "bottle":
		return false
	if it.data.get("corked", false):
		it.data.corked = false
		refresh_bottle(it)
		var r: float = it.parts.B.r
		var n := 0
		for x in all:
			if x.cork_mesh:
				n += 1
		var ck := Mk.mi(self, Mk.cyl(r * 1.15, r * 0.95, 0.035, 10), Mk.mat(0xa0703a, {"rough": 0.9}))
		ck.global_position = CORK_TRAY + Vector3(-0.07 + (n % 4) * 0.045, 0.02, 0.03 if n > 3 else -0.03)
		it.cork_mesh = ck
		PC.ev("cork", {"out": true, "pos": PC.player.mouth_world()})
		say(PC.ts("msg_uncorked"), "info")
	else:
		if it.cork_mesh and is_instance_valid(it.cork_mesh):
			var m: Node3D = it.cork_mesh
			var done := func(): m.queue_free()
			PC.move_to(m, PC.player.mouth_world(), 0.25, done)
		it.cork_mesh = null
		it.data.corked = true
		refresh_bottle(it)
		PC.ev("cork", {"out": false, "pos": PC.player.mouth_world()})
		say(PC.ts("msg_corkedBack"), "info")
	return true


# ------------------------------------------------------------------ Rayon de vente (prix affichés) et râtelier de stockage
func _shelf_and_rack() -> void:
	shelf_g = Mk.node(self, Vector3(-4.75, 0, -1.6), "SaleShelf")
	var wood := Mk.mat(0x7a5434, {"rough": 0.8})
	var dark := Mk.mat(0x5a3a24, {"rough": 0.85})
	for z in [-1.05, 1.05]:
		Mk.mi(shelf_g, Mk.box(0.45, 2.0, 0.07), dark, Vector3(0.225, 1.0, z))
	for y in [0.53, 1.03, 1.53]:
		Mk.mi(shelf_g, Mk.box(0.45, 0.04, 2.04), wood, Vector3(0.225, y, 0))
	Mk.mi(shelf_g, Mk.box(0.03, 2.0, 2.1), dark, Vector3(0.015, 1.0, 0))
	stand_g = Mk.node(self, Vector3(2.5, 0, -1.15), "Stand")
	Mk.mi(stand_g, Mk.box(1.4, 0.05, 0.5), Mk.mat(0xc8a070), Vector3(0, 0.9, 0))
	for q in [[-0.65, -0.2], [0.65, -0.2], [-0.65, 0.2], [0.65, 0.2]]:
		Mk.mi(stand_g, Mk.box(0.05, 0.9, 0.05), dark, Vector3(q[0], 0.45, q[1]))
	Mk.mi(stand_g, Mk.box(1.42, 0.02, 0.52), Mk.mat(0x1f6f6a), Vector3(0, 0.93, 0))
	stand_g.visible = false
	var defs := []
	for p in W().SALE_SLOTS:
		defs.append({"p": p, "stand": false})
	for p in W().STAND_SLOTS:
		defs.append({"p": p, "stand": true})
	for i in range(defs.size()):
		_sale_slot(i, defs[i].p, defs[i].stand)
	# râtelier interne (stockage, aucune vente) + étagère supplémentaire de la rénovation
	for i in range(W().RACK_SLOTS.size()):
		_rack_slot("rack" + str(i), W().RACK_SLOTS[i], false)
	rack_upper = Mk.node(self)
	rack_upper.visible = false
	Mk.mi(rack_upper, Mk.box(1.96, 0.04, 0.3), Mk.mat(0xc8a070), Vector3(0, 1.85, -7.57))
	for x in [-0.7, -0.24, 0.24, 0.7]:
		_rack_slot("rackUp" + str(x), Vector3(x, 1.89, -7.57), true)


func _sale_slot(i: int, pos: Vector3, stand: bool) -> void:
	var slot := Slot.new(pos, {"kind": "shelf", "rot_y": PI / 2})
	slot.index = i
	slot.stand = stand
	slot.browse = W().spots.standSpot if stand else W().spots.shelfSpot
	var g := Mk.node(self, pos)
	Mk.proxy(g, Mk.box_shape(0.3, 0.3, 0.42), Vector3(0, 0.15, 0))
	slot.node = g
	var tag_n := Mk.node(self, pos)
	if stand:
		tag_n.position = pos + Vector3(0, 0.02, 0.24)
		tag_n.rotation = Vector3(-0.5, 0, 0)
	else:
		tag_n.position = pos + Vector3(0.24, 0.03, 0)
		tag_n.rotation = Vector3(-0.25, PI / 2, 0)
		tag_n.rotation_order = EULER_ORDER_YXZ
	slot.tag_bg = Mk.mi(tag_n, Mk.quad(0.3, 0.13), Mk.mat(0xf6ecd2, {"rough": 1.0}), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	slot.tag = Mk.label3d(tag_n, "", Vector3(0, 0, 0.004), 24, Color(0.23, 0.16, 0.13), false)
	slot.tag.outline_size = 0
	slot.tag.pixel_size = 0.0016
	slot.tag_bg.visible = false
	slot.tag.visible = false
	slot.enabled_fn = func(): return not stand or PC.G.upgrades.get("renovation", false)
	slot.label_fn = func(held):
		if not (held and held.type == "bottle"):
			return ""
		if slot.item:
			return PC.ts("lbl_occupied")
		if held.data.get("potion") == null:
			return PC.ts("lbl_shelfEmptyBottle")
		if held.data.potion.quality == "ruined":
			return PC.ts("lbl_shelfRuined")
		if PC.price_of(held.data.potion) <= 0:
			return PC.ts("lbl_shelfNotForSale")
		if not held.data.get("corked", false):
			return PC.ts("lbl_shelfCork")
		return PC.ts("lbl_shelfPut", {"p": PC.price_of(held.data.potion)})
	slot.click_fn = func(held):
		if not (held and held.type == "bottle"):
			return
		if slot.item:
			say(PC.ts("lbl_occupied"), "warn")
			return
		if held.data.get("potion") == null:
			say(PC.ts("lbl_shelfEmptyBottle"), "warn")
			return
		if held.data.potion.quality == "ruined":
			say(PC.ts("msg_shelfRuined"), "warn")
			return
		if PC.price_of(held.data.potion) <= 0:
			say(PC.ts("lbl_shelfNotForSale"), "warn")
			return
		if not held.data.get("corked", false):
			say(PC.ts("lbl_shelfCork"), "warn")
			return
		slot.put(held)
		held.for_sale = true
		draw_tag(slot)
		PC.ev("shelf:put", {"it": held, "slot": slot})
	slot.take_label_fn = func(it): return PC.ts("lbl_reserved") if it.reserved else PC.ts("lbl_take", {"n": name_of(it)})
	slot.take_fn = func(it):
		if it.reserved:
			say(PC.ts("lbl_reserved"), "warn")
			return
		it.for_sale = false
		PC.player.take(it)
		draw_tag(slot)
		PC.ev("shelf:take", {"it": it})
	slot.on_release = func(): draw_tag(slot)
	var lab := func(held):
		if held:
			return slot.label_fn.call(held)
		return slot.take_label_fn.call(slot.item) if slot.item else PC.ts("lbl_saleSlot")
	var clk := func(held):
		if held:
			slot.click_fn.call(held)
		elif slot.item:
			slot.take_fn.call(slot.item)
	inter("sale" + str(i), g, 1.9, lab, clk, {"enabled_fn": slot.enabled_fn})
	shelf_slots.append(slot)


func draw_tag(slot: Slot) -> void:
	var it = slot.item
	slot.tag.visible = it != null
	slot.tag_bg.visible = it != null
	if it == null or it.data.get("potion") == null:
		return
	var p: Dictionary = it.data.potion
	var nm := PC.ts("rec_" + str(p.recipe))
	if nm.length() > 20:
		nm = nm.substr(0, 19) + "…"
	slot.tag.text = nm + "\n" + str(PC.price_of(p)) + " " + PC.ts("coin_short") + (" ★" if p.quality == "perfect" else "")


func shelf_available() -> Array:
	var out := []
	for s in shelf_slots:
		if s.enabled() and s.item and not s.item.reserved and s.item.for_sale:
			out.append(s)
	return out


func _rack_slot(id: String, pos: Vector3, extra: bool) -> void:
	var slot := Slot.new(pos, {"kind": "rack"})
	slot.extra = extra
	var g := Mk.node(self, pos)
	Mk.proxy(g, Mk.box_shape(0.4, 0.38, 0.3), Vector3(0, 0.15, 0))
	slot.node = g
	slot.label_fn = func(held): return (PC.ts("lbl_occupied") if slot.item else PC.ts("lbl_rackPut")) if held and held.type == "bottle" else ""
	slot.click_fn = func(held):
		if held and held.type == "bottle":
			if slot.item:
				say(PC.ts("lbl_occupied"), "warn")
				return
			slot.put(held)
	slot.take_label_fn = func(it): return PC.ts("lbl_take", {"n": name_of(it)})
	slot.take_fn = func(it): PC.player.take(it)
	var lab := func(held):
		if held:
			return slot.label_fn.call(held)
		return slot.take_label_fn.call(slot.item) if slot.item else PC.ts("lbl_rack")
	var clk := func(held):
		if held:
			slot.click_fn.call(held)
		elif slot.item:
			slot.take_fn.call(slot.item)
	var en := func(): return true
	if extra:
		en = func(): return PC.G.upgrades.get("renovation", false)
	slot.enabled_fn = en
	inter(id, g, 2.1 if extra else 1.9, lab, clk, {"enabled_fn": en})
	rack_slots.append(slot)


## Test (lancement avec -- --potions) : une potion parfaite de chaque recette, débouchée, rangée sur l'étagère
## à potions (ou posée au sol devant le joueur si l'étagère est pleine), pour essayer tous les effets.
func give_test_potions() -> int:
	var n := 0
	for rid in Data.RECIPES.keys():
		var r: Dictionary = Data.RECIPES[rid]
		var pot := {"id": PC.uid("pot"), "recipe": rid, "quality": "perfect", "color": r.color, "inclusion": r.inclusion}
		var it := create("bottle", {"shape": "round", "corked": false, "potion": pot, "level": 1.0})
		var where := "étagère"
		if rack_store(it):
			# placement immédiat (l'animation de rangement dépend de l'horloge du jeu, qui peut être en pause au départ)
			var s = it.container
			it.obj.global_position = s.pos + Vector3(0, s.opts.get("dy", 0.0), 0)
		else:
			var f := Vector3(-sin(PC.player.yaw), 0, -cos(PC.player.yaw))
			var side := Vector3(-f.z, 0, f.x)
			place_world(it, PC.player.pos + f * 0.7 + side * (n % 4 - 1.5) * 0.18 + Vector3(0, 0.03, 0))
			where = "sol"
		print("[v6] potion de test %s -> %s %s" % [rid, where, str(it.obj.global_position.snapped(Vector3.ONE * 0.01))])
		n += 1
	return n


func rack_store(it: Item) -> bool:
	for s in rack_slots:
		if s.item == null and s.enabled():
			s.put(it)
			return true
	return false


# ------------------------------------------------------------------ Outils et leurs emplacements
func tool_place(it: Item) -> bool:
	if not homes.has(it.type):
		return false
	var h: Dictionary = homes[it.type]
	if it.holder == "player" and PC.player:
		PC.player.release(it)
	it.holder = ""
	if it.container:
		it.container.release(it)
	reparent_world(it.obj)
	PC.move_to(it.obj, h.pos, 0.35, null, 0.08)
	it.obj.rotation = Vector3(0, h.get("rot", 0.0), PI / 2 if h.get("lay", false) else 0.0)
	if h.get("lean", false):
		it.obj.rotation = Vector3(0.08, 0, -0.08)
	it.at_home = true
	return true


func tools_create() -> void:
	for t in ["knife", "pestle", "spoon", "jug"]:
		if tools.has(t) and tools[t] and not tools[t].dead:
			remove(tools[t])
		var it := create(t, {"doses": 3} if t == "jug" else {}, homes[t].pos)
		tools[t] = it
		tool_place(it)
		it.obj.global_position = homes[t].pos
	refresh_water(tools.jug)


## « Rangement » : outils à leur place, bouteilles posées au râtelier
func tidy(silent := false) -> int:
	var n := 0
	for t in ["knife", "pestle", "spoon", "jug"]:
		var it = tools.get(t)
		if it == null or it.dead or it.holder in ["player", "clone", "spell"]:
			continue
		if it.obj.global_position.distance_to(homes[t].pos) > 0.05:
			tool_place(it)
			n += 1
	for it in all.duplicate():
		if it.type == "bottle" and it.holder == "" and it.container == null:
			if rack_store(it):
				n += 1
	if not silent:
		say(PC.ts("msg_tidy" if n > 0 else "msg_tidyNothing", {"n": n}), "info")
	return n


func _tool_homes() -> void:
	for t in ["knife", "pestle", "spoon"]:
		var g := Mk.node(self, homes[t].pos)
		Mk.proxy(g, Mk.box_shape(0.22, 0.25, 0.22), Vector3(0, 0.05, 0))
		var en := func(): return PC.player != null and PC.player.held != null and PC.player.held.type == t
		var lab := func(held): return PC.ts("lbl_toolHome") if held and held.type == t else ""
		var clk := func(held):
			if held and held.type == t:
				tool_place(held)
				PC.ev("place", {"it": held, "where": "tool", "pos": homes[t].pos})
		inter("home_" + t, g, 1.8, lab, clk, {"enabled_fn": en})


# ------------------------------------------------------------------ Surfaces où poser n'importe quel objet (et sol)
func _surface(id: String, x0: float, x1: float, y: float, z0: float, z1: float, kind: String) -> void:
	var g := Mk.node(self, Vector3((x0 + x1) / 2.0, y, (z0 + z1) / 2.0))
	Mk.proxy(g, Mk.box_shape(x1 - x0, 0.02, z1 - z0))
	var lab := func(held): return PC.ts("lbl_dropFloor" if kind == "floor" else "lbl_putHere") if held and held.type != "can" else ""
	var clk := func(held, hit: Dictionary):
		if held == null:
			return
		var p: Vector3 = hit.get("position", Vector3((x0 + x1) / 2.0, y, (z0 + z1) / 2.0))
		p.y = y + 0.01
		place_world(held, p, randf() * 6.0)
		PC.ev("place", {"it": held, "where": kind, "pos": p})
	inter(id, g, 2.0, lab, clk, {"surface": true})


func _surfaces() -> void:
	_surface("benchTop", -3.95, -1.55, W().BENCH_TOP, -6.25, -5.35, "bench")
	_surface("counterTop", -4.0, 1.3, W().COUNTER_TOP, -3.35, -2.75, "counter")
	_surface("shopFloor", -4.7, 4.7, 0.03, -7.7, -0.3, "floor")


# ------------------------------------------------------------------ Volets, portes, grimoire, registre, plaque
func _shop_fixtures() -> void:
	var FW: Array = W().FWIN
	for i in range(2):
		var w: Array = FW[i]
		var g := Mk.node(self)
		var panels := []
		for s in [-1, 1]:
			var hinge := Mk.node(g, Vector3(w[0] if s < 0 else w[1], 1.0, -0.3))
			Mk.mi(hinge, Mk.box(0.7, 1.3, 0.04), Mk.mat(0x5a3a24, {"rough": 0.85}), Vector3(-s * 0.35, 0.65, 0))
			for y in [0.3, 1.0]:
				Mk.mi(hinge, Mk.box(0.66, 0.06, 0.05), Mk.mat(0x4a2e1c), Vector3(-s * 0.35, y, -0.01))
			panels.append(hinge)
		Mk.proxy(g, Mk.box_shape(1.5, 1.4, 0.3), Vector3((w[0] + w[1]) / 2.0, 1.65, -0.35))
		var sh := {"g": g, "panels": panels, "open": false, "i": i, "x": (w[0] + w[1]) / 2.0}
		shutters.append(sh)
		var lab := func(_h): return PC.ts("lbl_shutterClose") if sh.open else PC.ts("lbl_shutter")
		var clk := func(_h):
			if sh.open:
				close_shutter(sh)
			else:
				open_shutter(sh)
		inter("shutter" + str(i), g, 2.6, lab, clk)
	front = _door(0.0, -0.12, 1.3, 1.0, "frontDoor")
	back = _door(2.2, -7.88, 1.2, -1.0, "backDoor")
	var door_anim := func(dt: float, _t: float) -> void: _doors_update(dt)
	W().anim.append(door_anim)
	# Grimoire
	var book := Mk.node(self, W().LECTERN)
	book.rotation_order = EULER_ORDER_YXZ
	book.rotation = Vector3(-0.35, PI * 0.15 + PI, 0)
	Mk.mi(book, Mk.box(0.34, 0.05, 0.42), Mk.mat(0x6a2a3a, {"rough": 0.7}), Vector3(0, 0.025, 0))
	Mk.mi(book, Mk.box(0.32, 0.045, 0.4), Mk.mat(0xf2e6c8), Vector3(0.008, 0.028, 0))
	Mk.mi(book, Mk.cyl(0.03, 0.03, 0.42, 10), Mk.mat(0x5a1a2a), Vector3(-0.17, 0.028, 0), Vector3(PI / 2, 0, 0))
	for b in [[-0.05, 0xd84a4a], [0.05, 0x4a8ad8], [0.12, 0xe8c040]]:
		Mk.mi(book, Mk.box(0.018, 0.004, 0.12), Mk.mat(b[1]), Vector3(b[0], 0.052, 0.24))
	Mk.mi(book, Mk.torus(0.05, 0.006, 16, 6), Mk.mat(0xe8c060, {"metal": 0.8}), Vector3(0.02, 0.052, 0))
	Mk.proxy(book, Mk.box_shape(0.45, 0.2, 0.5))
	inter("grimoire", book, 2.2, func(_h): return PC.ts("lbl_grimoire"), func(_h): PC.ev("openBook", {}))
	# Registre (améliorations, commande de caisse, bilan)
	var CT: float = W().COUNTER_TOP
	Mk.mi(self, Mk.box(0.26, 0.04, 0.2), Mk.mat(0x3a5a3a), Vector3(0.7, CT + 0.02, -3.05))
	Mk.mi(self, Mk.box(0.24, 0.005, 0.18), Mk.mat(0xf2e6c8), Vector3(0.7, CT + 0.043, -3.05))
	var lg := Mk.node(self, Vector3(0.7, CT + 0.02, -3.05))
	Mk.proxy(lg, Mk.box_shape(0.34, 0.12, 0.3))
	inter("ledger", lg, 2.0, func(_h): return PC.ts("lbl_ledger"), func(_h): PC.ev("openLedger", {}))
	# Plaque du propriétaire (au-dessus de la porte, côté intérieur)
	plaque = Mk.node(self, Vector3(0, 2.75, -0.27))
	plaque.rotation.y = PI
	Mk.mi(plaque, Mk.box(0.7, 0.24, 0.02), Mk.mat(0xd7a64a, {"metal": 0.7, "rough": 0.3}))
	plaque_label = Mk.label3d(plaque, "", Vector3(0, 0, 0.012), 22, Color(0.23, 0.14, 0.06), false)
	plaque_label.outline_size = 0
	plaque_label.pixel_size = 0.0017
	plaque.visible = false


func open_shutter(sh: Dictionary, instant := false) -> void:
	if sh.open:
		return
	sh.open = true
	if instant:
		for k in range(2):
			sh.panels[k].rotation.y = (-1.0 if k else 1.0) * 1.9
	else:
		var step := func(k: float) -> void:
			for j in range(2):
				sh.panels[j].rotation.y = (-1.0 if j else 1.0) * 1.9 * PC.ease_io(k)
		PC.tween(0.9, step, null, "game")
		PC.ev("shutter", {"pos": Vector3(sh.x, 1.6, -0.3), "open": true})
	PC.ev("shutters:changed", {"open": shutters_open()})


func close_shutter(sh: Dictionary) -> void:
	if not sh.open:
		return
	sh.open = false
	var step := func(k: float) -> void:
		for j in range(2):
			sh.panels[j].rotation.y = (-1.0 if j else 1.0) * 1.9 * (1.0 - PC.ease_io(k))
	PC.tween(0.7, step, null, "game")
	PC.ev("shutter", {"pos": Vector3(sh.x, 1.6, -0.3), "open": false})
	PC.ev("shutters:changed", {"open": shutters_open()})


func close_shutters_instant() -> void:
	for sh in shutters:
		sh.open = false
		for p in sh.panels:
			p.rotation.y = 0.0
	PC.ev("shutters:changed", {"open": 0})


func shutters_open() -> int:
	var n := 0
	for s in shutters:
		if s.open:
			n += 1
	return n


func _door(x: float, z: float, w: float, dir: float, id: String) -> Dictionary:
	var hinge := Mk.node(self, Vector3(x - w / 2.0, 0, z))
	Mk.mi(hinge, Mk.box(w, 2.25, 0.07), Mk.mat(0x6a4428, {"rough": 0.8}), Vector3(w / 2.0, 1.125, 0))
	Mk.mi(hinge, Mk.sph(0.035, 8, 6), Mk.mat(0xd7a64a, {"metal": 0.8}), Vector3(w - 0.12, 1.05, dir * 0.06))
	Mk.mi(hinge, Mk.sph(0.035, 8, 6), Mk.mat(0xd7a64a, {"metal": 0.8}), Vector3(w - 0.12, 1.05, -dir * 0.06))
	Mk.proxy(hinge, Mk.box_shape(w, 2.25, 0.25), Vector3(w / 2.0, 1.125, 0))
	var d := {"hinge": hinge, "open": 0.0, "target": 0.0, "x": x, "z": z, "dir": dir, "id": id, "manual": false}
	doors.append(d)
	var lab := func(_h): return PC.ts("lbl_doorClose") if d.target > 0.5 else PC.ts("lbl_doorOpen")
	var clk := func(_h):
		d.manual = true
		d.target = 0.0 if d.target > 0.5 else 1.0
		PC.ev("door", {"pos": Vector3(x, 1.2, z), "open": d.target > 0.5, "id": id})
	inter(id, hinge, 2.8, lab, clk)
	return d


func _doors_update(dt: float) -> void:
	for d in doors:
		var near := false
		if PC.player and Vector2(PC.player.pos.x - d.x, PC.player.pos.z - d.z).length() < 1.6:
			near = true
		if PC.npcs:
			for n in PC.npcs.list:
				if n.alive and Vector2(n.pos.x - d.x, n.pos.z - d.z).length() < 1.8:
					near = true
		var want: float = d.target if d.manual else (1.0 if near else 0.0)
		if not d.manual and want != d.target:
			d.target = want
			PC.ev("door", {"pos": Vector3(d.x, 1.2, d.z), "open": want > 0.5, "auto": true, "id": d.id})
		if d.manual and near and d.target < 0.5:
			d.target = 1.0
			d.manual = false
		d.open += (d.target - d.open) * minf(1.0, dt * 4.0)
		d.hinge.rotation.y = d.dir * d.open * 1.6


func door_openness() -> float:
	return front.open


# ------------------------------------------------------------------ Liquide du chaudron, bulles, morceaux, vapeur (à chaque image)
func update(dt: float, t: float) -> void:
	_fx_update(dt)
	var C: Craft = PC.craft
	var want := C.liquid_color()
	liq_col = liq_col.lerp(want, minf(1.0, dt * 3.0))
	liq_mat.set_shader_parameter("color", liq_col)
	liquid.visible = C.doses > 0 or C.ruined != null
	liq_ang += dt * (0.6 if C.heat else 0.12)
	liq_mat.set_shader_parameter("ang", liq_ang)
	# flamme : scintillement doux (pas de valeur aléatoire à chaque image) + allumage/extinction progressifs
	var hw: float = (1.6 + 0.15 * sin(t * 7.0) + 0.1 * sin(t * 11.3)) if C.heat else 0.0
	W().hearth_light.light_energy += (hw - W().hearth_light.light_energy) * minf(1.0, dt * 3.0)
	if C.heat:
		for i in range(flame_ms.size()):
			flame_ms[i].scale = Vector3(1, 0.8 + sin(t * 14.0 + i * 2) * 0.2 + randf() * 0.1, 1)
	if liquid.visible:
		bub_acc += dt * (3.0 + (14.0 if C.heat else 0.0))
		while bub_acc > 1.0:
			bub_acc -= 1.0
			var a := randf() * TAU
			var r := randf() * 0.33
			fx_spawn(Vector3(CP.x + cos(a) * r, LIQ_Y, CP.z + sin(a) * r), Vector3(0, 0.12 + randf() * 0.12, 0), 0.9, 0.012 + randf() * 0.014, liq_col.lerp(Color.WHITE, 0.35), 0.0)
			if randf() < 0.3:
				PC.ev("bubble", {"heat": C.heat})
		if C.heat and randf() < dt * 6.0:
			fx_spawn(Vector3(CP.x + (randf() - 0.5) * 0.4, LIQ_Y + 0.1, CP.z + (randf() - 0.5) * 0.4), Vector3(0, 0.35, 0), 1.6, 0.03, 0xe8e0f0, -0.05)
	var i := piece_float.size() - 1
	while i >= 0:
		var p: Dictionary = piece_float[i]
		p.t += dt
		p.ang += dt * 0.8
		var g: Node3D = p.g
		g.global_position = Vector3(CP.x + cos(p.ang) * 0.18, LIQ_Y + sin(p.t * 3.0) * 0.008 - maxf(0.0, p.t - p.life + 1.0) * 0.04, CP.z + sin(p.ang) * 0.18)
		g.scale = Vector3.ONE * maxf(0.05, 1.0 - maxf(0.0, p.t - (p.life - 1.0)))
		if p.t > p.life:
			g.queue_free()
			piece_float.remove_at(i)
		i -= 1
