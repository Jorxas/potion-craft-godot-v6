extends Node3D
## Jardin derrière la boutique (port de garden.js, sans histoire) : six parcelles ; planter (choix de graine),
## arroser (arrosoir rempli au puits), croissance visible par étapes (rythme accéléré affiché), récolter
## (quantités exactes, une graine rendue : le jardin reste une source gratuite), greffoir : fusion de deux
## composants → graine hybride (combinaisons explicites, réponse claire sinon).

var plots: Array = []
var can: Item
var CAN_HOME: Vector3
var core: MeshInstance3D
var core_mat: StandardMaterial3D
var cup_vis: Array = []


func say(t: String, k := "info") -> void:
	PC.toast(t, k)


func st(i: int) -> Dictionary:
	return PC.G.garden[i]


# ------------------------------------------------------------------ Modèles de plantes par espèce et étape
func _leaf(parent: Node3D, c: int, s: float, pos: Vector3, rz: float, ry: float) -> void:
	Mk.mi(parent, Mk.sph(0.06 * s, 10, 6), Mk.mat(c, {"double": true, "emissive": c, "emi": 0.06}), pos, Vector3(0, ry, rz), Vector3(1, 0.18, 0.5))


func plant_model(sp: String, stage: int) -> Node3D:
	var g := Node3D.new()
	var d: Dictionary = Data.SPECIES[sp]
	var stem := Mk.mat(0x4f8a3a)
	if stage == 0:
		for i in range(6):
			Mk.mi(g, Mk.sph(0.012, 6, 4), Mk.mat(0x3a2414), Vector3((i % 3 - 1) * 0.25, 0.17, 0.2 if i > 2 else -0.2), Vector3.ZERO, Vector3.ONE, false)
		return g
	var ground := sp in ["champignon", "mousse", "lichen"]
	var n := 3 if stage == 1 else (5 if stage == 2 else 7)
	var h := 0.12 if stage == 1 else (0.3 if stage == 2 else 0.5)
	if ground:
		# champignons, mousse et lichen poussent au ras du sol, en touffes qui s'étendent
		var cnt := 2 + stage * 3
		for k in range(cnt):
			var a := k * 2.4
			var r := 0.08 + (k % 4) * 0.1
			var p := Vector3(cos(a) * r, 0.17, sin(a) * r * 0.8)
			var sz := 0.5 + stage * 0.25
			if sp == "champignon":
				Mk.mi(g, Mk.cyl(0.012 * sz, 0.016 * sz, 0.06 * sz, 8), Mk.mat(0xf4efe6), p + Vector3(0, 0.03 * sz, 0), Vector3.ZERO, Vector3.ONE, false)
				Mk.mi(g, Mk.sph(0.04 * sz, 12, 6, true), Mk.mat(d.color, {"emissive": 0x401020, "emi": 0.5}), p + Vector3(0, 0.055 * sz, 0))
			elif sp == "mousse":
				Mk.mi(g, Mk.sph(0.05 * sz, 8, 6), Mk.mat(d.color, {"rough": 1.0}), p, Vector3.ZERO, Vector3(1, 0.55, 1))
			else:
				Mk.mi(g, Mk.cyl(0.035 * sz, 0.04 * sz, 0.012, 9), Mk.mat(d.color, {"rough": 1.0, "emissive": 0x2a3a10}), p + Vector3(0, 0.01 + (k % 3) * 0.008, 0), Vector3(0.2, a, 0), Vector3.ONE, false)
		return g
	var lc := 0xc8a040 if sp == "ardente" else (0x7ab860 if sp == "racine" else 0x5fbf6a)
	for k in range(n):
		var a := float(k) / n * TAU
		var r := 0.08 if stage == 1 else 0.22
		var x := cos(a) * r * 0.6
		var z := sin(a) * r * 0.6
		Mk.mi(g, Mk.cyl(0.008, 0.012, h, 5), stem, Vector3(x, 0.17 + h / 2.0, z), Vector3(sin(a) * 0.25, 0, -cos(a) * 0.25))
		_leaf(g, lc, 0.7 if stage == 1 else 1.2, Vector3(x * 1.4, 0.17 + h, z * 1.4), cos(a) * 0.6, a)
		if stage >= 2:
			_leaf(g, lc, 1.0, Vector3(x * 1.1, 0.17 + h * 0.6, z * 1.1), cos(a) * 0.9, a + 0.5)
	if stage == 3:
		match sp:
			"menthe", "ardente":
				for k in range(6):
					_leaf(g, d.color, 1.1, Vector3(cos(k) * 0.15, 0.45 + (k % 3) * 0.05, sin(k) * 0.15), 0.3, k)
			"racine":
				Mk.mi(g, Mk.sph(0.07, 12, 8), Mk.mat(0xe8d6a8), Vector3(0, 0.2, 0), Vector3.ZERO, Vector3(1, 0.8, 1))
			"piment":
				for k in range(5):
					Mk.mi(g, Mk.cap(0.018, 0.086), Mk.mat(0xff5a2a, {"emissive": 0x4a1200}), Vector3(cos(k * 1.3) * 0.16, 0.38 + (k % 2) * 0.08, sin(k * 1.3) * 0.16), Vector3(0, 0, 0.4))
			"baie":
				for k in range(9):
					Mk.mi(g, Mk.sph(0.022, 8, 6), Mk.mat(d.color, {"rough": 0.3, "emissive": 0x3a1a6a}), Vector3(cos(k * 0.9) * 0.18, 0.4 + (k % 3) * 0.06, sin(k * 0.9) * 0.18))
	return g


