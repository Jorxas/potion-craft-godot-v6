extends Node
## PC : espace commun du jeu (autoload).
## Bus d'événements (synchronise logique, son, animation, interface), temps de jeu qui s'arrête en pause,
## minuteries et animations « à portée » (annulables d'un coup au redémarrage), préférences persistées,
## traduction (lang/fr.json et lang/de.json, mêmes clés), petits outils.

var time := 0.0                       ## temps de jeu (s), arrêté pendant la pause
var paused := false
var G: Dictionary = {}                ## état de la partie (voir game.gd : new_state)

# Références vers les systèmes (renseignées par main.gd)
var main: Node3D
var world
var player
var items
var craft
var ui
var audio
var npcs
var game
var garden
var effects
var clone
var spells
var supply
var shop
var tools
var shelf
var rack

var test_mode := false
var args := {}                        ## arguments après « -- » : --lang=de, --test=nom, --xr=off…
var infinite_money := false           ## v6.3 : argent infini (Data.ECON.infinite_money, --argent=infini|normal)

var _handlers := {}
var _timers: Array = []
var _tweens: Array = []
var _uid := 0
var lang_tables := {}

# ------------------------------------------------------------------ Préférences
const PREF_PATH := "user://prefs_v6.cfg"
var prefs := {
	"lang": "fr", "name": "",
	"vol_master": 0.8, "vol_amb": 0.8, "vol_sfx": 0.9, "vol_music": 0.6, "vol_voice": 0.8, "muted": false,
	"sens": 1.0, "invert_y": false, "fov": 72.0, "shadows_hq": true, "brightness": 0.85
}


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a).trim_prefix("--")
		var p := s.split("=", true, 1)
		args[p[0]] = p[1] if p.size() > 1 else "1"
	test_mode = args.has("test")
	# les tests automatiques gardent l'économie normale (ils vérifient les débits), sauf --argent=infini
	var am := str(args.get("argent", "normal" if test_mode else ("infini" if Data.ECON.infinite_money else "normal")))
	infinite_money = am in ["infini", "infinite", "unendlich", "1"]
	prefs.lang = "fr" if OS.get_locale_language() == "fr" else "de"
	_load_prefs()
	if args.get("lang", "") in ["fr", "de"]:
		prefs.lang = args.lang
	for l in ["fr", "de"]:
		var f := FileAccess.open("res://lang/%s.json" % l, FileAccess.READ)
		if f:
			var d = JSON.parse_string(f.get_as_text())
			lang_tables[l] = d if d is Dictionary else {}
		else:
			lang_tables[l] = {}


func _load_prefs() -> void:
	if test_mode:
		return  # les tests partent toujours des valeurs par défaut
	var cf := ConfigFile.new()
	if cf.load(PREF_PATH) != OK:
		return
	for k in prefs.keys():
		if cf.has_section_key("prefs", k):
			prefs[k] = cf.get_value("prefs", k)


func save_prefs() -> void:
	if test_mode:
		return
	var cf := ConfigFile.new()
	for k in prefs.keys():
		cf.set_value("prefs", k, prefs[k])
	cf.save(PREF_PATH)


# ------------------------------------------------------------------ Bus d'événements
func on(ev_name: String, fn: Callable) -> Callable:
	if not _handlers.has(ev_name):
		_handlers[ev_name] = []
	_handlers[ev_name].append(fn)
	return fn


func off(ev_name: String, fn: Callable) -> void:
	if _handlers.has(ev_name):
		_handlers[ev_name].erase(fn)


func ev(ev_name: String, data: Dictionary = {}) -> void:
	if not _handlers.has(ev_name):
		return
	for fn in _handlers[ev_name].duplicate():
		if fn.is_valid():
			fn.call(data)


# ------------------------------------------------------------------ Temps de jeu, minuteries et animations à portée
## Chaque minuterie/animation appartient à une portée : "game", "scene", "clone", "ui"…
func after(sec: float, fn: Callable, scope := "game") -> Dictionary:
	var t := {"at": time + sec, "fn": fn, "scope": scope, "dead": false}
	_timers.append(t)
	return t


func cancel(t) -> void:
	if t is Dictionary:
		t.dead = true


func tween(dur: float, fn: Callable, done: Variant = null, scope := "game") -> Dictionary:
	var tw := {"t": 0.0, "dur": maxf(1e-4, dur), "fn": fn, "done": done, "scope": scope, "dead": false}
	_tweens.append(tw)
	return tw


