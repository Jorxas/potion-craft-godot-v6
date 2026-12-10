extends Node
## Scénarios de vérification (lancés par : godot --path . -- --test=<nom> ; « all » enchaîne les scénarios sans
## affichage). Le joueur agit comme une personne : il se place, VISE l'objet (rayon + portée + occlusion),
## clique ou maintient le clic ; le temps attendu est du temps de JEU (indépendant des images par seconde).
## Le stock est complété au début des scénarios de fabrication : c'est une préparation de test, signalée ;
## les sources d'approvisionnement sont vérifiées à part (scénario « supply » et « garden »).
## Résultats : lignes « [TEST] … » dans la sortie, code de sortie 0 si tout passe.

var results: Array = []
var notes: Array = []
var P
var shot_dir := ""


func log_line(s: String) -> void:
	print("[TEST] " + s)


func check(name: String, ok: bool, detail := "") -> bool:
	results.append({"name": name, "ok": ok, "detail": detail})
	log_line(("PASS " if ok else "FAIL ") + name + ((" — " + detail) if detail != "" else ""))
	return ok


func note(s: String) -> void:
	notes.append(s)
	log_line("note: " + s)


# ------------------------------------------------------------------ Attente (temps de jeu)
func frames(n := 1) -> void:
	for i in range(n):
		await get_tree().process_frame


func wait(sec: float) -> void:
	var end: float = PC.time + sec
	var guard := 0
	while PC.time < end and guard < 200000:
		await get_tree().process_frame
		guard += 1


func until(cond: Callable, timeout: float) -> bool:
	var end: float = PC.time + timeout
	while PC.time < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return bool(cond.call())


# ------------------------------------------------------------------ Gestes du joueur
func _area_of(n: Node) -> Area3D:
	if n is Area3D:
		return n
	for c in n.get_children():
		var a := _area_of(c)
		if a:
			return a
	return null


func center_of(e: Inter) -> Vector3:
	var a := _area_of(e.node)
	if a:
		for c in a.get_children():
			if c is CollisionShape3D:
				return c.global_position
		return a.global_position
	return e.node.global_position


