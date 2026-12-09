class_name Craft
extends RefCounted
## Moteur de recette UNIQUE, partagé par le joueur, le sort « Mélange doucement » et le clone (port de crafting.js v3).
## Chaque action passe par ces fonctions ; une étape n'est validée qu'une fois (index d'étape + acteur),
## les erreurs sont récupérables et expliquées. Aucune logique d'affichage : tout sort par événements PC.ev().
## v6 : une étape « pour » peut exiger une potion finie (« potion »: "soin") versée depuis une bouteille.

var recipe = null           # id de recette (String) ou null
var step := 0
var doses := 0
var contents: Array = []
var heat := false
var ruined = null           # raison (String) ou null
var dev := 0                # écarts (qualité)
var dev_notes: Array = []
var stir_prog := 0.0
var heat_prog := 0.0
var wrong_stir := 0.0
var wrong_noted := false
var overheat := 0.0
var over_noted := false
var heat_phase := false
var last_actor = null
var version := 0
var test_injected := false
var quiet := false          # vérification silencieuse (étiquettes de visée) : aucun événement de refus


func R() -> Dictionary:
	return Data.RECIPES.get(recipe, {}) if recipe != null else {}


func current_step():
	var r := R()
	if r.is_empty():
		return null
	return r.steps[step] if step < r.steps.size() else null


func is_ready() -> bool:
	var s = current_step()
	return s != null and s.type == "bottle" and ruined == null


func is_empty() -> bool:
	return doses == 0 and contents.is_empty()


static func ing_name(id) -> String:
	if id is Array:
		var parts := []
		for x in id:
			parts.append(PC.ts("ing_" + str(x)))
		return " / ".join(PackedStringArray(parts))
	return PC.ts("ing_" + str(id))


# ------------------------------------------------------------------ Description lisible d'une étape
func describe(s) -> String:
	if s == null:
		return ""
	var dir_txt := {"cw": PC.ts("dir_cw"), "ccw": PC.ts("dir_ccw"), "any": PC.ts("dir_any")}
	match s.type:
		"pour":
			if s.has("potion"):
				return PC.ts("st_pourPotion", {"p": PC.ts("rec_" + s.potion)})
			return PC.ts("st_pour", {"ing": ing_name(s.ing)})
		"prep":
			return PC.ts("st_cut" if s.state == "cut" else "st_crush", {"ing": ing_name(s.ing)})
		"add":
			var st := ""
			if not (s.state is Dictionary):
				st = PC.ts("state_cut") if s.state == "cut" else (PC.ts("state_crushed") if s.state == "crushed" else "")
			return PC.ts("st_add", {"ing": ing_name(s.ing) + (" (" + st + ")" if st != "" else "")})
		"heat_on":
			return PC.ts("st_heat_on")
		"heat_off":
			return PC.ts("st_heat_off")
		"heat":
			return PC.ts("st_heat", {"s": s.dur})
		"stir":
			var extra := ""
			if s.heat == true:
				extra = " · " + PC.ts("st_withHeat")
			elif s.heat == false:
				extra = " · " + PC.ts("st_noHeat")
			return PC.ts("st_stir", {"s": int(s.dur), "dir": dir_txt[s.dir]}) + extra
		"bottle":
			return PC.ts("st_bottle")
	return str(s.type)


func _emit_step(actor) -> void:
	PC.ev("craft:changed", {"recipe": recipe, "step": step, "actor": actor})


func _validate(actor) -> void:
	var s = current_step()
	if s == null:
		return
	var idx := step
	if s.type == "heat_on":
		heat_phase = true
	if s.type == "heat_off":
		heat_phase = false
	step += 1
	stir_prog = 0.0
	heat_prog = 0.0
	wrong_stir = 0.0
	wrong_noted = false
	last_actor = actor
	version += 1
	PC.ev("craft:step", {"index": idx, "step": s, "actor": actor, "recipe": recipe})
	var nx = current_step()
	if nx != null and nx.type == "bottle":
		PC.ev("craft:ready", {"recipe": recipe})
	_auto_advance()
	_emit_step(actor)


