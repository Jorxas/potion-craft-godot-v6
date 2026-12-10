extends CanvasLayer
## Interface (port de ui.js, version 3) : HUD (argent, confiance, plaintes, lieu, commandes, objet tenu,
## étape de recette avec progression de mélange / chauffe, clone, écoute vocale), réticule + invite, messages
## brefs, dialogues (une conversation à la fois, choix numérotés), choix simples, menus (accueil, pause,
## réglages, aide, sorts, inventaire, registre avec commande de caisse, marchand), grimoire (recettes,
## jardin et fusions, sorts, journal), écran de Game Over. Toute information sonore importante a un
## équivalent visuel. En VR, la racine de l'interface est rendue dans une texture affichée devant le joueur.

const INK := Color(0.96, 0.92, 0.82)
const GOLD := Color(0.91, 0.75, 0.38)
const DIM := Color(0.75, 0.68, 0.58)
const BAD := Color(1.0, 0.45, 0.38)
const GOOD := Color(0.55, 0.95, 0.6)
const PAUSING := ["pause", "settings", "help", "start", "gameover"]

var root: Control
var theme_r: Theme
var overlay := ""
var ov_nodes := {}
var toasts_box: VBoxContainer
var toasts: Array = []
var hud := {}
var crosshair: Label
var prompt: Label
var progress: Label
var hurt: ColorRect
var fade: ColorRect
var hp_bar: ProgressBar
var dlg := {"active": false, "choosing": false, "queue": [], "cur": null, "i": 0}
var dlg_panel: PanelContainer
var dlg_name: Label
var dlg_text: Label
var dlg_next: Label
var dlg_choices: VBoxContainer
var choose_opts: Array = []
var choose_pick: Callable
var choose_cancel: Callable
var shop_title := ""
var shop_goods: Array = []
var shop_buy: Callable
var book := {"tab": "recipes", "sel": null}
var crate_qty := {}
var crate_cat := "plants"   # v6.3 : catégorie affichée dans le registre (Data.CRATE_CATS)
var _hud_t := 0.0
var _heard_t := 0.0
# VR
var vr_vp: SubViewport
var vr_quad: MeshInstance3D


func _ready() -> void:
	PC.ui = self
	layer = 10


func T(k: String, p := {}) -> String:
	return PC.ts(k, p)


# ------------------------------------------------------------------ Thème et briques
func _theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 17
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.11, 0.075, 0.06, 0.92)
	panel.border_color = Color(0.72, 0.55, 0.28, 0.9)
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(10)
	panel.set_content_margin_all(14)
	th.set_stylebox("panel", "PanelContainer", panel)
	var hudbox := StyleBoxFlat.new()
	hudbox.bg_color = Color(0.08, 0.06, 0.05, 0.62)
	hudbox.set_corner_radius_all(8)
	hudbox.set_content_margin_all(8)
	th.set_stylebox("hud", "PanelContainer", hudbox)
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var b := StyleBoxFlat.new()
		b.set_corner_radius_all(7)
		b.set_content_margin_all(8)
		b.content_margin_left = 14
		b.content_margin_right = 14
		match st:
			"normal":
				b.bg_color = Color(0.36, 0.2, 0.15)
			"hover":
				b.bg_color = Color(0.5, 0.29, 0.2)
			"pressed":
				b.bg_color = Color(0.28, 0.15, 0.1)
			"disabled":
				b.bg_color = Color(0.22, 0.18, 0.16)
			"focus":
				b.bg_color = Color(0, 0, 0, 0)
				b.border_color = GOLD
				b.set_border_width_all(2)
		th.set_stylebox(st, "Button", b)
	th.set_color("font_color", "Button", INK)
	th.set_color("font_hover_color", "Button", Color(1, 0.95, 0.8))
	th.set_color("font_disabled_color", "Button", Color(0.55, 0.5, 0.45))
	th.set_color("font_color", "Label", INK)
	th.set_color("default_color", "RichTextLabel", INK)
	th.set_constant("separation", "VBoxContainer", 8)
	th.set_constant("separation", "HBoxContainer", 10)
	return th