func _free(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.3
	q.shape = sh
	q.transform = Transform3D(Basis(), Vector3(p.x, 0.9, p.z))
	q.collision_mask = Mk.LAYER_WORLD
	return P.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func find_inter(id) -> Inter:
	if id is Inter:
		return id
	if id is Item:
		return id.entry
	if id is NPC:
		return id.entry
	return PC.items.find(str(id))


## Se placer, viser, puis cliquer (ou maintenir le clic)
func use(id, o := {}) -> bool:
	var e := find_inter(id)
	if e == null:
		note("introuvable : " + str(id))
		return false
	if not e.enabled():
		note("indisponible : " + e.id)
		return false
	if PC.ui.overlay != "" and not (PC.ui.overlay in ["start", "gameover"]):
		PC.ui.close_overlay()   # comme Échap : une fenêtre restée ouverte (grimoire…) bloque la visée
		await frames(2)
	var c := center_of(e)
	var zc: String = PC.world.zone_at(c)
	var stands := []
	if o.has("stand"):
		stands.append(o.stand)
	var here: Vector3 = P.pos
	if Vector2(here.x - c.x, here.z - c.z).length() < e.reach - 0.6:
		stands.append(here)
	for r in [0.45, 0.6, 0.8, 1.05, 1.3, 1.6, 1.9]:
		for a in range(16):
			var ang := a / 16.0 * TAU
			stands.append(Vector3(c.x + cos(ang) * r, 0, c.z + sin(ang) * r))
	for sp in stands:
		if not _free(sp):
			continue
		if PC.world.zone_at(sp) != zc and zc != "street":
			continue
		if Vector3(sp.x, 1.65, sp.z).distance_to(c) > e.reach - 0.1:
			continue
		P.teleport(sp.x, sp.z)
		P.look_at_point(c)
		await frames(2)
		if not aims_at(e):
			continue
		if o.has("hold"):
			await hold_on(e, o.hold, o.get("during", Callable()))
		else:
			P.click()
			await wait(0.25)
		return true
	var extra := ""
	if PC.args.has("verbose") and P.target and P.target.item:
		var ti: Item = P.target.item
		extra = " · objet visé : porteur « %s », conteneur %s, position %s · en main : %s · joueur %s" % [ti.holder, kind_of(ti), str(ti.obj.global_position), P.held.id if P.held else "rien", str(P.pos)]
	if PC.args.has("verbose"):
		extra += " · figé %s, mode %s, surcouche « %s », dialogue %s, joueur %s, en main %s" % [str(P.frozen), P.mode, PC.ui.overlay, str(PC.ui.dialog_active()), str(P.pos), P.held.id if P.held else "rien"]
	note("impossible de viser : " + e.id + " (cible actuelle : " + (P.target.id if P.target else "aucune") + ")" + extra)
	return false


## La cible visée est e, ou un objet posé dans e (planche, mortier, case) : le jeu transmet alors le clic à e
func aims_at(e: Inter) -> bool:
	var t: Inter = P.target
	if t == e:
		return true
	if t == null or t.item == null or t.item.container == null:
		return false
	return t.item.container.node == e.node or kind_of(t.item) == e.id


func hold_on(e: Inter, secs: float, during: Callable) -> void:
	P.down = true
	P.hold_first = true
	var end: float = PC.time + secs
	while PC.time < end:
		await get_tree().process_frame
		if during.is_valid():
			if during.call() == false:
				break
		elif not aims_at(e):
			break
	P.down = false
	P.end_hold()
	await wait(0.2)


func key(nm: String) -> void:
	PC.main.shortcut(nm)
	await wait(0.3)


func held_is(ing: String, st: String) -> bool:
	return P.held != null and P.held.type == "ing" and P.held.data.ing == ing and P.held.data.get("state", "whole") == st


func kind_of(it: Item) -> String:
	return it.container.opts.get("kind", "") if it.container else ""


func station_item(kind: String) -> Item:
	for it in PC.items.all:
		if not it.dead and kind_of(it) == kind and it.type == "ing":
			return it
	return null


func free_bowl() -> String:
	for i in range(3):
		var busy := false
		for it in PC.items.all:
			if not it.dead and it.container and it.container == PC.items.bowls[i]:
				busy = true
		if not busy:
			return "bowl" + str(i)
	return ""


func drop() -> void:
	var h = P.held
	if h == null:
		return
	if h.type == "bottle" and h.data.get("potion") == null:
		await use("crate_round")
		if P.held:
			await key("drop")
		return
	if h.type == "ing" and h.data.get("state", "whole") != "whole":
		var b := free_bowl()
		if b != "":
			await use(b)
	if P.held:
		await key("drop")


func take_tool(t: String) -> bool:
	var it: Item = PC.garden.can if t == "can" else PC.items.tools[t]
	if P.held == it:
		return true
	await drop()
	await use(it.entry)
	return P.held == it


func take_from_jar(ing: String) -> bool:
	if held_is(ing, "whole"):
		return true
	await drop()
	await use("jar_" + ing)
	return held_is(ing, "whole")


func work(station: String) -> void:
	var tool := "knife" if station == "board" else "pestle"
	var fin := "cut" if station == "board" else "crushed"
	if not await take_tool(tool):
		note("outil non pris : " + tool)
		return
	for k in range(12):
		var it := station_item(station)
		if it == null or it.data.state == fin:
			break
		await use(station)
		await wait(0.15)
	await drop()


func prepare(ing: String, st: String) -> bool:
	if held_is(ing, st):
		return true
	var station := "board" if st == "cut" else "mortar"
	var on := station_item(station)
	if on and not (on.data.ing == ing):
		await drop()
		await use(station)
		await drop()
	on = station_item(station)
	if on == null:
		if not await take_from_jar(ing):
			note("pas de " + ing + " en réserve")
			return false
		await use(station)
	await work(station)
	await drop()
	await use(station)
	return held_is(ing, st)


func need_of(s: Dictionary) -> Array:
	var G := PC.G
	if s.type == "prep":
		if s.has("alt") and G.stock.get(s.alt, 0) > 0:
			return [s.alt, "whole"]
		return [s.ing, s.state]
	var id = s.ing
	if id is Array:
		var pick = id[0]
		for x in id:
			if G.stock.get(x, 0) > 0:
				pick = x
				break
		id = pick
	var st = s.get("state", "whole")
	if st is Dictionary:
		st = st.get(id, "whole")
	return [str(id), str(st)]


func obtain(ing: String, st: String) -> bool:
	if held_is(ing, st):
		return true
	if st == "whole":
		return await take_from_jar(ing)
	return await prepare(ing, st)


func add_held() -> bool:
	var s0: int = PC.craft.step
	await use("cauldron")
	await wait(0.4)
	return PC.craft.step != s0


func pour_water() -> bool:
	if not await take_tool("jug"):
		return false
	if P.held.data.doses < 1:
		await use("fountain")
	var s0: int = PC.craft.step
	await use("cauldron", {"hold": 1.6})
	await drop()
	return PC.craft.step != s0


func set_heat(on: bool) -> void:
	if PC.craft.heat == on:
		return
	await drop()
	await use("heatLever")


func stir(s: Dictionary) -> void:
	if not await take_tool("spoon"):
		note("cuillère non prise")
		return
	var C: Craft = PC.craft
	var s0: int = C.step
	var dir := -1.0 if s.dir == "cw" else 1.0
	var cp: Vector3 = PC.world.CAULDRON
	var st := {"a": null}
	var during := func() -> bool:
		if C.step != s0 or C.ruined != null:
			return false
		if not P.manip:
			return true
		var tip: Vector3 = P.spoon_tip
		if st.a == null:
			st.a = atan2(-(tip.z - cp.z), tip.x - cp.x)
		st.a += dir * 4.2 * get_process_delta_time()
		P.spoon_tip = Vector3(cp.x + cos(st.a) * 0.2, tip.y, cp.z - sin(st.a) * 0.2)
		return true
	await use("cauldron", {"hold": s.dur * 3.0 + 5.0, "during": during})
	await drop()


func bottle_from_crate() -> bool:
	await drop()
	await use("crate_round")
	if P.held == null or P.held.type != "bottle":
		await use("crate_round")   # la réserve de secours a pu remplir la caisse au premier clic
	if P.held == null or P.held.type != "bottle":
		return false
	if P.held.data.get("corked", false):
		await key("cork")
	return true


func bottle_up() -> Dictionary:
	if not await bottle_from_crate():
		note("aucune bouteille vide")
		return {}
	await use("cauldron")
	await wait(1.0)
	if P.held and P.held.data.get("potion") != null:
		var pot: Dictionary = P.held.data.potion
		if not P.held.data.get("corked", false):
			await key("cork")
		return pot
	return {}


func find_bottle(rid: String) -> Item:
	for it in PC.items.all:
		if not it.dead and it.type == "bottle" and it.data.get("potion") != null and it.data.potion.recipe == rid and it.data.potion.quality != "ruined" and it.holder != "npc" and not it.reserved:
			return it
	return null


func take_bottle(rid: String) -> bool:
	var b := find_bottle(rid)
	if b == null:
		return false
	if P.held == b:
		return true
	await drop()
	var tgt = b.entry
	if b.container != null:
		for e in PC.items.inters:
			if e.node == b.container.node:
				tgt = e   # une bouteille rangée se prend en visant sa case (râtelier, rayon)
	await use(tgt)
	return P.held == b


func pour_potion(rid: String) -> bool:
	if not await take_bottle(rid):
		note("aucune potion « " + rid + " » disponible à verser")
		return false
	if P.held.data.get("corked", false):
		await key("cork")
	var s0: int = PC.craft.step
	if PC.args.has("verbose"):
		log_line("  verser : tenu %s, étiquette « %s »" % [str(P.held.data), PC.items.find("cauldron").label(P.held)])
	await use("cauldron", {"hold": 1.7})
	var ok: bool = PC.craft.step != s0
	if PC.args.has("verbose"):
		log_line("  après : étape %d→%d, tenu %s, toasts %s" % [s0, PC.craft.step, str(P.held.data) if P.held else "rien", str(PC.ui.toast_texts() if PC.ui.has_method("toast_texts") else "")])
	await drop()
	return ok


func select_recipe(rid: String) -> void:
	PC.ui.book.sel = rid
	PC.ui._book_prepare(rid)   # même fonction que le bouton « Préparer cette recette » du grimoire
	await wait(0.2)


## Fabrique une recette de bout en bout, étape par étape, uniquement par des gestes du joueur
func brew(rid: String, keep := true) -> Dictionary:
	var C: Craft = PC.craft
	if C.recipe != null and (C.doses > 0 or C.ruined != null):
		await use("valve")
	await set_heat(false)
	await select_recipe(rid)
	if C.recipe != rid:
		note("recette non choisie : " + rid)
		return {}
	var guard := 0
	while guard < 40:
		guard += 1
		if C.ruined != null:
			note("mélange gâché (" + rid + ") : " + str(C.ruined))
			return {}
		var s = C.current_step()
		if s == null:
			break
		if PC.args.has("verbose"):
			log_line("  %s étape %d %s · tenu : %s" % [rid, C.step, str(s), (P.held.type + " " + str(P.held.data)) if P.held else "rien"])
		match s.type:
			"pour":
				if s.has("potion"):
					await pour_potion(s.potion)
				else:
					await pour_water()
			"prep":
				var nd := need_of(s)
				if nd[1] == "whole":
					await take_from_jar(nd[0])
					await add_held()
				else:
					await prepare(nd[0], nd[1])
					await add_held()
			"add":
				var nd2 := need_of(s)
				if await obtain(nd2[0], nd2[1]):
					await add_held()
			"heat_on":
				await set_heat(true)
			"heat_off":
				await set_heat(false)
			"heat":
				await set_heat(true)
				await until(func(): return C.current_step() != s, s.dur + 4.0)
			"stir":
				if s.get("heat") == true:
					await set_heat(true)
				elif s.get("heat") == false:
					await set_heat(false)
				await stir(s)
			"bottle":
				var pot := await bottle_up()
				if not keep and P.held:
					pass
				if P.held and P.held.type == "bottle":
					await key("drop")   # rangée sur le râtelier
				return pot
	note("%s : arrêt à l'étape %d (%s)" % [rid, C.step, str(C.current_step())])
	return {}


func stock_for_tests() -> void:
	var G := PC.G
	for k in ["champignon", "mousse", "baie", "menthe", "racine", "piment", "cristal", "ecaille", "plume", "miroir", "ardente", "lichen"]:
		G.stock[k] = maxi(G.stock.get(k, 0), 6)
	G.stock.fiole = maxi(G.stock.get("fiole", 0), 14)
	PC.items.refresh_stock_views()
	note("stock complété pour le scénario (préparation de test)")


func quiet_world() -> void:
	# pas de client spontané pendant les scénarios de fabrication (ils sont testés à part)
	PC.game.free_t = 99999.0
	PC.npcs.buyer_t = 99999.0
	PC.supply.merchant_t = 99999.0


# ------------------------------------------------------------------ Scénarios
func run(name: String) -> void:
	P = PC.player
	shot_dir = str(PC.args.get("shots", ""))
	await frames(5)
	log_line("début : " + name + " · langue " + PC.prefs.lang)
	var list: Array = Array(name.split(","))
	if name == "all":
		list = ["boot", "door", "jug", "recipes", "mannequin", "clone", "spells", "customers", "supply", "money", "garden", "recover", "upgrades", "lang", "gameover"]
	for t in list:
		log_line("=== " + t + " (langue " + PC.prefs.lang + ")")
		if t != list[0]:
			PC.game.restart()
			await wait(0.5)
		if has_method("t_" + t):
			await call("t_" + t)
		else:
			check("scénario " + t, false, "inconnu")
	var bad := 0
	for r in results:
		if not r.ok:
			bad += 1
	log_line("RÉSUMÉ : %d contrôles, %d échecs" % [results.size(), bad])
	for r in results:
		if not r.ok:
			log_line("  échec : " + r.name + " — " + r.detail)
	PC.main.quit_clean(0 if bad == 0 else 1)


func t_boot() -> void:
	await wait(3.0)
	check("démarrage : boutique construite", PC.items.inters.size() > 60, "%d éléments interactifs" % PC.items.inters.size())
	check("démarrage : joueur dans la boutique", P.zone == "shop")
	check("démarrage : passants dans la rue", PC.npcs.passers.size() >= 4, "%d passants" % PC.npcs.passers.size())
	check("démarrage : 8 recettes", Data.RECIPE_ORDER.size() == 8)
	check("démarrage : son (bibliothèque chargée)", PC.audio.stats().failed.is_empty(), str(PC.audio.stats()))


## La carafe à la fontaine (v6.1) : maintenir le clic remplit sans rien renverser ; la carafe se place sous le
## robinet ; maintenir le clic en visant un objet qui ne reçoit pas de liquide ne verse rien
func t_jug() -> void:
	check("carafe : prise en main", await take_tool("jug"))
	var J: Item = P.held
	J.data.doses = 0
	PC.items.refresh_water(J)
	var f := find_inter("fountain")
	var placed := {"ok": false}   # (une fonction anonyme GDScript copie les variables locales simples)
	await use("fountain", {"hold": 1.5, "during": func():
		if P.target == f and J.obj.global_position.distance_to(PC.items.SPOUT) < 0.45:
			placed.ok = true
		return true})
	check("carafe : remplie en maintenant le clic à la fontaine", J.data.doses == 3, "doses %d" % J.data.doses)
	check("carafe : placée sous le robinet pendant le remplissage", placed.ok)
	await use("fountain", {"hold": 2.5, "during": func(): return true})
	check("carafe : rester plus longtemps à la fontaine ne renverse rien", J.data.doses == 3, "doses %d" % J.data.doses)
	await use("board", {"hold": 2.0, "during": func(): return true})
	check("carafe : maintenir en visant la planche ne verse rien", J.data.doses == 3, "doses %d" % J.data.doses)
	await drop()


## La porte d'entrée laisse passer les clients mais arrête le joueur
func t_door() -> void:
	quiet_world()
	P.teleport(0.0, -1.2, 0.0)   # face à la porte d'entrée (vers +z)
	P.yaw = PI
	await frames(2)
	P.bot_move = {"x": 0.0, "z": 1.0}
	var max_z := -99.0
	var end: float = PC.time + 6.0
	while PC.time < end:
		await get_tree().process_frame
		max_z = maxf(max_z, P.pos.z)
	P.bot_move = null
	check("porte : le joueur ne sort pas dans la rue", max_z < 0.1 and P.zone == "shop", "z max %.2f, zone %s" % [max_z, P.zone])
	check("porte : la porte s'ouvre quand on s'approche", PC.items.door_openness() > 0.5, "ouverture %.2f" % PC.items.door_openness())
	# glissement le long de la façade : jamais dehors
	for dx in [-1.0, 1.0]:
		P.teleport(0.0, -0.9)
		var e2: float = PC.time + 3.0
		P.bot_move = {"x": dx, "z": 0.6}
		while PC.time < e2:
			await get_tree().process_frame
			max_z = maxf(max_z, P.pos.z)
		P.bot_move = null
	check("porte : glisser en biais ne fait pas sortir", max_z < 0.1, "z max %.2f" % max_z)
	# fenêtres : on ne passe pas non plus
	P.teleport(-3.0, -1.0)
	P.bot_move = {"x": 0.0, "z": 1.0}
	await wait(3.0)
	P.bot_move = null
	check("fenêtres : infranchissables", P.pos.z < 0.0, "z %.2f" % P.pos.z)
	# un client entre bien par cette porte
	var n: NPC = PC.game.spawn_free_customer("soin")
	var inside := await until(func(): return n.alive and PC.world.inside_shop(n.pos) and n.pos.z < -1.0, 60.0)
	check("porte : un client entre dans la boutique", inside, "position %s, état %s" % [str(n.pos), n.state])
	# rue visible : volets ouverts
	await use("shutter0")
	await use("shutter1")
	check("volets : les deux s'ouvrent", PC.items.shutters_open() == 2)
	await wait(2.0)
	check("rue : rumeur de la rue plus présente volets ouverts", PC.audio.street_open > 0.5, str(PC.audio.stats()))


func t_recipes() -> void:
	quiet_world()
	stock_for_tests()
	var money0: int = PC.G.money
	for rid in PC.args.get("only", "soin,lumiere,givre,feu,transfo,clonage,vitalite,feufollet").split(","):
		var pot := await brew(rid)
		var q = pot.get("quality", "—") if not pot.is_empty() else "—"
		check("recette « %s » faite de bout en bout" % rid, not pot.is_empty() and pot.recipe == rid and q != "ruined", "qualité %s" % q)
	# variantes : lichen (lumière) et feuille ardente (feu)
	PC.G.stock.champignon = 0
	var p2 := await brew("lumiere")
	check("variante : lumière avec lichen-lanterne", not p2.is_empty() and p2.quality != "ruined", str(p2.get("quality", "—")))
	PC.G.stock.piment = 0
	var p3 := await brew("feu")
	check("variante : feu avec feuille ardente", not p3.is_empty() and p3.quality != "ruined", str(p3.get("quality", "—")))
	check("recettes : aucune dépense cachée", PC.G.money == money0, "argent %d → %d" % [money0, PC.G.money])
	# erreurs : potion versée au mauvais moment, mélange gâché, vidange
	await select_recipe("soin")
	await pour_water()
	var pot_l := find_bottle("lumiere")
	if pot_l and await take_bottle("lumiere"):
		if P.held.data.get("corked", false):
			await key("cork")
		var lbl: String = PC.items.find("cauldron").label(P.held)
		check("versement refusé hors étape (étiquette)", lbl == PC.ts("lbl_notInCauldron"), lbl)
		await drop()
	PC.craft.add("player", "piment", "whole")   # ingrédient étranger : gâche le mélange
	check("mélange gâché par un ingrédient étranger", PC.craft.ruined != null)
	await use("valve")
	check("vanne : le chaudron est vidé", PC.craft.doses == 0 and PC.craft.ruined == null)


func t_mannequin() -> void:
	quiet_world()
	stock_for_tests()
	for rid in ["soin", "lumiere", "vitalite", "feufollet", "soin", "lumiere", "givre", "transfo", "feu"]:
		await brew(rid)
	var E = PC.effects
	for rid in ["lumiere", "givre", "transfo", "soin", "vitalite", "feufollet"]:
		if not await take_bottle(rid):
			check("marionnette : potion " + rid, false, "bouteille absente")
			continue
		if P.held.data.get("corked", false):
			await key("cork")
		await use("mannequin", {"hold": 1.7})
		await wait(0.5)
		var st: Dictionary = E.state
		var ok := false
		match rid:
			"lumiere":
				ok = st.glow > 0.1 or st.glow_t > 0
			"givre":
				ok = st.frost_t > 0
			"transfo":
				ok = st.trans_t > 0
			"soin":
				ok = st.healed
			"vitalite":
				ok = st.vital_t > 0
			"feufollet":
				ok = st.wisp_t > 0
		check("marionnette : effet visible de " + rid, ok, str(st))
		await drop()
	if await take_bottle("feu"):
		if P.held.data.get("corked", false):
			await key("cork")
		await use("brazier", {"hold": 1.7})
		check("brasero : l'élixir de feu l'allume", E.state.fire_t > 0, str(E.state))
		await drop()
	await use("resetLever")
	await wait(0.5)
	check("levier : la marionnette est remise à zéro", E.state.frost_t <= 0 and E.state.trans_t <= 0 and not E.state.healed, str(E.state))


func t_clone() -> void:
	quiet_world()
	stock_for_tests()
	var pot := await brew("clonage")
	check("clone : potion de clonage fabriquée", not pot.is_empty())
	if not await take_bottle("clonage"):
		check("clone : bouteille de clonage en main", false)
		return
	if P.held.data.get("corked", false):
		await key("cork")
	await key("use")
	await wait(1.0)
	check("clone : boire fait apparaître le double", PC.clone.active, str(PC.clone.status()))
	# le clone remue et gère la chauffe ; le joueur fait le reste
	await select_recipe("soin")
	await pour_water()
	var lever_by_clone := await until(func(): return PC.craft.heat, 20.0)
	check("clone : il allume la chauffe tout seul", lever_by_clone and PC.craft.last_actor == "clone", "dernier acteur %s" % str(PC.craft.last_actor))
	await take_from_jar("mousse")
	await add_held()
	await prepare("racine", "cut")
	await add_held()
	var stirred := await until(func(): return PC.craft.current_step() != null and PC.craft.current_step().type == "bottle", 60.0)
	check("clone : il remue (bon sens) et éteint la chauffe", stirred and not PC.craft.heat, "historique : " + str(PC.clone.history.slice(-8)))
	var p := await bottle_up()
	check("clone : potion terminée avec son aide", not p.is_empty() and p.quality != "ruined", str(p.get("quality", "—")))
	if P.held:
		await key("drop")


func t_spells() -> void:
	quiet_world()
	PC.items.tidy(true)
	await wait(0.5)
	P.teleport(1.5, -3.5, PI)
	await frames(2)
	PC.ui.open_spells()
	check("sorts : menu ouvert (G)", PC.ui.overlay == "spells")
	PC.ui.choose_index(0)   # « Aqua, viens à moi » choisi au clavier (1)
	await wait(3.0)
	check("sort Aqua (menu) : la cruche arrive en main", P.held != null and P.held.type == "jug", str(P.held.type if P.held else "rien"))
	await key("drop")
	var r = PC.spells.handle_transcript("couteau viens a moi", "voice")
	await wait(3.0)
	check("sort Couteau (texte reconnu, même chemin que la voix)", P.held != null and P.held.type == "knife", str(r))
	await key("drop")
	r = PC.spells.handle_transcript("abracadabra", "voice")
	check("formule inconnue : aucune action", r == null or (r is Dictionary and not r.get("ok", false)), str(r))
	PC.items.place_world(PC.items.tools.spoon, Vector3(2.0, 0.03, -2.0))
	var r2: Dictionary = PC.spells.cast("rangement", "menu")
	await wait(2.0)
	check("sort Rangement : la cuillère revient à sa place", r2.get("ok", false) and PC.items.tools.spoon.at_home, str(r2))
	stock_for_tests()
	await select_recipe("lumiere")
	await pour_water()
	await prepare("champignon", "cut")
	await add_held()
	P.teleport(0.0, -4.4, 0.0)
	await frames(2)
	var r3: Dictionary = PC.spells.cast("melange", "menu")
	var done := await until(func(): return PC.craft.current_step() != null and PC.craft.current_step().type == "bottle", 40.0)
	check("sort Mélange : la cuillère remue seule jusqu'au bout de l'étape", r3.get("ok", false) and done, str(r3))
	await voice_offline()


## Reconnaissance vocale Windows (System.Speech) sans micro : la formule est synthétisée en WAV par la voix
## française de Windows puis passée au MÊME script de reconnaissance que le jeu (grammaire = formules du jeu).
func voice_offline() -> void:
	if OS.get_name() != "Windows":
		note("voix : non vérifiée (pas Windows)")
		return
	var S = PC.spells
	S._write_script()
	var out := []
	OS.execute("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", S._script_path(), "-culture", "list"], out, true)
	var langs := []
	for line in str(out[0] if out.size() else "").split("
"):
		if line.begins_with("LANG|"):
			langs.append(line.substr(5).strip_edges())
	note("voix : reconnaisseurs Windows installés : " + str(langs))
	var lang0: String = PC.prefs.lang
	var langs0: Array = S.voice.langs
	S.voice.langs = langs
	var voices := []
	var ov := []
	OS.execute("powershell", ["-NoProfile", "-Command", "Add-Type -AssemblyName System.Speech; (New-Object System.Speech.Synthesis.SpeechSynthesizer).GetInstalledVoices() | % { 'V|' + $_.VoiceInfo.Culture.Name }"], ov, true)
	for line in str(ov[0] if ov.size() else "").split("\n"):
		if line.strip_edges().begins_with("V|"):
			voices.append(line.strip_edges().substr(2))
	for lang in ["fr", "de"]:
		PC.prefs.lang = lang
		if langs.is_empty():
			note("voix : aucun reconnaisseur Windows → non vérifiée (le jeu renvoie au menu des sorts)")
			break
		var cul: String = S.lang_culture()
		var want := "fr-FR" if lang == "fr" else "de-DE"
		if cul != want:
			note("voix %s : pas de reconnaisseur %s → reconnaisseur de repli %s (formules allemandes « à la française » ajoutées)" % [lang, want, cul])
		# voix de synthèse : celle de la langue si installée, sinon la française (lecture « avec l'accent »)
		var tts_cul := want if voices.has(want) else ("fr-FR" if voices.has("fr-FR") else "")
		if tts_cul == "":
			note("voix " + lang + " : pas de voix de synthèse pour fabriquer l'essai → non vérifiée")
			continue
		var pfile := ProjectSettings.globalize_path("user://voice_phrases_test.txt")
		var pf := FileAccess.open(pfile, FileAccess.WRITE)
		for c in S.all_phrases(cul):
			pf.store_line(str(c.ph))
		pf.close()
		var tb: Dictionary = PC.lang_tables[lang]
		var ok_n := 0
		var rep := []
		for sp in Data.SPELLS:
			var say_text: String = str(tb["sp_" + sp.id]).replace(",", "").replace("'", " ")
			var wav := ProjectSettings.globalize_path("user://voice_test.wav")
			var tts := "Add-Type -AssemblyName System.Speech; $s = New-Object System.Speech.Synthesis.SpeechSynthesizer; $v = $s.GetInstalledVoices() | ? { $_.VoiceInfo.Culture.Name -eq '%s' } | select -First 1; $s.SelectVoice($v.VoiceInfo.Name); $s.Rate = -1; $s.SetOutputToWaveFile('%s'); $s.Speak('%s'); $s.Dispose(); 'DONE'" % [tts_cul, wav, say_text]
			OS.execute("powershell", ["-NoProfile", "-Command", tts], [], true)
			var o2 := []
			OS.execute("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", S._script_path(), "-culture", cul, "-phrasesFile", pfile, "-timeout", "6", "-wav", wav], o2, true)
			var txt := ""
			for line in str(o2[0] if o2.size() else "").split("\n"):
				if line.strip_edges().begins_with("OK|"):
					txt = line.strip_edges().split("|")[1]
			var m = S.match_text(txt) if txt != "" else null
			var good: bool = m != null and m.id == sp.id
			ok_n += 1 if good else 0
			rep.append("« %s » → « %s »%s" % [say_text, txt, "" if good else " ✗"])
		check("voix %s (reconnaisseur %s, synthèse %s) : %d/%d formules reconnues" % [lang, cul, tts_cul, ok_n, Data.SPELLS.size()], ok_n == Data.SPELLS.size(), " · ".join(rep))
		# chemin complet du jeu : la phrase reconnue lance bien le sort (couteau en main)
		await drop()
		PC.items.tidy(true)
		await wait(0.3)
		S.cd = {}
		var r = S.handle_transcript(str(tb["sp_couteau_ph"][0]), "voice")
		await wait(3.0)
		check("voix %s : formule du couteau reconnue puis lancée" % lang, P.held != null and P.held.type == "knife", str(r))
		await drop()
	PC.prefs.lang = lang0
	S.voice.langs = langs0


