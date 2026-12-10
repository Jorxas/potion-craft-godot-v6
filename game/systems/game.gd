extends Node
## État de partie (PC.G), inventaire unique, argent, états de jeu explicites (normal, conversation,
## upgrade, attack, gameover), commandes libres (mode libre, sans histoire), livraisons, plaintes différées
## et avertissements, cinquième mauvaise livraison → représailles et Game Over, paliers d'amélioration,
## points de contrôle et redémarrage. Port de economy.js + story.js (v3) SANS la campagne narrative.

var scene = null
var scene_name := ""
var attack := false
var over := false
var attack_pending := false
var attack_ready := false
var attack_warned := false
var attackers: Array = []
var crowd: Array = []
var damage := false
var checkpoints: Array = []
var free_t := 14.0
var decor: Node3D
var _cp_soon := false

const OSWIN := {"role": "guildrep", "color": 0x5a3a6a, "seed": 4, "beard": true, "name": "Oswin"}


func say(t: String, k := "info") -> void:
	PC.toast(t, k)


# ------------------------------------------------------------------ État initial (mode libre)
func new_state() -> Dictionary:
	var stock := {"fiole": 8}
	for k in Data.ING:
		if k != "eau":
			stock[k] = 0
	for k in Data.ITEMS:
		if k != "fiole":
			stock[k] = 0
	# réserve de départ : de quoi lancer soin et lumière tout de suite
	for k in {"champignon": 2, "racine": 2, "mousse": 2, "menthe": 2, "baie": 1, "cristal": 1}:
		stock[k] = {"champignon": 2, "racine": 2, "mousse": 2, "menthe": 2, "baie": 1, "cristal": 1}[k]
	for s in ["graine_menthe", "graine_racine", "graine_piment", "graine_champignon", "graine_mousse", "graine_baie"]:
		stock[s] = 2
	return {
		"money": Data.ECON.infinite_amount if PC.infinite_money else Data.ECON.start_money, "stock": stock,
		"good": 0, "bad": 0, "tx": {}, "wronged": [], "warnings": [], "journal": [],
		"garden": [
			{"species": "menthe", "stage": 3, "t": 0.0, "watered": true},
			{"species": "racine", "stage": 1, "t": 8.0, "watered": true},
			{"species": "champignon", "stage": 2, "t": 4.0, "watered": true},
			{"species": "mousse", "stage": 1, "t": 0.0, "watered": false},
			{"species": null, "stage": 0, "t": 0.0, "watered": false},
			{"species": null, "stage": 0, "t": 0.0, "watered": false},
		],
		"upgrades": {"renovation": false, "ownership": false, "city": false}, "offers": [],
		"stats": {"served": 0, "sold": 0, "revenue": 0, "spent": 0, "discoveries": 0, "brewed": 0, "merchant": 0, "crates": 0},
		"pending_complaints": [], "complaints_heard": 0,
		"flags": {"shutters": [false, false]},
		"supply": {"crate": null, "emergency_at": -999.0},
		"test": false, "test_log": [], "attack_done": false,
	}


# ------------------------------------------------------------------ Inventaire et argent
func inv_add(id: String, n: int, source := "") -> void:
	PC.G.stock[id] = PC.G.stock.get(id, 0) + n
	PC.ev("inv:changed", {"id": id, "n": n, "source": source})


func inv_take(id: String, n: int) -> bool:
	if PC.G.stock.get(id, 0) < n:
		return false
	PC.G.stock[id] -= n
	PC.ev("inv:changed", {"id": id, "n": -n})
	return true


func inv_has(id: String, n := 1) -> bool:
	return PC.G.stock.get(id, 0) >= n


func add_money(n: int, why := "", tx := "") -> void:
	if PC.infinite_money:
		PC.G.money = maxi(PC.G.money, Data.ECON.infinite_amount)   # la caisse ne baisse jamais (statistiques gardées)
	else:
		PC.G.money += n
	if n > 0:
		PC.G.stats.revenue += n
	else:
		PC.G.stats.spent -= n
	PC.ev("money", {"n": n, "why": why, "tx": tx})


# ------------------------------------------------------------------ États de jeu
func mode() -> String:
	if over:
		return "gameover"
	if attack:
		return "attack"
	if scene != null:
		return str(scene)
	if PC.ui and PC.ui.dialog_active():
		return "conversation"
	return "normal"