func _lbl(parent: Node, text := "", size := 17, color := INK, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _btn(parent: Node, text: String, cb: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	b.pressed.connect(_click_snd)
	parent.add_child(b)
	return b


func _click_snd() -> void:
	PC.ev("ui", {})


func _rich(parent: Node, min_h := 200) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = false
	r.scroll_active = true
	r.custom_minimum_size = Vector2(0, min_h)
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_theme_font_size_override("normal_font_size", 17)
	r.add_theme_font_size_override("bold_font_size", 18)
	parent.add_child(r)
	return r


func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


## Ancres et décalages fixés explicitement (set_anchors_preset garde la position courante et étire le contrôle)
## Deux-points selon la langue : espace avant en français, pas en allemand
func _colon() -> String:
	return " : " if PC.prefs.lang == "fr" else ": "


func _anchor(c: Control, al: float, at: float, ar: float, ab: float, ol: float, ot: float, or_: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = or_
	c.offset_bottom = ob


func _hud_panel(anchor: String, off: Vector2) -> VBoxContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = &"hud"
	p.add_theme_stylebox_override("panel", theme_r.get_stylebox("hud", "PanelContainer"))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	match anchor:
		"tl":
			p.set_anchors_preset(Control.PRESET_TOP_LEFT)
			p.position = off
		"tr":
			_anchor(p, 1.0, 0.0, 1.0, 0.0, -off.x, off.y, -14, off.y)
			p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		"bc":
			_anchor(p, 0.5, 1.0, 0.5, 1.0, 0, -off.y, 0, -off.y)
			p.grow_horizontal = Control.GROW_DIRECTION_BOTH
			p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	return v


# ------------------------------------------------------------------ Construction
func build() -> void:
	theme_r = _theme()
	root = Control.new()
	root.name = "UIRoot"
	root.theme = theme_r
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# (v6.2 : « vignette de confort » retirée — c'était un voile noir plein écran à 55 % qui assombrissait
	#  toute l'image à chaque mouvement de souris : la lumière semblait s'éteindre / se rallumer)
	hurt = _full_rect(Color(0.6, 0, 0, 0))
	# HUD : état de la boutique
	var a := _hud_panel("tl", Vector2(14, 14))
	hud.money = _lbl(a, "", 20, GOLD)
	hud.trust = _lbl(a, "", 16)
	hud.complaints = _lbl(a, "", 16)
	hud.zone = _lbl(a, "", 15, DIM)
	hud.mode = _lbl(a, "", 13, DIM)
	var o := _hud_panel("tl", Vector2(14, 168))
	_lbl(o, T("ui_orders"), 16, GOLD)
	hud.orders = _lbl(o, "", 15)
	hud.crate = _lbl(o, "", 14, DIM)
	hud.clone = _lbl(o, "", 15, Color(0.75, 0.88, 1.0))
	hud.voice = _lbl(o, "", 15, Color(0.75, 1.0, 0.85))
	hud.test = _lbl(o, "", 14, BAD)
	var b := _hud_panel("bc", Vector2(0, 16))
	hud.recipe = _lbl(b, "", 18)
	hud.recipe.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.held = _lbl(b, "", 15, DIM)
	hud.held.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_bar = ProgressBar.new()
	hp_bar.custom_minimum_size = Vector2(260, 16)
	hp_bar.max_value = 100
	hp_bar.show_percentage = false
	hp_bar.visible = false
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hp_bar)
	# réticule, invite, progression
	crosshair = _lbl(root, "+", 26, Color(1, 1, 1, 0.8))
	_anchor(crosshair, 0.5, 0.5, 0.5, 0.5, 0, 0, 0, 0)
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair.grow_horizontal = Control.GROW_DIRECTION_BOTH
	crosshair.grow_vertical = Control.GROW_DIRECTION_BOTH
	prompt = _lbl(root, "", 19, INK)
	_anchor(prompt, 0.5, 0.5, 0.5, 0.5, -400, 26, 400, 26)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	progress = _lbl(root, "", 18, GOLD)
	_anchor(progress, 0.5, 0.5, 0.5, 0.5, -400, 56, 400, 56)
	progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress.grow_horizontal = Control.GROW_DIRECTION_BOTH
	# messages brefs
	toasts_box = VBoxContainer.new()
	_anchor(toasts_box, 1.0, 0.0, 1.0, 0.0, -470, 14, -14, 14)
	toasts_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	toasts_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toasts_box)
	# dialogue
	dlg_panel = PanelContainer.new()
	_anchor(dlg_panel, 0.5, 1.0, 0.5, 1.0, -420, -110, 420, -110)
	dlg_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dlg_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dlg_panel.visible = false
	root.add_child(dlg_panel)
	var dv := VBoxContainer.new()
	dlg_panel.add_child(dv)
	dlg_name = _lbl(dv, "", 18, GOLD)
	dlg_text = _lbl(dv, "", 18, INK, true)
	dlg_text.custom_minimum_size = Vector2(780, 0)
	dlg_choices = VBoxContainer.new()
	dv.add_child(dlg_choices)
	dlg_next = _lbl(dv, "", 13, DIM)
	dlg_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fade = _full_rect(Color(0, 0, 0, 0))
	for id in ["start", "pause", "settings", "help", "spells", "inventory", "ledger", "book", "choose", "shop", "gameover"]:
		ov_nodes[id] = _overlay_shell(id)
	PC.on("toast", _on_toast)
	PC.on("bark", func(e): bark(e.get("n"), T(str(e.get("key", "")))))
	PC.on("openBook", func(e): open_book(e.get("page", "")))
	PC.on("openLedger", func(_e): open_ledger())
	PC.on("gameOver", _on_game_over)
	PC.on("voice", _on_voice)
	PC.on("inv:changed", func(_e): _refresh_open())
	PC.on("money", func(_e): _refresh_open())
	PC.on("crate", func(_e): _refresh_open())


func _full_rect(c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(r)
	return r


func _overlay_shell(id: String) -> Dictionary:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.visible = false
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(cc)
	var p := PanelContainer.new()
	cc.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	var w := {"book": 1120, "ledger": 820, "help": 820, "shop": 640, "gameover": 760, "start": 680}
	v.custom_minimum_size = Vector2(w.get(id, 520), 0)
	return {"dim": dim, "box": v, "panel": p}


func _ov_box(id: String) -> VBoxContainer:
	var b: VBoxContainer = ov_nodes[id].box
	_clear(b)
	return b


func open_overlay(id: String) -> void:
	if overlay != "":
		ov_nodes[overlay].dim.visible = false
	overlay = id
	ov_nodes[id].dim.visible = true
	PC.player.set_mode("cursor")


func close_overlay() -> void:
	if overlay == "":
		return
	ov_nodes[overlay].dim.visible = false
	var was := overlay
	overlay = ""
	if was == "shop" and PC.supply and PC.supply.merchant:
		PC.supply.merchant.c.set_anim("idle")
	if not dlg.choosing:
		PC.player.set_mode("explore")


func is_paused() -> bool:
	return overlay in PAUSING


func typing() -> bool:
	var f := root.get_viewport().gui_get_focus_owner() if root and root.is_inside_tree() else null
	return f is LineEdit


func _title(box: Node, text: String) -> void:
	var l := _lbl(box, text, 24, GOLD)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _refresh_open() -> void:
	match overlay:
		"inventory":
			open_inventory()
		"ledger":
			open_ledger()
		"shop":
			_draw_shop()
		"book":
			_draw_book()


# ------------------------------------------------------------------ Messages brefs
func _on_toast(e: Dictionary) -> void:
	var text: String = e.get("text", "")
	if text == "":
		return
	var kind: String = e.get("kind", "info")
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(9)
	var col := {"good": Color(0.12, 0.3, 0.18, 0.9), "warn": Color(0.38, 0.27, 0.08, 0.92), "bad": Color(0.42, 0.1, 0.1, 0.92),
		"magic": Color(0.2, 0.16, 0.4, 0.92), "bark": Color(0.18, 0.18, 0.2, 0.85)}
	sb.bg_color = col.get(kind, Color(0.12, 0.1, 0.09, 0.9))
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _lbl(p, text, 16, INK, true)
	l.custom_minimum_size = Vector2(430, 0)
	toasts_box.add_child(p)
	toasts.append({"n": p, "t": minf(7.0, 3.0 + text.length() / 30.0)})
	while toasts.size() > 3:
		var old = toasts.pop_front()
		old.n.queue_free()


func toast_texts() -> Array:
	var out := []
	for t in toasts:
		out.append(t.n.get_child(0).text)
	return out


# ------------------------------------------------------------------ Dialogues
func _speaker(who) -> Dictionary:
	if who == null:
		return {"name": "", "pos": null, "angry": false}
	if who is NPC:
		return {"name": who.name, "pos": who.pos, "angry": who.kind in ["attacker", "complaint"]}
	if str(who) == "player":
		var nm := PC.player_name()
		return {"name": nm if nm != "" else T("you"), "pos": null, "angry": false}
	return {"name": str(who), "pos": null, "angry": false}


func dialog(spec: Dictionary) -> void:
	if dlg.active:
		dlg.queue.append(spec)
		return
	dlg.active = true
	dlg.cur = spec
	dlg.i = 0
	dlg.choosing = false
	dlg_panel.visible = true
	_show_line()


func _show_line() -> void:
	var s: Dictionary = dlg.cur
	var lines: Array = s.get("lines", [])
	if lines.is_empty():
		lines = [{"who": s.get("who"), "text": ""}]
		s.lines = lines
	var ln: Dictionary = lines[dlg.i]
	var sp := _speaker(ln.get("who", s.get("who")))
	var text: String = ln.get("text", T(ln.get("key", "")) if ln.has("key") else "")
	dlg_name.text = sp.name
	dlg_name.add_theme_color_override("font_color", BAD if sp.angry else GOLD)
	dlg_text.text = text
	_clear(dlg_choices)
	dlg_next.text = T("dlg_next")
	if sp.pos != null:
		PC.ev("dialogLine", {"pos": sp.pos, "len": text.length(), "angry": sp.angry})
	var last: bool = dlg.i >= lines.size() - 1
	var choices: Array = s.get("choices", [])
	if last and not choices.is_empty():
		dlg.choosing = true
		dlg_next.text = ""
		for k in range(choices.size()):
			var c: Dictionary = choices[k]
			_btn(dlg_choices, str(k + 1) + ". " + str(c.get("text", "")), _pick.bind(c), c.get("disabled", false))
		PC.player.set_mode("cursor")


func _pick(c: Dictionary) -> void:
	if c.get("disabled", false):
		return
	var s: Dictionary = dlg.cur
	dlg.choosing = false
	_end_dialog()
	if overlay == "":
		PC.player.set_mode("explore")
	var f = s.get("on_choice")
	if f is Callable and f.is_valid():
		f.call(c.get("value"))


func advance() -> void:
	if not dlg.active or dlg.choosing:
		return
	if dlg.i < dlg.cur.lines.size() - 1:
		dlg.i += 1
		_show_line()
		return
	var s: Dictionary = dlg.cur
	_end_dialog()
	var f = s.get("on_end")
	if f is Callable and f.is_valid():
		f.call()


func _end_dialog() -> void:
	dlg.active = false
	dlg.cur = null
	dlg_panel.visible = false
	if not dlg.queue.is_empty():
		var nx = dlg.queue.pop_front()
		dialog.call_deferred(nx)


func dialog_close(all := false) -> void:
	if all:
		dlg.queue = []
	if dlg.active:
		dlg.active = false
		dlg.cur = null
		dlg.choosing = false
		dlg_panel.visible = false
		if overlay == "":
			PC.player.set_mode("explore")


func dialog_active() -> bool:
	return dlg.active


func dialog_choose(k: int) -> void:
	if not dlg.choosing:
		return
	var cs: Array = dlg.cur.get("choices", [])
	if k >= 0 and k < cs.size():
		_pick(cs[k])


func blocks_world() -> bool:
	return dlg.active and not dlg.choosing


func dialog_text() -> String:
	return dlg_text.text if dlg.active else ""


## Murmure d'un passant (bulle brève, sans bloquer)
func bark(n, text: String) -> void:
	var nm: String = n.name if n is NPC and n.name != "" else ""
	PC.toast((nm + _colon() if nm != "" else "") + text, "bark")
	if n is NPC:
		PC.ev("dialogLine", {"pos": n.pos, "len": text.length()})


# ------------------------------------------------------------------ Choix simples (plantation, fusion)
func choose(title: String, options: Array, on_pick: Callable, on_cancel := Callable()) -> void:
	open_overlay("choose")
	var box := _ov_box("choose")
	_title(box, title)
	choose_opts = options
	choose_pick = on_pick
	choose_cancel = on_cancel
	for k in range(options.size()):
		var o: Dictionary = options[k]
		_btn(box, str(k + 1) + ". " + str(o.label), _choose_do.bind(k), o.get("disabled", false))
	_btn(box, T("spm_close"), _choose_cancel)


func _choose_do(k: int) -> void:
	var o: Dictionary = choose_opts[k]
	if o.get("disabled", false):
		return
	var f := choose_pick
	close_overlay()
	f.call(o.value)


func _choose_cancel() -> void:
	var f := choose_cancel
	close_overlay()
	if f.is_valid():
		f.call()


func choose_index(k: int) -> bool:
	if dlg.choosing:
		dialog_choose(k)
		return true
	if overlay == "choose" and k < choose_opts.size():
		_choose_do(k)
		return true
	if overlay == "spells" and k < Data.SPELLS.size():
		close_overlay()
		PC.spells.cast(Data.SPELLS[k].id, "menu")
		return true
	if overlay == "shop" and k < shop_goods.size():
		_shop_buy(k)
		return true
	return false


# ------------------------------------------------------------------ Accueil, pause, réglages, aide
func open_start() -> void:
	open_overlay("start")
	var box := _ov_box("start")
	_title(box, T("game_title"))
	_lbl(box, T("start_sub"), 17, DIM, true)
	var row := HBoxContainer.new()
	box.add_child(row)
	_lbl(row, T("set_name"), 17)
	var le := LineEdit.new()
	le.text = str(PC.prefs.name)
	le.placeholder_text = T("start_name")
	le.max_length = 20
	le.custom_minimum_size = Vector2(300, 0)
	var on_name := func(t: String) -> void:
		PC.prefs.name = t
		PC.save_prefs()
	le.text_changed.connect(on_name)
	row.add_child(le)
	_lbl(box, T("start_ctrl_plain"), 15, INK, true)
	_lbl(box, T("start_note"), 14, DIM, true)
	var r2 := HBoxContainer.new()
	box.add_child(r2)
	_btn(r2, T("start_btn"), _start_game)
	_btn(r2, T("start_lang"), _toggle_lang_start)


func _start_game() -> void:
	close_overlay()
	PC.ev("gameStart", {})


func _toggle_lang_start() -> void:
	_toggle_lang()
	open_start()


func _toggle_lang() -> void:
	PC.prefs.lang = "de" if PC.prefs.lang == "fr" else "fr"
	PC.save_prefs()
	apply_lang()


func apply_lang() -> void:
	# reconstruit les libellés fixes du HUD (les autres textes sont relus à chaque mise à jour)
	_hud_t = 0.0
	PC.ev("lang", {})


func open_pause() -> void:
	open_overlay("pause")
	var box := _ov_box("pause")
	_title(box, T("menu_title"))
	_btn(box, T("menu_resume"), close_overlay)
	_btn(box, T("menu_help"), open_help)
	_btn(box, T("menu_settings"), open_settings)
	_btn(box, T("menu_inventory"), open_inventory)
	_btn(box, T("menu_recenter"), _menu_recenter)
	_btn(box, T("menu_recover"), _menu_recover)
	_btn(box, T("menu_home"), _menu_home)
	_btn(box, T("menu_checkpoint"), _menu_checkpoint)
	_btn(box, T("menu_restart"), _menu_restart)
	_btn(box, T("menu_lang"), _menu_lang)
	if not OS.has_feature("web"):
		_btn(box, T("menu_quit"), _menu_quit)


func _menu_recenter() -> void:
	close_overlay()
	PC.player.recenter()


func _menu_recover() -> void:
	close_overlay()
	PC.items.tidy()
	PC.garden.reset_can()


func _menu_home() -> void:
	close_overlay()
	if not PC.game.attack:
		PC.player.teleport(-0.5, -1.5, PI)


func _menu_checkpoint() -> void:
	close_overlay()
	PC.game.load_checkpoint()


func _menu_restart() -> void:
	close_overlay()
	PC.game.restart()


func _menu_lang() -> void:
	_toggle_lang()
	open_pause()


func _menu_quit() -> void:
	PC.main.quit_clean(0)


func open_settings() -> void:
	open_overlay("settings")
	var box := _ov_box("settings")
	_title(box, T("menu_settings"))
	for s in [["set_master", "vol_master", 0.0, 1.0, 0.05], ["set_amb", "vol_amb", 0.0, 1.0, 0.05], ["set_sfx", "vol_sfx", 0.0, 1.0, 0.05],
			["set_music", "vol_music", 0.0, 1.0, 0.05], ["set_voice", "vol_voice", 0.0, 1.0, 0.05], ["set_sens", "sens", 0.3, 2.5, 0.1], ["set_fov", "fov", 55.0, 95.0, 1.0], ["set_bright", "brightness", 0.5, 1.3, 0.05], ["set_scale", "render_scale", 0.5, 1.0, 0.05]]:
		var row := HBoxContainer.new()
		box.add_child(row)
		var l := _lbl(row, T(s[0]), 16)
		l.custom_minimum_size = Vector2(230, 0)
		var sl := HSlider.new()
		sl.min_value = s[2]
		sl.max_value = s[3]
		sl.step = s[4]
		sl.value = float(PC.prefs.get(s[1], 0.5)) if s[1] != "render_scale" else get_viewport().scaling_3d_scale
		sl.custom_minimum_size = Vector2(240, 24)
		sl.focus_mode = Control.FOCUS_NONE
		sl.value_changed.connect(_set_pref.bind(s[1]))
		row.add_child(sl)
	for c in [["set_mute", "muted"], ["set_invert", "invert_y"], ["set_shadowsHQ", "shadows_hq"]]:
		var cb := CheckBox.new()
		cb.text = T(c[0])
		cb.button_pressed = bool(PC.prefs.get(c[1], c[1] == "shadows_hq"))
		cb.focus_mode = Control.FOCUS_NONE
		cb.toggled.connect(_set_pref.bind(c[1]))
		box.add_child(cb)
	_btn(box, T("set_close"), close_overlay)


func _set_pref(v, key: String) -> void:
	PC.prefs[key] = v
	PC.save_prefs()
	if PC.audio:
		PC.audio.apply_volumes()
	if key == "shadows_hq" and PC.world:
		PC.world.apply_shadow_quality()
	if key == "brightness" and PC.world:
		PC.world.apply_brightness()
	if key == "render_scale" and PC.main:
		PC.main.apply_render_scale()


func open_help() -> void:
	open_overlay("help")
	var box := _ov_box("help")
	_title(box, T("menu_help"))
	var r := _rich(box, 460)
	r.text = T("help_bb")
	_btn(box, T("set_close"), close_overlay)


# ------------------------------------------------------------------ Sorts, inventaire
func open_spells() -> void:
	open_overlay("spells")
	var box := _ov_box("spells")
	_title(box, T("spm_title"))
	_lbl(box, T("spm_voice_ok") if PC.spells.voice_available() else T("spm_voice_no"), 14, DIM, true).custom_minimum_size = Vector2(500, 0)
	for k in range(Data.SPELLS.size()):
		var sp: Dictionary = Data.SPELLS[k]
		var cd: int = PC.spells.cd_left(sp.id)
		var t := "%d. %s « %s » — %s" % [k + 1, sp.icon, T("sp_" + sp.id), T("sp_" + sp.id + "_d")]
		if cd > 0:
			t += " (" + T("spm_cd", {"s": cd}) + ")"
		var b := _btn(box, t, _cast_menu.bind(sp.id))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(500, 0)
	_btn(box, T("spm_close"), close_overlay)


func _cast_menu(id: String) -> void:
	close_overlay()
	PC.spells.cast(id, "menu")


func open_inventory() -> void:
	if overlay != "inventory":
		open_overlay("inventory")
	var box := _ov_box("inventory")
	_title(box, T("inv_title"))
	var G := PC.G
	_lbl(box, T("ui_money", {"m": PC.money_text()}), 19, GOLD)
	var any := false
	var ids: Array = G.stock.keys()
	ids.sort()
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	for k in ids:
		if G.stock[k] > 0:
			any = true
			_lbl(grid, "• " + PC.item_name(k) + "  ×" + str(G.stock[k]), 16)
	if not any:
		_lbl(box, T("inv_empty"), 16, DIM)
	_btn(box, T("inv_close"), close_overlay)


# ------------------------------------------------------------------ Registre : bilan, améliorations, caisse de livraison
func open_ledger() -> void:
	if overlay != "ledger":
		open_overlay("ledger")
		crate_qty = {}
	var box := _ov_box("ledger")
	var G := PC.G
	_title(box, T("led_title"))
	_lbl(box, T("led_stats", {"s": G.stats.served, "v": G.stats.sold, "d": G.stats.discoveries, "r": G.stats.revenue, "e": G.stats.spent}), 15, INK, true)
	_lbl(box, T("bk_trust", {"g": G.good, "b": G.bad, "m": Data.ECON.max_complaints}), 15, INK, true)
	# commande de caisse
	_lbl(box, T("led_crate"), 19, GOLD)
	var c = G.supply.get("crate")
	if c != null:
		var st := T("led_crateComing", {"s": maxi(0, ceili(c.due - PC.time))}) if c.state == "ordered" else (T("led_crateOnWay") if c.state == "coming" else T("led_crateArrived"))
		_lbl(box, st, 16, GOOD, true)
	else:
		_lbl(box, T("led_crateHelp", {"f": Data.CRATE.fee, "s": roundi(Data.CRATE.delay)}), 14, DIM, true)
		# v6.3 : tout se commande, classé par catégorie (un onglet par catégorie, le panier les garde toutes)
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 6)
		box.add_child(tabs)
		for cat in Data.CRATE_CATS:
			var nb := 0
			for g in Data.CRATE.goods:
				if g.cat == cat:
					nb += crate_qty.get(g.id, 0)
			var tb := _btn(tabs, T("led_cat_" + cat) + (" (%d)" % nb if nb > 0 else ""), _crate_tab.bind(cat), cat == crate_cat)
			tb.tooltip_text = T("led_cat_" + cat)
		var grid := GridContainer.new()
		grid.columns = 8   # deux articles par ligne : le registre tient en 720 px de haut
		grid.add_theme_constant_override("h_separation", 6)
		box.add_child(grid)
		var lines := []
		for i in range(Data.CRATE.goods.size()):
			var g: Dictionary = Data.CRATE.goods[i]
			var n: int = crate_qty.get(g.id, 0)
			if n > 0:
				var ln := g.duplicate()
				ln.n = n
				lines.append(ln)
			if g.cat != crate_cat:
				continue
			var l := _lbl(grid, "%s ×%d — %d %s" % [PC.item_name(g.id), g.qty, g.price, T("coin_short")], 15)
			l.custom_minimum_size = Vector2(250, 0)
			_btn(grid, "−", _crate_add.bind(g.id, -1), n <= 0)
			_lbl(grid, str(n), 16, GOLD).custom_minimum_size = Vector2(26, 0)
			_btn(grid, "+", _crate_add.bind(g.id, 1), n >= 5)
		if crate_cat == "potions":
			_lbl(box, T("led_potionsHelp"), 14, DIM, true)
		var cost: int = PC.supply.crate_cost(lines) if not lines.is_empty() else 0
		var row := HBoxContainer.new()
		box.add_child(row)
		_lbl(row, T("led_crateTotal", {"p": cost}) if cost > 0 else T("led_crateEmpty"), 16, GOLD)
		_btn(row, T("led_crateOrder"), _crate_order.bind(lines), lines.is_empty() or G.money < cost)
	# améliorations
	_lbl(box, T("led_offers"), 19, GOLD)
	for u in Data.UPGRADES:
		var owned: bool = G.upgrades.get(u.id, false)
		var offered: bool = G.offers.has(u.id)
		var can: bool = G.money >= u.cost
		var row2 := HBoxContainer.new()
		box.add_child(row2)
		var l2 := _lbl(row2, "%s — %d ✓ · %d %s" % [T("up_" + u.id), u.at, u.cost, T("coin")], 16)
		l2.custom_minimum_size = Vector2(430, 0)
		if owned:
			_lbl(row2, T("led_owned"), 16, GOOD)
		elif offered or PC.infinite_money:   # v6.3 : en argent infini (test), tout s'achète tout de suite
			_btn(row2, T("led_buy", {"c": u.cost}) if can else T("led_cant", {"m": u.cost - G.money}), _buy_upgrade.bind(u.id), not can)
		else:
			_lbl(row2, T("led_at", {"n": u.at}), 15, DIM)
	_btn(box, T("led_close"), close_overlay)


func _crate_add(id: String, d: int) -> void:
	crate_qty[id] = clampi(crate_qty.get(id, 0) + d, 0, 5)
	open_ledger()


func _crate_tab(cat: String) -> void:
	crate_cat = cat
	open_ledger()


func _crate_order(lines: Array) -> void:
	if PC.supply.order_crate(lines):
		crate_qty = {}
		close_overlay()


func _buy_upgrade(id: String) -> void:
	close_overlay()
	PC.game.buy_upgrade(id, null)


# ------------------------------------------------------------------ Marchand ambulant
func shop_open(title: String, goods: Array, buy_cb: Callable) -> void:
	shop_title = title
	shop_goods = goods
	shop_buy = buy_cb
	open_overlay("shop")
	_draw_shop()


func _draw_shop() -> void:
	var box := _ov_box("shop")
	_title(box, shop_title)
	_lbl(box, T("shop_sub", {"m": PC.money_text()}), 15, DIM, true)
	for k in range(shop_goods.size()):
		var g: Dictionary = shop_goods[k]
		var nm := PC.item_name(g.id) + (" ×" + str(g.qty) if g.qty > 1 else "")
		var have: int = PC.G.stock.get(g.id, 0)
		var b := _btn(box, "%d. %s — %d %s   (%s)" % [k + 1, nm, g.price, T("coin"), T("bk_have", {"n": have})], _shop_buy.bind(k), PC.G.money < g.price)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_btn(box, T("spm_close"), close_overlay)


func _shop_buy(k: int) -> void:
	if shop_buy.is_valid():
		shop_buy.call(shop_goods[k])
	if overlay == "shop":
		_draw_shop()


func shop_is_open() -> bool:
	return overlay == "shop"


func shop_close_if(title: String) -> void:
	if overlay == "shop" and shop_title == title:
		close_overlay()


# ------------------------------------------------------------------ Grimoire
func open_book(page := "") -> void:
	if overlay == "book":
		close_overlay()
		return
	if PC.game.mode() in ["attack", "gameover"]:
		return
	if page == "recipe":
		book.tab = "recipes"
	if book.sel == null:
		book.sel = PC.craft.recipe if PC.craft.recipe != null else Data.RECIPE_ORDER[0]
	open_overlay("book")
	_draw_book()


func _draw_book() -> void:
	var box := _ov_box("book")
	var tabs := HBoxContainer.new()
	box.add_child(tabs)
	for tb in ["recipes", "garden", "spells", "journal"]:
		var b := _btn(tabs, T("bk_" + tb), _book_tab.bind(tb))
		if book.tab == tb:
			b.add_theme_color_override("font_color", GOLD)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(spacer)
	_btn(tabs, T("bk_close"), close_overlay)
	var body := HBoxContainer.new()
	body.custom_minimum_size = Vector2(0, 560)
	box.add_child(body)
	match book.tab:
		"recipes":
			_book_recipes(body)
		"garden":
			_book_garden(body)
		"spells":
			_book_spells(body)
		_:
			_book_journal(body)


func _book_tab(tb: String) -> void:
	book.tab = tb
	_draw_book()


func _col(body: Node, w: int) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(w, 560)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	return v


func _hex(c: int) -> String:
	return "#%06x" % c


func _book_recipes(body: Node) -> void:
	var left := _col(body, 380)
	_lbl(left, T("bk_recipes"), 22, GOLD)
	for rid in Data.RECIPE_ORDER:
		var t := T("rec_" + rid) + ("   ← " + T("bk_current") if PC.craft.recipe == rid else "")
		var b := _btn(left, t, _book_sel.bind(rid))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_color_override("font_color", Color.hex((Data.RECIPES[rid].color << 8) | 0xff).lerp(INK, 0.35) if book.sel != rid else GOLD)
	_lbl(left, T("bk_cloneTasks"), 14, DIM, true).custom_minimum_size = Vector2(360, 0)
	var right := _col(body, 700)
	var rid: String = book.sel
	var r: Dictionary = Data.RECIPES[rid]
	var rt := _rich(right, 470)
	var s := "[font_size=24][color=%s]%s[/color][/font_size]\n[i]%s%s%s[/i]\n\n" % [_hex(r.color), T("rec_" + rid), T("bk_effect"), _colon(), T("rec_" + rid + "_fx")]
	var need := {}
	for st in r.steps:
		if st.type == "add":
			var id: String = str(st.ing[0] if st.ing is Array else st.ing)
			need[id] = need.get(id, 0) + 1
		if st.type == "pour":
			need[("potion:" + str(st.potion)) if st.has("potion") else str(st.ing)] = 1
	s += "[b][color=#e8c060]%s[/color][/b]\n" % T("bk_ingredients")
	for id in need:
		if id == "eau":
			s += "• %s\n" % PC.item_name("eau")
		elif id.begins_with("potion:"):
			var pr: String = id.substr(7)
			s += "• %s  [i](%s)[/i]\n" % [T("rec_" + pr), T("bk_potionIng")]
		else:
			var have: int = PC.G.stock.get(id, 0)
			s += "• %s%s  (%s) — [i]%s[/i]%s\n" % ["[color=#ff8a70]" if have <= 0 else "", PC.item_name(id), T("bk_have", {"n": have}), PC.source_hint(id), "[/color]" if have <= 0 else ""]
	s += "\n[b][color=#e8c060]%s[/color][/b]\n" % T("bk_steps")
	var active: bool = PC.craft.recipe == rid
	for i in range(r.steps.size()):
		var st: Dictionary = r.steps[i]
		var cur: bool = active and PC.craft.step == i
		var done: bool = active and PC.craft.step > i
		var line := "%d. %s%s%s" % [i + 1, PC.craft.describe(st), ("  ✦ " + T("bk_clone")) if st.actor == "both" else "", "  ✓" if done else ""]
		if cur:
			line = "[bgcolor=#5a4010][b]" + line + "[/b][/bgcolor]"
		elif done:
			line = "[color=#9aa58a]" + line + "[/color]"
		s += line + "\n"
	rt.text = s
	if not active:
		_btn(right, T("bk_prepare"), _book_prepare.bind(rid))


func _book_sel(rid: String) -> void:
	book.sel = rid
	_draw_book()


func _book_prepare(rid: String) -> void:
	if PC.craft.select(rid, "player"):
		PC.toast(T("rec_" + rid) + " — " + T("bk_current"), "info")
	_draw_book()


func _book_garden(body: Node) -> void:
	var left := _col(body, 540)
	_lbl(left, T("bk_species"), 22, GOLD)
	var rt := _rich(left, 480)
	var s := ""
	for sp in Data.SPECIES:
		var d: Dictionary = Data.SPECIES[sp]
		if d.get("hybrid", false) and not PC.G.journal.has("fusion:graine_" + sp):
			var planted := false
			for p in PC.G.garden:
				if p.species == sp:
					planted = true
			if not planted:
				continue
		var y := []
		for k in d.yield:
			y.append(PC.item_name(k) + " ×" + str(d.yield[k]))
		s += "[color=%s]●[/color] [b]%s[/b]\n   %s · 3 × %d s%s\n" % [_hex(d.color), T("species_" + sp), ", ".join(PackedStringArray(y)), roundi(d.stage_time), ("  · " + T("bk_seedBack")) if d.get("seed_back", false) else ("  · " + T("bk_regrow"))]
	var seeds := []
	for k in Data.ITEMS:
		if Data.ITEMS[k].has("seed") and PC.G.stock.get(k, 0) > 0:
			seeds.append(PC.item_name(k) + " ×" + str(PC.G.stock[k]))
	s += "\n[i]" + T("bk_demoPace", {"s": 22}) + "[/i]\n" + T("bk_seedsHave", {"n": ", ".join(PackedStringArray(seeds)) if not seeds.is_empty() else "—"})
	rt.text = s
	var right := _col(body, 540)
	_lbl(right, T("bk_fusions"), 22, GOLD)
	var rt2 := _rich(right, 300)
	var s2 := ""
	for f in Data.FUSIONS:
		var known: bool = PC.G.journal.has("fusion:" + f.out)
		if known:
			s2 += "• %s + %s → [b]%s[/b]\n" % [PC.item_name(f.a), PC.item_name(f.b), PC.item_name(f.out)]
		else:
			s2 += "• %s (%s + ?)\n" % [T("bk_fusionUnknown"), PC.item_name(f.a)]
	s2 += "\n[i]" + T("bk_fusionHelp") + "[/i]"
	rt2.text = s2


func _book_spells(body: Node) -> void:
	var left := _col(body, 640)
	_lbl(left, T("bk_spells"), 22, GOLD)
	var rt := _rich(left, 480)
	var s := ""
	for sp in Data.SPELLS:
		var ph: Array = PC.tl("sp_" + sp.id + "_ph")
		s += "[b]%s « %s »[/b]\n   %s · %d s\n   [i]%s[/i]\n" % [sp.icon, T("sp_" + sp.id), T("sp_" + sp.id + "_d"), roundi(sp.cooldown), " / ".join(PackedStringArray(ph.slice(0, 3)))]
	rt.text = s
	var right := _col(body, 440)
	_lbl(right, T("spm_voice_ok") if PC.spells.voice_available() else T("spm_voice_no"), 15, DIM, true).custom_minimum_size = Vector2(420, 0)


func _book_journal(body: Node) -> void:
	var G := PC.G
	var left := _col(body, 540)
	_lbl(left, T("bk_journal"), 22, GOLD)
	_lbl(left, T("bk_trust", {"g": G.good, "b": G.bad, "m": Data.ECON.max_complaints}), 16, INK, true).custom_minimum_size = Vector2(520, 0)
	_lbl(left, T("led_stats", {"s": G.stats.served, "v": G.stats.sold, "d": G.stats.discoveries, "r": G.stats.revenue, "e": G.stats.spent}), 15, INK, true).custom_minimum_size = Vector2(520, 0)
	var right := _col(body, 540)
	_lbl(right, T("bk_warnings"), 22, GOLD)
	if G.warnings.is_empty():
		_lbl(right, T("bk_noWarn"), 16, DIM)
	for i in range(G.warnings.size()):
		var w: Dictionary = G.warnings[i]
		var l := _lbl(right, "%d. %s" % [i + 1, T("go_wronged", {"n": w.name, "r": T("rec_" + str(w.wanted)), "g": T("rec_" + str(w.got)) if w.got != null else T("potion_ruined")})], 15, BAD if w.level >= 4 else INK, true)
		l.custom_minimum_size = Vector2(520, 0)


# ------------------------------------------------------------------ Game Over
func _on_game_over(e: Dictionary) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 2.0)
	var show := func() -> void: _show_game_over(e)
	tw.tween_callback(show)