# ------------------------------------------------------------------ Construction
func build() -> void:
	var W = PC.world
	var soil_mat := Mk.proc(6, 0x6a4a34, 1.0, 1.0)
	for i in range(W.PLOTS.size()):
		var p: Vector3 = W.PLOTS[i]
		var soil := Mk.mi(self, Mk.box(1.72, 0.02, 1.52), soil_mat, Vector3(p.x, 0.16, p.z), Vector3.ZERO, Vector3.ONE, false)
		var wet := Mk.mi(self, Mk.box(1.7, 0.004, 1.5), Mk.mat(0x2a2a3a, {"alpha": 0.35}), Vector3(p.x, 0.172, p.z), Vector3.ZERO, Vector3.ONE, false)
		wet.visible = false
		var holder := Mk.node(self, p)
		var hit := Mk.node(self, Vector3(p.x, 0.3, p.z))
		Mk.proxy(hit, Mk.box_shape(1.9, 0.6, 1.7))
		var plot := {"i": i, "p": p, "soil": soil, "wet": wet, "holder": holder, "built": ""}
		plots.append(plot)
		PC.items.inter("plot" + str(i), hit, 2.3, func(held): return _plot_label(plot, held), func(held): _plot_click(plot, held))
	# puits et arrosoir
	var wg := Mk.node(self, W.WELL)
	Mk.mi(wg, Mk.cyl(0.6, 0.6, 0.01, 18), Mk.mat(0x3a6a9a, {"emissive": 0x0a2a4a}), Vector3(0, 0.7, 0), Vector3.ZERO, Vector3.ONE, false)
	Mk.proxy(wg, Mk.cyl_shape(0.9, 1.4), Vector3(0, 0.7, 0))
	CAN_HOME = Vector3(W.WELL.x - 0.95, 0.02, W.WELL.z + 0.35)
	PC.items.homes.can = {"pos": CAN_HOME, "rot": 0.0}
	var wlab := func(held):
		if held and held.type == "can":
			return PC.ts("lbl_fillCan")
		if held and held.type == "jug":
			return PC.ts("lbl_fillJug")
		return PC.ts("lbl_well")
	var wclk := func(held):
		if held and held.type == "can":
			held.data.water = 1
			PC.items.refresh_water(held)
			PC.ev("fill", {"what": "can", "pos": W.WELL})
			say(PC.ts("msg_canFilled"), "good")
			return
		if held and held.type == "jug":
			held.data.doses = 3
			PC.items.refresh_water(held)
			PC.ev("fill", {"what": "jug", "pos": W.WELL})
			say(PC.ts("msg_jugFilled"), "good")
			return
		say(PC.ts("msg_needCanOrJug"), "info")
	PC.items.inter("well", wg, 2.0, wlab, wclk)
	can = PC.items.create("can", {"water": 0}, CAN_HOME)
	# greffoir
	var gr := Mk.node(self, W.GRAFTER)
	var cup_m := Mk.mat(0xc8c0d8, {"metal": 0.4, "rough": 0.4, "double": true})
	for x in [-0.22, 0.22]:
		Mk.mi(gr, Mk.cyl(0.1, 0.06, 0.08, 14, false), cup_m, Vector3(x, 0.95, 0))
	Mk.mi(gr, Mk.torus(0.26, 0.025, 24, 8), Mk.mat(0x9a8ab8, {"metal": 0.5}), Vector3(0, 0.95, 0), Vector3(0, 0, 0), Vector3(1, 1, 1))
	core_mat = Mk.umat(0xb8f0ff, {"emissive": 0x3ab8d8, "emi": 0.4})
	core = Mk.mi(gr, Mk.octa(0.06), core_mat, Vector3(0, 1.25, 0))
	Mk.proxy(gr, Mk.cyl_shape(0.6, 1.5), Vector3(0, 0.75, 0))
	for i in range(2):
		cup_vis.append(Mk.node(gr, Vector3(-0.22 if i == 0 else 0.22, 0.97, 0)))
	var spin := func(_dt: float, t: float) -> void:
		core.rotation.y = t * 0.8
		core.position.y = 1.25 + sin(t * 1.6) * 0.03
	W.anim.append(spin)
	PC.items.inter("grafter", gr, 2.0, func(_h): return PC.ts("lbl_grafter"), func(_h): _grafter_click())