func t_customers() -> void:
	quiet_world()
	stock_for_tests()
	await brew("soin")
	await brew("lumiere")
	await brew("soin")
	var n: NPC = PC.game.spawn_free_customer("soin")
	var at := await until(func(): return n.state in ["waitService", "waiting"], 60.0)
	check("client : il entre et attend au comptoir", at, n.state)
	await wait(5.0)
	check("client : aucune urgence avant acceptation", n.order.state == "pending" and n.alive)
	await drop()
	await use(n)
	check("client : conversation de commande", PC.ui.dialog_active() and PC.ui.dlg.choosing, PC.ui.dialog_text())
	PC.ui.dialog_choose(0)
	await wait(0.5)
	check("client : commande acceptée", n.order.state == "accepted", n.order.state)
	var m0: int = PC.G.money
	await take_bottle("soin")
	await use(n)
	await wait(1.0)
	while PC.ui.dialog_active():
		PC.ui.advance()
		await wait(0.2)
	var paid: int = PC.G.money - m0
	check("client : bonne potion livrée et payée", paid > 0 and PC.G.good == 1, "+%d écus, confiance %d" % [paid, PC.G.good])
	var m1: int = PC.G.money
	PC.npcs.deliver(n, PC.items.create("bottle", {"shape": "round", "corked": true, "potion": {"id": "t", "recipe": "soin", "quality": "good", "color": Data.RECIPES.soin.color, "inclusion": Data.RECIPES.soin.inclusion}, "level": 1.0}, n.pos))
	check("client : jamais payé deux fois", PC.G.money == m1)
	# mauvaise livraison → plainte différée
	var n2: NPC = PC.game.spawn_free_customer("soin")
	await until(func(): return n2.state in ["waitService", "waiting"], 60.0)
	PC.npcs.accept(n2)
	await wait(0.3)
	await take_bottle("lumiere")
	await use(n2)
	await wait(0.5)
	while PC.ui.dialog_active():
		PC.ui.advance()
		await wait(0.2)
	check("plainte : comptée à la livraison, réclamation programmée plus tard", PC.G.bad == 1 and PC.G.pending_complaints.size() == 1 and PC.G.complaints_heard == 0, "plaintes %d, en attente %d" % [PC.G.bad, PC.G.pending_complaints.size()])
	await wait(10.0)
	check("plainte : personne ne revient tout de suite", PC.G.complaints_heard == 0)
	var came := await until(func(): return PC.G.complaints_heard >= 1, Data.ECON.complaint_delay + 60.0)
	check("plainte : le client lésé revient se plaindre plus tard (%d s de délai)" % int(Data.ECON.complaint_delay), came, "réclamations entendues %d, file %d" % [PC.G.complaints_heard, PC.G.pending_complaints.size()])
	while PC.ui.dialog_active():
		PC.ui.advance()
		await wait(0.2)
	# rayon de vente : un acheteur, un seul paiement
	await take_bottle("soin")
	if P.held and not P.held.data.get("corked", false):
		await key("cork")
	await use("sale0")
	check("rayon : potion bouchée posée à la vente", PC.items.shelf_slots[0].item != null)
	var m2: int = PC.G.money
	var sold0: int = PC.G.stats.sold
	var b: NPC = PC.npcs.shelf_buyer(true)
	check("rayon : un acheteur entre", b != null)
	var bought := await until(func(): return PC.G.stats.sold > sold0, 90.0)
	var m_after: int = PC.G.money
	check("rayon : la bouteille est achetée et payée", bought and m_after > m2 and PC.items.shelf_slots[0].item == null, "+%d écus" % (m_after - m2))
	await wait(20.0)
	check("rayon : un seul paiement (rien de plus 20 s après)", PC.G.money == m_after and PC.G.stats.sold == sold0 + 1, "argent %d → %d, ventes +%d" % [m_after, PC.G.money, PC.G.stats.sold - sold0])


