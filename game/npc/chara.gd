class_name Chara
extends Node3D
## Humanoïde procédural (port de characters.js) : silhouettes et équipements par rôle, animations simples
## mais lisibles (attente, marche, parole, commande, achat, attaque, remuer, levier, salut, colère…),
## bulle d'état au-dessus de la tête. Aucun modèle importé.

const SKINS := [0xf1c7a4, 0xd9a47c, 0xb57a52, 0x8a5a3a, 0xf6d6bc]
const HAIRS := [0x2a1a10, 0x5a3a1a, 0x8a6a3a, 0xc89a50, 0x1a1a1a, 0x9a3a1a]

var def := {}
var role := "villager"
var hips: Node3D
var torso: Node3D
var neck: Node3D
var head: Node3D
var arm_l := {}
var arm_r := {}
var leg_l := {}
var leg_r := {}
var anim := "idle"
var anim_t := 0.0
var t := 0.0
var phase := 0.0
var look := 0.0
var speed_mul := 1.0
var skirted := ""
var extras := {}
var step_sign := 0.0
var on_step: Callable
var bubble: Label3D
var bubble_bg: Sprite3D
var bubble_sym := ""
var shadows := true

static var _mats := {}


static func m(color: int, o := {}) -> StandardMaterial3D:
	var k := str(color) + JSON.stringify(o)
	if not _mats.has(k):
		var mm := StandardMaterial3D.new()
		mm.albedo_color = PC.col(color)
		mm.roughness = o.get("rough", 0.8)
		mm.metallic = o.get("metal", 0.0)
		if o.has("emissive"):
			mm.emission_enabled = true
			mm.emission = PC.col(o.emissive)
			mm.emission_energy_multiplier = o.get("emi", 1.0)
		if o.get("double", false):
			mm.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[k] = mm
	return _mats[k]