func reset_can() -> void:
	if can == null or can.dead:
		can = PC.items.create("can", {"water": 0}, CAN_HOME)
	can.holder = ""
	if PC.player.held == can:
		PC.player.release(can)
	PC.items.place_world(can, CAN_HOME, 0.0)
	can.data.water = 0
	PC.items.refresh_water(can)


# ------------------------------------------------------------------ Parcelles
func _sp_name(sp: String) -> String:
	return PC.ts("species_" + sp)


func _plot_label(plot: Dictionary, held) -> String:
	var s := st(plot.i)
	if s.species == null:
		return PC.ts("lbl_plotEmpty")
	var nm := _sp_name(s.species)
	if not s.watered:
		if held and held.type == "can":
			return PC.ts("lbl_water", {"n": nm}) if held.data.get("water", 0) > 0 else PC.ts("lbl_canEmpty")
		return PC.ts("lbl_plotNeedsWater", {"n": nm})
	if s.stage >= 3:
		return PC.ts("lbl_harvest", {"n": nm})
	return PC.ts("lbl_growing", {"n": nm, "k": s.stage, "s": ceili(Data.SPECIES[s.species].stage_time - s.t)})


func seeds_available() -> Array:
	var out := []
	for k in Data.ITEMS:
		if Data.ITEMS[k].has("seed") and PC.G.stock.get(k, 0) > 0:
			out.append(k)
	return out


func _plot_click(plot: Dictionary, held) -> void:
	var s := st(plot.i)
	if s.species == null:
		if held:
			say(PC.ts("msg_handsFullPlant"), "warn")
			return
		var seeds := seeds_available()
		if seeds.is_empty():
			say(PC.ts("msg_noSeed"), "warn")
			return
		var opts := []
		for k in seeds:
			opts.append({"label": PC.item_name(k) + " ×" + str(PC.G.stock[k]), "value": k})
		PC.ui.choose(PC.ts("ch_plant"), opts, func(k): plant(plot.i, k))
		return
	if not s.watered:
		if held == null or held.type != "can":
			say(PC.ts("msg_needCan"), "warn")
			return
		water(plot.i, held)
		return
	if s.stage >= 3:
		harvest(plot.i)
		return
	say(PC.ts("msg_stillGrowing", {"s": ceili(Data.SPECIES[s.species].stage_time - s.t)}), "info")