func sales_blocked() -> bool:
	return attack or over or attack_pending or PC.G.bad >= Data.ECON.max_complaints


func begin_scene(kind: String, nm := "") -> void:
	scene = kind
	scene_name = nm if nm != "" else kind
	PC.ev("scene", {"kind": kind, "name": scene_name, "on": true})


func end_scene() -> void:
	var k = scene
	scene = null
	scene_name = ""
	PC.ev("scene", {"kind": k, "on": false})


# ------------------------------------------------------------------ Mise en place
func setup() -> void:
	PC.on("orderTalk", _on_order_talk)
	PC.on("orderRemind", _on_order_remind)
	PC.on("delivery", _on_delivery)
	PC.on("shelfSale", func(e): say(PC.ts("msg_shelfSale", {"p": e.price, "n": e.n.name}), "good"))
	PC.on("complaintDue", _on_complaint_due)
	PC.on("shutters:changed", _on_shutters)
	var brewed := func(e):
		if e.potion.quality != "ruined":
			PC.G.stats.brewed += 1
	PC.on("craft:bottled", brewed)
	PC.on("talkPasser", _on_talk_passer)
	# décorations de la rénovation (guirlandes, plantes)
	decor = Mk.node(PC.world, Vector3.ZERO, "RenovationDecor")
	for i in range(12):
		var c: int = [0xffd060, 0xff8a6a, 0x8ad8ff][i % 3]
		Mk.mi(decor, Mk.sph(0.05, 8, 6), Mk.mat(c, {"emissive": [0x8a6010, 0x8a3a2a, 0x2a6a8a][i % 3], "emi": 0.6}), Vector3(-4.4 + i * 0.8, 3.05 - sin(i / 11.0 * PI) * 0.25, -0.35), Vector3.ZERO, Vector3.ONE, false)
	for p in [[-4.3, -0.5], [4.3, -3.2], [-0.9, -2.6]]:
		Mk.mi(decor, Mk.cyl(0.16, 0.12, 0.3, 12), Mk.mat(0xb8643a), Vector3(p[0], 0.15, p[1]))
		Mk.mi(decor, Mk.sph(0.28, 8, 5), Mk.mat(0x5a9a4a), Vector3(p[0], 0.5, p[1]))
	decor.visible = false


func _on_shutters(_e: Dictionary) -> void:
	var arr := []
	for sh in PC.items.shutters:
		arr.append(sh.open)
	PC.G.flags.shutters = arr


func _on_talk_passer(e: Dictionary) -> void:
	var n: NPC = e.n
	var keys := ["bark_n2", "bark_n3", "bark_n5"]
	if PC.G.flags.get("streetWary", false):
		keys = ["bark_w1", "bark_w2", "bark_w3"]
	elif PC.G.upgrades.get("ownership", false):
		keys = ["bark_o1", "bark_o2", "bark_n2"]
	PC.ui.bark(n, PC.ts(PC.pick(keys)))


# ------------------------------------------------------------------ Dialogue de commande (aucune urgence avant acceptation)
func _rname(r) -> String:
	return PC.ts("rec_" + str(r)) if r != null else PC.ts("potion_ruined")


func _on_order_talk(e: Dictionary) -> void:
	var n: NPC = e.n
	var o: Dictionary = n.order
	if sales_blocked():
		PC.ui.dialog({"who": n, "lines": [{"who": n, "text": PC.ts("d_blocked")}]})
		return
	var lines := []
	if PC.G.flags.get("hesitate", false):
		lines.append({"who": n, "text": PC.ts("d_hesitate")})
		PC.G.flags.hesitate = false
	lines.append({"who": n, "text": PC.ts("d_ord_generic_" + str(n.def.get("role", "warrior")), {"r": _rname(o.recipe)})})
	var choices := [{"text": PC.ts("c_accept"), "value": "accept"}, {"text": PC.ts("c_refuse"), "value": "no"}]
	var on_choice := func(v):
		if v == "accept":
			if PC.npcs.accept(n):
				say(PC.ts("msg_orderAccepted", {"r": _rname(o.recipe)}) + " " + PC.ts("msg_patience", {"s": roundi(o.patience / 60.0)}), "info")
		else:
			PC.npcs.decline(n)
	PC.ui.dialog({"who": n, "lines": lines, "choices": choices, "on_choice": on_choice})


