extends Node3D
## Approvisionnement SANS sortir de la boutique (v6, remplace le marché de la ville) :
## - Dorn, marchand ambulant, ENTRE régulièrement par la porte avec sa hotte (minéraux, composants rares,
##   fioles, graines) et reste un moment près de l'entrée ;
## - une caisse de livraison se commande au registre du comptoir (frais fixes + délai) : un coursier la
##   dépose à l'intérieur, on la déballe d'un clic ;
## - réserve de secours : jamais bloqué sans fiole ni argent (2 fioles offertes, délai entre deux dons).
## Le jardin reste la source gratuite des plantes (graine rendue à chaque récolte).

const DORN := {"role": "merchant", "color": 0x6a5a3a, "seed": 3, "beard": true, "hat": 0x4a3a2a, "apron": 0x8a6a4a, "pack": 0x7a5232, "name": "Dorn"}
const COURIER := {"role": "villager", "color": 0x3a5a7a, "seed": 6, "hat": 0x3a3a3a, "name": "Courier"}

var merchant: NPC
var merchant_t := 50.0
var merchant_left := 0.0
var crate_node: Node3D
var crate_inter: Inter
var courier: NPC
var flying: Array = []    # v6.3 : objets qui s'envolent de la caisse vers leur rangement
var _gen := 0             # change à chaque nouvelle partie : un vol en cours n'ajoute rien à la partie suivante


func say(t: String, k := "info") -> void:
	PC.toast(t, k)


func setup() -> void:
	PC.on("noBottles", func(_e): emergency_bottles())
	merchant_t = Data.MERCHANT.first_visit


func reset() -> void:
	if merchant and merchant.alive:
		PC.npcs.despawn(merchant)
	merchant = null
	if courier and courier.alive:
		PC.npcs.despawn(courier)
	courier = null
	_remove_crate()
	_gen += 1
	for n in flying:
		if is_instance_valid(n):
			n.queue_free()
	flying.clear()
	merchant_t = Data.MERCHANT.first_visit


# ------------------------------------------------------------------ Marchand ambulant
func merchant_present() -> bool:
	return merchant != null and merchant.alive and merchant.state == "selling"


func spawn_merchant() -> NPC:
	if merchant and merchant.alive:
		return merchant
	var n: NPC = PC.npcs.spawn(DORN, PC.world.spots.streetW, "merchant")
	n.name = "Dorn"
	n.char_id = "dorn"
	n.state = "arriving"
	merchant = n
	var arrived := func(x: NPC) -> void:
		x.state = "selling"
		x.face(Vector3(-1.0, 0, -3.0))
		x.c.set_anim("wave")
		x.c.set_bubble("✦", Color(0.63, 0.38, 0.1))
		merchant_left = Data.MERCHANT.stay
		PC.ev("merchant", {"phase": "arrived", "pos": x.pos})
		say(PC.ts("msg_merchantHere"), "info")
	PC.npcs.go_to(n, PC.world.spots.merchantSpot, arrived, Vector3(-1.0, 0, -3.0))
	n.label_fn = func(_held): return PC.ts("lbl_merchant") if n.state == "selling" else ""
	n.click_fn = func(_held):
		if n.state == "selling":
			open_merchant()
	n.tick_fn = func(_dt: float) -> void:
		if n.state == "selling" and n.path.is_empty() and n.c.anim != "wave":
			n.c.set_anim("talk" if sin(PC.time * 0.6) > 0.6 else "idle")
	return n


func open_merchant() -> void:
	if not merchant_present():
		return
	merchant.c.set_anim("talk")
	PC.ui.shop_open(PC.ts("shop_title"), Data.MERCHANT.goods, buy_merchant)
	PC.ev("merchant", {"phase": "talk"})