func water(i: int, held: Item) -> bool:
	var s := st(i)
	if held.data.get("water", 0) <= 0:
		say(PC.ts("lbl_canEmpty"), "warn")
		return false
	held.data.water = maxf(0.0, held.data.water - 0.5)
	PC.items.refresh_water(held)
	s.watered = true
	PC.ev("water", {"pos": plots[i].p})
	for k in range(24):
		PC.items.fx_spawn(PC.player.mouth_world(), Vector3((randf() - 0.5) * 0.4, -0.6, (randf() - 0.5) * 0.4), 0.5, 0.01, 0x8fd0ff, 4.0)
	say(PC.ts("msg_watered", {"s": roundi(Data.SPECIES[s.species].stage_time * (3 - s.stage))}), "good")
	refresh(plots[i])
	PC.ev("garden:changed", {"i": i})
	return true


func plant(i: int, seed_id: String) -> bool:
	var s := st(i)
	if s.species != null:
		return false
	if not PC.game.inv_take(seed_id, 1):
		return false
	s.species = Data.ITEMS[seed_id].seed
	s.stage = 0
	s.t = 0.0
	s.watered = false
	PC.ev("plant", {"pos": plots[i].p, "seed": seed_id, "i": i})
	say(PC.ts("msg_planted", {"n": PC.item_name(seed_id)}), "good")
	refresh(plots[i])
	PC.ev("garden:changed", {"i": i})
	return true


func harvest(i: int) -> bool:
	var s := st(i)
	if s.species == null or s.stage < 3:
		return false
	var sp: Dictionary = Data.SPECIES[s.species]
	var out := []
	for k in sp.yield:
		PC.game.inv_add(k, sp.yield[k], "harvest")
		out.append(PC.item_name(k) + " ×" + str(sp.yield[k]))
	var species: String = s.species
	if sp.get("seed_back", false):
		PC.game.inv_add("graine_" + species, 1, "harvest")
		out.append(PC.item_name("graine_" + species) + " ×1")
	if sp.has("regrow"):
		s.stage = sp.regrow
		s.t = 0.0
	else:
		s.species = null
		s.stage = 0
		s.t = 0.0
		s.watered = false
	PC.items.fx_burst(plots[i].p + Vector3(0, 0.4, 0), sp.color, 18, 0.8, 0.8, 1.5, 0.014)
	PC.ev("harvest", {"pos": plots[i].p, "species": species, "where": "garden"})
	say(PC.ts("msg_harvested", {"n": ", ".join(PackedStringArray(out))}), "good")
	refresh(plots[i])
	PC.ev("garden:changed", {"i": i, "harvested": species})
	return true


func refresh(plot: Dictionary) -> void:
	var s := st(plot.i)
	var key := str(s.species) + str(s.stage)
	plot.wet.visible = s.watered and s.species != null
	if plot.built == key:
		return
	plot.built = key
	for c in plot.holder.get_children():
		c.queue_free()
	if s.species != null:
		plot.holder.add_child(plant_model(s.species, s.stage))


func refresh_all() -> void:
	for p in plots:
		p.built = ""
		refresh(p)


func update(dt: float, _t: float) -> void:
	for i in range(PC.G.garden.size()):
		var s: Dictionary = PC.G.garden[i]
		if s.species == null or not s.watered or s.stage >= 3:
			continue
		s.t += dt
		var need: float = Data.SPECIES[s.species].stage_time
		if s.t >= need:
			s.t = 0.0
			s.stage += 1
			refresh(plots[i])
			PC.ev("grow", {"i": i, "species": s.species, "stage": s.stage, "pos": plots[i].p})
			if s.stage == 3:
				PC.ev("garden:mature", {"i": i, "species": s.species})