func _on_order_remind(e: Dictionary) -> void:
	var n: NPC = e.n
	PC.ui.dialog({"who": n, "lines": [{"who": n, "text": PC.ts("d_remind", {"r": _rname(n.order.recipe)})}]})


func _on_delivery(e: Dictionary) -> void:
	var n: NPC = e.n
	var o: Dictionary = e.order
	if e.good:
		say(PC.ts("msg_paid", {"p": e.pay}), "good")
		var end := func():
			PC.npcs.leave(n)
		PC.ui.dialog({"who": n, "lines": [{"who": n, "text": PC.ts("d_ok_generic")}], "on_end": end})
		checkpoint("delivery")
		check_upgrades()
	else:
		var end2 := func(): PC.npcs.leave(n)
		PC.ui.dialog({"who": n, "lines": [{"who": n, "text": PC.ts("d_bad_unaware")}], "on_end": end2})
		PC.G.journal.append("bad:" + str(o.recipe))
		if PC.G.bad >= Data.ECON.max_complaints:
			prepare_attack()
		else:
			say(PC.ts("msg_badDelivery", {"k": PC.G.bad, "m": Data.ECON.max_complaints}), "bad")
			if PC.G.bad == Data.ECON.max_complaints - 1:
				say(PC.ts("msg_lastWarning"), "bad")
				PC.G.journal.append("lastWarning")


# ------------------------------------------------------------------ Commandes libres
func tick_free(dt: float) -> void:
	if mode() != "normal" or sales_blocked():
		return
	free_t -= dt
	if free_t <= 0 and PC.npcs.active_orders() < 2:
		free_t = PC.rand(Data.ECON.free_order_every[0], Data.ECON.free_order_every[1])
		spawn_free_customer()


func spawn_free_customer(recipe := "") -> NPC:
	var a: Dictionary = PC.pick(Data.ADVENTURERS)
	var r: String = recipe if recipe != "" else PC.pick(a.wants)
	var nm: String = PC.pick(a.names)
	var d := {"role": a.role, "color": a.color, "seed": randi() % 9, "name": nm, "helmet": a.role == "warrior" and randf() < 0.5, "beard": randf() < 0.4, "long": randf() < 0.4}
	var n: NPC = PC.npcs.spawn_customer(d, PC.npcs.make_order(r, Data.ORDER_PAY[r]))
	if n:
		n.name = nm
		if PC.G.flags.get("streetWary", false):
			PC.G.flags.hesitate = true
	return n


# ------------------------------------------------------------------ Plaintes : retours différés et avertissements progressifs
func _on_complaint_due(e: Dictionary) -> void:
	var c: Dictionary = e.c
	var g := PC.G
	var level := mini(4, g.warnings.size() + 1)
	var d: Dictionary = c.get("def", {"role": "villager", "color": 0x8a4a3a, "seed": 3})
	var n: NPC = PC.npcs.spawn(d, PC.world.spots.streetE, "complaint")
	n.name = c.name
	n.char_id = str(c.get("char_id", "x")) + "_cp"
	n.state = "complain"
	PC.npcs.customers.append(n)
	var sp = PC.npcs.claim(n, ["counterA", "counterB", "waitW3"])
	var arrived := func(x: NPC) -> void:
		x.face(PC.npcs.COUNTER_FACE)
		x.c.set_anim("angry")
		x.c.set_bubble("!", Color(0.54, 0.1, 0.1))
		var lines := [{"who": x, "text": PC.ts("cp_line_" + str(level), {"r": _rname(c.wanted), "g": _rname(c.got)})}]
		PC.ev("complaint", {"level": level, "pos": x.pos})
		g.warnings.append({"level": level, "name": c.name, "wanted": c.wanted, "got": c.got, "at": roundi(PC.time)})
		g.complaints_heard += 1
		var end := func():
			PC.npcs.leave(x)
			if level == 2:
				g.flags.streetWary = true
				g.flags.hesitate = true
				say(PC.ts("msg_streetWary"), "bad")
			if level >= 3:
				PC.after(3.0, func(): guild_warning(level), "game")
		PC.ui.dialog({"who": x, "lines": lines, "on_end": end})
	PC.npcs.go_to(n, PC.world.spots[sp if sp != "" else "doorIn"], arrived)


