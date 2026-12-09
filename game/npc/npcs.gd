extends Node3D
## Habitants et clients (port de customers.js) : gestion des PNJ, emplacements d'attente réservés
## (jamais deux personnages au même endroit), trajets qui ENTRENT par la porte d'entrée, passants de la rue
## (décor vu par les fenêtres), clients à commande (aucune urgence avant acceptation), acheteurs du rayon
## (réservation d'UNE bouteille réellement disponible, paiement unique par transaction), livraisons
## (identifiant de transaction, un seul compteur, une seule fois), retours différés des clients lésés.

var list: Array = []
var customers: Array = []
var passers: Array = []
var occ := {}
var buyer_t := 12.0
var order_seq := 0
var animals: Array = []
const COUNTER_FACE := Vector3(-1.2, 0, -4)


func SP() -> Dictionary:
	return PC.world.spots


func say(t: String, k := "info") -> void:
	PC.toast(t, k)


func spawn(d: Dictionary, p: Vector3, kind := "npc") -> NPC:
	var n := NPC.new(d, p, self)
	n.kind = kind
	n.name = d.get("name", "")
	list.append(n)
	Mk.proxy(n.c, Mk.cyl_shape(0.38, 1.85), Vector3(0, 0.92, 0))
	var e := Inter.new()
	e.id = n.id
	e.node = n.c
	e.reach = 3.0
	e.npc = n
	e.label_fn = func(held):
		if n.label_fn.is_valid():
			return n.label_fn.call(held)
		return PC.ts("lbl_talk", {"n": n.name}) if n.name != "" else ""
	e.click_fn = func(held):
		if n.click_fn.is_valid():
			n.click_fn.call(held)
	e.enabled_fn = func(): return n.alive and n.c.visible
	n.entry = PC.items.reg(e)
	return n


## Personnage parti : on lâche ses fonctions anonymes (cycles de références) une fois l'image terminée
func _forget_npc(n: NPC) -> void:
	n.on_arrive = Callable()
	n.tick_fn = Callable()
	n.label_fn = Callable()
	n.click_fn = Callable()
	n.entry = null


func despawn(n: NPC) -> void:
	if n == null or not n.alive:
		return
	n.remove()
	PC.items.unreg(n.entry)
	_forget_npc.call_deferred(n)
	list.erase(n)
	customers.erase(n)
	passers.erase(n)
	free_spot(n)
	if n.carry:
		PC.items.remove(n.carry)
		n.carry = null


func by_char(id: String) -> NPC:
	for n in list:
		if n.char_id == id and n.alive:
			return n
	return null


func update(dt: float) -> void:
	for n in list.duplicate():
		if not n.alive:
			continue
		n.update(dt, list)
		if n.tick_fn.is_valid():
			n.tick_fn.call(dt)
	for a in animals:
		a.call(dt, PC.time)


# ------------------------------------------------------------------ Emplacements réservés
func claim(n: NPC, names: Array) -> String:
	for s in names:
		if not occ.has(s):
			free_spot(n)
			occ[s] = n.id
			n.spot = s
			return s
	return ""


func free_spot(n: NPC) -> void:
	if n.spot != "" and occ.get(n.spot, "") == n.id:
		occ.erase(n.spot)
	n.spot = ""


func inside(p: Vector3) -> bool:
	return PC.world.inside_shop(p)


## Trajet vers un repère : on entre et on sort UNIQUEMENT par la porte d'entrée (côté rue)
func route(n: NPC, dest: Vector3) -> Array:
	var pts := []
	var dest_in := inside(dest)
	var cur_in := inside(n.pos)
	var S := SP()
	if not cur_in and dest_in:
		pts.append_array([S.shopFront, S.doorOut, S.doorIn])
	if cur_in and not dest_in:
		pts.append_array([S.doorIn, S.doorOut, S.shopFront])
	pts.append(dest)
	return pts


func go_to(n: NPC, dest: Vector3, cb := Callable(), face = null) -> void:
	var arrive := func(x: NPC) -> void:
		if face != null:
			x.face(face)
		if cb.is_valid():
			cb.call(x)
	n.walk(route(n, dest), arrive)


func leave(n: NPC, cb := Callable()) -> void:
	free_spot(n)
	var S := SP()
	var exit: Vector3 = PC.pick([S.streetW, S.streetE])
	n.state = "leaving"
	n.c.set_bubble("")
	var done := func(x: NPC) -> void:
		if cb.is_valid():
			cb.call(x)
		despawn(x)
	go_to(n, exit, done)