func t_supply() -> void:
	PC.game.free_t = 99999.0
	PC.npcs.buyer_t = 99999.0
	PC.supply.merchant_t = 0.5
	var arrived := await until(func(): return PC.supply.merchant_present(), 90.0)
	check("marchand : Dorn entre dans la boutique", arrived and PC.world.inside_shop(PC.supply.merchant.pos), str(PC.supply.merchant.pos) if PC.supply.merchant else "absent")
	if arrived:
		await use(PC.supply.merchant)
		check("marchand : sa hotte s'ouvre", PC.ui.overlay == "shop")
		var c0: int = PC.G.stock.cristal
		var m0: int = PC.G.money
		PC.ui.choose_index(0)   # cristal
		await wait(0.3)
		check("marchand : achat d'un cristal", PC.G.stock.cristal == c0 + 1 and PC.G.money == m0 - 6, "cristal %d → %d, argent %d → %d" % [c0, PC.G.stock.cristal, m0, PC.G.money])
		PC.ui.close_overlay()
	# caisse au registre
	PC.G.money = 60
	await use("ledger")
	check("registre : ouvert depuis le comptoir", PC.ui.overlay == "ledger")
	PC.ui._crate_add("ecaille", 1)
	PC.ui._crate_add("plume", 1)
	var e0: int = PC.G.stock.ecaille
	var lines := [Data.crate_good("ecaille").duplicate(), Data.crate_good("plume").duplicate()]
	lines[0].n = 1
	lines[1].n = 1
	PC.ui._crate_order(lines)
	check("caisse : commandée (frais + articles)", PC.G.supply.crate != null and PC.G.money == 60 - (4 + 10 + 11), "argent %d" % PC.G.money)
	var dl := await until(func(): return PC.supply.crate_node != null, Data.CRATE.delay + 60.0)
	check("caisse : le coursier la dépose à l'intérieur", dl and PC.world.inside_shop(PC.supply.crate_node.global_position))
	check("caisse : posée sur le comptoir (pas au sol)", dl and absf(PC.supply.crate_node.global_position.y - PC.world.COUNTER_TOP) < 0.05, str(PC.supply.crate_node.global_position) if dl else "")
	await use("deliveryCrate")
	var flew := await until(func(): return not PC.supply.flying.is_empty(), 3.0)
	check("caisse : à l'ouverture, les objets s'envolent vers leur rangement", flew and PC.G.supply.crate == null)
	var stored := await until(func(): return PC.G.stock.ecaille == e0 + 1 and PC.supply.flying.is_empty(), 10.0)
	check("caisse : rangé tout seul (stock augmenté à l'arrivée au bocal)", stored, "écaille %d → %d" % [e0, PC.G.stock.ecaille])
	# v6.3 : tout se commande (ingrédients sauf l'eau, graines, fioles, potions finies), classé par catégorie
	var absent := []
	for k in Data.ING:
		if k != "eau" and Data.crate_good(k).is_empty():
			absent.append(k)
	for k in Data.ITEMS:
		if Data.crate_good(k).is_empty():
			absent.append(k)
	for rid in Data.RECIPES:
		if Data.crate_good("potion_" + rid).is_empty():
			absent.append("potion_" + rid)
	var badcat := Data.CRATE.goods.filter(func(g): return not (g.get("cat", "") in Data.CRATE_CATS))
	check("caisse : tout est commandable, chaque article dans une catégorie", absent.is_empty() and badcat.is_empty(), "manque %s" % str(absent))
	await use("ledger")
	PC.ui._crate_tab("potions")
	await frames(2)
	check("registre : onglet « potions finies »", PC.ui.overlay == "ledger" and PC.ui.crate_cat == "potions")
	PC.ui.close_overlay()
	# commande de potions finies : livrées bouchées sur l'étagère à potions
	PC.G.money = 500
	var pl := [Data.crate_good("potion_soin").duplicate(), Data.crate_good("potion_feu").duplicate()]
	pl[0].n = 2
	pl[1].n = 1
	var sd := Data.crate_good("graine_baie").duplicate()
	sd.n = 2
	pl.append(sd)
	var gb0: int = PC.G.stock.get("graine_baie", 0)
	var cnt := func(rid): return PC.items.all.filter(func(it): return not it.dead and it.type == "bottle" and it.data.get("potion") != null and it.data.potion.get("recipe") == rid).size()
	var s0: int = cnt.call("soin")
	var f0: int = cnt.call("feu")
	PC.supply.order_crate(pl)
	check("caisse de potions : commandée", PC.G.supply.crate != null and PC.G.money == 500 - (4 + 48 + 36 + 6), "argent %d" % PC.G.money)
	PC.G.supply.crate.due = PC.time   # pas besoin d'attendre le délai complet une deuxième fois
	var dl2 := await until(func(): return PC.supply.crate_node != null, 60.0)
	if dl2:
		await use("deliveryCrate")
	await wait(4.0)
	var on_rack: int = PC.items.rack_slots.filter(func(sl): return sl.item and sl.item.data.get("potion") != null and sl.item.data.potion.get("recipe") in ["soin", "feu"]).size()
	var corked: int = PC.items.all.filter(func(it): return not it.dead and it.type == "bottle" and it.data.get("potion") != null and it.data.potion.get("recipe") == "feu" and it.data.get("corked", false)).size()
	check("caisse : graines envolées dans le coffret à graines", PC.G.stock.get("graine_baie", 0) == gb0 + 2 and PC.items.seed_box != null, "graines %d → %d" % [gb0, PC.G.stock.get("graine_baie", 0)])
	check("caisse de potions : 2 soins + 1 feu livrés, bouchés, sur l'étagère", dl2 and cnt.call("soin") == s0 + 2 and cnt.call("feu") == f0 + 1 and corked >= 1 and on_rack >= 3, "soin %d → %d, feu %d → %d, sur l'étagère %d" % [s0, cnt.call("soin"), f0, cnt.call("feu"), on_rack])
	# réserve de secours
	PC.G.stock.fiole = 0
	PC.G.money = 0
	for it in PC.items.all.duplicate():
		if it.type == "bottle" and it.data.get("potion") == null:
			PC.items.remove(it)
	await drop()
	await use("crate_round")
	check("secours : 2 fioles quand on n'a ni fiole ni argent", PC.G.stock.fiole >= 1 or (P.held and P.held.type == "bottle"), "fioles %d" % PC.G.stock.fiole)
	# chaque ingrédient a au moins une source accessible sans sortir
	var ok := true
	var miss := []
	for k in Data.ING:
		var srcs: Array = Data.ING[k].get("sources", [])
		var fine := false
		for s in srcs:
			if s in ["fountain", "garden", "merchant", "crate", "hybrid"]:
				fine = true
		if s_in_merchant(k) or s_in_crate(k):
			fine = true
		if not fine:
			ok = false
			miss.append(k)
	check("approvisionnement : chaque ingrédient a une source dans la boutique ou le jardin", ok, ", ".join(PackedStringArray(miss)))