func guild_warning(level: int) -> void:
	var g := PC.G
	var n: NPC = PC.npcs.spawn(OSWIN, PC.world.spots.streetE, "guild")
	n.char_id = "oswin_warn"
	n.name = "Oswin"
	g.flags.tension = maxi(g.flags.get("tension", 0), 2 if level >= 4 else 1)
	PC.ev("tension", {"level": g.flags.tension})
	var arrived := func(x: NPC) -> void:
		x.face(PC.npcs.COUNTER_FACE)
		x.c.set_anim("talk")
		var end := func():
			PC.npcs.leave(x)
			g.journal.append("warn:" + str(level))
		PC.ui.dialog({"who": x, "lines": [{"who": x, "text": PC.ts("d_oswin_warn4" if level >= 4 else "d_oswin_warn3")}], "on_end": end})
	PC.npcs.go_to(n, PC.world.spots.counterB, arrived)


# ------------------------------------------------------------------ Cinquième mauvaise livraison : représailles et Game Over
func prepare_attack() -> void:
	var g := PC.G
	if g.attack_done or attack_pending or attack:
		return
	attack_pending = true
	g.pending_complaints = []
	say(PC.ts("msg_fifth"), "bad")
	PC.ev("tension", {"level": 3})
	PC.after(Data.ECON.complaint_delay * 0.5, func(): attack_ready = true, "game")


func update_attack() -> void:
	if not attack_pending or not attack_ready or attack:
		return
	if scene != null or PC.ui.dialog_active():
		return
	if PC.player.zone != "shop":
		if not attack_warned:
			attack_warned = true
			say(PC.ts("msg_angryVoices"), "bad")
		return
	scene_attack()


func scene_attack() -> void:
	var g := PC.G
	attack_pending = false
	attack_ready = false
	attack = true
	g.attack_done = true
	attack_warned = false
	if PC.clone and PC.clone.active:
		PC.clone.dismiss("attack")
	if PC.spells:
		PC.spells.reset()
	for c in PC.npcs.customers.duplicate():
		if c.reserve:
			c.reserve.reserved = false
		PC.npcs.leave(c)
	PC.ui.dialog_close(true)
	PC.ev("attack", {"phase": "steps"})
	# les clients lésés (mémorisés) se rassemblent dans la rue, devant la vitrine
	var seen := {}
	var list := []
	for w in g.wronged:
		if seen.has(w.name):
			continue
		seen[w.name] = true
		list.append(w)
	while list.size() < 4:
		list.append({"name": PC.ts("angry_villager"), "def": {"role": "villager", "color": 0x6a3a2a, "seed": list.size() + 3}, "wanted": "soin", "got": null})
	var front := [Vector3(-1.8, 0, 2.6), Vector3(-0.6, 0, 3.0), Vector3(0.6, 0, 3.0), Vector3(1.8, 0, 2.6), Vector3(0, 0, 3.6), Vector3(-1.2, 0, 3.8)]
	attackers = []
	for i in range(mini(6, list.size())):
		var w: Dictionary = list[i]
		var d: Dictionary = w.get("def", {"role": "villager", "color": 0x6a3a2a, "seed": i}).duplicate()
		var n: NPC = PC.npcs.spawn(d, Vector3(14 + i * 0.8, 0, 4.5 + (i % 2)), "attacker")
		n.name = w.name
		n.state = "gather"
		n.speed = 2.2
		n.extra.w = w
		var gathered := func(x: NPC) -> void:
			x.face(Vector3(0, 0, -2))
			x.c.set_anim("angry")
		n.walk([front[i]], gathered)
		attackers.append(n)
	PC.player.frozen = true
	PC.player.look_only = true
	PC.after(9.0, _attack_speech, "scene")


func _attack_speech() -> void:
	if not attack or attackers.size() < 2:
		return
	var first: NPC = attackers[0]
	var w: Dictionary = first.extra.w
	PC.ev("attack", {"phase": "speech", "pos": first.pos})
	var lines := [{"who": first, "text": PC.ts("atk_first", {"r": _rname(w.get("wanted", "soin")), "g": _rname(w.get("got"))})}, {"who": attackers[1], "text": PC.ts("atk_second")}]
	PC.ui.dialog({"who": first, "lines": lines, "on_end": _attack_enter})


