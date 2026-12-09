extends Node3D
## Le double magique, assistant de fabrication (port de clone.js ; un seul actif).
## Il lit l'ÉTAT RÉEL de la recette (PC.craft) – aucun scénario minuté – et n'agit que sur les étapes
## autorisées : remuer avec la cuillère disponible, allumer/éteindre la chauffe. Mêmes règles que le joueur
## (Craft.stir / Craft.set_heat). Il ne récolte, n'achète, ne prépare ni n'ajoute jamais d'ingrédient.

var POS := {"idle": Vector3(1.45, 0, -6.75), "spoon": Vector3(1.15, 0, -6.2), "stir": Vector3(1.02, 0, -5.55), "lever": Vector3(1.5, 0, -5.35)}
var active := false
var npc: NPC
var state := "idle"
var intent := ""
var task = null
var left := 0.0
var abort = null
var ang := 0.0
var stir_reason = null
var spoon: Item
var history: Array = []
var bub: Label3D
var _intent_after_move = null


func say(t: String, k := "info") -> void:
	PC.toast(t, k)


func setup() -> void:
	var on_reset := func(e):
		if active and e.why != "bottle":
			abort = e.why
	PC.on("craft:reset", on_reset)
	var on_recipe := func(e):
		if active and (e.drained or task != null):
			abort = "recipe"
	PC.on("craft:recipe", on_recipe)
	var on_destroyed := func(_e):
		if active:
			dismiss("destroyed")
	PC.on("stationDestroyed", on_destroyed)


func _set_state(st: String, key = null, params := {}) -> void:
	var txt := PC.ts(key, params) if key != null else ""
	if state != st or intent != txt:
		state = st
		intent = txt
		history.append(st + ":" + str(key))
		if history.size() > 60:
			history.pop_front()
		PC.ev("clone:intent", {"state": st, "text": txt, "pos": npc.pos if npc else Vector3.ZERO})
		if bub:
			bub.text = txt if txt.length() <= 34 else txt.substr(0, 33) + "…"
			bub.visible = txt != ""


func summon(potion = null) -> bool:
	if active:
		return false
	var pp: Vector3 = PC.player.pos
	var f := Vector3(-sin(PC.player.yaw), 0, -cos(PC.player.yaw))
	var start := pp + f * 1.0
	start.y = 0
	npc = NPC.new({"role": "player", "color": 0x1f6f6a, "sleeve": 0x1f6f6a, "pants": 0x3a2a2e, "seed": 2, "hair": 0x5a3a1a, "ghost": "clone"}, start, self)
	npc.speed = 1.7
	npc.yaw = PC.player.yaw + PI
	bub = Mk.label3d(npc.c, "", Vector3(0, 2.2, 0), 30, Color(0.91, 0.94, 1.0))
	bub.outline_modulate = Color(0.08, 0.12, 0.24, 0.9)
	bub.outline_size = 14
	bub.no_depth_test = true
	active = true
	left = Data.CLONE.duration + (60.0 if potion is Dictionary and potion.get("quality") == "perfect" else 0.0)
	task = null
	abort = null
	history = []
	PC.items.fx_burst(start + Vector3(0, 1, 0), 0x9fc8ff, 40, 1.2, 1.0, 0.2)
	PC.ev("clone:summon", {"pos": start})
	_set_state("idle", "cl_hello")
	return true


func dismiss(why := "") -> void:
	if not active:
		return
	if spoon:
		var s := spoon
		spoon = null
		s.holder = ""
		PC.items.tool_place(s)
	var p := npc.pos
	PC.items.fx_burst(p + Vector3(0, 1, 0), 0x9fc8ff, 34, 1.0, 1.0, -0.3)
	npc.remove()
	npc = null
	bub = null
	active = false
	task = null
	state = "done"
	intent = ""
	PC.ev("clone:dismiss", {"why": why, "pos": p})
	if why == "time":
		say(PC.ts("cl_timeUp"), "info")