func buy_merchant(good: Dictionary) -> bool:
	if not merchant_present():
		return false
	if PC.G.money < good.price:
		say(PC.ts("msg_noMoney", {"p": good.price, "m": PC.G.money}) + " " + PC.ts("msg_noMoneyHelp"), "warn")
		PC.ev("buyFail", {"good": good})
		return false
	PC.game.add_money(-good.price, "buy")
	PC.game.inv_add(good.id, good.qty, "buy")
	PC.G.stats.merchant += 1
	var nm := PC.item_name(good.id) + (" ×" + str(good.qty) if good.qty > 1 else "")
	PC.ev("buy", {"good": good, "pos": merchant.pos + Vector3(0, 1.2, 0)})
	say(PC.ts("msg_bought", {"n": nm, "p": good.price, "m": PC.money_text()}), "good")
	merchant.c.set_anim("give")
	_coins(merchant.pos + Vector3(0, 1.15, 0), mini(4, maxi(1, ceili(good.price / 3.0))))
	return true


func _coins(to: Vector3, n: int) -> void:
	var from: Vector3 = PC.player.hand_world()
	for i in range(n):
		var spawn_coin := func():
			var c := Mk.mi(self, Mk.cyl(0.018, 0.018, 0.005, 12), Mk.mat(0xe8c050, {"metal": 0.8, "rough": 0.3}), from, Vector3.ZERO, Vector3.ONE, false)
			PC.move_to(c, to, 0.42, func(): c.queue_free(), 0.18)
		PC.after(i * 0.07, spawn_coin, "game")


func _merchant_leave() -> void:
	if merchant == null or not merchant.alive:
		return
	merchant.state = "leaving"
	merchant.c.set_bubble("")
	PC.ui.shop_close_if(PC.ts("shop_title"))
	say(PC.ts("msg_merchantLeaves"), "info")
	PC.npcs.leave(merchant)


# ------------------------------------------------------------------ Caisse de livraison commandée au registre
func crate_cost(lines: Array) -> int:
	var total: int = Data.CRATE.fee
	for l in lines:
		total += l.price * l.get("n", 1)
	return total


func order_crate(lines: Array) -> bool:
	var g := PC.G
	if lines.is_empty():
		return false
	if g.supply.crate != null:
		say(PC.ts("msg_crateAlready"), "warn")
		return false
	var cost := crate_cost(lines)
	if g.money < cost:
		say(PC.ts("msg_noMoney", {"p": cost, "m": g.money}), "warn")
		return false
	PC.game.add_money(-cost, "crate")
	g.supply.crate = {"lines": lines.duplicate(true), "due": PC.time + Data.CRATE.delay, "state": "ordered"}
	g.stats.crates += 1
	say(PC.ts("msg_crateOrdered", {"s": roundi(Data.CRATE.delay), "p": cost}), "good")
	PC.ev("crate", {"phase": "ordered"})
	return true


func _deliver_crate() -> void:
	var g := PC.G
	g.supply.crate.state = "coming"
	var n: NPC = PC.npcs.spawn(COURIER, PC.world.spots.streetE, "courier")
	n.name = PC.ts("courier")
	courier = n
	var box := Mk.node(n.c.arm_r.hand, Vector3(-0.2, 0.05, 0.25))
	Mk.mi(box, Mk.box(0.5, 0.32, 0.36), Mk.mat(0x9a7048))
	var gen := _gen
	var dropped := func(x: NPC) -> void:
		# v6.3 : il pose la caisse SUR le comptoir (elle glisse de ses mains jusqu'au plateau)
		x.c.set_anim("give")
		box.reparent(self)
		var on_counter := func():
			if is_instance_valid(box):
				box.queue_free()
			if gen != _gen or PC.G.supply.get("crate") == null:
				return
			_place_crate()
			x.c.set_anim("wave")
			say(PC.ts("msg_crateArrived"), "good")
			PC.ev("crate", {"phase": "arrived", "pos": PC.world.spots.crateDrop})
			PC.after(1.2, func(): PC.npcs.leave(x), "game")
		PC.move_to(box, PC.world.spots.crateDrop + Vector3(0, 0.16, 0), 0.5, on_counter, 0.15)
	PC.npcs.go_to(n, PC.world.spots.courierStand, dropped, PC.world.spots.crateDrop)