func clear_scope(scope := "") -> void:
	for t in _timers:
		if scope == "" or t.scope == scope:
			t.dead = true
	for t in _tweens:
		if scope == "" or t.scope == scope:
			t.dead = true


func count_scope(scope := "") -> Dictionary:
	var nt := 0
	var nw := 0
	for t in _timers:
		if not t.dead and (scope == "" or t.scope == scope):
			nt += 1
	for t in _tweens:
		if not t.dead and (scope == "" or t.scope == scope):
			nw += 1
	return {"timers": nt, "tweens": nw}


func update_time(dt: float) -> void:
	time += dt
	var i := _tweens.size() - 1
	while i >= 0:
		if i >= _tweens.size():
			i = _tweens.size() - 1
			continue
		var tw: Dictionary = _tweens[i]
		if tw.dead:
			_tweens.remove_at(i)
			_drop_fns(tw)
			i -= 1
			continue
		tw.t += dt
		var k := minf(1.0, tw.t / tw.dur)
		if tw.fn.is_valid():
			tw.fn.call(k)
		else:
			tw.dead = true
		if k >= 1.0:
			var idx := _tweens.find(tw)
			if idx >= 0:
				_tweens.remove_at(idx)
			if tw.done is Callable and not tw.dead and tw.done.is_valid():
				tw.done.call()
			_drop_fns(tw)
		i -= 1
	i = _timers.size() - 1
	while i >= 0:
		if i >= _timers.size():
			i = _timers.size() - 1
			continue
		var t: Dictionary = _timers[i]
		if t.dead:
			_timers.remove_at(i)
			_drop_fns(t)
		elif time >= t.at:
			_timers.remove_at(i)
			if t.fn.is_valid():
				t.fn.call()
			_drop_fns(t)
		i -= 1


## Une minuterie ou animation terminée lâche ses fonctions : les fermetures qui gardent leur propre poignée
## (st.tw = PC.tween(...)) formeraient sinon un cycle jamais libéré.
func _drop_fns(d: Dictionary) -> void:
	d.fn = Callable()
	if d.has("done"):
		d.done = null


## Déplace un nœud (position globale) avec un léger arc.
func move_to(node: Node3D, to: Vector3, dur: float, done: Variant = null, arc := 0.0, scope := "game") -> Dictionary:
	var from := node.global_position
	var step := func(k: float) -> void:
		if not is_instance_valid(node):
			return
		var p := from.lerp(to, ease_io(k))
		p.y += sin(k * PI) * arc
		node.global_position = p
	return tween(dur, step, done, scope)


# ------------------------------------------------------------------ Traduction
func t(key: String, params: Dictionary = {}) -> Variant:
	var tb: Dictionary = lang_tables.get(prefs.lang, {})
	var v = tb.get(key, null)
	if v == null:
		v = lang_tables.get("fr", {}).get(key, null)
	if v == null:
		return key
	if v is String and v.contains("{k"):
		v = key_names(v)
	if v is String and not params.is_empty():
		return fmt(v, params)
	return v


## À la fermeture : casse les cycles de références (objets interactifs ↔ fonctions anonymes qui les capturent,
## abonnements aux événements) pour que tout soit libéré proprement.
func shutdown() -> void:
	_handlers.clear()
	_timers.clear()
	_tweens.clear()
	var seen := {}
	var stack: Array = []
	if items:
		stack.append_array(items.inters)
		stack.append_array(items.all)
	if npcs:
		stack.append_array(npcs.list)
		stack.append_array(npcs.customers)
		stack.append_array(npcs.passers)
	for sys in [items, craft, npcs, game, garden, effects, clone, spells, supply]:   # (pas le joueur : propriétés calculées)
		if sys == null:
			continue
		if sys is RefCounted:
			stack.append(sys)
			continue
		for p in sys.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				var v = sys.get(p.name)
				if v is RefCounted and not (v is Resource):
					stack.append(v)
				elif v is Array:
					for x in v:
						if x is RefCounted and not (x is Resource):
							stack.append(x)
				elif v is Dictionary:
					for x in v.values():
						if x is RefCounted and not (x is Resource):
							stack.append(x)
						elif x is Dictionary:
							for y in x.values():
								if y is RefCounted and not (y is Resource):
									stack.append(y)
	while stack.size() > 0:
		var o = stack.pop_back()
		if not (o is RefCounted) or seen.has(o.get_instance_id()):
			continue
		seen[o.get_instance_id()] = true
		for p in o.get_property_list():
			if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
				continue
			var v = o.get(p.name)
			if v is Callable:
				o.set(p.name, Callable())
			elif v is RefCounted and not (v is Resource):
				stack.append(v)
				o.set(p.name, null)
			elif v is Array and not v.is_read_only():
				for x in v:
					if x is RefCounted and not (x is Resource):
						stack.append(x)
				v.clear()
			elif v is Dictionary and not v.is_read_only():
				for x in v.values():
					if x is RefCounted and not (x is Resource):
						stack.append(x)
				v.clear()
	G = {}