func _attack_enter() -> void:
	PC.ev("attack", {"phase": "enter"})
	var inside := [Vector3(-3.6, 0, -1.6), Vector3(-1.0, 0, -2.2), Vector3(1.8, 0, -1.4), Vector3(0.4, 0, -1.0), Vector3(-2.4, 0, -1.2), Vector3(3.2, 0, -2.2)]
	for i in range(attackers.size()):
		var n: NPC = attackers[i]
		n.state = "attack"
		var hitpose := func(x: NPC) -> void:
			x.face(PC.player.pos)
			x.c.set_anim("attack")
		PC.npcs.go_to(n, inside[i], hitpose)
	PC.after(4.5, destroy_shop, "scene")
	var st := {"hits": 0}
	var hit := func(self_ref: Callable) -> void:
		if not attack:
			return
		st.hits += 1
		PC.player.hp = maxi(0, 100 - st.hits * 17)
		PC.ev("playerHit", {"hp": PC.player.hp, "pos": PC.player.pos})
		if PC.player.hp <= 0:
			PC.after(1.5, game_over, "scene")
			return
		PC.after(1.3, func(): self_ref.call(self_ref), "scene")
	PC.after(7.0, func(): hit.call(hit), "scene")


func destroy_shop() -> void:
	var sh: Node3D = PC.items.shelf_g
	var topple := func(k: float) -> void:
		sh.rotation.z = -k * 1.35
		sh.position.x = -4.75 + k * 0.5
	PC.tween(1.1, topple, null, "scene")
	PC.ev("break", {"what": "shelf", "pos": Vector3(-4.4, 1.2, -1.6)})
	var bottles := []
	for it in PC.items.all:
		if it.type == "bottle" and it.container and it.container.opts.get("kind", "") in ["shelf", "rack"]:
			bottles.append(it)
	for i in range(mini(8, bottles.size())):
		var it: Item = bottles[i]
		var smash := func():
			if it.dead:
				return
			var p := it.obj.global_position
			PC.items.fx_burst(p, 0xd8e8ff, 10, 1.2, 0.6, 4.0, 0.01)
			if it.data.get("potion") != null:
				PC.items.fx_burst(p, it.data.potion.color, 8, 0.8, 0.5, 4.0, 0.012)
			PC.ev("break", {"what": "bottle", "pos": p})
			PC.items.remove(it)
		PC.after(0.3 + i * 0.25, smash, "scene")
	var station := func():
		var cg: Node3D = PC.items.get_node("Cauldron")
		var tip := func(k: float) -> void:
			cg.rotation.z = k * 1.25
			cg.position.x = PC.world.CAULDRON.x + k * 0.5
			cg.position.y = 0.36 - k * 0.1
		PC.tween(0.9, tip, null, "scene")
		PC.craft.reset("destroyed")
		PC.craft.set_heat(false, "attack")
		PC.ev("stationDestroyed", {})
		PC.ev("break", {"what": "station", "pos": PC.world.CAULDRON + Vector3(0, 0.8, 0)})
		var k := 0
		for t in ["knife", "pestle", "jug"]:
			var tool: Item = PC.items.tools.get(t)
			if tool and tool.holder != "player":
				PC.items.place_world(tool, Vector3(-1.5 + k * 1.2, 0.04, -4.4 + (k % 2) * 0.6), k)
			k += 1
		damage = true
		PC.ev("shopDamage", {"on": true})
	PC.after(1.6, station, "scene")


func repair_shop() -> void:
	var sh: Node3D = PC.items.shelf_g
	sh.rotation = Vector3.ZERO
	sh.position = Vector3(-4.75, 0, -1.6)
	var cg: Node3D = PC.items.get_node("Cauldron")
	cg.rotation = Vector3.ZERO
	cg.position = Vector3(PC.world.CAULDRON.x, 0.36, PC.world.CAULDRON.z)
	damage = false
	PC.ev("shopDamage", {"on": false})


func game_over() -> void:
	attack = false
	over = true
	PC.ev("music", {"motif": "dark"})
	PC.ev("gameOver", {"wronged": PC.G.wronged.duplicate(true), "warnings": PC.G.warnings.duplicate(true), "bad": PC.G.bad})


# ------------------------------------------------------------------ Paliers commerciaux et améliorations
func check_upgrades() -> void:
	var g := PC.G
	for u in Data.UPGRADES:
		if g.good >= u.at and not g.upgrades[u.id] and not g.offers.has(u.id):
			g.offers.append(u.id)
			PC.ev("offer", {"id": u.id})
			offer_visit(u.id)