## Étapes déjà satisfaites par l'état réel (chauffe déjà allumée/éteinte)
func _auto_advance() -> void:
	var s = current_step()
	if s == null or ruined != null:
		return
	if s.type == "heat_on" and heat:
		_validate("auto")
	elif s.type == "heat_off" and not heat:
		_validate("auto")


func _reject(reason: String, actor = null, params := {}) -> Dictionary:
	var text := PC.ts("rj_" + reason, params)
	if quiet:
		return {"ok": false, "reason": reason, "text": text}
	PC.ev("craft:reject", {"reason": reason, "actor": actor, "params": params, "text": text})
	return {"ok": false, "reason": reason, "text": text}


func _ruin(reason: String, params := {}) -> void:
	if ruined != null:
		return
	ruined = reason
	version += 1
	PC.ev("craft:ruined", {"reason": reason, "text": PC.ts("ru_" + reason, params), "recipe": recipe})
	_emit_step(null)


func _step_txt() -> String:
	return describe(current_step())


# ------------------------------------------------------------------ Sélection de recette
func select(rid, actor = null) -> bool:
	if rid != null and not Data.RECIPES.has(rid):
		return false
	var changed: bool = rid != recipe
	var had_content: bool = not is_empty() or ruined != null
	if changed and had_content:
		reset("recipe")
	recipe = rid
	step = 0
	stir_prog = 0.0
	heat_prog = 0.0
	heat_phase = false
	version += 1
	PC.ev("craft:recipe", {"recipe": rid, "actor": actor, "drained": changed and had_content})
	_auto_advance()
	_emit_step(actor)
	return true


func reset(why := "") -> void:
	doses = 0
	contents = []
	ruined = null
	dev = 0
	dev_notes = []
	step = 0
	stir_prog = 0.0
	heat_prog = 0.0
	wrong_stir = 0.0
	wrong_noted = false
	overheat = 0.0
	over_noted = false
	heat_phase = false
	test_injected = false
	version += 1
	PC.ev("craft:reset", {"why": why})
	_emit_step(null)


func drain(actor = null) -> bool:
	var had: bool = not is_empty() or ruined != null
	reset("drain")
	PC.ev("craft:drained", {"actor": actor, "had": had})
	return had


# ------------------------------------------------------------------ Verser (eau de la cruche ou potion d'une bouteille)
## liquid : "eau" ou "potion:<recette>". quality : qualité de la potion versée (v6).
func can_pour(liquid: String, quality := "") -> Dictionary:
	var s = current_step()
	if recipe == null:
		return _reject("noRecipe")
	if ruined != null:
		return _reject("ruined")
	if s == null:
		return _reject("notNow", null, {"step": ""})
	var is_potion := liquid.begins_with("potion:")
	if s.type != "pour":
		if not is_potion and doses > 0:
			return _reject("enoughWater", null, {"step": _step_txt()})
		return _reject("notNow", null, {"step": _step_txt()})
	if s.has("potion"):
		if not is_potion:
			return _reject("wrongLiquid", null, {"step": _step_txt()})
		if quality == "ruined":
			return _reject("potionRuined", null, {"step": _step_txt()})
		if liquid.substr(7) != s.potion:
			return _reject("wrongPotion", null, {"p": PC.ts("rec_" + s.potion)})
		return {"ok": true}
	if is_potion or s.ing != liquid:
		return _reject("wrongLiquid", null, {"step": _step_txt()})
	return {"ok": true}


## Vérification sans effet ni événement (pour les étiquettes affichées en continu)
func peek_pour(liquid: String, quality := "") -> Dictionary:
	quiet = true
	var r := can_pour(liquid, quality)
	quiet = false
	return r


func peek_add(ing: String, state: String) -> Dictionary:
	quiet = true
	var r := can_add(ing, state)
	quiet = false
	return r


func pour(actor, liquid: String, quality := "") -> Dictionary:
	var ck := can_pour(liquid, quality)
	if not ck.ok:
		return ck
	doses += 1
	contents.append({"ing": liquid, "state": "whole", "liquid": true})
	if liquid.begins_with("potion:") and quality == "good":
		dev += 1                     # une potion d'entrée seulement « bonne » abaisse la qualité finale
		dev_notes.append("inputGood")
	PC.ev("craft:pour", {"ing": liquid, "actor": actor})
	_validate(actor)
	return {"ok": true}