func _show_game_over(e: Dictionary) -> void:
	open_overlay("gameover")
	var box := _ov_box("gameover")
	_title(box, T("go_title"))
	_lbl(box, T("go_text"), 17, DIM, true)
	_lbl(box, T("go_causes"), 19, GOLD)
	var lines := []
	for w in e.get("wronged", []):
		lines.append("• " + T("go_wronged", {"n": w.name, "r": T("rec_" + str(w.wanted)), "g": T("rec_" + str(w.got)) if w.get("got") != null else T("potion_ruined")}))
	lines.append(T("go_bad", {"b": e.get("bad", 0)}))
	lines.append(T("go_warns", {"w": e.get("warnings", []).size()}))
	_lbl(box, "\n".join(PackedStringArray(lines)), 16, INK, true).custom_minimum_size = Vector2(720, 0)
	var row := HBoxContainer.new()
	box.add_child(row)
	_btn(row, T("go_restart"), _go_restart)
	_btn(row, T("go_checkpoint"), _go_checkpoint)


func _go_restart() -> void:
	close_overlay()
	fade.color.a = 0.0
	PC.game.restart()


func _go_checkpoint() -> void:
	close_overlay()
	fade.color.a = 0.0
	PC.game.load_checkpoint()


func _on_voice(e: Dictionary) -> void:
	if e.get("status", "") == "ended" and str(e.get("text", "")) != "":
		hud.voice.text = T("vo_heard", {"t": e.text})
		_heard_t = 3.5