func _msh(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	return Mk.mi(parent, mesh, mat, pos, rot, scl, shadows)


func _cap(parent: Node3D, r: float, length: float, mat: Material) -> MeshInstance3D:
	return _msh(parent, Mk.cap(r, length + 2.0 * r), mat, Vector3(0, -length / 2.0 - r * 0.6, 0))


func _skirt(parent: Node3D, top_r: float, bot_r: float, h: float, mat: Material) -> MeshInstance3D:
	return _msh(parent, Mk.cyl(top_r, bot_r, h, 18, false), mat, Vector3(0, 0.1 - h / 2.0, 0))


func _init(d := {}) -> void:
	def = d
	role = d.get("role", "villager")
	shadows = d.get("shadows", true)
	var sc: float = d.get("scale", 1.0)
	scale = Vector3.ONE * sc
	var seed_i: int = d.get("seed", 0)
	var skin := m(d.get("skin", SKINS[seed_i % SKINS.size()]))
	var hair := m(d.get("hair", HAIRS[(seed_i + 1) % HAIRS.size()]))
	var main := m(d.get("color", 0x6a5a4a))
	var dark := m(0x3a2a1e)
	var boots := m(0x3a2618)
	var metal := m(0x9a9ca4, {"metal": 0.7, "rough": 0.35})
	hips = Mk.node(self, Vector3(0, 0.92, 0))
	torso = Mk.node(hips)
	_msh(torso, Mk.cap(0.17, 0.66), main, Vector3(0, 0.3, 0), Vector3.ZERO, Vector3(1.08, 1, 0.72))
	_msh(torso, Mk.cyl(0.175, 0.175, 0.06, 12), dark, Vector3(0, 0.06, 0), Vector3.ZERO, Vector3(1, 1, 0.75))
	neck = Mk.node(torso, Vector3(0, 0.56, 0))
	head = Mk.node(neck)
	_msh(head, Mk.sph(0.115, 16, 10), skin, Vector3(0, 0.12, 0), Vector3.ZERO, Vector3(0.95, 1.08, 1))
	var eye := m(0x1a1a22)
	for x in [-0.04, 0.04]:
		_msh(head, Mk.sph(0.014, 8, 6), eye, Vector3(x, 0.135, 0.1))
	_msh(head, Mk.cone(0.018, 0.04, 6), skin, Vector3(0, 0.11, 0.115), Vector3(PI / 2, 0, 0))
	if not d.get("helmet", false) and not d.get("bald", false):
		_msh(head, Mk.sph(0.122, 14, 6, true), hair, Vector3(0, 0.13, -0.01), Vector3.ZERO, Vector3(1, 0.75, 1))
		if d.get("long", false):
			_msh(head, Mk.cap(0.1, 0.38), hair, Vector3(0, 0.0, -0.06), Vector3.ZERO, Vector3(1.1, 1, 0.6))
		if d.get("bun", false):
			_msh(head, Mk.sph(0.06, 10, 8), hair, Vector3(0, 0.21, -0.09))
	if d.get("beard", false):
		_msh(head, Mk.sph(0.08, 10, 8), hair, Vector3(0, 0.05, 0.07), Vector3.ZERO, Vector3(1, 1.1, 0.7))
	var sleeve := m(d.sleeve) if d.has("sleeve") else main
	var pants := m(d.get("pants", 0x4a3a2e))
	arm_l = _arm(-1, sleeve, skin)
	arm_r = _arm(1, sleeve, skin)
	leg_l = _leg(-1, pants, boots)
	leg_r = _leg(1, pants, boots)
	match role:
		"warrior":
			_msh(torso, Mk.cap(0.18, 0.66), metal, Vector3(0, 0.29, 0), Vector3.ZERO, Vector3(1.1, 1, 0.76))
			_msh(torso, Mk.box(0.26, 0.5, 0.02), main, Vector3(0, 0.2, 0.135))
			for s in [-1, 1]:
				_msh(torso, Mk.sph(0.09, 10, 5, true), metal, Vector3(s * 0.22, 0.5, 0))
			var sword := Mk.node(torso, Vector3(0.12, 0.45, -0.14))
			_msh(sword, Mk.box(0.05, 0.75, 0.015), metal, Vector3(0, 0.42, 0))
			_msh(sword, Mk.box(0.2, 0.03, 0.04), m(0x8a6a2a), Vector3(0, 0.05, 0))
			_msh(sword, Mk.cyl(0.02, 0.02, 0.14, 6), dark, Vector3(0, -0.03, 0))
			sword.rotation.z = 0.5
			extras.sword = sword
			var shield := _msh(torso, Mk.cyl(0.24, 0.24, 0.04, 16), m(0x6a2a1a), Vector3(0, 0.3, -0.16), Vector3(PI / 2, 0, 0))
			_msh(shield, Mk.cyl(0.06, 0.06, 0.05, 10), metal)
			if d.get("helmet", false):
				_msh(head, Mk.sph(0.13, 14, 6, true), metal, Vector3(0, 0.13, 0))
				_msh(head, Mk.box(0.02, 0.1, 0.03), metal, Vector3(0, 0.1, 0.12))
		"ranger":
			var capem := m(d.get("cape", 0x2f5a3a), {"double": true})
			extras.cape = _msh(torso, Mk.cyl(0.0, 0.3, 0.95, 12, false), capem, Vector3(0, 0.12, -0.04), Vector3.ZERO, Vector3(1, 1, 0.6))
			_msh(head, Mk.sph(0.14, 12, 6, true), capem, Vector3(0, 0.1, -0.03), Vector3(-0.3, 0, 0))
			_msh(torso, Mk.box(0.26, 0.3, 0.14), m(0x7a5a3a), Vector3(0, 0.3, -0.2))
			_msh(torso, Mk.torus(0.38, 0.012, 20, 6), m(0x6a4a2a), Vector3(0.05, 0.3, -0.25), Vector3(PI / 2, 0, 1.6), Vector3(1, 1, 0.5))
			_msh(torso, Mk.cyl(0.05, 0.05, 0.4, 8), m(0x5a3a1a), Vector3(-0.12, 0.4, -0.22), Vector3(0, 0, -0.4))
		"mage":
			extras.skirt = _skirt(hips, 0.2, 0.36, 0.98, m(d.get("color", 0x3a4a9a), {"double": true}))
			skirted = "long"
			var hat := Mk.node(head)
			_msh(hat, Mk.cyl(0.24, 0.24, 0.02, 18), main, Vector3(0, 0.2, 0))
			_msh(hat, Mk.cone(0.13, 0.36, 14), main, Vector3(0, 0.38, -0.02), Vector3(-0.18, 0, 0))
			var staff := Mk.node(arm_r.hand)
			_msh(staff, Mk.cyl(0.018, 0.022, 1.6, 8), m(0x5a3a1a), Vector3(0, 0.2, 0))
			_msh(staff, Mk.octa(0.06), m(0x8fd8ff, {"emissive": 0x2a6a9a}), Vector3(0, 1.04, 0))
			extras.staff = staff
			_msh(torso, Mk.box(0.14, 0.18, 0.05), m(0x7a2a3a), Vector3(-0.19, 0.0, 0.06))
		"merchant", "villager":
			if d.has("apron"):
				_msh(torso, Mk.box(0.3, 0.55, 0.02), m(d.apron), Vector3(0, 0.12, 0.13))
			if d.has("hat"):
				_msh(head, Mk.cyl(0.15, 0.17, 0.07, 14), m(d.hat), Vector3(0, 0.23, 0))
				_msh(head, Mk.cyl(0.22, 0.22, 0.015, 16), m(d.hat), Vector3(0, 0.2, 0))
			if d.has("skirt"):
				extras.skirt = _skirt(hips, 0.2, 0.33, 0.68, m(d.skirt, {"double": true}))
				skirted = "short"
			if d.has("pack"):
				_msh(torso, Mk.box(0.36, 0.5, 0.24), m(d.pack), Vector3(0, 0.3, -0.24))
				_msh(torso, Mk.cyl(0.08, 0.08, 0.42, 8), m(0x8a6a4a), Vector3(0, 0.6, -0.24), Vector3(0, 0, PI / 2))
		"guildrep":
			extras.skirt = _skirt(hips, 0.2, 0.32, 0.78, m(d.get("color", 0x5a3a6a), {"double": true}))
			skirted = "short"
			_msh(head, Mk.cyl(0.13, 0.15, 0.16, 14), dark, Vector3(0, 0.26, 0))
			_msh(head, Mk.cyl(0.2, 0.2, 0.015, 16), dark, Vector3(0, 0.19, 0))
			_msh(torso, Mk.box(0.06, 0.2, 0.02), m(0xe8c040, {"metal": 0.6}), Vector3(0.08, 0.38, 0.14))
		"player":
			extras.skirt = _skirt(hips, 0.2, 0.32, 0.8, m(0x1f6f6a, {"double": true}))
			skirted = "short"
			_msh(torso, Mk.box(0.04, 0.5, 0.02), m(0xe8c060, {"metal": 0.5}), Vector3(0, 0.25, 0.13))
			_msh(hips, Mk.box(0.2, 0.18, 0.08), m(0x7a5232), Vector3(0.2, -0.02, 0.05))
			var gog := Mk.node(head, Vector3(0, 0.22, 0.07))
			gog.rotation.x = -0.5
			for x in [-0.045, 0.045]:
				_msh(gog, Mk.torus(0.03, 0.008, 12, 6), m(0xc8a050, {"metal": 0.6}), Vector3(x, 0, 0), Vector3(PI / 2, 0, 0))
	if d.has("ghost"):
		_ghostify(self)
	# bulle d'état
	bubble_bg = Sprite3D.new()
	bubble_bg.texture = _bubble_tex()
	bubble_bg.pixel_size = 0.0033
	bubble_bg.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble_bg.position.y = 2.15
	bubble_bg.visible = false
	bubble_bg.no_depth_test = false
	add_child(bubble_bg)
	bubble = Mk.label3d(self, "", Vector3(0, 2.17, 0), 64, Color.WHITE)
	bubble.pixel_size = 0.0033
	bubble.outline_size = 0
	bubble.visible = false
	bubble.render_priority = 1


static var _btex: ImageTexture
static func _bubble_tex() -> ImageTexture:
	if _btex:
		return _btex
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in range(128):
		for x in range(128):
			var dc := Vector2(x - 64, y - 58).length()
			var tri := y > 90 and y < 122 and absf(x - 64) < (122 - y) * 0.4
			if dc < 44 or tri:
				img.set_pixel(x, y, Color(1, 0.98, 0.94, 0.95))
	_btex = ImageTexture.create_from_image(img)
	return _btex


func _ghostify(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			var src: StandardMaterial3D = c.material_override
			var g := src.duplicate() as StandardMaterial3D
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.albedo_color.a = 0.82
			g.emission_enabled = true
			g.emission = PC.col(0x3a6aff)
			g.emission_energy_multiplier = 0.45
			c.material_override = g
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ghostify(c)


func _arm(side: int, sleeve: Material, skin: Material) -> Dictionary:
	var sh := Mk.node(torso, Vector3(side * 0.215, 0.48, 0))
	_cap(sh, 0.055, 0.2, sleeve)
	var el := Mk.node(sh, Vector3(0, -0.29, 0))
	_cap(el, 0.047, 0.19, sleeve)
	var hand := Mk.node(el, Vector3(0, -0.29, 0))
	_msh(hand, Mk.sph(0.05, 10, 8), skin)
	return {"sh": sh, "el": el, "hand": hand}


func _leg(side: int, pants: Material, boots: Material) -> Dictionary:
	var hp := Mk.node(hips, Vector3(side * 0.09, 0, 0))
	_cap(hp, 0.075, 0.33, pants)
	var kn := Mk.node(hp, Vector3(0, -0.46, 0))
	_cap(kn, 0.062, 0.32, pants)
	_msh(kn, Mk.box(0.1, 0.08, 0.22), boots, Vector3(0, -0.43, 0.04))
	_msh(kn, Mk.cyl(0.07, 0.075, 0.16, 10), boots, Vector3(0, -0.33, 0))
	return {"hp": hp, "kn": kn}


func set_bubble(sym: String, color := Color(0.75, 0.22, 0.17)) -> void:
	var key := sym + color.to_html()
	if bubble_sym == key:
		return
	bubble_sym = key
	if sym == "":
		bubble.visible = false
		bubble_bg.visible = false
		return
	bubble.text = sym
	bubble.modulate = color
	bubble.visible = true
	bubble_bg.visible = true


func set_anim(a: String) -> void:
	if anim != a:
		anim = a
		anim_t = 0.0


func _z(o: Node3D, axis: int, v: float, k: float) -> void:
	o.rotation[axis] += (v - o.rotation[axis]) * k


func update(dt: float) -> void:
	t += dt
	anim_t += dt
	var a := anim
	var k := minf(1.0, dt * 10.0)
	var hips_y := 0.92
	var lean := 0.0
	var head_yaw := look
	var head_pitch := 0.0
	var lhx := 0.0
	var rhx := 0.0
	var lkx := 0.0
	var rkx := 0.0
	var lsx := 0.05
	var rsx := 0.05
	var lsz := 0.08
	var rsz := -0.08
	var lex := -0.15
	var rex := -0.15
	# Godot : rotation x positive = vers l'arrière pour les membres pendants ; on garde les signes de three.js (même repère)
	match a:
		"walk", "run":
			phase += dt * (11.0 if a == "run" else 7.5) * speed_mul
			var s := sin(phase)
			var s2 := sin(phase + PI)
			var sw := 0.24 if skirted == "long" else (0.34 if skirted != "" else 0.55)
			var kw := 0.35 if skirted == "long" else (0.55 if skirted != "" else 0.9)
			lhx = s * sw
			rhx = s2 * sw
			lkx = maxf(0.0, -cos(phase)) * kw
			rkx = maxf(0.0, -cos(phase + PI)) * kw
			lsx = -s * 0.45
			rsx = -s2 * 0.45
			lex = -0.35
			rex = -0.35
			hips_y = 0.92 + absf(cos(phase)) * 0.035
			var stp := signf(s)
			if stp != step_sign:
				step_sign = stp
				if on_step.is_valid():
					on_step.call()
		"talk":
			rsx = -0.5 - sin(t * 3.1) * 0.25
			rsz = -0.25
			rex = -0.9 - sin(t * 4.2) * 0.3
			lsx = -0.2 + sin(t * 2.3) * 0.12
			lex = -0.5
			head_pitch = sin(t * 2.6) * 0.06
		"order":
			rsx = -1.1 + sin(t * 2.0) * 0.08
			rex = -0.4
			lsx = -0.3
			lex = -0.6
			head_pitch = -0.05
		"point":
			rsx = -1.45
			rsz = -0.1
			rex = -0.05
		"reach", "buy":
			var p := minf(1.0, anim_t / 0.5)
			rsx = -1.2 * sin(p * PI) - 0.2
			rex = -0.6
			lean = 0.12 * sin(p * PI)
		"observe":
			rsx = -1.6
			rsz = -0.5
			rex = -2.2
			head_pitch = 0.18 + sin(t * 0.7) * 0.05
			head_yaw += sin(t * 0.5) * 0.35
		"attack":
			var p := fmod(anim_t * 1.6, 1.0)
			rsx = -2.6 * (p / 0.4) if p < 0.4 else -2.6 + (p - 0.4) / 0.6 * 3.2
			rex = -0.3
			lean = 0.25 if p > 0.4 and p < 0.7 else 0.05
			lsx = -0.5
			lex = -1.2
		"stir":
			var p := t * 5.0
			rsx = -0.9 + sin(p) * 0.25
			rsz = -0.35 + cos(p) * 0.25
			rex = -0.9
			lean = 0.15
			lsx = -0.2
		"lever":
			var p := minf(1.0, anim_t / 0.6)
			rsx = -1.3 + sin(p * PI) * 0.6
			rex = -0.2
			lean = 0.15 * sin(p * PI)
		"wave":
			rsx = -2.8
			rsz = -0.2 + sin(t * 8.0) * 0.35
			rex = -0.3
		"cheer":
			rsx = -2.9
			lsx = -2.9
			rsz = -0.3
			lsz = 0.3
			hips_y = 0.92 + absf(sin(t * 6.0)) * 0.05
		"sad":
			head_pitch = 0.35
			lsx = 0.1
			rsx = 0.1
			lean = 0.08
		"angry":
			rsx = -1.0 + sin(t * 9.0) * 0.4
			rex = -1.4
			lsx = -0.4
			lex = -1.6
			head_pitch = -0.05
		"give":
			var p := minf(1.0, anim_t / 0.7)
			rsx = -1.25 * sin(minf(1.0, p * 1.4) * PI / 2.0)
			rex = -0.25
			lean = 0.08
		"plant", "tend":
			hips_y = 0.6
			lhx = -1.3
			rhx = -1.0
			lkx = 2.0
			rkx = 1.6
			lean = 0.5
			rsx = -1.2 + sin(t * 2.2) * 0.25
			lsx = -1.2 + sin(t * 2.2 + 1.0) * 0.25
			rex = -0.5
			lex = -0.5
			head_pitch = 0.35
		_:
			var br := sin(t * 1.6)
			lsx = 0.05 + br * 0.02
			rsx = 0.05 - br * 0.02
			hips_y = 0.92 + br * 0.004
			head_yaw += sin(t * 0.3) * 0.15
	# repère : en three.js comme en Godot, une rotation x négative lève le bras vers l'avant (+z local)
	hips.position.y += (hips_y - hips.position.y) * k
	_z(torso, 0, lean, k)
	_z(head, 1, head_yaw, k)
	_z(head, 0, head_pitch, k)
	_z(leg_l.hp, 0, lhx, k)
	_z(leg_r.hp, 0, rhx, k)
	_z(leg_l.kn, 0, lkx, k)
	_z(leg_r.kn, 0, rkx, k)
	_z(arm_l.sh, 0, lsx, k)
	_z(arm_r.sh, 0, rsx, k)
	_z(arm_l.sh, 2, lsz, k)
	_z(arm_r.sh, 2, rsz, k)
	_z(arm_l.el, 0, lex, k)
	_z(arm_r.el, 0, rex, k)
	if extras.has("cape"):
		extras.cape.rotation.x = 0.1 + (0.18 if a == "walk" else sin(t * 1.3) * 0.03)
	if extras.has("skirt"):
		var sk: Node3D = extras.skirt
		var walking := a == "walk" or a == "run"
		sk.rotation.x += (((leg_l.hp.rotation.x + leg_r.hp.rotation.x) * 0.25 + 0.04 if walking else 0.0) - sk.rotation.x) * k
		var fl := 1.08 if walking else 1.0
		sk.scale.x += (fl - sk.scale.x) * k
		sk.scale.z += (fl - sk.scale.z) * k
