extends Node3D
## Point d'entrée (port de main.js, version 3) : construction dans l'ordre, boucle principale, raccourcis
## clavier, éclairage intérieur selon les volets, miroir magique (texture basse résolution, une image sur deux),
## mode VR OpenXR si l'interface s'initialise (lancer avec --xr-mode on), compteur de performances (F3),
## lancement des scénarios de test (-- --test=nom).

const MX := 4.72
const MY := 1.55
const MZ := -1.6

var vr := false
var mirror_vp: SubViewport
var mirror_cam: Camera3D
var mirror_glass: MeshInstance3D
var _mirror_frame := 0
var perf_label: Label
var perf := {"frames": 0, "t": 0.0, "fps": 0.0, "min_fps": 999.0, "samples": []}
var _sys := {}


func _ready() -> void:
	PC.main = self
	get_tree().set_auto_accept_quit(false)
	DisplayServer.window_set_title("Potion Craft — La boutique et son jardin (v6)")
	_build()
	if PC.test_mode:
		var scr = load("res://game/tests/tests.gd")
		if scr == null or not scr.can_instantiate():
			printerr("[TEST] FAIL script de test illisible")
			get_tree().quit(2)
			return
		var tests = scr.new()
		add_child(tests)
		tests.run.call_deferred(str(PC.args.test))
	else:
		PC.ui.open_start()


func _add(script_path: String, nm: String, parent: Node = self) -> Node:
	var n: Node = load(script_path).new()
	n.name = nm
	parent.add_child(n)
	_sys[nm] = n
	return n


func _exit_tree() -> void:
	PC.shutdown()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_clean(0)


## Sortie propre : on coupe d'abord tous les sons, puis on laisse passer quelques images pour que le serveur
## audio relâche les lectures en cours (≈ 150 ms réelles) (sinon Godot signale des ressources encore utilisées à la fermeture).
var _quitting := false
func quit_clean(code: int = 0) -> void:
	if _quitting:
		return
	_quitting = true
	get_tree().paused = false   # un lecteur en pause ne relâche pas ses lectures
	if PC.audio and PC.audio.has_method("silence"):
		PC.audio.silence()
	var t0 := Time.get_ticks_msec()
	var n := 0
	while n < 4 or Time.get_ticks_msec() - t0 < 150:   # temps réel : le mixage audio n'avance pas au rythme des images
		await get_tree().process_frame
		n += 1
	get_tree().quit(code)


func _build() -> void:
	var game = _add("res://game/systems/game.gd", "Game")
	PC.game = game
	PC.G = game.new_state()
	PC.craft = Craft.new()
	var world = _add("res://game/world/world.gd", "World")
	PC.world = world
	world.build()
	var player := CharacterBody3D.new()
	player.set_script(load("res://game/player/player.gd"))
	player.name = "Player"
	add_child(player)
	var items = _add("res://game/world/items.gd", "Items")
	PC.items = items
	items.build()
	items.tools_create()
	var npcs = _add("res://game/npc/npcs.gd", "NPCs")
	PC.npcs = npcs
	var garden = _add("res://game/systems/garden.gd", "Garden")
	PC.garden = garden
	garden.build()
	var effects = _add("res://game/systems/effects.gd", "Effects")
	PC.effects = effects
	effects.build()
	var clone = _add("res://game/systems/clone.gd", "Clone")
	PC.clone = clone
	var spells = _add("res://game/systems/spells.gd", "Spells")
	PC.spells = spells
	var supply = _add("res://game/systems/supply.gd", "Supply")
	PC.supply = supply
	var audio = _add("res://game/systems/audio.gd", "Audio")
	var ui = _add("res://game/ui/ui.gd", "UI")
	ui.build()
	npcs.setup_street()
	game.setup()
	supply.setup()
	clone.setup()
	audio.setup()
	spells.voice_init()
	_perf_overlay()   # (miroir retiré en v6.1 à la demande : coûteux en VR et peu utile)
	game.restart()
	items.refresh_stock_views()
	garden.refresh_all()
	apply_render_scale()
	_try_xr()
	if PC.args.has("potions"):   # test des effets : une potion de chaque type au départ
		var n: int = items.give_test_potions()
		PC.after(1.5, func(): PC.toast("Test : %d potions (une de chaque type) sur l'étagère à potions" % n, "info"), "game")
		get_tree().create_timer(4.0).timeout.connect(func():
			var left: Array = PC.items.all.filter(func(it): return it.type == "bottle" and it.data.get("potion") != null and not it.dead)
			print("[v6] potions de test présentes après 4 s : %d" % left.size()))