## v6.3 (rendu) : livraison posée sur le comptoir, objets qui s'envolent, coffret à graines
func t_delivery() -> void:
	quiet_world()
	PC.G.money = 900
	var lines := []
	for id in ["champignon", "cristal", "graine_menthe", "fiole", "potion_soin", "potion_givre"]:
		var g: Dictionary = Data.crate_good(id).duplicate()
		g.n = 2
		lines.append(g)
	PC.supply.order_crate(lines)
	PC.G.supply.crate.due = PC.time
	await until(func(): return PC.supply.courier != null and PC.supply.courier.alive, 20.0)
	await until(func(): return PC.supply.courier.path.is_empty() or PC.supply.crate_node != null, 60.0)
	await look_from(-1.3, -5.0, Vector3(-1.55, 1.1, -2.6))
	await shot("d1_livreur_au_comptoir")
	await until(func(): return PC.supply.crate_node != null, 10.0)
	await wait(0.3)
	await shot("d2_caisse_sur_le_comptoir")
	await look_from(-1.0, -1.6, Vector3(-2.4, 1.3, -6.0))
	PC.supply.unpack_crate()
	await wait(0.75)
	await shot("d3_objets_qui_s_envolent")
	await wait(4.0)
	await shot("d4_ranges")
	await look_from(1.3, -6.0, Vector3(1.3, 0.5, -7.6))
	await shot("d5_coffret_a_graines")
	check("livraison : captures", true, shot_dir)