func _walk_to(p: Vector3, cb: Callable) -> void:
	_set_state("moving", _intent_after_move if _intent_after_move != null else "cl_moving")
	npc.walk([p], func(_n): cb.call())


func _decide() -> void:
	var C: Craft = PC.craft
	var s = C.current_step()
	if C.recipe == null or s == null:
		_set_state("idle", "cl_noRecipe")
		_go_idle()
		return
	if C.ruined != null:
		_set_state("idle", "cl_ruined")
		_go_idle()
		return
	if spoon and s.type != "stir":
		_start_task("returnSpoon")
		return
	if s.type == "stir":
		if s.heat == true and not C.heat:
			_start_task("lever", {"on": true})
			return
		if s.heat == false and C.heat:
			_start_task("lever", {"on": false})
			return
		if spoon:
			_start_task("stir")
			return
		var sp: Item = PC.items.tools.spoon
		if sp.holder == "player":
			_set_state("waitTool", "cl_freeSpoon")
			_go_idle(true)
			return
		if sp.holder == "spell":
			_set_state("waitTool", "cl_spellStirs")
			_go_idle(true)
			return
		_start_task("getSpoon")
		return
	if (s.type == "heat_on" or s.type == "heat") and not C.heat:
		_start_task("lever", {"on": true})
		return
	if s.type == "heat" and C.heat:
		_set_state("heating", "cl_watchHeat", {"s": "%.1f" % maxf(0.0, s.dur - C.heat_prog)})
		_go_idle(true)
		return
	if s.type == "heat_off" and C.heat:
		_start_task("lever", {"on": false})
		return
	var first_ing := func(id) -> String: return PC.item_name(str(id[0] if id is Array else id))
	match s.type:
		"pour":
			_set_state("waitPlayer", "cl_waitPour")
		"prep":
			_set_state("waitPlayer", "cl_waitCut" if s.state == "cut" else "cl_waitCrush", {"n": first_ing.call(s.ing)})
		"add":
			_set_state("waitPlayer", "cl_waitAdd", {"n": first_ing.call(s.ing)})
		"bottle":
			_set_state("waitPlayer", "cl_waitBottle")
		_:
			_set_state("waitPlayer", "cl_wait")
	_go_idle()


func _go_idle(near := false) -> void:
	var tgt: Vector3 = POS.spoon if near else POS.idle
	if npc.path.is_empty() and Vector2(npc.pos.x - tgt.x, npc.pos.z - tgt.z).length() > 0.3:
		npc.walk([tgt], func(n): n.face(PC.world.CAULDRON))
	elif npc.path.is_empty():
		npc.face(PC.world.CAULDRON)
		npc.c.set_anim("idle")


func _start_task(type: String, opt := {}) -> void:
	task = {"type": type, "recipe": PC.craft.recipe, "step": PC.craft.step, "phase": "go", "t": 0.0}
	task.merge(opt, true)
	var tk: Dictionary = task
	var arrived := func():
		tk.phase = "arrived"
	match type:
		"getSpoon":
			_intent_after_move = "cl_getSpoon"
			var p: Vector3 = PC.items.tools.spoon.obj.global_position
			_walk_to(Vector3(p.x + 0.35, 0, p.z + 0.25), arrived)
		"stir":
			_intent_after_move = "cl_toStir"
			var a2 := func():
				tk.phase = "arrived"
				if npc:
					npc.face(PC.world.CAULDRON)
			_walk_to(POS.stir, a2)
		"lever":
			_intent_after_move = "cl_heatOn" if opt.on else "cl_heatOff"
			var a3 := func():
				tk.phase = "arrived"
				if npc:
					npc.face(PC.world.CAULDRON + Vector3(1.0, 0, 0.4))
			_walk_to(POS.lever, a3)
		"returnSpoon":
			_intent_after_move = "cl_returnSpoon"
			_walk_to(POS.spoon, arrived)
	_intent_after_move = null