## Touches lues par position physique (disposition QWERTY) : leur nom réel dépend du clavier
## (la touche physique Q est « A » sur un clavier AZERTY). {kdrop} = poser.
var _key_cache := {}
func key_names(s: String) -> String:
	if not _key_cache.has("kdrop"):
		var lbl := ""
		if DisplayServer.get_name() != "headless":
			lbl = OS.get_keycode_string(DisplayServer.keyboard_get_label_from_physical(KEY_Q))
		_key_cache.kdrop = lbl if lbl.length() == 1 else "Q"
	return s.replace("{kdrop}", _key_cache.kdrop)


## Texte simple (toujours une chaîne).
func ts(key: String, params: Dictionary = {}) -> String:
	var v = t(key, params)
	if v is Array:
		return " ".join(PackedStringArray(v))
	return str(v)


## Lignes de dialogue (toujours un tableau).
func tl(key: String, params: Dictionary = {}) -> Array:
	var v = t(key, params)
	if v is Array:
		var out := []
		for s in v:
			out.append(fmt(str(s), params))
		return out
	return [str(v)]


func fmt(s: String, p: Dictionary) -> String:
	for k in p:
		s = s.replace("{" + str(k) + "}", str(p[k]))
	return s


func has_key(key: String) -> bool:
	return lang_tables.get("fr", {}).has(key)


func player_name() -> String:
	return str(prefs.name).strip_edges()


# ------------------------------------------------------------------ Outils
func rand(a: float, b: float) -> float:
	return a + randf() * (b - a)


func pick(arr: Array) -> Variant:
	return arr[randi() % arr.size()] if arr.size() > 0 else null


func uid(prefix := "id") -> String:
	_uid += 1
	return "%s-%d-%d" % [prefix, Time.get_ticks_usec() % 1000000, _uid]


func col(c: int) -> Color:
	return Color.hex((c << 8) | 0xFF)


func ease_io(k: float) -> float:
	return 2.0 * k * k if k < 0.5 else 1.0 - pow(-2.0 * k + 2.0, 2.0) / 2.0


func wrap_angle(a: float) -> float:
	while a > PI:
		a -= TAU
	while a < -PI:
		a += TAU
	return a


func dist2(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func toast(text: String, kind := "info") -> void:
	ev("toast", {"text": text, "kind": kind})


# ------------------------------------------------------------------ Noms affichés (ingrédients, objets, potions)
func item_name(id: String) -> String:
	if id.begins_with("potion_"):
		return ts("rec_" + id.substr(7))
	if has_key("ing_" + id):
		return ts("ing_" + id)
	return ts("item_" + id)


func potion_name(p) -> String:
	if p == null or not (p is Dictionary):
		return ts("empty")
	if p.quality == "ruined":
		return ts("potion_ruined")
	return ts("rec_" + str(p.recipe)) + " · " + ts("q_" + str(p.quality)) + (" · " + ts("test_tag") if p.get("test", false) else "")


func price_of(p: Dictionary) -> int:
	var r := Data.recipe(p.get("recipe"))
	if r.is_empty():
		return 0
	return roundi(r.price * Data.ECON.quality_price.get(p.quality, 1.0))


## Argent affiché : « ∞ » en mode argent infini
func money_text() -> String:
	return "∞" if infinite_money else str(G.money)


## Où trouver un ingrédient ou un objet (jardin, marchand ambulant, caisse de livraison, fontaine, fusion)
func source_hint(id: String) -> String:
	var d: Dictionary = Data.ING.get(id, Data.ITEMS.get(id, {}))
	var src: Array = d.get("sources", [])
	if id.begins_with("graine_") or id == "fiole":
		src = ["merchant", "crate"] if d.has("price") else ["hybrid", "crate"]
		if id == "fiole":
			src = ["merchant", "crate"]
	var out := []
	for s in src:
		out.append(ts("src_" + s))
	return " · ".join(PackedStringArray(out))