func _place_crate() -> void:
	_remove_crate()
	PC.G.supply.crate.state = "arrived"
	crate_node = Mk.node(self, PC.world.spots.crateDrop)
	Mk.mi(crate_node, Mk.box(0.5, 0.32, 0.36), Mk.mat(0x9a7048), Vector3(0, 0.16, 0))
	for x in [-0.2, 0.2]:
		Mk.mi(crate_node, Mk.box(0.04, 0.33, 0.37), Mk.mat(0x6a4a2a), Vector3(x, 0.16, 0))
	Mk.proxy(crate_node, Mk.box_shape(0.6, 0.45, 0.45), Vector3(0, 0.2, 0))
	crate_inter = PC.items.inter("deliveryCrate", crate_node, 2.0, func(_h): return PC.ts("lbl_unpackCrate"), func(_h): unpack_crate())


func unpack_crate() -> void:
	var c = PC.G.supply.crate
	if c == null or c.state != "arrived":
		return
	# v6.3 : ouverture magique — chaque objet sort de la caisse et s'envole tout seul jusqu'à son rangement
	# (bocal de l'ingrédient, coffret à graines, caisse à fioles, étagère à potions). Le stock augmente à l'arrivée.
	var from: Vector3 = crate_node.global_position + Vector3(0, 0.3, 0)
	var out := []
	var jobs := []   # [fabrique du modèle, destination, à l'arrivée]
	var free_slots: Array = PC.items.rack_slots.filter(func(s): return s.item == null and s.enabled())
	var k := 0
	for l in c.lines:
		var id: String = l.id
		var q: int = l.qty * l.get("n", 1)
		out.append(PC.item_name(id) + " ×" + str(q))
		if id.begins_with("potion_"):
			for i in range(q):
				var slot = free_slots[k] if k < free_slots.size() else null
				jobs.append({"potion": id.substr(7), "slot": slot, "k": k})
				k += 1
			continue
		var vis := mini(q, 3)   # au plus 3 objets volants par ligne ; le stock est réparti entre eux
		for i in range(vis):
			var share: int = q / vis + (1 if i < q % vis else 0)
			jobs.append({"id": id, "n": share})
	var step := minf(0.14, 4.0 / maxf(1.0, jobs.size()))
	for i in range(jobs.size()):
		var j: Dictionary = jobs[i]
		if j.has("potion"):
			_fly_potion(j.potion, j.slot, j.k, from, i * step)
		else:
			_fly_stock(j.id, j.n, from, i * step)
	PC.G.supply.crate = null
	PC.items.fx_sparkle(from + Vector3(0, 0.1, 0), 0xffe9a0, 28)
	PC.ev("crate", {"phase": "unpacked", "pos": crate_node.global_position})
	_remove_crate()
	say(PC.ts("msg_crateUnpacked", {"n": ", ".join(PackedStringArray(out))}), "magic")


## Où se range un article du stock
func store_pos(id: String) -> Vector3:
	for J in PC.items.jars:
		if J.id == id:
			return J.g.global_position + Vector3(0, 0.22, 0)
	if id.begins_with("graine_") and PC.items.seed_box:
		return PC.items.seed_box.global_position + Vector3(0, 0.62, 0)
	return PC.world.CRATE + Vector3(0, 0.3, 0)   # fioles : caisse à bouteilles


func _fly_stock(id: String, n: int, from: Vector3, delay: float) -> void:
	var gen := _gen
	var go := func():
		if gen != _gen:
			return
		var node := Node3D.new()
		add_child(node)
		node.global_position = from
		var m: Node3D = PC.items.ing_model(id, "whole") if Data.ING.has(id) else (PC.items.build_bottle("round", false) if id == "fiole" else PC.items.seed_model(id))
		node.add_child(m)
		flying.append(node)
		var to := store_pos(id)
		var landed := func():
			flying.erase(node)
			if is_instance_valid(node):
				node.queue_free()
			if gen != _gen:
				return
			PC.game.inv_add(id, n, "crate")
			PC.items.fx_sparkle(to, Data.ING.get(id, Data.ITEMS.get(id, {})).get("color", 0xffe9a0), 8)
		var spin := func(kk: float) -> void:
			if is_instance_valid(node):
				node.rotation.y = kk * 12.0   # tourne sur lui-même pendant le vol
		PC.tween(1.1, spin, null, "game")
		PC.move_to(node, to, 1.1, landed, 0.9)
	PC.after(delay, go, "game")


