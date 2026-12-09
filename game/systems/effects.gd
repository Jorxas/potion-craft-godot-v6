extends Node3D
## Usages visibles des potions et espace de test (port de effects.js) : marionnette d'essai (lumière, givre,
## soin d'un bras fêlé, transformation temporaire, vitalité, feu follet), brasero (feu contrôlé), levier de
## réinitialisation, boire la potion de clonage. Tester une potion ne compte jamais comme une livraison.

const NOT_FOR_TEST := ["clonage"]

var man: Chara
var man_mat: StandardMaterial3D
var crack: Node3D
var frost_g: Node3D
var halo: Sprite3D
var aura: Sprite3D
var toad: Node3D
var wisps: Node3D
var br_fl: Node3D
var reset_lever: Node3D
var state := {}


func say(t: String, k := "info") -> void:
	PC.toast(t, k)


static func radial_tex(inner: Color, mid: Color) -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
			var c := inner.lerp(mid, clampf(d / 0.4, 0, 1)) if d < 0.4 else mid.lerp(Color(1, 1, 1, 0), clampf((d - 0.4) / 0.6, 0, 1))
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func build() -> void:
	var W = PC.world
	man = Chara.new({"role": "villager", "color": 0xc8a070, "pants": 0xb08a5a, "skin": 0xd8b080, "bald": true, "seed": 0})
	man_mat = Mk.umat(0xc8a070, {"rough": 0.75})
	man_mat.emission_enabled = true
	man_mat.emission = PC.col(0xc8ff5a)
	man_mat.emission_energy_multiplier = 0.0
	_set_mat(man, man_mat)
	add_child(man)
	man.position = W.MANNEQUIN + Vector3(0, 0.12, 0)
	man.rotation.y = -PI * 0.75
	Mk.mi(man, Mk.cyl(0.03, 0.03, 0.5, 8), Mk.mat(0x6a4a2a), Vector3(0, 0.25, 0))
	# fissure du bras (cible abîmée : se répare avec une potion de soin ou de vitalité)
	crack = Mk.node(man.arm_l.el)
	for i in range(3):
		Mk.mi(crack, Mk.box(0.1, 0.008, 0.006), Mk.mat(0x2a1a10), Vector3(0, -0.1 - i * 0.04, 0.05), Vector3(0, 0, 0.4 * (1 if i % 2 else -1)), Vector3.ONE, false)
	# cristaux de givre
	frost_g = Mk.node(man)
	for i in range(16):
		Mk.mi(frost_g, Mk.octa(0.05), Mk.mat(0xcff4ff, {"emissive": 0x5ab8e8, "emi": 0.5, "alpha": 0.85, "rough": 0.1}), Vector3((randf() - 0.5) * 0.4, 0.3 + randf() * 1.3, (randf() - 0.5) * 0.3), Vector3(randf(), randf(), randf()), Vector3(0.6, 1.6, 0.6), false)
	frost_g.visible = false
	# halo de lumière et aura dorée (sprites additifs, aucune lumière supplémentaire)
	halo = _sprite(radial_tex(Color(1, 1, 0.86, 1), Color(0.9, 1, 0.6, 0.5)), Vector3(0, 1.0, 0), 0.03)
	aura = _sprite(radial_tex(Color(1, 0.95, 0.7, 1), Color(1, 0.6, 0.25, 0.45)), Vector3(0, 1.0, 0), 0.032)
	# forme transformée : crapaud de bois
	toad = Mk.node(man, Vector3(0, 0.2, 0))
	var tm := Mk.mat(0x6aa85a, {"emissive": 0x1a3a1a})
	Mk.mi(toad, Mk.sph(0.32, 16, 10), tm, Vector3(0, 0.25, 0), Vector3.ZERO, Vector3(1.2, 0.75, 1))
	for x in [-0.13, 0.13]:
		Mk.mi(toad, Mk.sph(0.08, 10, 8), tm, Vector3(x, 0.5, 0.18))
		Mk.mi(toad, Mk.sph(0.04, 8, 6), Mk.mat(0x1a1a1a), Vector3(x, 0.52, 0.25))
	for q in [[-0.3, 0.1], [0.3, 0.1], [-0.25, -0.2], [0.25, -0.2]]:
		Mk.mi(toad, Mk.sph(0.1, 8, 6), tm, Vector3(q[0], 0.06, q[1]), Vector3.ZERO, Vector3(1, 0.4, 1.3))
	toad.visible = false
	# feux follets (petites lueurs en orbite)
	wisps = Mk.node(man, Vector3(0, 1.1, 0))
	for i in range(5):
		Mk.mi(wisps, Mk.sph(0.045, 10, 8), Mk.mat(0x7affd8, {"emissive": 0x7affd8, "emi": 2.5, "unshaded": true}), Vector3(cos(i * 1.256) * 0.5, sin(i * 2.0) * 0.2, sin(i * 1.256) * 0.5), Vector3.ZERO, Vector3.ONE, false)
	wisps.visible = false
	var hit := Mk.node(self, Vector3(W.MANNEQUIN.x, 1.0, W.MANNEQUIN.z))
	Mk.proxy(hit, Mk.cyl_shape(0.45, 2.0))
	var mlab := func(held): return PC.ts("lbl_testOn", {"n": PC.potion_name(held.data.potion)}) if held and held.type == "bottle" and held.data.get("potion") != null else PC.ts("lbl_mannequin")
	var mclk := func(held):
		if held and held.type == "bottle" and held.data.get("potion") != null:
			say(PC.ts("msg_holdToPour"), "info")
		else:
			say(PC.ts("msg_mannequinInfo"), "info")
	var mhold := func(held, dt: float, ctx: Dictionary) -> void:
		if held == null or held.type != "bottle" or held.data.get("potion") == null:
			return
		if held.data.potion.recipe in NOT_FOR_TEST:
			if ctx.get("first", false):
				say(PC.ts("msg_cloneDrink"), "warn")
			return
		PC.items.pour_tick(held, dt, "mannequin", ctx)
	PC.items.inter("mannequin", hit, 2.2, mlab, mclk, {"hold_fn": mhold})
	# brasero
	var brz := Mk.node(self, W.BRAZIER)
	br_fl = Mk.node(brz, Vector3(0, 1.05, 0))
	for i in range(5):
		Mk.mi(br_fl, Mk.cone(0.07, 0.3, 8), Mk.mat(0xffb454 if i % 2 else 0xff5a2a, {"unshaded": true, "alpha": 0.9}), Vector3(cos(i * 1.26) * 0.08, 0.12, sin(i * 1.26) * 0.08), Vector3.ZERO, Vector3.ONE, false)
	br_fl.visible = false
	Mk.proxy(brz, Mk.cyl_shape(0.35, 1.3), Vector3(0, 0.7, 0))
	var blab := func(held): return PC.ts("lbl_pourOnBrazier") if held and held.type == "bottle" and held.data.get("potion") != null else PC.ts("lbl_brazier")
	var bhold := func(held, dt: float, ctx: Dictionary) -> void:
		if held and held.type == "bottle" and held.data.get("potion") != null:
			if held.data.potion.recipe in NOT_FOR_TEST:
				if ctx.get("first", false):
					say(PC.ts("msg_cloneDrink"), "warn")
				return
			PC.items.pour_tick(held, dt, "brazier", ctx)
	PC.items.inter("brazier", brz, 2.2, blab, func(_h): say(PC.ts("msg_brazierInfo"), "info"), {"hold_fn": bhold})
	# levier de réinitialisation
	reset_lever = Mk.node(self, Vector3(3.0, 0, -7.45))
	Mk.mi(reset_lever, Mk.box(0.1, 0.9, 0.1), Mk.mat(0x5a4a6a), Vector3(0, 0.45, 0))
	Mk.mi(reset_lever, Mk.cyl(0.012, 0.012, 0.25, 6), Mk.mat(0x9a9ab8, {"metal": 0.7}), Vector3(0, 1.0, 0))
	Mk.mi(reset_lever, Mk.sph(0.035, 8, 6), Mk.mat(0x46e0bf, {"emissive": 0x1a6a5a}), Vector3(0, 1.13, 0))
	Mk.proxy(reset_lever, Mk.box_shape(0.3, 1.2, 0.3), Vector3(0, 0.6, 0))
	var rclk := func(_h):
		reset_mannequin()
		PC.ev("lever", {"pos": reset_lever.position})
		say(PC.ts("msg_mannequinReset"), "info")
	PC.items.inter("resetLever", reset_lever, 2.0, func(_h): return PC.ts("lbl_resetMannequin"), rclk)
	PC.on("potionPoured", _on_poured)
	reset_mannequin(true)