## Résolution du rendu 3D (l'interface reste nette). Réglage « render_scale » ; s'il n'a jamais été choisi,
## 80 % sur une carte graphique intégrée (Intel UHD…), 100 % sinon. --scale=0.75 force une valeur.
func apply_render_scale() -> void:
	var v: float = float(PC.prefs.get("render_scale", 0.0))
	if PC.args.has("scale"):
		v = float(PC.args.scale)
	if v <= 0.0:
		v = 0.8 if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU else 1.0
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR   # (FSR : rendu Forward+ seulement)
	vp.scaling_3d_scale = clampf(v, 0.5, 1.0)


# ------------------------------------------------------------------ VR (OpenXR)
func _try_xr() -> void:
	if PC.test_mode or PC.args.get("xr", "") == "off":
		return
	var xri := XRServer.find_interface("OpenXR")
	if xri == null or not xri.is_initialized():
		if PC.args.has("vr"):
			PC.toast(PC.ts("msg_noVR"), "warn")
		return
	vr = true
	var vp := get_viewport()
	vp.use_xr = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# netteté dans le casque : anticrénelage MSAA 4x (bords et objets fins ne scintillent plus) et pleine
	# résolution 3D, sauf si la personne a choisi une autre valeur dans les Réglages (ou --scale=…)
	vp.msaa_3d = Viewport.MSAA_4X
	if float(PC.prefs.get("render_scale", 0.0)) <= 0.0 and not PC.args.has("scale"):
		vp.scaling_3d_scale = 1.0
	PC.player.setup_vr()
	PC.ui.vr_attach()
	print("[v6] OpenXR initialisé : mode VR actif")


func shortcut(nm: String) -> void:
	var ui = PC.ui
	match nm:
		"pause":
			if ui.overlay == "":
				ui.open_pause()
			else:
				ui.close_overlay()
		"spells":
			if ui.overlay == "":
				ui.open_spells()
		"book":
			ui.open_book("")
		"drop":
			if ui.overlay == "" and not PC.player.frozen:
				PC.player.drop_held()
		"cork":
			if PC.player.held and PC.player.held.type == "bottle" and not PC.player.frozen:
				PC.items.toggle_cork(PC.player.held)
		"use":
			if not PC.player.frozen:
				PC.effects.use_held()
		"tidy":
			PC.items.tidy()


# ------------------------------------------------------------------ Raccourcis clavier
func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo:
		return
	var k: int = e.physical_keycode
	var ui = PC.ui
	var P = PC.player
	if k == KEY_F3:
		perf_label.visible = not perf_label.visible
		return
	if k == KEY_TAB:
		if ui.overlay != "" and not (ui.overlay in ["start", "gameover"]):
			ui.close_overlay()
		elif ui.overlay == "":
			P.set_mode("explore" if P.mode == "cursor" else "cursor")
		return
	if k == KEY_ESCAPE:
		if ui.overlay != "" and not (ui.overlay in ["gameover", "start"]):
			ui.close_overlay()
		elif ui.overlay == "" and not ui.dlg.choosing:
			ui.open_pause()
		return
	if k >= KEY_1 and k <= KEY_9:
		ui.choose_index(k - KEY_1)
		return
	if k == KEY_SPACE or k == KEY_ENTER or k == KEY_KP_ENTER:
		if ui.blocks_world():
			ui.advance()
		return
	if ui.overlay in ["start", "gameover"] or ui.typing():
		return
	if k == KEY_B:
		ui.open_book("")
		return
	if ui.overlay != "":
		return
	match k:
		KEY_P:
			ui.open_pause()
			return
		KEY_G:
			ui.open_spells()
			return
		KEY_I:
			ui.open_inventory()
			return
		KEY_L:
			ui.open_ledger()
			return
		KEY_H:
			ui.open_help()
			return
		KEY_R:
			P.recenter()
			return
	if ui.dialog_active() or P.frozen:
		return
	match k:
		KEY_C:
			shortcut("cork")
		KEY_F:
			shortcut("use")
		KEY_Q:
			shortcut("drop")
		KEY_V:
			PC.spells.start_listening()