# ------------------------------------------------------------------ Greffoir
func fusible() -> Array:
	var out := []
	for k in PC.G.stock:
		if PC.G.stock[k] <= 0:
			continue
		if (Data.ITEMS.has(k) and k != "fiole") or Data.FUSIBLE.has(k):
			out.append(k)
	return out


func _grafter_click() -> void:
	var lst := fusible()
	if lst.size() < 2 and not (lst.size() == 1 and PC.G.stock[lst[0]] >= 2):
		say(PC.ts("msg_needTwo"), "warn")
		return
	var opts := []
	for k in lst:
		opts.append({"label": PC.item_name(k) + " ×" + str(PC.G.stock[k]), "value": k})
	var pick_b := func(a):
		_show_cup(0, a)
		var opts2 := []
		for k in lst:
			if k != a or PC.G.stock[k] >= 2:
				opts2.append({"label": PC.item_name(k) + " ×" + str(PC.G.stock[k]), "value": k})
		var do_fuse := func(b):
			_show_cup(1, b)
			fuse(a, b)
		PC.ui.choose(PC.ts("ch_fuse2", {"a": PC.item_name(a)}), opts2, do_fuse, func(): _clear_cups())
	PC.ui.choose(PC.ts("ch_fuse1"), opts, pick_b, func(): _clear_cups())


func _show_cup(i: int, id: String) -> void:
	for c in cup_vis[i].get_children():
		c.queue_free()
	var m: Node3D
	if Data.ING.has(id):
		m = PC.items.ing_model(id, "whole")
	else:
		m = PC.items.seed_model(id)
		m.scale = Vector3.ONE * 0.6
	cup_vis[i].add_child(m)


func _clear_cups() -> void:
	for cv in cup_vis:
		for c in cv.get_children():
			c.queue_free()


func fuse(a: String, b: String) -> bool:
	var f = null
	for x in Data.FUSIONS:
		if (x.a == a and x.b == b) or (x.a == b and x.b == a):
			f = x
	if f == null:
		PC.ev("fuseFail", {"pos": PC.world.GRAFTER})
		var flash := func(k: float) -> void:
			core_mat.emission = PC.col(0xff4a3a)
			core_mat.emission_energy_multiplier = sin(k * PI) * 2.0
		var back := func():
			core_mat.emission = PC.col(0x3ab8d8)
			core_mat.emission_energy_multiplier = 0.4
			_clear_cups()
		PC.tween(0.8, flash, back, "game")
		say(PC.ts("msg_fuseFail", {"a": PC.item_name(a), "b": PC.item_name(b)}), "warn")
		return false
	PC.game.inv_take(a, 1)
	PC.game.inv_take(b, 1)
	PC.ev("fuse", {"pos": PC.world.GRAFTER, "out": f.out})
	var anim := func(k: float) -> void:
		for i in range(2):
			var c: Node3D = cup_vis[i]
			c.position.x = (0.22 if i else -0.22) * (1.0 - k)
			c.position.y = 0.97 + sin(k * PI) * 0.25
			c.scale = Vector3.ONE * (1.0 - k * 0.7)
		core_mat.emission_energy_multiplier = 0.4 + sin(k * PI) * 2.5
	var done := func():
		_clear_cups()
		for i in range(2):
			cup_vis[i].position = Vector3(0.22 if i else -0.22, 0.97, 0)
			cup_vis[i].scale = Vector3.ONE
		core_mat.emission_energy_multiplier = 0.4
		PC.game.inv_add(f.out, 1, "fusion")
		PC.items.fx_sparkle(PC.world.GRAFTER + Vector3(0, 1.2, 0), 0xffe9a0, 30)
		say(PC.ts("msg_fused", {"n": PC.item_name(f.out)}), "good")
		if not PC.G.journal.has("fusion:" + f.out):
			PC.G.journal.append("fusion:" + f.out)
			PC.G.stats.discoveries += 1
		PC.ev("fused", {"out": f.out})
	PC.tween(1.6, anim, done, "game")
	return true