# ------------------------------------------------------------------ Ajout d'un ingrédient (objet tenu par le joueur)
func _matches_add(s, ing: String, state: String) -> bool:
	if s == null or s.type != "add":
		return false
	var ings: Array = s.ing if s.ing is Array else [s.ing]
	if not ings.has(ing):
		return false
	var want = s.state.get(ing, "") if s.state is Dictionary else s.state
	return want == "" or want == null or want == state


func can_add(ing: String, state: String) -> Dictionary:
	var r := R()
	if r.is_empty():
		return _reject("noRecipe")
	if ruined != null:
		return _reject("ruined")
	if doses == 0 and r.steps[0].type == "pour":
		return _reject("waterFirst", null, {"step": _step_txt()})
	var s = current_step()
	# une étape de préparation est satisfaite si l'ingrédient arrive déjà préparé
	if s != null and s.type == "prep":
		var nx = r.steps[step + 1] if step + 1 < r.steps.size() else null
		if (s.ing == ing or s.get("alt", "") == ing) and _matches_add(nx, ing, state):
			return {"ok": true, "via_prep": true}
		if s.ing == ing and state != s.state:
			return _reject("mustCut" if s.state == "cut" else "mustCrush", null, {"ing": ing_name(ing)})
	if _matches_add(s, ing, state):
		return {"ok": true}
	# ingrédient de la recette, mais mauvais état ou mauvais moment
	for st in r.steps:
		if st.type != "add":
			continue
		var ings: Array = st.ing if st.ing is Array else [st.ing]
		if not ings.has(ing):
			continue
		var want = st.state.get(ing, "") if st.state is Dictionary else st.state
		for c in contents:
			if c.ing == ing:
				return _reject("already", null, {"ing": ing_name(ing)})
		if want != "" and want != null and want != state:
			return _reject("mustCut" if want == "cut" else "mustCrush", null, {"ing": ing_name(ing)})
		return _reject("notYet", null, {"ing": ing_name(ing), "step": _step_txt()})
	return {"ok": true, "foreign": true}   # ingrédient étranger : accepté, mais il gâche le mélange (récupérable)


func add(actor, ing: String, state: String) -> Dictionary:
	var ck := can_add(ing, state)
	if not ck.ok:
		return ck
	contents.append({"ing": ing, "state": state})
	PC.ev("craft:add", {"ing": ing, "state": state, "actor": actor, "foreign": ck.get("foreign", false)})
	if ck.get("foreign", false):
		_ruin("foreign", {"ing": ing_name(ing)})
		return {"ok": true, "ruined": true}
	if ck.get("via_prep", false):
		_validate(actor)   # préparation faite en amont
	_validate(actor)
	return {"ok": true}


## Préparation terminée sur la planche ou au mortier : valide l'étape « prep » correspondante
func prepared(ing: String, state: String, actor = "player") -> void:
	var s = current_step()
	if s != null and s.type == "prep" and (s.ing == ing or s.get("alt", "") == ing) and (s.state == state or s.get("alt", "") == ing):
		_validate(actor)


# ------------------------------------------------------------------ Chauffe (joueur ou clone)
func set_heat(on: bool, actor = null) -> Dictionary:
	if heat == on:
		return {"ok": true, "same": true}
	heat = on
	version += 1
	PC.ev("craft:heat", {"on": heat, "actor": actor})
	var s = current_step()
	if s != null and ruined == null:
		if (s.type == "heat_on" and heat) or (s.type == "heat_off" and not heat):
			_validate(actor)
	_emit_step(actor)
	return {"ok": true}


func _heat_allowed() -> bool:
	var s = current_step()
	if s == null:
		return false
	return heat_phase or s.type == "heat" or s.type == "heat_off" or s.type == "heat_on"