## v6.3 : argent infini (mode test du jeu) — rien ne débite la caisse, tout s'achète
func t_money() -> void:
	quiet_world()
	PC.infinite_money = true
	PC.game.restart()
	quiet_world()
	await wait(0.5)
	var G := PC.G
	var m0: int = G.money
	check("argent infini : caisse pleine au départ", m0 >= Data.ECON.infinite_amount, "argent %d" % m0)
	var big := []
	for g in Data.CRATE.goods:
		var ln: Dictionary = g.duplicate()
		ln.n = 5
		big.append(ln)
	var ok: bool = PC.supply.order_crate(big)
	check("argent infini : la plus grosse caisse possible se commande", ok and G.money == m0, "argent %d → %d" % [m0, G.money])
	G.offers = ["renovation", "ownership", "city"]
	for u in Data.UPGRADES:
		PC.game.buy_upgrade(u.id, null)
		await wait(0.3)
	check("argent infini : toutes les améliorations achetées, caisse intacte", G.upgrades.renovation and G.upgrades.ownership and G.upgrades.city and G.money == m0, "argent %d" % G.money)
	await wait(0.6)
	check("argent infini : le HUD affiche ∞", PC.ui.hud.money.text.contains("∞"), PC.ui.hud.money.text)
	PC.infinite_money = false


func s_in_merchant(k: String) -> bool:
	for g in Data.MERCHANT.goods:
		if g.id == k:
			return true
	return false


func s_in_crate(k: String) -> bool:
	for g in Data.CRATE.goods:
		if g.id == k:
			return true
	return false