# ------------------------------------------------------------------ Rue : passants (décor vu par les fenêtres et la porte), pigeons, chat
func setup_street() -> void:
	var pdefs := [
		{"role": "villager", "color": 0x9a4a3a, "seed": 1, "hat": 0x6a5a3a},
		{"role": "villager", "color": 0x4a6a9a, "seed": 4, "skirt": 0x5a4a8a, "long": true},
		{"role": "villager", "color": 0x7a8a3a, "seed": 6},
		{"role": "villager", "color": 0x8a5a8a, "seed": 7, "skirt": 0x8a3a4a, "bun": true},
		{"role": "villager", "color": 0x3a6a8a, "seed": 2, "hat": 0x2a3a5a},
		{"role": "merchant", "color": 0xa86a4a, "seed": 5, "apron": 0xe8dcc0, "skirt": 0x6a3a2a},
	]
	var loop: Array = PC.world.street_loop
	for i in range(pdefs.size()):
		var d: Dictionary = pdefs[i]
		d.shadows = false
		var start: Vector3 = loop[(i * 2) % loop.size()]
		var n := spawn(d, start, "passer")
		n.speed = 1.1 + i * 0.08
		n.loop_i = (i * 2) % loop.size()
		n.state = "stroll"
		n.name = PC.ts("passer")
		n.click_fn = func(_h): PC.ev("talkPasser", {"n": n})
		n.tick_fn = func(dt: float) -> void: _passer_tick(n, dt, loop)
		passers.append(n)
	# vendeurs immobiles derrière les étals de la rue (décor)
	var stall_x := [-10.0, -4.0, 2.5, 8.5]
	for i in range(stall_x.size()):
		var sd := {"role": "merchant", "color": [0x5a7a3a, 0x3a5a8a, 0x6a3a7a, 0x9a5a2a][i], "seed": 3 + i, "apron": 0xe8dcc0, "shadows": false}
		if i % 2:
			sd.hat = 0x6a5a3a
		var v := spawn(sd, Vector3(stall_x[i], 0, 9.05), "stallkeeper")
		v.yaw = PI
		v.name = PC.ts("passer")
		v.click_fn = func(_h): PC.ev("talkPasser", {"n": v})
		v.tick_fn = func(_dt: float) -> void: v.c.set_anim("talk" if sin(PC.time * 0.4 + v.pos.x) > 0.5 else "idle")
	_animals()


func _passer_tick(n: NPC, dt: float, loop: Array) -> void:
	if n.state != "stroll" or n.path.size() > 0:
		return
	n.wait -= dt
	if n.wait > 0:
		return
	n.loop_i = (n.loop_i + 1) % loop.size()
	var tgt: Vector3 = loop[n.loop_i] + Vector3((randf() - 0.5) * 1.2, 0, (randf() - 0.5) * 1.2)
	var arrive := func(x: NPC) -> void:
		x.wait = 2.0 + randf() * 3.0 if randf() < 0.3 else 0.0
		if x.wait > 0:
			x.c.set_anim("observe" if randf() < 0.5 else "talk")
			# méfiance après les plaintes : les passants regardent la boutique
			if PC.G.get("flags", {}).get("streetWary", false):
				x.face(Vector3(0, 0, 0))
		PC.ev("passerPause", {"n": x})
	n.walk([tgt], arrive)