# ------------------------------------------------------------------ Mélange (même règle pour tous les acteurs)
## d_theta > 0 : sens antihoraire vu de dessus ; < 0 : sens horaire.
func stir(actor, d_theta: float, dt: float) -> Dictionary:
	var s = current_step()
	var w := absf(d_theta) / maxf(dt, 1e-3)
	var res := {"counted": false, "reason": "", "progress": 0.0, "need": 0.0}
	if recipe == null:
		res.reason = "noRecipe"
		return res
	if ruined != null:
		res.reason = "ruined"
		return res
	if s == null or s.type != "stir":
		res.reason = "noStirNow"
		return res
	res.need = s.dur
	if w < 1.0 or w > 30.0:
		res.reason = "tooSlow" if w < 1.0 else "tooFast"
		res.progress = stir_prog
		return res
	if s.heat == true and not heat:
		res.reason = "needHeat"
		res.progress = stir_prog
		return res
	if s.heat == false and heat:
		res.reason = "needNoHeat"
		res.progress = stir_prog
		return res
	var dir := "cw" if d_theta < 0 else "ccw"
	if s.dir != "any" and dir != s.dir:
		wrong_stir += dt
		res.reason = "wrongDir"
		res.progress = stir_prog
		if wrong_stir > 1.5 and not wrong_noted:
			wrong_noted = true
			dev += 1
			dev_notes.append("wrongDir")
			PC.ev("craft:deviation", {"why": "wrongDir"})
		return res
	stir_prog += dt
	res.counted = true
	res.progress = stir_prog
	PC.ev("craft:stirTick", {"actor": actor, "progress": stir_prog, "need": s.dur})
	if stir_prog >= s.dur:
		_validate(actor)
	return res


# ------------------------------------------------------------------ Mise en bouteille
func quality() -> String:
	return "perfect" if dev == 0 else ("good" if dev <= 2 else "ruined")


func can_bottle() -> Dictionary:
	if is_empty() and ruined == null:
		return _reject("empty")
	if ruined != null:
		return {"ok": true, "ruined": true}
	if not is_ready():
		return _reject("notReady", null, {"step": _step_txt()})
	return {"ok": true}


func bottle(actor = null) -> Dictionary:
	var ck := can_bottle()
	if not ck.ok:
		return ck
	var r := R()
	var potion: Dictionary
	if ck.get("ruined", false) or quality() == "ruined":
		potion = {"id": PC.uid("pot"), "recipe": null, "quality": "ruined", "color": 0x6a5a3a, "inclusion": 0x3a3020, "intended": recipe}
	else:
		potion = {"id": PC.uid("pot"), "recipe": recipe, "quality": quality(), "color": r.color, "inclusion": r.inclusion}
	if test_injected:
		potion.test = true
	var rid = recipe
	reset("bottle")
	recipe = rid
	step = 0
	_auto_advance()
	_emit_step(actor)
	PC.ev("craft:bottled", {"potion": potion, "actor": actor})
	return {"ok": true, "potion": potion}


# ------------------------------------------------------------------ Mise à jour continue (durées de chauffe, surchauffe)
func update(dt: float) -> void:
	var s = current_step()
	if recipe == null or ruined != null:
		return
	if s != null and s.type == "heat" and heat:
		heat_prog += dt
		PC.ev("craft:heatTick", {"progress": heat_prog, "need": s.dur})
		if heat_prog >= s.dur:
			_validate("auto")
	if heat and not _heat_allowed() and not is_empty():
		overheat += dt
		if overheat > 4.0 and not over_noted:
			over_noted = true
			dev += 1
			dev_notes.append("overheat")
			PC.ev("craft:deviation", {"why": "overheat"})
		if overheat > 12.0:
			_ruin("burnt")


## Couleur actuelle du liquide (de l'eau vers la couleur de la recette)
func liquid_color() -> Color:
	var r := R()
	if ruined != null:
		return PC.col(0x5e4a2c)
	if is_empty() or r.is_empty():
		return PC.col(0x3a6f8a)
	var k := minf(1.0, float(step) / maxf(1.0, r.steps.size() - 1))
	return PC.col(0x4f8fb0).lerp(PC.col(r.color), 0.15 + 0.85 * k)


func snapshot() -> Dictionary:
	var cs := []
	for c in contents:
		cs.append(str(c.ing) + ":" + str(c.state))
	return {"recipe": recipe, "step": step, "step_total": R().get("steps", []).size(), "doses": doses, "heat": heat, "ruined": ruined, "dev": dev, "stir_prog": stir_prog, "contents": cs}