func t_garden() -> void:
	quiet_world()
	# aller au jardin à pied par la porte du fond
	P.teleport(2.2, -6.6, PI)
	P.yaw = 0.0
	await frames(2)
	P.bot_move = {"x": 0.0, "z": -1.0}
	await until(func(): return P.zone == "garden", 8.0)
	await wait(1.0)
	P.bot_move = null
	check("jardin : on y entre par la porte du fond", P.zone == "garden", "position %s" % str(P.pos))
	# limites : murs et clôture
	var W = PC.world
	for d in [Vector2(0, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(0.7, -0.7)]:
		P.teleport(0.5, -12.5)
		P.bot_move = {"x": d.x, "z": d.y, "run": true}
		await wait(6.0)
		P.bot_move = null
		var p: Vector3 = P.pos
		check("jardin : limite (%s)" % str(d), p.x > W.GARDEN.x0 and p.x < W.GARDEN.x1 and p.z > W.GARDEN.z0 and P.zone == "garden", "position %.2f, %.2f" % [p.x, p.z])
	# arrosoir, puits, arrosage, plantation, croissance, récolte
	var can: Item = PC.garden.can
	await use(can.entry)
	check("jardin : arrosoir pris", P.held == can)
	await use("well")
	check("jardin : arrosoir rempli au puits", can.data.water > 0)
	await use("plot3")
	check("jardin : parcelle arrosée", PC.G.garden[3].watered)
	await key("drop")
	var seeds0: int = PC.G.stock.graine_baie
	await use("plot4")
	check("jardin : choix de la graine", PC.ui.overlay == "choose")
	var idx := -1
	for i in range(PC.ui.choose_opts.size()):
		if PC.ui.choose_opts[i].value == "graine_baie":
			idx = i
	PC.ui.choose_index(idx)
	await wait(0.3)
	check("jardin : graine plantée", PC.G.garden[4].species == "baie" and PC.G.stock.graine_baie == seeds0 - 1)
	await use(can.entry)
	if can.data.water <= 0:
		await use("well")
	await use("plot4")
	await key("drop")
	check("jardin : jeune pousse arrosée", PC.G.garden[4].watered)
	var grown := await until(func(): return PC.G.garden[4].stage >= 3, Data.SPECIES.baie.stage_time * 3.0 + 20.0)
	check("jardin : croissance visible jusqu'à maturité", grown, "stade %d" % PC.G.garden[4].stage)
	var b0: int = PC.G.stock.baie
	await use("plot4")
	check("jardin : récolte (baies + graine rendue)", PC.G.stock.baie > b0 and PC.G.stock.graine_baie == seeds0, "baies %d → %d, graines %d" % [b0, PC.G.stock.baie, PC.G.stock.graine_baie])
	# greffoir : menthe + piment → graine ardente ; champignon + mousse → graine de lichen
	PC.G.stock.menthe = maxi(PC.G.stock.menthe, 1)
	PC.G.stock.piment = maxi(PC.G.stock.piment, 1)
	await use("grafter")
	var pick := func(v: String) -> void:
		for i in range(PC.ui.choose_opts.size()):
			if PC.ui.choose_opts[i].value == v:
				PC.ui.choose_index(i)
				return
	pick.call("menthe")
	await wait(0.2)
	pick.call("piment")
	await wait(3.0)
	check("greffoir : menthe + piment → graine ardente", PC.G.stock.graine_ardente >= 1, "graines ardentes %d" % PC.G.stock.graine_ardente)
	PC.G.stock.champignon = maxi(PC.G.stock.champignon, 1)
	PC.G.stock.mousse = maxi(PC.G.stock.mousse, 1)
	await use("grafter")
	pick.call("champignon")
	await wait(0.2)
	pick.call("mousse")
	await wait(3.0)
	check("greffoir : champignon + mousse → spores de lichen", PC.G.stock.graine_lichen >= 1, "spores %d" % PC.G.stock.graine_lichen)


## Se refaire : 0 écu, aucun ingrédient, aucune fiole, aucune bouteille vide → jardin + réserve de secours → vente
func t_recover() -> void:
	quiet_world()
	var G := PC.G
	G.money = 0
	for k in Data.ING_ORDER:
		G.stock[k] = 0
	G.stock.fiole = 0
	for it in PC.items.all.duplicate():
		if it.type == "bottle":
			PC.items.remove(it)
	PC.items.refresh_stock_views()
	note("départ : 0 écu, aucun ingrédient, aucune fiole ni bouteille (graines et jardin de départ conservés)")
	# jardin : arroser la mousse (parcelle 3), attendre la maturité de la racine (1) et de la mousse (3)
	var can: Item = PC.garden.can
	await use(can.entry)
	await use("well")
	await use("plot3")
	await key("drop")
	var ripe := await until(func(): return G.garden[1].stage >= 3 and G.garden[3].stage >= 3, 200.0)
	check("se refaire : racine et mousse mûrissent sans dépenser", ripe, "stades %d / %d" % [G.garden[1].stage, G.garden[3].stage])
	await use("plot1")
	await use("plot3")
	check("se refaire : récolte gratuite", G.stock.racine >= 1 and G.stock.mousse >= 1 and G.money == 0, "racine %d, mousse %d" % [G.stock.racine, G.stock.mousse])
	var pot := await brew("soin")
	check("se refaire : potion de soin brassée avec une fiole de secours", not pot.is_empty() and pot.quality != "ruined", str(pot.get("quality", "—")))
	var n: NPC = PC.game.spawn_free_customer("soin")
	await until(func(): return n.state in ["waitService", "waiting"], 60.0)
	PC.npcs.accept(n)
	await take_bottle("soin")
	await use(n)
	while PC.ui.dialog_active():
		PC.ui.advance()
		await wait(0.2)
	check("se refaire : la vente remet de l'argent en caisse", G.money > 0, "argent %d écus" % G.money)

## Améliorations : l'inspecteur de la guilde vient proposer chaque palier ; achat sur place ou plus tard au registre
func t_upgrades() -> void:
	quiet_world()
	var G := PC.G
	G.money = 400
	# 1) rénovation : proposée sur place, achetée dans la conversation
	G.good = 5
	PC.game.check_upgrades()
	var asked := await until(func(): return PC.ui.dialog_active() and PC.ui.dlg.choosing, 90.0)
	check("améliorations : l'inspecteur vient proposer la rénovation (5 bonnes livraisons)", asked, PC.ui.dialog_text())
	var m0: int = G.money
	PC.ui.dialog_choose(0)
	await wait(0.5)
	while PC.ui.dialog_active():
		PC.ui.advance()
		await wait(0.3)
	check("améliorations : rénovation payée une fois et visible (étagère haute)", G.upgrades.renovation and G.money == m0 - 50 and PC.items.rack_upper.visible, "argent %d → %d" % [m0, G.money])
	check("améliorations : places supplémentaires du râtelier utilisables", _any_rack_up_enabled())
	# 2) achat du bâtiment : remis à plus tard, puis acheté au registre
	await wait(2.0)
	G.good = 10
	PC.game.check_upgrades()
	asked = await until(func(): return PC.ui.dialog_active() and PC.ui.dlg.choosing, 90.0)
	check("améliorations : proposition d'achat du bâtiment (10 bonnes livraisons)", asked)
	PC.ui.dialog_choose(1)   # « plus tard, au registre »
	await wait(1.0)
	while PC.ui.dialog_active():
		PC.ui.advance()
		await wait(0.3)
	check("améliorations : « plus tard » ne débite rien", not G.upgrades.ownership and G.money == m0 - 50)
	await use("ledger")
	var m1: int = G.money
	PC.ui._buy_upgrade("ownership")   # bouton « Acheter » de la ligne du registre
	await wait(0.5)
	while PC.ui.dialog_active():
		PC.ui.advance()
		await wait(0.3)
	check("améliorations : achat du bâtiment depuis le registre (plaque visible)", G.upgrades.ownership and G.money == m1 - 110 and PC.items.plaque != null and PC.items.plaque.visible, "argent %d → %d" % [m1, G.money])
	# 3) enseigne de la ville : bannières et habitants qui acclament dans la rue (décor)
	await wait(2.0)
	G.good = 15
	PC.game.check_upgrades()
	asked = await until(func(): return PC.ui.dialog_active() and PC.ui.dlg.choosing, 90.0)
	PC.ui.dialog_choose(0)
	await wait(1.0)
	var crowd_ok: bool = PC.game.crowd.size() > 0
	var crowd_out := true
	for c in PC.game.crowd:
		if PC.world.inside_shop(c.pos):
			crowd_out = false
	while PC.ui.dialog_active():
		PC.ui.advance()
		await wait(0.3)
	check("améliorations : enseigne de la ville, bannières visibles", G.upgrades.city and PC.world.city_banners.size() > 0 and PC.world.city_banners[0].visible)
	check("améliorations : la foule se rassemble dans la rue (pas dans la boutique)", crowd_ok and crowd_out)
	check("améliorations : le joueur reste dans la boutique pendant la scène", P.zone == "shop" and P.pos.z < 0.0, str(P.pos))


func _any_rack_up_enabled() -> bool:
	for e in PC.items.inters:
		if e.id.begins_with("rackUp") and e.enabled():
			return true
	return false

func t_lang() -> void:
	var fr: Dictionary = PC.lang_tables.fr
	var de: Dictionary = PC.lang_tables.de
	var only_fr := []
	var only_de := []
	for k in fr:
		if not de.has(k):
			only_fr.append(k)
	for k in de:
		if not fr.has(k):
			only_de.append(k)
	check("langues : mêmes clés en français et en allemand", only_fr.is_empty() and only_de.is_empty(), "%d / %d clés ; FR seul : %s ; DE seul : %s" % [fr.size(), de.size(), str(only_fr), str(only_de)])
	var empty := []
	for k in fr:
		if str(fr[k]).strip_edges() == "" or str(de[k]).strip_edges() == "":
			empty.append(k)
	check("langues : aucun texte vide", empty.is_empty(), str(empty))
	var need := []
	for rid in Data.RECIPE_ORDER:
		need.append_array(["rec_" + rid, "rec_" + rid + "_fx"])
	for k in Data.ING:
		need.append("ing_" + k)
	for k in Data.ITEMS:
		need.append("item_" + k)
	for k in Data.SPECIES:
		need.append("species_" + k)
	for s in Data.SPELLS:
		need.append_array(["sp_" + s.id, "sp_" + s.id + "_d", "sp_" + s.id + "_ph"])
	var miss := []
	for k in need:
		if not fr.has(k) or not de.has(k):
			miss.append(k)
	check("langues : noms de toutes les recettes, ingrédients, espèces, sorts", miss.is_empty(), str(miss))
	var story := RegEx.create_from_string("(?i)(éliane|eliane|maëlle|vesna|soren|médaillon|medaillon|expédition|expedition|forêt|souvenirs|erinnerung|mutter|\\bmère\\b)")
	var hits := []
	for k in fr:
		if story.search(JSON.stringify(fr[k])) or story.search(JSON.stringify(de[k])):
			hits.append(k)
	check("langues : aucune trace de l'histoire (Éliane, mère, médaillon, expédition, forêt…)", hits.is_empty(), str(hits))
	# toutes les clés écrites en dur dans les scripts (ts("…"), t("…"), T("…"), tl("…")) existent dans les deux langues
	var rx := RegEx.create_from_string(r'\b(?:ts|tl|t|T)\(\s*"([a-zA-Z0-9_]+)"')
	var keys := {}
	var stack := ["res://game"]
	while stack.size() > 0:
		var d: String = stack.pop_back()
		for sub in DirAccess.get_directories_at(d):
			stack.append(d.path_join(sub))
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd") and f != "tests.gd":
				for m in rx.search_all(FileAccess.get_file_as_string(d.path_join(f))):
					if not m.get_string(1).ends_with("_"):   # préfixe d'une clé composée (« rec_ » + id) : vérifié par la liste ci-dessus
						keys[m.get_string(1)] = f
	var absent := []
	for k in keys:
		if not fr.has(k) or not de.has(k):
			absent.append(k + " (" + keys[k] + ")")
	check("langues : les %d clés écrites dans les scripts existent en FR et en DE" % keys.size(), absent.is_empty(), str(absent))
	var lang0: String = PC.prefs.lang
	PC.prefs.lang = "de"
	PC.ui.open_pause()
	await frames(5)   # (pas wait() : le temps de jeu est arrêté pendant la pause)
	check("langues : l'interface passe en allemand", PC.ts("menu_resume") == de.menu_resume)
	PC.ui.close_overlay()
	PC.prefs.lang = lang0


func t_gameover() -> void:
	quiet_world()
	stock_for_tests()
	await brew("lumiere")
	PC.G.bad = 4
	var n: NPC = PC.game.spawn_free_customer("soin")
	await until(func(): return n.state in ["waitService", "waiting"], 60.0)
	PC.npcs.accept(n)
	await take_bottle("lumiere")
	await use(n)
	while PC.ui.dialog_active():
		PC.ui.advance()
		await wait(0.2)
	var over := false
	var end: float = PC.time + Data.ECON.complaint_delay + 160.0
	while PC.time < end:
		await get_tree().process_frame
		if PC.ui.dialog_active():
			PC.ui.advance()
		if PC.game.over:
			over = true
			break
	check("Game Over : 5 plaintes → représailles puis fin de partie", over, "plaintes %d, mode %s" % [PC.G.bad, PC.game.mode()])
	await wait(3.0)
	check("Game Over : écran avec les causes", PC.ui.overlay == "gameover")
	PC.ui._go_restart()
	await wait(1.0)
	check("Game Over : recommencer remet une partie neuve", not PC.game.over and PC.G.bad == 0 and PC.G.money == Data.ECON.start_money)


# ------------------------------------------------------------------ Captures et performances (avec affichage)
func shot(name: String) -> void:
	await frames(3)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var dir := shot_dir if shot_dir != "" else "user://shots"
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(name + ".png")
	img.save_png(path)
	log_line("capture : " + ProjectSettings.globalize_path(path))


func look_from(x: float, z: float, at: Vector3) -> void:
	P.teleport(x, z)
	P.look_at_point(at)
	await wait(0.6)


func t_shots() -> void:
	quiet_world()
	PC.ui.root.visible = true
	await wait(2.0)
	await look_from(-0.5, -5.0, Vector3(0, 1.4, 0))
	await shot("01_interieur_volets_fermes")
	PC.items.open_shutter(PC.items.shutters[0])
	PC.items.open_shutter(PC.items.shutters[1])
	await wait(2.5)
	await shot("02_interieur_volets_ouverts")
	await look_from(-2.6, -1.4, Vector3(-2.6, 1.5, 3.0))
	await shot("03_rue_par_la_fenetre")
	await look_from(0.0, -1.3, Vector3(0, 1.4, 6.0))
	await wait(1.0)
	await shot("04_rue_par_la_porte_ouverte")
	await look_from(-3.0, -4.6, Vector3(-3.0, 1.0, -6.3))
	await shot("05_etabli_armoire")
	await look_from(2.6, -3.0, Vector3(0, 1.0, -5.8))
	await shot("06_chaudron")
	await look_from(2.2, -9.2, Vector3(0.5, 0.6, -13.0))
	await shot("07_jardin")
	await look_from(3.5, -2.5, Vector3(4.72, 1.55, -1.6))
	await shot("08_mur_est")
	# interface : objet en main + étape de recette, grimoire, registre, dialogue de commande, aide, allemand
	await look_from(-0.5, -5.0, Vector3(0, 1.4, 0))
	await select_recipe("soin")
	await take_tool("jug")
	await look_from(-0.5, -4.6, Vector3(0, 0.9, -5.8))
	await shot("09_hud_cruche_en_main")
	PC.ui.open_book("")
	await wait(0.5)
	await shot("10_grimoire")
	PC.ui.close_overlay()
	PC.ui.open_ledger()
	await wait(0.5)
	await shot("11_registre")
	PC.ui._crate_add("potion_soin", 2)
	PC.ui._crate_add("cristal", 1)
	PC.ui._crate_tab("potions")
	await wait(0.3)
	await shot("11b_registre_potions")
	PC.ui._crate_tab("seeds")
	await wait(0.3)
	await shot("11c_registre_graines")
	PC.ui.close_overlay()
	await drop()
	var n: NPC = PC.game.spawn_free_customer("lumiere")
	await until(func(): return n.state in ["waitService", "waiting"], 60.0)
	await use(n)
	await wait(0.6)
	await shot("12_dialogue_commande")
	PC.ui.dialog_choose(0)
	await wait(0.5)
	PC.ui.open_help()
	await frames(20)   # l'aide met en pause : pas de temps de jeu
	await shot("13_aide")
	PC.ui.close_overlay()
	PC.prefs.lang = "de"
	PC.ui.open_book("")
	await wait(0.5)
	await shot("14_grimoire_allemand")
	PC.ui.close_overlay()
	PC.prefs.lang = "fr"
	check("captures enregistrées", true, shot_dir)


func t_perf() -> void:
	if PC.args.has("novsync"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	log_line("PERF fenêtre %s, synchro verticale %s, écran %.0f Hz" % [str(DisplayServer.window_get_size()), "coupée" if DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED else "active", DisplayServer.screen_get_refresh_rate()])
	quiet_world()
	PC.game.free_t = 5.0
	PC.npcs.buyer_t = 10.0
	await wait(2.0)
	var views := [["boutique_comptoir", -0.5, -5.0, Vector3(0, 1.4, 0)], ["boutique_volets_ouverts", -0.5, -5.0, Vector3(0, 1.4, 0)],
		["rue_par_la_porte", 0.0, -1.3, Vector3(0, 1.4, 6.0)], ["jardin", 2.2, -9.2, Vector3(0.5, 0.6, -13.0)], ["mur_est", 3.5, -2.5, Vector3(4.72, 1.55, -1.6)]]
	for v in views:
		if v[0] == "boutique_volets_ouverts":
			PC.items.open_shutter(PC.items.shutters[0])
			PC.items.open_shutter(PC.items.shutters[1])
		await look_from(v[1], v[2], v[3])
		await frames(30)
		var t0 := Time.get_ticks_usec()
		var n := 0
		var worst := 0.0
		var last := t0
		while Time.get_ticks_usec() - t0 < 5000000:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			worst = maxf(worst, (now - last) / 1000.0)
			last = now
			n += 1
		var secs := (Time.get_ticks_usec() - t0) / 1000000.0
		var s: Dictionary = PC.main.perf_stats()
		log_line("PERF %s : %.1f FPS moyens sur %.1f s, image la plus lente %.1f ms, appels %d, triangles %d, objets %d, logique %.1f ms, GPU %s" % [v[0], n / secs, secs, worst, s.draw_calls, s.primitives, s.objects, s.process_ms, s.gpu])
	check("mesures de performance faites", true)


## Éclairage stable quand la caméra tourne (v6.2) — rendu requis (pas --headless) : --test=lightpan
## Bug corrigé : un voile noir plein écran (« vignette de confort ») assombrissait l'image à chaque mouvement de souris.
func _screen_lum(img: Image) -> float:
	var acc := 0.0
	var n := 0
	for x in range(int(img.get_width() * 0.3), int(img.get_width() * 0.7), 16):
		for y in range(int(img.get_height() * 0.25), int(img.get_height() * 0.6), 16):
			var c := img.get_pixel(x, y)
			acc += (c.r + c.g + c.b) / 3.0
			n += 1
	return acc / maxf(1.0, n)


func _grab() -> Image:
	await frames(2)
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func t_lightpan() -> void:
	quiet_world()
	PC.ui.root.visible = true
	await look_from(0.0, -2.6, Vector3(0, 1.4, -6.0))
	await wait(3.0)
	# 1) souris qui bouge sur place (aller-retour d'un pixel) : l'image ne doit pas s'assombrir
	var still := _screen_lum(await _grab())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var moving := 0.0
	for i in range(6):
		var ev := InputEventMouseMotion.new()
		ev.relative = Vector2(1 if i % 2 == 0 else -1, 0)
		Input.parse_input_event(ev)
		moving += _screen_lum(await _grab()) / 6.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	check("souris en mouvement : l'image ne s'assombrit pas", absf(moving - still) < 0.02, "immobile %.3f, en mouvement %.3f" % [still, moving])
	# 2) un même point du monde garde sa couleur quand on tourne la tête sur place (sans interface ni mains)
	PC.ui.root.visible = false
	for n in PC.player.find_children("*", "VisualInstance3D", true, false):
		n.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	var pts := [Vector3(-2.0, 0.02, -3.6), Vector3(2.2, 0.02, -3.4), Vector3(-4.74, 1.9, -3.0), Vector3(4.74, 1.9, -3.4), Vector3(-2.6, 2.6, -7.74)]
	var o: Vector3 = cam.global_position
	var lum := {}
	for yaw in range(0, 360, 30):
		for pitch in [-40.0, -10.0, 20.0]:
			P.look_at_point(o + Vector3(0, 0, -1).rotated(Vector3.RIGHT, deg_to_rad(pitch)).rotated(Vector3.UP, deg_to_rad(yaw)) * 3.0)
			var img: Image = await _grab()
			for i in range(pts.size()):
				if cam.is_position_behind(pts[i]):
					continue
				var sp := cam.unproject_position(pts[i]) * Vector2(img.get_size()) / get_viewport().get_visible_rect().size
				if sp.x < 8 or sp.y < 8 or sp.x > img.get_width() - 8 or sp.y > img.get_height() - 8:
					continue
				var c := img.get_pixel(int(sp.x), int(sp.y))
				if not lum.has(i):
					lum[i] = []
				lum[i].append((c.r + c.g + c.b) / 3.0)
	var worst := 0.0
	for i in lum:
		if lum[i].size() >= 3:
			worst = maxf(worst, lum[i].max() - lum[i].min())
	check("tête qui tourne : un même point garde sa luminosité", worst < 0.03, "écart max %.3f" % worst)
	PC.ui.root.visible = true


## Captures d'inspection (diagnostic visuel)
func t_inspect() -> void:
	quiet_world()
	PC.ui.root.visible = false
	await wait(1.5)
	var views := [
		["i01_porte_entree", 0.0, -2.2, Vector3(0, 0.4, 0)],
		["i02_porte_arriere", 2.2, -5.8, Vector3(2.2, 0.6, -8.0)],
		["i03_chaudron_haut", 1.6, -4.0, Vector3(0, 2.6, -5.8)],
		["i04_chaudron_dessous", 0.6, -4.9, Vector3(0, 3.4, -5.8)],
		["i05_mur_est", 2.4, -2.0, Vector3(4.75, 1.4, -1.6)],
		["i06_cote_est", 0.5, -1.5, Vector3(4.7, 1.0, -5.0)],
		["i07_rayon_vente", -2.0, -1.2, Vector3(-4.6, 0.7, -1.6)],
		["i08_armoire_ingredients", -3.0, -5.0, Vector3(-3.0, 0.8, -7.7)],
		["i09_coin_ouest", 0.5, -4.5, Vector3(-4.7, 1.0, -6.5)],
		["i10_ratelier", 0.0, -4.6, Vector3(0, 0.8, -7.6)],
	]
	for v in views:
		await look_from(v[1], v[2], v[3])
		await shot(v[0])
	PC.ui.root.visible = true
	await look_from(-2.6, -4.8, Vector3(-2.6, 0.9, -5.9))
	await take_tool("knife")
	await wait(0.5)
	await shot("i11_couteau_en_main")
	await look_from(-2.6, -4.8, Vector3(-2.95, 0.95, -5.9))
	await shot("i12_couteau_planche")