# ------------------------------------------------------------------ Mise à jour
func update(dt: float) -> void:
	for i in range(toasts.size() - 1, -1, -1):
		var o: Dictionary = toasts[i]
		o.t -= dt
		if o.t < 0.4:
			o.n.modulate.a = maxf(0.0, o.t / 0.4)
		if o.t <= 0:
			o.n.queue_free()
			toasts.remove_at(i)
	var P = PC.player
	var G := PC.G
	var tgt = P.target
	var lbl: String = tgt.label(P.held) if tgt and P.mode == "explore" else ""
	prompt.text = lbl
	crosshair.visible = P.mode == "explore" and not P.frozen and not P.vr
	crosshair.add_theme_color_override("font_color", GOLD if tgt else Color(1, 1, 1, 0.75))
	# progression de mélange / chauffe
	var C: Craft = PC.craft
	var s = C.current_step()
	var st: Dictionary = PC.items.stir_st.last
	var prog := ""
	if s != null and s.type == "stir" and (PC.items.stir_st.show > 0 or C.stir_prog > 0):
		prog = T("ui_stir", {"p": "%.1f" % C.stir_prog, "n": s.dur, "d": T("dir_" + s.dir)})
		if not st.is_empty() and PC.items.stir_st.show > 0:
			if st.get("counted", false):
				prog += " · " + T("stir_counted")
			elif st.get("reason") != null:
				prog += " · " + T("stir_" + str(st.reason))
	elif s != null and s.type == "heat" and C.heat:
		prog = T("ui_heatProg", {"p": "%.1f" % C.heat_prog, "n": s.dur})
	PC.items.stir_st.show = maxf(0.0, PC.items.stir_st.show - dt)
	progress.text = prog
	var atk: bool = PC.game.attack
	hurt.color.a = (1.0 - P.hp / 100.0) * 0.6 if atk else 0.0
	hp_bar.visible = atk
	hp_bar.value = P.hp
	if _heard_t > 0:
		_heard_t -= dt
	_hud_t -= dt
	if _hud_t > 0:
		return
	_hud_t = 0.2
	hud.money.text = T("ui_money", {"m": PC.money_text()}) + ("  " + T("ui_moneyTest") if PC.infinite_money else "")
	hud.trust.text = T("ui_trust", {"n": G.good})
	hud.complaints.text = T("ui_complaints", {"n": G.bad, "m": Data.ECON.max_complaints})
	hud.complaints.add_theme_color_override("font_color", BAD if G.bad >= 4 else (GOLD if G.bad >= 2 else INK))
	hud.zone.text = T("zone_" + str(P.zone))
	hud.mode.text = T("ui_modeCursor") if P.mode == "cursor" else (T("ui_modeVR") if P.vr else T("ui_modeExplore"))
	var lines := []
	for c in PC.npcs.customers:
		if c.order != null and c.order.state in ["pending", "accepted"]:
			var o: Dictionary = c.order
			var t: String = c.name + _colon() + T("rec_" + o.recipe)
			if o.state == "pending":
				t += " (" + T("ui_orderPending") + ")"
			elif o.get("patience", 0) > 0:
				t += " " + T("ui_orderLeft", {"s": maxi(0, ceili(o.patience - (PC.time - o.accepted_at)))})
			lines.append(t)
	hud.orders.text = "\n".join(PackedStringArray(lines)) if not lines.is_empty() else T("ui_noOrder")
	var cr = G.supply.get("crate")
	hud.crate.text = ""
	if cr != null:
		hud.crate.text = T("ui_crate", {"s": maxi(0, ceili(cr.due - PC.time))}) if cr.state == "ordered" else T("ui_crateHere")
	if PC.supply.merchant_present():
		hud.crate.text += ("\n" if hud.crate.text != "" else "") + T("ui_merchantHere")
	hud.held.text = T("ui_held", {"n": PC.items.name_of(P.held) if P.held else T("ui_nothing")})
	if C.recipe == null:
		hud.recipe.text = T("ui_noRecipe")
		hud.recipe.add_theme_color_override("font_color", DIM)
	else:
		var r: Dictionary = Data.RECIPES[C.recipe]
		var line := T("rec_" + C.recipe) + " · "
		if C.ruined != null:
			line += T("ui_ruined")
		elif s != null:
			line += T("ui_step", {"i": C.step + 1, "n": r.steps.size(), "s": C.describe(s)}) + " (" + (T("ui_stepBoth") if s.actor == "both" else T("ui_stepActor")) + ")"
		hud.recipe.text = line
		hud.recipe.add_theme_color_override("font_color", BAD if C.ruined != null else Color.hex((r.color << 8) | 0xff).lerp(INK, 0.4))
	var K = PC.clone
	hud.clone.visible = K.active
	if K.active:
		hud.clone.text = T("ui_clone", {"s": roundi(K.left), "i": K.intent if K.intent != "" else "…"})
	var v: Dictionary = PC.spells.voice
	hud.voice.visible = v.listening or _heard_t > 0
	if v.listening:
		hud.voice.text = "🎙 " + T("vo_listening")
	hud.test.visible = G.get("test", false)
	hud.test.text = T("ui_testShort")