func offer_visit(id: String) -> void:
	var try_visit := func(self_ref: Callable) -> void:
		if mode() != "normal" or sales_blocked() or PC.G.upgrades[id]:
			if not PC.G.upgrades[id] and not over:
				PC.after(8.0, func(): self_ref.call(self_ref), "game")
			return
		var n: NPC = PC.npcs.spawn(OSWIN, PC.world.spots.streetE, "guild")
		n.char_id = "oswin_offer"
		n.name = "Oswin"
		var arrived := func(x: NPC) -> void:
			x.face(PC.npcs.COUNTER_FACE)
			offer_dialog(id, x, func(): PC.npcs.leave(x))
		PC.npcs.go_to(n, PC.world.spots.counterB, arrived)
	PC.after(3.0, func(): try_visit.call(try_visit), "game")


func upgrade_def(id: String) -> Dictionary:
	for u in Data.UPGRADES:
		if u.id == id:
			return u
	return {}


func offer_dialog(id: String, n, after := Callable()) -> void:
	var u := upgrade_def(id)
	var can: bool = PC.G.money >= u.cost
	var who = n if n != null else "oswin"
	var choices := [
		{"text": PC.ts("c_buy", {"c": u.cost}) if can else PC.ts("c_buyNo", {"c": u.cost, "m": u.cost - PC.G.money}), "value": "buy", "disabled": not can},
		{"text": PC.ts("c_laterLedger"), "value": "later"},
	]
	var on_choice := func(v):
		if v == "buy":
			buy_upgrade(id, n, after)
		else:
			say(PC.ts("msg_offerLater"), "info")
			if after.is_valid():
				after.call()
	PC.ui.dialog({"who": who, "lines": [{"who": who, "text": PC.ts("d_offer_" + id, {"c": u.cost})}], "choices": choices, "on_choice": on_choice})


func buy_upgrade(id: String, n = null, after := Callable()) -> bool:
	var u := upgrade_def(id)
	var g := PC.G
	if g.upgrades[id] or g.money < u.cost:
		return false
	add_money(-u.cost, "upgrade")
	g.upgrades[id] = true
	g.offers.erase(id)
	_scene_upgrade(id, n, after)
	return true


func _scene_upgrade(id: String, n, after: Callable) -> void:
	begin_scene("upgrade", id)
	PC.ev("music", {"motif": "festive"})
	PC.ev("upgradeScene", {"id": id})
	PC.items.fx_sparkle(Vector3(0, 2.2, -3), 0xffe9a0, 60)
	apply_upgrade_visuals()
	var who = n if n != null else "oswin"
	var lines := []
	for k in PC.tl("d_up_" + id, {"n": PC.player_name() if PC.player_name() != "" else PC.ts("plaque_noname")}):
		lines.append({"who": who, "text": k})
	if id == "city":
		_gather_town()
	var end := func():
		end_scene()
		checkpoint("upgrade_" + id)
		if after.is_valid():
			after.call()
	PC.ui.dialog({"who": who, "lines": lines, "on_end": end})


func apply_upgrade_visuals() -> void:
	var g := PC.G
	var reno: bool = g.upgrades.renovation
	PC.items.stand_g.visible = reno
	PC.items.rack_upper.visible = reno
	PC.world.lamp_light.light_color = PC.col(0xffb870 if reno else 0xffc888)
	# (énergie de la lampe gérée en douceur par main._lighting)
	decor.visible = reno
	for b in PC.world.city_banners:
		b.visible = g.upgrades.city
	PC.items.refresh_stock_views()


## Acquisition des établissements : les habitants se rassemblent DANS LA RUE et acclament (décor vu par la porte)
func _gather_town() -> void:
	crowd = []
	for i in range(6):
		var d := {"role": "villager", "color": [0x9a4a3a, 0x4a6a9a, 0x7a8a3a, 0x8a5a8a, 0x3a6a8a, 0xa86a4a][i], "seed": i + 1, "shadows": false}
		if i % 2:
			d.skirt = 0x5a4a8a
		var n: NPC = PC.npcs.spawn(d, Vector3(10 + i, 0, 7.5), "crowd")
		n.name = PC.ts("passer")
		var cheer := func(x: NPC) -> void:
			x.face(Vector3(0, 0, 0))
			x.c.set_anim("cheer")
		n.walk([Vector3(-2.5 + i, 0, 3.0 + (i % 2) * 0.9)], cheer)
		crowd.append(n)
	PC.ev("cheer", {})
	var go := func():
		for c in crowd:
			if c.alive:
				PC.npcs.leave(c)
		crowd = []
	PC.after(25.0, go, "game")