func _sprite(tex: Texture2D, pos: Vector3, px: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = px
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.position = pos
	s.modulate = Color(1, 1, 1, 0)
	s.shaded = false
	s.transparent = true
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	s.scale = Vector3(1.0, 1.35, 1.0)
	man.add_child(s)
	return s


func _set_mat(n: Node, m: Material) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			c.material_override = m
		_set_mat(c, m)


func reset_mannequin(_silent := false) -> void:
	state = {"glow": 0.0, "glow_t": 0.0, "frost_t": 0.0, "trans_t": 0.0, "healed": false, "fire_t": 0.0, "vital_t": 0.0, "wisp_t": 0.0}
	crack.visible = true
	frost_g.visible = false
	toad.visible = false
	man.hips.visible = true
	halo.modulate.a = 0.0
	aura.modulate.a = 0.0
	wisps.visible = false
	br_fl.visible = false
	man_mat.emission_energy_multiplier = 0.0


func _on_poured(e: Dictionary) -> void:
	var p: Dictionary = e.potion
	var q := 1.4 if p.quality == "perfect" else 1.0
	if e.target != "mannequin" and e.target != "brazier":
		return
	PC.ev("potionEffect", {"recipe": p.recipe, "target": e.target, "quality": p.quality})
	var W = PC.world
	if p.quality == "ruined":
		PC.items.fx_burst(W.MANNEQUIN + Vector3(0, 1, 0), 0x5e4a2c, 14, 0.5, 0.8, 1.0)
		say(PC.ts("fx_ruined"), "warn")
		return
	if e.target == "brazier":
		if p.recipe == "feu":
			state.fire_t = 20.0 * q
			br_fl.visible = true
			say(PC.ts("fx_fire"), "good")
			PC.items.fx_burst(W.BRAZIER + Vector3(0, 1.1, 0), 0xffb454, 24, 1.0, 0.8, -0.5)
		else:
			say(PC.ts("fx_brazierNothing"), "info")
		return
	var pos: Vector3 = W.MANNEQUIN + Vector3(0, 1.1, 0)
	match p.recipe:
		"lumiere":
			state.glow_t = 15.0 * q
			state.glow = q
			PC.items.fx_sparkle(pos, 0xf0ffb0, 30)
			say(PC.ts("fx_light"), "good")
		"givre":
			state.frost_t = 15.0 * q
			frost_g.visible = true
			PC.items.fx_burst(pos, 0xdff6ff, 26, 0.9, 0.9, 1.0)
			say(PC.ts("fx_frost"), "good")
		"soin":
			state.healed = true
			crack.visible = false
			PC.items.fx_sparkle(pos, 0xff8fa0, 24)
			say(PC.ts("fx_heal"), "good")
		"feu":
			state.fire_t = 6.0
			br_fl.visible = true
			say(PC.ts("fx_fireMannequin"), "info")
		"transfo":
			state.trans_t = 12.0 * q
			toad.visible = true
			man.hips.visible = false
			PC.items.fx_burst(pos, 0xff9bf0, 30, 1.0, 0.8, 0.5)
			say(PC.ts("fx_transfo"), "good")
		"vitalite":
			state.healed = true
			crack.visible = false
			state.vital_t = 15.0 * q
			PC.items.fx_sparkle(pos, 0xffd27a, 40)
			say(PC.ts("fx_vitalite"), "good")
		"feufollet":
			state.wisp_t = 15.0 * q
			wisps.visible = true
			PC.items.fx_sparkle(pos, 0x7affd8, 30)
			say(PC.ts("fx_feufollet"), "good")
		_:
			say(PC.ts("fx_none"), "info")


func update(dt: float, time: float) -> void:
	var W = PC.world
	if state.glow_t > 0:
		state.glow_t -= dt
		halo.modulate.a = minf(1.0, state.glow_t) * 0.85 * state.glow
		man_mat.emission_energy_multiplier = minf(1.0, state.glow_t) * 0.6
		if state.glow_t <= 0:
			halo.modulate.a = 0.0
			man_mat.emission_energy_multiplier = 0.0
	if state.vital_t > 0:
		state.vital_t -= dt
		aura.modulate.a = minf(1.0, state.vital_t) * (0.6 + sin(time * 3.0) * 0.15)
		aura.rotation.z = time * 0.3
		if randf() < dt * 6.0:
			PC.items.fx_spawn(W.MANNEQUIN + Vector3((randf() - 0.5) * 0.5, 0.3, (randf() - 0.5) * 0.5), Vector3(0, 0.6, 0), 1.2, 0.012, 0xffd27a, -0.1)
		if state.vital_t <= 0:
			aura.modulate.a = 0.0
	if state.wisp_t > 0:
		state.wisp_t -= dt
		wisps.rotation.y = time * 1.6
		wisps.position.y = 1.1 + sin(time * 2.0) * 0.12
		if state.wisp_t <= 0:
			wisps.visible = false
			PC.items.fx_sparkle(W.MANNEQUIN + Vector3(0, 1.1, 0), 0x7affd8, 16)
	if state.frost_t > 0:
		state.frost_t -= dt
		if state.frost_t <= 0:
			frost_g.visible = false
	if state.trans_t > 0:
		state.trans_t -= dt
		toad.position.y = 0.2 + absf(sin(time * 3.0)) * 0.06
		if state.trans_t <= 0:
			toad.visible = false
			man.hips.visible = true
			PC.items.fx_burst(W.MANNEQUIN + Vector3(0, 1, 0), 0xff9bf0, 20, 0.8, 0.7, 0.5)
			say(PC.ts("fx_transfoEnd"), "info")
	if state.fire_t > 0:
		state.fire_t -= dt
		var i := 0
		for f in br_fl.get_children():
			f.scale = Vector3(1, 0.8 + sin(time * 13.0 + i) * 0.25, 1)
			i += 1
		if randf() < dt * 10.0:
			PC.items.fx_spawn(W.BRAZIER + Vector3((randf() - 0.5) * 0.15, 1.2, (randf() - 0.5) * 0.15), Vector3(0, 0.6, 0), 0.6, 0.012, 0xffb454, -0.3)
		if state.fire_t <= 0:
			br_fl.visible = false
	var slow := 0.15 if state.frost_t > 0 else 1.0
	man.set_anim("idle")
	man.update(dt * slow)


## F : boire (seule la potion de clonage se boit) ; sur une bouteille ordinaire : déboucher / reboucher
func use_held() -> void:
	var it = PC.player.held
	if it == null:
		say(PC.ts("msg_nothingHeld"), "info")
		return
	if it.type == "bottle" and it.data.get("potion") != null:
		var r = it.data.potion.recipe
		if it.data.get("corked", false):
			say(PC.ts("msg_corked"), "warn")
			return
		if r == "clonage":
			if PC.clone.active:
				say(PC.ts("cl_already"), "warn")
				return
			var pot: Dictionary = it.data.potion
			it.data.potion = null
			it.data.level = 0.0
			PC.items.refresh_bottle(it)
			PC.ev("drink", {"recipe": r})
			PC.clone.summon(pot)
			return
		say(PC.ts("msg_noDrink"), "info")
		return
	say(PC.ts("msg_nothingToUse"), "info")