# ------------------------------------------------------------------ VR : interface dans une texture devant le joueur
func vr_attach() -> void:
	vr_vp = SubViewport.new()
	vr_vp.size = Vector2i(1280, 800)
	vr_vp.transparent_bg = true
	vr_vp.gui_embed_subwindows = true
	vr_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vr_vp)
	remove_child(root)
	vr_vp.add_child(root)
	root.size = Vector2(1280, 800)
	vr_quad = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.0)
	vr_quad.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = vr_vp.get_texture()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR   # texte net (pas de niveaux de détail flous)
	m.no_depth_test = true
	m.render_priority = 10
	vr_quad.material_override = m
	vr_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PC.world.add_child(vr_quad)


func vr_update() -> void:
	if vr_quad == null:
		return
	var P = PC.player
	var cam: Node3D = P.xr_cam
	var f := -cam.global_basis.z
	f.y = 0
	f = f.normalized() if f.length() > 0.01 else Vector3(0, 0, -1)
	# Panneau d'interface : en jeu, petit et en bas du champ de vision (il ne cache plus la scène) ; dès qu'un
	# menu, le grimoire ou un dialogue est ouvert, il revient en grand face au joueur pour être lu et pointé.
	var focus: bool = P.mode == "cursor" or overlay != "" or dialog_active()
	var want := cam.global_position + f * (1.25 if focus else 1.1) + Vector3(0, -0.12 if focus else -0.55, 0)
	var sc_want := 1.0 if focus else 0.55
	vr_quad.global_position = vr_quad.global_position.lerp(want, 0.08)
	var s := lerpf(vr_quad.scale.x, sc_want, 0.12)
	vr_quad.look_at(cam.global_position, Vector3.UP, true)
	vr_quad.scale = Vector3(s, s, 1.0)
	# pointeur : rayon de la manette droite vers le panneau quand un menu est ouvert
	if P.mode != "cursor":
		return
	var ctl: Node3D = P.ctl_r
	var o := ctl.global_position
	var d := -ctl.global_basis.z
	var plane := Plane(vr_quad.global_basis.z, vr_quad.global_position)
	var hitp = plane.intersects_ray(o, d)
	if hitp == null:
		return
	var local: Vector3 = vr_quad.to_local(hitp)
	var uv := Vector2(local.x / 1.6 + 0.5, 0.5 - local.y / 1.0)   # (to_local tient compte de l'échelle du panneau)
	if uv.x < 0 or uv.x > 1 or uv.y < 0 or uv.y > 1:
		return
	var px := uv * Vector2(vr_vp.size)
	var mm := InputEventMouseMotion.new()
	mm.position = px
	mm.global_position = px
	vr_vp.push_input(mm)
	var trig: bool = P.ctl_r.get_float("trigger") > 0.6
	if trig != bool(get_meta("vr_trig", false)):
		set_meta("vr_trig", trig)
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = trig
		mb.position = px
		mb.global_position = px
		vr_vp.push_input(mb)