# ------------------------------------------------------------------ Points de contrôle, chargement, redémarrage
func checkpoint(label: String) -> void:
	var g := PC.G
	if attack or over or g.bad >= Data.ECON.max_complaints:
		return   # jamais un état menant directement au Game Over
	var potions := []
	for it in PC.items.all:
		if it.type == "bottle" and it.data.get("potion") != null and it.holder != "npc":
			potions.append({"potion": it.data.potion.duplicate(true), "shape": it.data.shape, "corked": it.data.get("corked", true), "shelf": it.container != null and it.container.opts.get("kind", "") == "shelf"})
	var snap: Dictionary = g.duplicate(true)
	snap.saved_potions = potions
	checkpoints.append({"label": label, "snap": snap, "time": PC.time})
	if checkpoints.size() > 6:
		checkpoints.pop_front()
	PC.ev("checkpoint", {"label": label})


func load_state(state: Dictionary, label := "") -> void:
	PC.clear_scope("game")
	PC.clear_scope("scene")
	PC.clear_scope("clone")
	PC.ui.dialog_close(true)
	if PC.clone and PC.clone.active:
		PC.clone.dismiss("reset")
	if PC.spells:
		PC.spells.reset()
	scene = null
	attack = false
	over = false
	attack_pending = false
	attack_ready = false
	attack_warned = false
	attackers = []
	crowd = []
	PC.npcs.clear_customers()
	PC.supply.reset()
	for it in PC.items.all.duplicate():
		if it.type in ["ing", "bottle", "seed"]:
			PC.items.remove(it)
	PC.player.reset()
	for t in ["knife", "pestle", "spoon", "jug"]:
		var it: Item = PC.items.tools[t]
		it.holder = ""
		if it.container:
			it.container.release(it)
		PC.items.tool_place(it)
		it.obj.global_position = PC.items.homes[t].pos
	PC.items.tools.jug.data.doses = 3
	PC.items.refresh_water(PC.items.tools.jug)
	PC.garden.reset_can()
	PC.craft.reset("game")
	PC.craft.recipe = null
	PC.craft.set_heat(false, "reset")
	PC.items.fx_clear()
	PC.effects.reset_mannequin(true)
	repair_shop()
	PC.G = state.duplicate(true)
	var g := PC.G
	for sp in g.get("saved_potions", []):
		var it: Item = PC.items.create("bottle", {"shape": sp.get("shape", "round"), "corked": sp.get("corked", true), "potion": sp.potion, "level": 1.0}, Vector3(0, 1, -7))
		var slot = null
		if sp.get("shelf", false):
			for s in PC.items.shelf_slots:
				if s.item == null and s.enabled():
					slot = s
					break
		if slot:
			slot.put(it)
			it.obj.global_position = slot.pos
			it.for_sale = true
		elif PC.items.rack_store(it):
			pass
		else:
			PC.items.place_world(it, Vector3(-1.2, PC.world.COUNTER_TOP + 0.01, -3.05))
	g.erase("saved_potions")
	PC.items.close_shutters_instant()
	var sflags: Array = g.flags.get("shutters", [false, false])
	for i in range(PC.items.shutters.size()):
		if i < sflags.size() and sflags[i]:
			PC.items.open_shutter(PC.items.shutters[i], true)
	PC.garden.refresh_all()
	apply_upgrade_visuals()
	PC.npcs.reset_timers()
	free_t = Data.ECON.first_order
	PC.player.frozen = false
	PC.ev("inv:changed", {})
	PC.ev("stateLoaded", {"label": label})


func restart() -> void:
	checkpoints = []
	load_state(new_state(), "restart")
	checkpoint("start")
	PC.ev("restarted", {})


func load_checkpoint() -> void:
	if checkpoints.is_empty():
		restart()
		return
	var cp: Dictionary = checkpoints[checkpoints.size() - 1]
	load_state(cp.snap, cp.label)
	PC.ev("restarted", {"checkpoint": cp.label})


func update(dt: float) -> void:
	update_attack()
	tick_free(dt)