func _animals() -> void:
	var fur := func(c: int) -> StandardMaterial3D: return Mk.mat(c, {"rough": 1.0})
	# pigeons dans la rue
	for i in range(3):
		var g := Mk.node(self, Vector3(-1.5 + i * 1.3, 0, 6.6 + (i % 2)))
		Mk.mi(g, Mk.sph(0.07, 8, 6), fur.call(0x8a8a9a), Vector3(0, 0.08, 0), Vector3.ZERO, Vector3(1, 0.9, 1.3), false)
		var h := Mk.mi(g, Mk.sph(0.04, 8, 6), fur.call(0x6a6a8a), Vector3(0, 0.15, 0.07), Vector3.ZERO, Vector3.ONE, false)
		var st := {"t": float(i), "peck": 0.0}
		var upd := func(dt: float, _time: float) -> void:
			st.t -= dt
			if st.t <= 0:
				st.t = 0.6 + randf() * 2.0
				st.peck = 0.25
				g.rotation.y = randf() * 6.0
			st.peck = maxf(0.0, st.peck - dt)
			h.position.y = 0.15 - (0.06 if st.peck > 0 else 0.0)
		animals.append(upd)
	# chat endormi sur un tonneau
	var cat := Mk.node(self, Vector3(-6.2, 0.95, 9.8))
	Mk.mi(cat, Mk.sph(0.16, 10, 8), fur.call(0xd8823a), Vector3.ZERO, Vector3.ZERO, Vector3(1.3, 0.6, 0.9), false)
	Mk.mi(cat, Mk.sph(0.08, 10, 8), fur.call(0xd8823a), Vector3(0.17, 0.02, 0), Vector3.ZERO, Vector3.ONE, false)
	var breathe := func(_dt: float, time: float) -> void: cat.scale.y = 1.0 + sin(time * 1.2) * 0.04
	animals.append(breathe)
	# oiseaux au-dessus du jardin et de la rue
	for i in range(6):
		var b := Mk.node(self)
		var bm := Mk.mat([0x3a3a4a, 0x8a5a3a, 0x4a6aa8][i % 3], {"double": true})
		Mk.mi(b, Mk.sph(0.06, 8, 6), bm, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
		var wl := Mk.mi(b, Mk.quad(0.22, 0.08), bm, Vector3(-0.1, 0, 0), Vector3(PI / 2, 0, 0), Vector3.ONE, false)
		var wr := Mk.mi(b, Mk.quad(0.22, 0.08), bm, Vector3(0.1, 0, 0), Vector3(PI / 2, 0, 0), Vector3.ONE, false)
		var c0 := Vector3(-4 + (i % 3) * 5.0, 9.0 + i, -24.0 + (i % 2) * 8.0) if i < 4 else Vector3(-6 + i * 4.0, 11.0, 8.0)
		var r := 5.0 + (i % 4) * 2.0
		var sp := 0.35 + (i % 3) * 0.1
		var ph := i * 1.7
		var fly := func(_dt: float, time: float) -> void:
			var ang := time * sp + ph
			b.position = Vector3(c0.x + cos(ang) * r, c0.y + sin(time * 0.7 + ph) * 0.8, c0.z + sin(ang) * r)
			b.rotation.y = -ang
			var f := sin(time * 14.0 + ph) * 0.7
			wl.rotation.z = f
			wr.rotation.z = -f
		animals.append(fly)


# ------------------------------------------------------------------ Clients à commande
func make_order(recipe: String, pay: int, extra := {}) -> Dictionary:
	order_seq += 1
	var o := {"id": "ord-%d-%s" % [order_seq, PC.uid("o").right(4)], "recipe": recipe, "pay": pay, "state": "pending", "patience": Data.ECON.order_patience, "accepted_at": 0.0}
	o.merge(extra, true)
	return o


func spawn_customer(d: Dictionary, order: Dictionary, opts := {}) -> NPC:
	var S := SP()
	var start: Vector3 = opts.get("from", S.streetW if randf() < 0.5 else S.streetE)
	var n := spawn(d, start, "customer")
	n.char_id = opts.get("char_id", "")
	n.order = order
	n.state = "arriving"
	customers.append(n)
	var sp := claim(n, ["counterA", "counterB"])
	if sp == "":
		sp = claim(n, ["waitW1", "waitW2", "waitW3"])
	if sp == "":
		despawn(n)
		return null
	var arrived := func(x: NPC) -> void:
		x.state = "waitService"
		x.face(COUNTER_FACE)
		x.c.set_bubble("!", Color(0.75, 0.22, 0.17))
		PC.ev("customerArrived", {"n": x})
	go_to(n, S[sp], arrived, COUNTER_FACE)
	n.label_fn = func(held): return _customer_label(n, held)
	n.click_fn = func(held): _customer_click(n, held)
	n.tick_fn = func(dt: float) -> void: _customer_tick(n, dt)
	return n


func _customer_label(n: NPC, held) -> String:
	var o = n.order
	if n.state in ["gather", "attack", "leaving"]:
		return ""
	if o != null and o.state == "accepted" and held and held.type == "bottle":
		return PC.ts("lbl_give", {"n": n.name, "p": PC.potion_name(held.data.get("potion"))})
	if o != null and o.state == "pending":
		return PC.ts("lbl_talkOrder", {"n": n.name})
	if o != null and o.state == "accepted":
		return PC.ts("lbl_waitingFor", {"n": n.name, "r": PC.ts("rec_" + o.recipe)})
	return PC.ts("lbl_talk", {"n": n.name})


func _customer_click(n: NPC, held) -> void:
	var o = n.order
	if PC.game.sales_blocked() and o != null and o.state != "done":
		say(PC.ts("msg_salesBlocked"), "bad")
		return
	if o != null and o.state == "pending" and n.state in ["waitService", "waiting"]:
		PC.ev("orderTalk", {"n": n})
		return
	if o != null and o.state == "accepted":
		if held and held.type == "bottle":
			deliver(n, held)
			return
		PC.ev("orderRemind", {"n": n})


func accept(n: NPC) -> bool:
	var o = n.order
	if o == null or o.state != "pending":
		return false
	if PC.game.sales_blocked():
		say(PC.ts("msg_salesBlocked"), "bad")
		return false
	o.state = "accepted"
	o.accepted_at = PC.time
	n.state = "waiting"
	n.c.set_bubble("…", Color(0.16, 0.42, 0.54))
	PC.craft.select(o.recipe, "order")
	PC.ev("orderAccepted", {"n": n, "order": o})
	if n.spot.begins_with("counter"):
		var s := claim(n, ["waitW1", "waitW2", "waitW3"])
		if s != "":
			go_to(n, SP()[s], Callable(), COUNTER_FACE)
	return true


func decline(n: NPC) -> void:
	if n.order != null:
		n.order.state = "declined"
	PC.ev("orderDeclined", {"n": n, "order": n.order})
	leave(n)


func _customer_tick(n: NPC, _dt: float) -> void:
	var o = n.order
	if n.state == "waiting" and o != null and o.state == "accepted" and o.patience > 0:
		var left: float = o.patience - (PC.time - o.accepted_at)
		if left <= 0:
			o.state = "expired"
			PC.ev("orderExpired", {"n": n, "order": o})
			say(PC.ts("msg_orderExpired", {"n": n.name}), "warn")
			n.c.set_anim("sad")
			leave(n)
	if n.path.is_empty() and n.state in ["waitService", "waiting"]:
		n.c.set_anim("observe" if sin(PC.time * 0.5 + n.pos.x) > 0.7 else "idle")


func hand_to(n: NPC, it: Item) -> void:
	if it.holder == "player":
		PC.player.release(it)
	if it.container:
		it.container.release(it)
	n.carry = it
	it.holder = "npc"
	var xf := it.obj.global_transform
	it.obj.get_parent().remove_child(it.obj)
	n.c.arm_r.hand.add_child(it.obj)
	it.obj.global_transform = xf
	it.obj.position = Vector3(0, -0.05, 0.05)
	it.obj.rotation = Vector3(PI, 0, 0)


# ------------------------------------------------------------------ Livraison : une transaction, un seul compteur, une seule fois
func deliver(n: NPC, bottle: Item) -> bool:
	var o = n.order
	if o == null or o.state != "accepted":
		return false
	if bottle.data.get("potion") == null or bottle.data.get("level", 0.0) < 0.2:
		say(PC.ts("msg_giveEmpty"), "warn")
		return false
	if PC.game.sales_blocked():
		say(PC.ts("msg_salesBlocked"), "bad")
		return false
	var G := PC.G
	var tx: String = "tx-" + o.id
	if G.tx.has(tx):
		say(PC.ts("msg_alreadyDelivered"), "warn")
		return false
	var p: Dictionary = bottle.data.potion
	var good: bool = p.recipe == o.recipe and p.quality in ["good", "perfect"]
	G.tx[tx] = {"good": good, "at": PC.time, "recipe": o.recipe, "got": p.recipe, "quality": p.quality, "who": n.name, "test": p.get("test", false)}
	o.state = "done"
	hand_to(n, bottle)
	n.c.set_anim("reach")
	n.c.set_bubble("")
	var pay := roundi(o.pay * (Data.ECON.quality_pay.get(p.quality, 1.0) if good else 1.0))
	PC.game.add_money(pay, "delivery", tx)
	G.stats.served += 1
	if good:
		G.good += 1
	else:
		G.bad += 1
		var w := {"char_id": n.char_id, "name": n.name, "def": n.def, "wanted": o.recipe, "got": p.recipe, "quality": p.quality, "tx": tx, "test": p.get("test", false)}
		G.wronged.append(w)
		G.pending_complaints.append({"tx": tx, "due": PC.time + Data.ECON.complaint_delay, "name": n.name, "char_id": n.char_id, "def": n.def, "wanted": o.recipe, "got": p.recipe})
	PC.ev("delivery", {"n": n, "order": o, "good": good, "potion": p, "pay": pay, "tx": tx})
	return true


# ------------------------------------------------------------------ Acheteurs du rayon (vente de potions déjà fabriquées)
func shelf_buyer(force := false) -> NPC:
	if PC.game.sales_blocked() or PC.game.mode() != "normal":
		return null
	for c in customers:
		if c.state.begins_with("buy"):
			return null
	var avail: Array = PC.items.shelf_available()
	var nm: String = PC.pick(Data.BUYER_NAMES)
	var d := {"role": "villager", "color": PC.pick([0x6a4a8a, 0x3a7a6a, 0x9a6a3a, 0x8a3a3a]), "seed": randi() % 9, "name": nm}
	if randf() < 0.5:
		d.skirt = 0x5a3a5a
	if randf() < 0.4:
		d.hat = 0x5a4a3a
	var S := SP()
	var n := spawn(d, S.streetE, "customer")
	customers.append(n)
	n.state = "buyArrive"
	n.name = nm
	if avail.is_empty():
		var look := func(x: NPC) -> void:
			x.c.set_anim("observe")
			x.c.set_bubble("?", Color(0.48, 0.35, 0.23))
			var go := func():
				PC.ev("bark", {"n": x, "key": "bark_shelfEmpty"})
				leave(x)
			PC.after(2.0, go, "game")
		n.walk([S.shopFrontR], look)
		return n
	var slot: Slot = PC.pick(avail)
	var it: Item = slot.item
	it.reserved = true
	n.reserve = it
	var spot_name := "standSpot" if slot.stand else "shelfSpot"
	if claim(n, [spot_name]) == "":
		it.reserved = false
		despawn(n)
		return null
	PC.ev("shelf:reserved", {"it": it, "n": n})
	var at_shelf := func(x: NPC) -> void:
		x.face(Vector3(2.5, 0, -1.2) if slot.stand else Vector3(-5, 0, -1.6))
		x.state = "buyLook"
		x.c.set_anim("observe")
		var take := func():
			if not x.alive:
				return
			if it.dead or not it.reserved or it.container != slot:
				PC.ev("bark", {"n": x, "key": "bark_gone"})
				leave(x)
				return
			x.c.set_anim("reach")
			slot.release(it)
			it.for_sale = false
			hand_to(x, it)
			PC.ev("shelf:taken", {"it": it, "n": x})
			var cs := claim(x, ["counterB", "counterA"])
			var pay_at := func(y: NPC) -> void:
				var tx: String = "shelf-" + it.id
				if not PC.G.tx.has(tx):
					var price := PC.price_of(it.data.potion)
					PC.G.tx[tx] = {"shelf": true, "price": price, "at": PC.time, "test": it.data.potion.get("test", false)}
					PC.game.add_money(price, "shelf", tx)
					PC.G.stats.sold += 1
					PC.ev("shelfSale", {"n": y, "it": it, "price": price, "tx": tx})
				y.state = "buyDone"
				y.c.set_anim("talk")
				it.reserved = false
				PC.after(1.2, func(): leave(y), "game")
			go_to(x, S[cs] if cs != "" else S.doorIn, pay_at, COUNTER_FACE)
		PC.after(2.2, take, "game")
	go_to(n, S[spot_name], at_shelf)
	return n


# ------------------------------------------------------------------ Clients lésés : retour différé
func update_complaints() -> void:
	var G := PC.G
	if PC.game.mode() != "normal" or PC.game.attack_pending:
		return
	var due = null
	for c in G.pending_complaints:
		if PC.time >= c.due:
			due = c
			break
	if due == null:
		return
	for c in customers:
		if c.state == "complain":
			return
	G.pending_complaints.erase(due)
	PC.ev("complaintDue", {"c": due})


func tick(dt: float) -> void:
	if PC.game.mode() != "normal":
		return
	buyer_t -= dt
	if buyer_t <= 0:
		buyer_t = PC.rand(Data.ECON.shelf_buyer_every[0], Data.ECON.shelf_buyer_every[1])
		if PC.items.shelf_available().size() > 0 or randf() < 0.25:
			shelf_buyer()
	update_complaints()


func reset_timers() -> void:
	buyer_t = 12.0


func clear_customers() -> void:
	for c in list.duplicate():
		if not (c.kind in ["passer", "stallkeeper"]):
			despawn(c)
	occ = {}


func active_orders() -> int:
	var k := 0
	for c in customers:
		if c.order != null and c.order.state in ["pending", "accepted"]:
			k += 1
	return k