func _fly_potion(rid: String, slot, k: int, from: Vector3, delay: float) -> void:
	var gen := _gen
	var go := func():
		if gen != _gen:
			return
		var it: Item = _deliver_potion(rid, k, from)
		if it == null:
			return
		var to: Vector3 = slot.pos + Vector3(0, slot.opts.get("dy", 0.0), 0) if slot != null else it.obj.global_position
		it.obj.global_position = from
		var landed := func():
			if gen != _gen or it.dead:
				return
			if slot != null and slot.item == null:
				slot.put(it)
			elif not PC.items.rack_store(it):
				PC.items.place_world(it, PC.world.spots.crateDrop + Vector3(-0.45 + (k % 5) * 0.16, 0.01, 0.0))
			PC.items.fx_sparkle(to + Vector3(0, 0.15, 0), 0xffe9a0, 8)
		PC.move_to(it.obj, to, 1.2, landed, 0.9)
	PC.after(delay, go, "game")


## v6.3 : potion finie commandée → bouteille bouchée (elle s'envole ensuite vers l'étagère à potions)
func _deliver_potion(rid: String, _k: int, at: Vector3) -> Item:
	var r := Data.recipe(rid)
	if r.is_empty():
		return null
	var pot := {"id": PC.uid("pot"), "recipe": rid, "quality": "good", "color": r.color, "inclusion": r.inclusion}
	return PC.items.create("bottle", {"shape": "round", "corked": true, "potion": pot, "level": 1.0}, at)


func _remove_crate() -> void:
	if crate_inter:
		PC.items.unreg(crate_inter)
		crate_inter = null
	if crate_node and is_instance_valid(crate_node):
		crate_node.queue_free()
	crate_node = null


# ------------------------------------------------------------------ Réserve de secours
func emergency_bottles() -> bool:
	var g := PC.G
	if g.stock.get("fiole", 0) > 0:
		return false
	for it in PC.items.all:
		if it.type == "bottle" and it.data.get("potion") == null and it.holder != "npc":
			return false
	if g.money >= Data.CRATE.fee + 4:
		return false
	if PC.time - g.supply.get("emergency_at", -999.0) < Data.EMERGENCY_BOTTLES.cooldown:
		return false
	g.supply.emergency_at = PC.time
	PC.game.inv_add("fiole", Data.EMERGENCY_BOTTLES.qty, "emergency")
	say(PC.ts("msg_emergencyBottles", {"n": Data.EMERGENCY_BOTTLES.qty}), "magic")
	return true


func update(dt: float) -> void:
	var g := PC.G
	if PC.game.mode() == "normal" or PC.game.mode() == "conversation":
		if merchant == null or not merchant.alive:
			merchant = null
			if PC.game.mode() == "normal" and not PC.game.sales_blocked():
				merchant_t -= dt
				if merchant_t <= 0:
					merchant_t = PC.rand(Data.MERCHANT.every[0], Data.MERCHANT.every[1])
					spawn_merchant()
		elif merchant.state == "selling":
			if not (PC.ui.shop_is_open() or PC.ui.dialog_active()):
				merchant_left -= dt
			if merchant_left <= 0:
				_merchant_leave()
	var c = g.supply.get("crate")
	if c != null and c.state == "ordered" and PC.time >= c.due and PC.game.mode() == "normal":
		_deliver_crate()
	elif c != null and c.state == "arrived" and crate_node == null:
		_place_crate()