# ------------------------------------------------------------------ Miroir magique (coût maîtrisé)
## Miroir plan exact : caméra placée au symétrique de l'œil du joueur, tournée perpendiculairement au miroir,
## avec un frustum décalé dont le plan proche EST le plan du miroir (rien derrière le mur n'apparaît) et dont
## le cadre est exactement la glace (l'image se plaque sans déformation). Coût maîtrisé : petite image,
## mise à jour une image sur deux, seulement quand le joueur est dans la boutique à moins de 7,5 m.
const MIRROR_W := 0.8
const MIRROR_H := 1.4
const MIRROR_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
uniform sampler2D reflection : source_color, filter_linear, repeat_disable;
uniform vec3 tint : source_color = vec3(0.87, 0.91, 1.0);
void fragment() {
	vec2 c = (UV - 0.5) * 2.0;
	if (dot(c, c) > 1.0) { discard; }   // glace ovale, inscrite dans le cadre
	ALBEDO = texture(reflection, vec2(1.0 - UV.x, UV.y)).rgb * tint;
}
"""


func _mirror() -> void:
	mirror_vp = SubViewport.new()
	mirror_vp.size = Vector2i(256, 448)
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	mirror_vp.msaa_3d = Viewport.MSAA_DISABLED
	add_child(mirror_vp)
	mirror_cam = Camera3D.new()
	mirror_cam.cull_mask = 0xFFFFF & ~Mk.VIS_MIRROR   # la caméra du miroir ne filme ni la glace ni son cadre
	mirror_cam.far = 30.0
	mirror_cam.projection = Camera3D.PROJECTION_FRUSTUM
	mirror_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	mirror_cam.rotation = Vector3(0, PI / 2, 0)        # regarde vers -x, comme le miroir (accroché au mur est)
	mirror_vp.add_child(mirror_cam)
	var g := Mk.node(PC.world, Vector3(MX, MY, MZ), "Mirror")
	g.rotation.y = -PI / 2
	var sh := Shader.new()
	sh.code = MIRROR_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("reflection", mirror_vp.get_texture())
	mirror_glass = MeshInstance3D.new()
	mirror_glass.mesh = Mk.quad(MIRROR_W, MIRROR_H)
	mirror_glass.material_override = m
	mirror_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mirror_glass.layers = Mk.VIS_MIRROR
	g.add_child(mirror_glass)
	var frame := Mk.mi(g, Mk.torus(0.78, 0.05, 40, 8), Mk.mat(0xd7a64a, {"metal": 0.8, "rough": 0.3}), Vector3(0, 0, 0.01), Vector3(PI / 2, 0, 0), Vector3(0.58, 1, 0.98), false)
	frame.layers = Mk.VIS_MIRROR
	var gem := Mk.mi(g, Mk.octa(0.05), Mk.mat(0x9fe6ff, {"emissive": 0x3ab8d8, "emi": 0.8}), Vector3(0, 0.8, 0.03), Vector3.ZERO, Vector3.ONE, false)
	gem.layers = Mk.VIS_MIRROR


func _update_mirror() -> void:
	if mirror_vp == null:
		return
	var pp: Vector3 = PC.player.pos
	var near: bool = PC.player.zone == "shop" and Vector2(pp.x - MX, pp.z - MZ).length() < 7.5 and pp.x < MX
	if not near:
		return
	_mirror_frame += 1
	if vr:
		# VR : reflet net et mis à jour à chaque image (en basse résolution une image sur deux, il saccade et paraît faux)
		if mirror_vp.size.x != 640:
			mirror_vp.size = Vector2i(640, 1120)
	elif _mirror_frame % 2 != 0:
		return
	var cp: Vector3 = PC.player.cam_pos()
	var c := Vector3(2.0 * MX - cp.x, cp.y, cp.z)       # œil reflété, derrière le miroir
	mirror_cam.position = c
	var d := maxf(0.02, c.x - MX)                       # distance au plan du miroir = plan proche
	# repère de la caméra : droite = -z du monde, haut = +y ; décalage du centre de la glace dans ce repère
	mirror_cam.set_frustum(MIRROR_H, Vector2(c.z - MZ, MY - c.y), d, 30.0)
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


# ------------------------------------------------------------------ Performances (F3)
func _perf_overlay() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 20
	add_child(cl)
	perf_label = Label.new()
	perf_label.anchor_top = 1.0
	perf_label.anchor_bottom = 1.0
	perf_label.offset_left = 14
	perf_label.offset_top = -120
	perf_label.offset_bottom = -10
	perf_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	perf_label.add_theme_font_size_override("font_size", 14)
	perf_label.add_theme_color_override("font_outline_color", Color.BLACK)
	perf_label.add_theme_constant_override("outline_size", 4)
	perf_label.visible = PC.args.has("perf")
	cl.add_child(perf_label)


func perf_stats() -> Dictionary:
	return {
		"fps": Engine.get_frames_per_second(),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"vram_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"gpu": RenderingServer.get_video_adapter_name(),
	}


# ------------------------------------------------------------------ Boucle principale
func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var ui = PC.ui
	var paused: bool = ui.is_paused()
	PC.paused = paused
	PC.player.update(0.0 if paused else dt)
	if not paused:
		PC.update_time(dt)
		PC.craft.update(dt)
		PC.npcs.update(dt)
		PC.npcs.tick(dt)
		PC.clone.update(dt)
		PC.garden.update(dt, PC.time)
		PC.effects.update(dt, PC.time)
		PC.game.update(dt)
		PC.supply.update(dt)
		PC.world.update(dt, PC.time)
		PC.items.update(dt, PC.time)
		PC.player.update_avatar(dt)
	PC.spells.update(dt)
	PC.audio.update(dt)
	ui.update(dt)
	if vr:
		ui.vr_update()
	_lighting(dt)
	_update_mirror()
	perf.frames += 1
	if perf_label.visible:
		var s := perf_stats()
		perf_label.text = "FPS %d · appels %d · objets %d · triangles %d · VRAM %.0f Mo · %s" % [s.fps, s.draw_calls, s.objects, s.primitives, s.vram_mb, s.gpu]


## Éclairage intérieur / extérieur selon le lieu et l'ouverture des volets (comme la v3)
func _lighting(dt: float) -> void:
	var W = PC.world
	var inside: bool = PC.player.zone == "shop"
	var sh: Array = PC.items.shutters
	var open := 0.0
	for s in sh:
		if s.open:
			open += 0.5
	var k := minf(1.0, dt * 2.0)
	var env: Environment = W.env.environment if W.env is WorldEnvironment else W.env
	if env:
		env.ambient_light_energy += ((0.36 + 0.3 * open if inside else 0.85) - env.ambient_light_energy) * k
	for i in range(W.window_lights.size()):
		var o: bool = i < sh.size() and sh[i].open
		var l: SpotLight3D = W.window_lights[i]
		l.light_energy += ((1.1 if o else 0.0) - l.light_energy) * k
		var m: Material = W.shafts[i].material_override
		if m is StandardMaterial3D:
			m.albedo_color.a += ((0.15 if o else 0.0) - m.albedo_color.a) * k
	var dmg: bool = PC.game.damage
	var lamp_want: float = (0.15 if dmg else (1.1 if PC.G.upgrades.get("renovation", false) else 0.8)) * ((0.5 + randf() * 0.5) if dmg else 1.0)
	W.lamp_light.light_energy += (lamp_want - W.lamp_light.light_energy) * minf(1.0, dt * 3.0)
	W.lamp_light.light_color = PC.col(0xff6a4a) if dmg else PC.col(0xffc888)
	W.work_light.light_energy = 0.6 + 0.3 * open if inside else 0.25