func _attach_spoon() -> void:
	if spoon and npc:
		var o := spoon.obj
		o.get_parent().remove_child(o)
		npc.c.arm_r.hand.add_child(o)
		o.position = Vector3(0, -0.02, 0.02)
		o.rotation = Vector3.ZERO


func update(dt: float) -> void:
	if not active:
		return
	left -= dt
	if left <= 0:
		dismiss("time")
		return
	if PC.game.mode() in ["attack", "gameover"]:
		dismiss("attack")
		return
	var C: Craft = PC.craft
	if abort != null:
		var why = abort
		abort = null
		npc.stop()
		task = null
		if spoon:
			_start_task("returnSpoon")
			_set_state("moving", "cl_abortRecipe" if why == "recipe" else "cl_abortReset")
		else:
			_set_state("idle", "cl_abortRecipe" if why == "recipe" else "cl_abortReset")
	var t = task
	if t == null:
		_decide()
	elif t.type == "getSpoon" and t.phase == "arrived":
		var sp: Item = PC.items.tools.spoon
		if sp.holder != "":
			task = null
			_set_state("waitTool", "cl_freeSpoon" if sp.holder == "player" else "cl_spellStirs")
		else:
			if sp.container:
				sp.container.release(sp)
			sp.holder = "clone"
			sp.at_home = false
			spoon = sp
			_attach_spoon()
			PC.ev("clone:grab", {"pos": npc.pos})
			task = null
	elif t.type == "stir":
		var s = C.current_step()
		if s == null or s.type != "stir" or C.recipe != t.recipe:
			task = null
		elif t.phase == "arrived":
			var dir := -1.0 if s.dir == "cw" else 1.0
			var w := 4.2
			ang += dir * w * dt
			var CP: Vector3 = PC.world.CAULDRON
			var tip := Vector3(CP.x + cos(ang) * 0.2, PC.items.LIQ_Y - 0.02, CP.z - sin(ang) * 0.2)
			if spoon:
				PC.items.reparent_world(spoon.obj)
				spoon.obj.global_position = tip
				spoon.obj.rotation = Vector3(0.25, 0, -0.35)
			npc.c.set_anim("stir")
			var r := C.stir("clone", dir * w * dt, dt)
			stir_reason = r.reason
			PC.items.liq_ang += dir * w * dt
			PC.ev("stirring", {"actor": "clone", "w": w, "counted": r.counted, "pos": tip})
			if r.counted:
				_set_state("stirring", "cl_stirring", {"p": "%.1f" % minf(r.progress, s.dur), "n": s.dur})
			elif r.reason in ["needHeat", "needNoHeat", "noStirNow"]:
				_attach_spoon()
				task = null
			if C.current_step() != s:
				_attach_spoon()
				task = null
				PC.ev("clone:stepDone", {"step": s})
	elif t.type == "lever" and t.phase == "arrived":
		t.t += dt
		npc.c.set_anim("lever")
		if t.t > 0.55:
			if C.heat != t.on and C.recipe == t.recipe:
				C.set_heat(t.on, "clone")
				PC.ev("clone:lever", {"on": t.on, "pos": PC.world.CAULDRON + Vector3(1.0, 0, 0.4)})
			_set_state("heating", "cl_heatOnDone" if t.on else "cl_heatOffDone")
			task = null
	elif t.type == "returnSpoon" and t.phase == "arrived":
		if spoon:
			var sp2 := spoon
			spoon = null
			sp2.holder = ""
			PC.items.tool_place(sp2)
			PC.ev("clone:place", {"pos": npc.pos})
		task = null
	if npc:
		npc.update(dt, [])


func status() -> Dictionary:
	return {"active": active, "state": state, "intent": intent, "left": maxi(0, roundi(left)), "task": (task.type + ":" + task.phase) if task != null else null, "holds_spoon": spoon != null}
