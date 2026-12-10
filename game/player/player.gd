extends CharacterBody3D
## Le joueur à la première personne (port de player.js, version 3) + variante VR (OpenXR).
## Bureau : déplacement ZQSD/WASD (touches physiques), regard à la souris (capturée) ou clic droit glissé / flèches,
## visée au réticule (portée, occlusion par les murs), main et objet tenu, manipulations maintenues
## (verser, remuer : la souris déplace la cuillère dans le chaudron), pas, vitalité, avatar pour le miroir.
## VR : XROrigin3D + XRCamera3D + deux manettes ; le rayon part de la manette droite, l'objet tenu suit la main,
## remuer = vrai mouvement circulaire de la main au-dessus du chaudron. Les gestes simulés à la souris ne sont
## PAS une reconnaissance de gestes validée sur casque.

const EYE := 1.65
const ARM := 1.05
const REACH_D := 0.34
const SHOULDER := Vector3(0.3, -0.5, 0.32)
const POSE := {
	"ing": [0, 0.035, -0.06, 0, 0, 0], "seed": [0, 0.035, -0.06, 0, 0, 0], "knife": [0, 0.02, -0.06, 0, 0, 0],
	"pestle": [0, 0.0, -0.05, 0.4, 0, 0], "spoon": [0, -0.04, -0.05, 0.3, 0, 0.3], "jug": [0, -0.02, -0.05, 0, 0.4, 0],
	"can": [0.02, -0.03, -0.06, 0, 0.6, 0], "bottle": [0, -0.01, -0.05, 0, 0, 0],
}
const GRIP := {"spoon": [0, 0.5, 0], "knife": [0, 0.012, 0.06], "pestle": [0, 0.15, 0], "jug": [-0.085, 0.12, 0], "can": [0, 0.22, 0], "bottle": [0, 0.1, 0], "ing": [0, 0, 0], "seed": [0, 0, 0]}

var pos: Vector3:
	get:
		return global_position
	set(v):
		global_position = Vector3(v.x, 0, v.z)
const VR_TURN_SPEED := 110.0   # rotation fluide au stick droit en VR (degrés / s, stick à fond)
var yaw := PI * 0.85
var pitch := -0.12
var held: Item = null
var tilt := 0.0
var spoon_tip := Vector3.ZERO
var target: Inter = null
var hit := {}
var mode := "explore"
var frozen := false
var look_only := false
var hp := 100
var zone := "shop"
var down := false
var hold_first := false
var manip := false
var moved := 0.0
var speed := 3.4
var bot_move = null          # tests : {x, z, run} déplacement simulé (mêmes collisions que les touches)

var head: Node3D
var cam: Camera3D
var anchor: Node3D
var hand_g: Node3D
var arm_mi: MeshInstance3D
var cuff_mi: MeshInstance3D
var avatar: Chara
var _chop_t := 0.0
var _pound_t := 0.0
var _reach_t := 0.0
var _reach_pt := Vector3.ZERO
var _step_acc := 0.0
var _bob := 0.0
var _rdrag := false

# VR
var vr := false
var origin: XROrigin3D
var xr_cam: XRCamera3D
var ctl_l: XRController3D
var ctl_r: XRController3D
var _snap_ready := true
var _vr_trigger := false
var laser: MeshInstance3D


func _ready() -> void:
	PC.player = self
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = Mk.LAYER_PLAYER
	collision_mask = Mk.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.28
	shape.height = 1.7
	cs.shape = shape
	cs.position.y = 0.85
	add_child(cs)
	head = Mk.node(self, Vector3(0, EYE, 0), "Head")
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.near = 0.04
	cam.far = 260.0
	cam.cull_mask = 0xFFFFF & ~Mk.VIS_AVATAR
	head.add_child(cam)
	cam.current = true
	anchor = Mk.node(cam, Vector3(0.25, -0.25, -0.5), "HandAnchor")
	_build_hand()
	avatar = Chara.new({"role": "player", "color": 0x1f6f6a, "sleeve": 0x1f6f6a, "pants": 0x3a2a2e, "seed": 2, "hair": 0x5a3a1a})
	avatar.name = "MirrorAvatar"
	PC.world.add_child(avatar)
	_set_layers(avatar, Mk.VIS_AVATAR)
	reset()


func _set_layers(n: Node, l: int) -> void:
	if n is VisualInstance3D:
		n.layers = l
	for c in n.get_children():
		_set_layers(c, l)


## v6.2 : le sorcier n'a pas de bras — seuls des GANTS magiques flottent et manipulent les objets
## (pas de peau, pas de manche ; un revers évasé et un liseré doré, légère lueur).
const GLOVE := 0x3c2a5e
const GLOVE_GLOW := 0x6a4aa8


static func glove_mat() -> StandardMaterial3D:
	return Mk.mat(GLOVE, {"rough": 0.55, "emissive": GLOVE_GLOW, "emi": 0.18})


func _build_hand() -> void:
	hand_g = Mk.node(anchor, Vector3.ZERO, "Hand")
	var glove := glove_mat()
	var trim := Mk.mat(0xe8c060, {"metal": 0.5, "rough": 0.4})
	Mk.mi(hand_g, Mk.sph(0.045, 12, 10), glove, Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.7, 1.2), false)
	for i in range(4):
		Mk.mi(hand_g, Mk.cap(0.009, 0.048), glove, Vector3(-0.025 + i * 0.017, 0.012, -0.05), Vector3(-1.2, 0, 0), Vector3.ONE, false)
	Mk.mi(hand_g, Mk.cap(0.01, 0.04), glove, Vector3(0.04, -0.004, -0.012), Vector3(-0.9, 0, -0.9), Vector3.ONE, false)
	arm_mi = Mk.mi(anchor, Mk.cyl(0.045, 0.055, 0.32, 10), glove, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	arm_mi.visible = false   # pas de bras
	# revers du gant : court, évasé vers l'arrière, liseré doré
	cuff_mi = Mk.mi(anchor, Mk.cyl(0.042, 0.052, 0.032, 14), glove, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	Mk.mi(cuff_mi, Mk.cyl(0.054, 0.054, 0.008, 14), trim, Vector3(0, -0.016, 0), Vector3.ZERO, Vector3.ONE, false)


func camera() -> Camera3D:
	return xr_cam if vr else cam


func cam_pos() -> Vector3:
	return camera().global_position


# ------------------------------------------------------------------ VR (OpenXR)
func setup_vr() -> void:
	vr = true
	origin = XROrigin3D.new()
	origin.name = "XROrigin"
	add_child(origin)
	xr_cam = XRCamera3D.new()
	xr_cam.near = 0.04
	xr_cam.far = 260.0
	xr_cam.cull_mask = cam.cull_mask
	origin.add_child(xr_cam)
	ctl_l = XRController3D.new()
	ctl_l.tracker = &"left_hand"
	ctl_l.pose = &"aim"
	origin.add_child(ctl_l)
	ctl_r = XRController3D.new()
	ctl_r.tracker = &"right_hand"
	ctl_r.pose = &"aim"
	origin.add_child(ctl_r)
	for c in [ctl_l, ctl_r]:
		var g := Mk.node(c, Vector3.ZERO)
		# gant magique flottant (pas de bras) : paume, doigts, revers évasé à liseré doré
		var gm := glove_mat()
		Mk.mi(g, Mk.sph(0.04, 10, 8), gm, Vector3(0, -0.02, 0.05), Vector3.ZERO, Vector3(1, 0.7, 1.3), false)
		for i in range(4):
			Mk.mi(g, Mk.cap(0.008, 0.042), gm, Vector3(-0.022 + i * 0.015, -0.01, 0.0), Vector3(-1.3, 0, 0), Vector3.ONE, false)
		Mk.mi(g, Mk.cyl(0.046, 0.06, 0.05, 12), gm, Vector3(0, -0.025, 0.11), Vector3(PI / 2, 0, 0), Vector3.ONE, false)
		Mk.mi(g, Mk.cyl(0.062, 0.062, 0.01, 12), Mk.mat(0xe8c060, {"metal": 0.5, "rough": 0.4}), Vector3(0, -0.025, 0.135), Vector3(PI / 2, 0, 0), Vector3.ONE, false)
	laser = Mk.mi(ctl_r, Mk.cyl(0.002, 0.002, 1.0, 6), Mk.umat(0x9fe6ff, {"alpha": 0.5}), Vector3(0, 0, -0.5), Vector3(PI / 2, 0, 0), Vector3.ONE, false)
	xr_cam.current = true
	cam.current = false
	head.visible = false
	# la main tenant les objets suit la manette droite
	anchor.get_parent().remove_child(anchor)
	ctl_r.add_child(anchor)
	anchor.position = Vector3(0, -0.03, 0.02)
	anchor.rotation = Vector3.ZERO
	hand_g.visible = false
	arm_mi.visible = false
	cuff_mi.visible = false
	ctl_r.button_pressed.connect(_vr_pressed.bind("r"))
	ctl_r.button_released.connect(_vr_released.bind("r"))
	ctl_l.button_pressed.connect(_vr_pressed.bind("l"))
	ctl_l.button_released.connect(_vr_released.bind("l"))


func _vr_pressed(nm: String, side: String) -> void:
	if side == "r":
		match nm:
			"trigger_click":
				_press_primary()
			"grip_click":
				if PC.main:
					PC.main.shortcut("drop")
			"ax_button":
				if PC.main:
					PC.main.shortcut("cork")
			"by_button":
				if PC.main:
					PC.main.shortcut("use")
	else:
		match nm:
			"menu_button":
				if PC.main:
					PC.main.shortcut("pause")
			"ax_button":
				if PC.main:
					PC.main.shortcut("spells")
			"by_button":
				if PC.main:
					PC.main.shortcut("book")
			"trigger_click":
				if PC.spells:
					PC.spells.start_listening()
			"primary_click":
				if PC.main:
					PC.main.shortcut("tidy")


func _vr_released(nm: String, side: String) -> void:
	if side == "r" and nm == "trigger_click":
		_release_primary()


# ------------------------------------------------------------------ Objet tenu
func take(it: Item) -> bool:
	if held != null:
		PC.toast(PC.ts("msg_handsFull"), "warn")
		return false
	if it.container:
		it.container.release(it)
	it.holder = "player"
	it.at_home = false
	var xf := it.obj.global_transform
	if it.obj.get_parent():
		it.obj.get_parent().remove_child(it.obj)
	anchor.add_child(it.obj)
	it.obj.global_transform = xf
	var p: Array = POSE.get(it.type, POSE.ing)
	var from := it.obj.position
	var to := Vector3(p[0], p[1], p[2])
	var o := it.obj
	var step := func(k: float) -> void:
		if is_instance_valid(o) and o.get_parent() == anchor:
			o.position = from.lerp(to, k)
	PC.tween(0.18, step, null, "game")
	it.obj.rotation = Vector3(p[3], p[4], p[5])
	held = it
	PC.ev("grab", {"it": it})
	PC.ev("held", {"it": it})
	return true


func release(it) -> void:
	if held == it and it != null:
		held = null
		it.holder = ""
		if is_instance_valid(it.obj):
			PC.items.reparent_world(it.obj)
		PC.ev("held", {"it": null})


func mouth_world() -> Vector3:
	var it := held
	if it == null or not is_instance_valid(it.obj):
		return cam_pos()
	match it.type:
		"jug":
			return it.obj.to_global(Vector3(0.07, 0.21, 0))
		"bottle":
			return it.obj.to_global(Vector3(0, it.parts.B.top, 0))
		"can":
			return it.obj.to_global(Vector3(0.25, 0.28, 0))
	return it.obj.global_position


func hand_world() -> Vector3:
	return hand_g.global_position if not vr else ctl_r.global_position


func chop() -> void:
	_chop_t = 0.22


func pound() -> void:
	_pound_t = 0.22


func reach_to(pt: Vector3) -> void:
	_reach_pt = pt
	_reach_t = REACH_D


## Poser l'objet tenu (Q) : rangement intelligent
func drop_held() -> void:
	var it := held
	if it == null:
		return
	if it.type == "can":
		PC.garden.reset_can()
		PC.toast(PC.ts("msg_canBack"), "info")
		return
	if PC.items.homes.has(it.type) and zone == "shop":
		PC.items.tool_place(it)
		PC.ev("place", {"it": it, "where": "tool", "pos": it.obj.global_position})
		return
	if it.type == "ing" and it.data.get("state", "whole") == "whole" and it.data.get("ing"):
		PC.game.inv_add(it.data.ing, 1, "return")
		release(it)
		PC.items.remove(it)
		PC.toast(PC.ts("msg_backToStock", {"n": PC.item_name(it.data.ing)}), "info")
		return
	if it.type == "seed":
		PC.game.inv_add(it.data.id, 1, "return")
		release(it)
		PC.items.remove(it)
		return
	if it.type == "bottle" and zone == "shop" and PC.items.rack_store(it):
		PC.toast(PC.ts("msg_toRack"), "info")
		return
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var p := pos + f * 0.6
	p.y = 0.03
	PC.items.place_world(it, p, randf() * 6.0)
	PC.ev("place", {"it": it, "where": "floor", "pos": p})


# ------------------------------------------------------------------ Entrées (bureau)
func set_mode(m: String) -> void:
	if mode == m:
		return
	mode = m
	down = false
	end_hold()
	_apply_mouse()
	PC.ev("mode", {"mode": m})


func _apply_mouse() -> void:
	if vr or PC.test_mode:
		return
	if mode == "explore" and DisplayServer.window_is_focused():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		down = false
		end_hold()
		if not vr and not PC.test_mode:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(e: InputEvent) -> void:
	if vr:
		return
	if e is InputEventMouseButton:
		if mode == "cursor":
			return
		if e.button_index == MOUSE_BUTTON_RIGHT:
			_rdrag = e.pressed
			return
		if e.button_index != MOUSE_BUTTON_LEFT:
			return
		if e.pressed:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not PC.test_mode:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_press_primary()
		else:
			_release_primary()
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion:
		if mode == "cursor":
			return
		var dx: float = e.relative.x
		var dy: float = e.relative.y
		if manip:
			manip_move(dx, dy)
			return
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _rdrag:
			var s := 0.0022 * float(PC.prefs.sens)
			yaw -= dx * s
			pitch -= dy * s * (-1.0 if PC.prefs.invert_y else 1.0)


func _press_primary() -> void:
	PC.ev("userGesture", {})
	if PC.ui and PC.ui.blocks_world():
		PC.ui.advance()
		return
	if mode == "cursor":
		return
	down = true
	hold_first = true
	click()


func _release_primary() -> void:
	down = false
	end_hold()


# ------------------------------------------------------------------ Visée et interaction
func update_target() -> void:
	target = null
	hit = {}
	if frozen and not look_only:
		return
	if mode == "cursor":
		return
	var from: Vector3
	var dir: Vector3
	if vr and (_vr_cauldron_target() or _vr_fountain_target()):
		return
	if vr:
		from = ctl_r.global_position
		dir = -ctl_r.global_basis.z
	else:
		from = cam.global_position
		dir = -cam.global_basis.z
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 4.5, Mk.LAYER_INTER | Mk.LAYER_VIEW)
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var ex: Array[RID] = []
	for _i in range(16):
		q.exclude = ex
		var r := space.intersect_ray(q)
		if r.is_empty():
			return
		var col = r.collider
		if not (col is Area3D):
			return  # mur : la visée s'arrête
		var e = col.get_meta("inter") if col.has_meta("inter") else null
		var d := from.distance_to(r.position)
		if e == null or not col.is_visible_in_tree() or (held != null and e.item == held) or not e.enabled() or d > e.reach:
			ex.append(r.rid)
			continue
		target = e
		hit = {"position": r.position, "normal": r.normal, "distance": d}
		return


## VR : verser (cruche, bouteille) et remuer (cuillère) se font la main AU-DESSUS du chaudron. En inclinant
## la cruche, la manette ne pointe plus le chaudron : le rayon le manquait et l'eau était perdue. Quand
## l'objet tenu est au-dessus de la cuve, le chaudron devient la cible, quelle que soit la direction du rayon.
var _cauldron_e: Inter = null

func _vr_cauldron_target() -> bool:
	if held == null or not (held.type in ["jug", "bottle", "spoon"]) or PC.items == null:
		return false
	if _cauldron_e == null:
		for e in PC.items.inters:
			if e.id == "cauldron":
				_cauldron_e = e
				break
	if _cauldron_e == null or not _cauldron_e.enabled():
		return false
	var C: Vector3 = PC.items.CAULDRON_TOP
	var p := mouth_world() if held.type != "spoon" else held.obj.global_position
	var flat := Vector2(p.x - C.x, p.z - C.z).length()
	if flat > 0.6 or p.y < C.y - 0.25 or p.y > C.y + 0.9:
		return false
	target = _cauldron_e
	hit = {"position": C, "normal": Vector3.UP, "distance": ctl_r.global_position.distance_to(C)}
	return true


## VR : la carafe (ou l'arrosoir) tenue sous le robinet : la fontaine devient la cible ; gâchette = remplir.
var _fountain_e: Inter = null

func _vr_fountain_target() -> bool:
	if held == null or not (held.type in ["jug", "can"]) or PC.items == null:
		return false
	if _fountain_e == null:
		_fountain_e = PC.items.find("fountain")
	if _fountain_e == null:
		return false
	var p: Vector3 = held.obj.global_position
	var s: Vector3 = PC.items.SPOUT
	if Vector2(p.x - s.x, p.z - s.z).length() > 0.35 or p.y > s.y + 0.1 or p.y < s.y - 0.7:
		return false
	target = _fountain_e
	hit = {"position": s, "normal": Vector3.UP, "distance": ctl_r.global_position.distance_to(s)}
	return true


## VR : montrer ce qui est sélectionné. Le rayon s'arrête sur l'objet visé, un point lumineux marque l'endroit
## touché et le nom de l'action (« Prendre : couteau », « Verser dans le chaudron »…) flotte au-dessus.
var _vr_dot: MeshInstance3D
var _vr_label: Label3D

func _vr_pointer() -> void:
	if laser == null:
		return
	if _vr_dot == null:
		_vr_dot = Mk.mi(PC.world, Mk.sph(0.016, 10, 8), Mk.umat(0xfff3a0), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
		_vr_label = Label3D.new()
		_vr_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_vr_label.no_depth_test = true
		_vr_label.render_priority = 9
		_vr_label.font_size = 40
		_vr_label.pixel_size = 0.0011
		_vr_label.outline_size = 10
		_vr_label.outline_modulate = Color(0.05, 0.04, 0.1, 0.95)
		_vr_label.modulate = Color(1.0, 0.96, 0.82)
		PC.world.add_child(_vr_label)
	var has := target != null and not hit.is_empty() and mode == "explore" and not frozen
	var L := 1.5
	if has:
		L = clampf(ctl_r.global_position.distance_to(hit.position), 0.05, 4.5)
	laser.scale = Vector3(1, L, 1)
	laser.position = Vector3(0, 0, -L * 0.5)
	_vr_dot.visible = has
	_vr_label.visible = false
	if has:
		_vr_dot.global_position = hit.position
		var txt := str(target.label(held))
		if txt != "":
			_vr_label.text = txt
			_vr_label.global_position = hit.position + Vector3(0, 0.12, 0)
			_vr_label.visible = true


func click() -> void:
	if frozen:
		return
	var e := target
	if e == null:
		if held:
			PC.ev("clickEmpty", {})
		return
	if not hit.is_empty() and not (e.npc != null and held == null):
		reach_to(hit.position)
	e.click(held, hit)


func hold_tick(dt: float) -> void:
	if not down or frozen:
		return
	var e := target
	var h := held
	if h and h.type in ["jug", "bottle", "can"] and e == null:
		# incliner dans le vide : le liquide est perdu, rien n'atteint une cible située ailleurs
		if h.type != "can":
			PC.items.pour_spill(h, dt, hold_first)
		hold_first = false
		return
	if h and h.type in ["jug", "bottle", "can"] and not e.has_hold():
		hold_first = false
		return   # on vise un objet qui ne reçoit pas de liquide : on ne verse pas, on ne perd rien
	if e and e.has_hold():
		var ctx := {"first": hold_first, "hit": hit}
		hold_first = false
		e.hold(h, dt, ctx)
		if h and h.type == "spoon" and e.id == "cauldron":
			manip = true


func end_hold() -> void:
	if manip:
		manip = false
		PC.items.stir_release()
	if target and held != null:
		target.release(held)
	PC.items.pour.done = true


func manip_move(dx: float, dy: float) -> void:
	var s := 0.0016 * float(PC.prefs.sens)
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	spoon_tip += right * dx * s - fwd * dy * s
	_clamp_tip()


func _clamp_tip() -> void:
	var c: Vector3 = PC.world.CAULDRON
	var d := Vector2(spoon_tip.x - c.x, spoon_tip.z - c.z).length()
	var R := 0.33
	if d > R:
		spoon_tip.x = c.x + (spoon_tip.x - c.x) / d * R
		spoon_tip.z = c.z + (spoon_tip.z - c.z) / d * R


# ------------------------------------------------------------------ Aides (tests et menus)
func teleport(x: float, z: float, y = null) -> void:
	velocity = Vector3.ZERO
	pos = Vector3(x, 0, z)
	if y != null:
		yaw = y


func look_at_point(p: Vector3) -> void:
	var cp := Vector3(pos.x, EYE, pos.z)
	var d := p - cp
	yaw = atan2(-d.x, -d.z)
	pitch = atan2(d.y, Vector2(d.x, d.z).length())
	_apply_camera()


func recenter() -> void:
	pitch = -0.1
	if vr:
		XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)
	PC.toast(PC.ts("msg_recentered"), "info")


func reset() -> void:
	teleport(-2.2, -4.8, PI * 0.85)
	pitch = -0.12
	hp = 100
	frozen = false
	look_only = false
	manip = false
	down = false
	if held:
		var h := held
		held = null
		h.holder = ""
		if is_instance_valid(h.obj):
			PC.items.reparent_world(h.obj)


func _apply_camera() -> void:
	pitch = clampf(pitch, -1.35, 1.25)
	head.position = Vector3(0, EYE + sin(_bob) * 0.025, 0)
	head.rotation = Vector3(pitch, yaw, 0)
	if absf(cam.fov - float(PC.prefs.fov)) > 0.01:
		cam.fov = float(PC.prefs.fov)


# ------------------------------------------------------------------ Mise à jour
func update(dt: float) -> void:
	var explore := mode == "explore"
	if vr:
		_vr_update(dt)
	elif explore and not manip:
		var ls := 1.8 * dt * float(PC.prefs.sens)
		if Input.is_physical_key_pressed(KEY_LEFT):
			yaw += ls
		if Input.is_physical_key_pressed(KEY_RIGHT):
			yaw -= ls
		if Input.is_physical_key_pressed(KEY_UP):
			pitch += ls
		if Input.is_physical_key_pressed(KEY_DOWN):
			pitch -= ls
	# déplacement
	var mv := Vector3.ZERO
	var run := false
	if not frozen and explore and dt > 0:
		var f := 0.0
		var s := 0.0
		if not (PC.ui and PC.ui.typing()):
			f = (1.0 if Input.is_physical_key_pressed(KEY_W) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_S) else 0.0)
			s = (1.0 if Input.is_physical_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_A) else 0.0)
			run = Input.is_physical_key_pressed(KEY_SHIFT)
		if vr:
			var st := ctl_l.get_vector2("primary")
			if st.length() > 0.15:
				f = st.y
				s = st.x
		if f != 0.0 or s != 0.0:
			var l := Vector2(f, s).length()
			if l > 1.0:
				f /= l
				s /= l
			mv = Vector3(-sin(yaw) * f + cos(yaw) * s, 0, -cos(yaw) * f - sin(yaw) * s)
		elif bot_move != null:
			mv = Vector3(bot_move.x, 0, bot_move.z)
			run = bot_move.get("run", false)
	if mv != Vector3.ZERO and dt > 0:
		var before := global_position
		velocity = mv * (5.2 if run else speed)
		move_and_slide()
		global_position.y = 0.0
		var m := Vector2(global_position.x - before.x, global_position.z - before.z).length()
		moved += m
		_step_acc += m
		_bob += m * 7.0
		if _step_acc > 0.62:
			_step_acc = 0.0
			PC.ev("step", {"pos": pos, "player": true, "zone": zone})
	else:
		velocity = Vector3.ZERO
	zone = PC.world.zone_at(pos)
	if not vr:
		_apply_camera()
	update_target()
	if vr:
		_vr_pointer()
	_update_hand(dt)
	hold_tick(dt)


func _update_hand(dt: float) -> void:
	var it := held
	hand_g.visible = not vr and (not frozen or look_only)
	var rest := Vector3(0, -0.01 if it else -0.05 + sin(_bob) * 0.01, 0)
	var hand_want := rest
	if it and is_instance_valid(it.obj):
		var p: Array = POSE.get(it.type, POSE.ing)
		var local := Vector3(p[0], p[1], p[2])
		var working := false
		var tid := target.id if target else ""
		var C: Vector3 = PC.items.CAULDRON_TOP
		var cp := cam_pos()
		if vr:
			# la main réelle tient l'objet ; remuer = la position de la cuillère au-dessus du chaudron
			if it.type == "spoon":
				var tipw := it.obj.global_position
				spoon_tip = Vector3(tipw.x, C.y, tipw.z)
				_clamp_tip()
				if tid == "cauldron":
					manip = down
		elif tid == "cauldron" and it.type in ["spoon", "jug", "bottle"]:
			if it.type == "spoon":
				if not manip:
					var dir := Vector3(C.x - cp.x, 0, C.z - cp.z).normalized()
					spoon_tip = Vector3(C.x - dir.x * 0.18, C.y, C.z - dir.z * 0.18)
				local = anchor.to_local(Vector3(spoon_tip.x, C.y - 0.02, spoon_tip.z))
			else:
				var dir2 := Vector3(C.x - cp.x, 0, C.z - cp.z).normalized()
				local = anchor.to_local(Vector3(C.x - dir2.x * 0.3, C.y + 0.28, C.z - dir2.z * 0.3))
			working = true
		elif tid == "board" and it.type == "knife":
			var ch := sin((_chop_t / 0.22) * PI) if _chop_t > 0 else 0.0
			local = anchor.to_local(PC.items.BOARD_TOP + Vector3(0.02, 0.1 - ch * 0.08, 0.1))
			working = true
		elif tid == "mortar" and it.type == "pestle":
			var pd := sin((_pound_t / 0.22) * PI) if _pound_t > 0 else 0.0
			local = anchor.to_local(PC.items.MORTAR_TOP + Vector3(0, 0.09 - pd * 0.07, 0))
			working = true
		elif tid == "fountain" and it.type in ["jug", "can"]:
			local = anchor.to_local(PC.items.SPOUT + Vector3(0, -0.24, 0))
			working = true
		elif not hit.is_empty() and it.type == "can" and tid.begins_with("plot"):
			local = anchor.to_local(_near_hit(cp, 0.5, 0.35))
			working = true
		elif not hit.is_empty() and it.type == "bottle" and it.data.get("potion") != null and tid in ["mannequin", "brazier"]:
			local = anchor.to_local(_near_hit(cp, 0.28, 0.3))
			working = true
		if not vr:
			if working:
				# la main tient l'outil par son manche ; trop loin : outil et main s'arrêtent au bout du bras
				var g: Array = GRIP.get(it.type, [0, 0, 0])
				var gl := Basis.from_euler(it.obj.rotation) * Vector3(g[0], g[1], g[2])
				var hw := local + gl
				if hw.length() > ARM:
					hw = hw.normalized() * ARM
					local = hw - gl
				hand_want = hw
			it.obj.position = it.obj.position.lerp(local, 1.0 - pow(0.0005, dt))
		var tilt_want := -1.9 if tilt > 0 else 0.0
		it.obj.rotation.z += ((float(p[5]) + tilt_want) - it.obj.rotation.z) * minf(1.0, dt * 8.0)
		if it.type == "knife" and _chop_t > 0:
			it.obj.rotation.x = -sin((_chop_t / 0.22) * PI) * 0.9
		elif it.type == "pestle" and _pound_t > 0 and not working:
			it.obj.position.y -= sin((_pound_t / 0.22) * PI) * 0.06
		else:
			it.obj.rotation.x += (float(p[3]) - it.obj.rotation.x) * minf(1.0, dt * 8.0)
	_chop_t = maxf(0.0, _chop_t - dt)
	_pound_t = maxf(0.0, _pound_t - dt)
	tilt = 0.0
	if vr:
		return
	# geste vers ce qu'on vient de toucher (prendre, poser, acheter, récolter, ouvrir…)
	if _reach_t > 0:
		_reach_t = maxf(0.0, _reach_t - dt)
		var k := sin((1.0 - _reach_t / REACH_D) * PI)
		var tl := anchor.to_local(_reach_pt)
		if tl.length() > ARM:
			tl = tl.normalized() * ARM
		hand_want = hand_want.lerp(tl, k * 0.9)
	hand_g.position = hand_g.position.lerp(hand_want, 1.0 - pow(0.00005, maxf(dt, 0.0001)))
	# l'avant-bras relie toujours la main à l'épaule (hors champ), même bras tendu
	var wrist := hand_g.position + Vector3(0.015, -0.025, 0.035)
	var d := SHOULDER - wrist
	var len := d.length()
	arm_mi.visible = false   # v6.2 : gants seuls, pas de bras
	cuff_mi.visible = hand_g.visible
	if len > 0.001:
		var q := Quaternion(Vector3.DOWN, d / len)
		cuff_mi.transform = Transform3D(Basis(q), wrist + d / len * 0.012)


func _near_hit(cp: Vector3, up: float, back: float) -> Vector3:
	var hp: Vector3 = hit.position
	var to_cam := cp - hp
	to_cam.y = 0
	to_cam = to_cam.normalized()
	return hp + to_cam * back + Vector3(0, up, 0)


## VR : le corps (capsule de collision) suit la tête. Sans cela, la capsule reste au centre de l'espace de jeu
## pendant que le joueur se déplace physiquement : il traverse comptoirs et murs, et le stick bute au mauvais endroit.
## On peut se pencher (au-dessus du chaudron, d'un comptoir) jusqu'à VR_LEAN ; au-delà, la vue est repoussée
## au bord de l'obstacle (pas de vision à travers les murs).
const VR_LEAN := 0.35

func _follow_head(dt: float) -> void:
	if dt <= 0.0 or origin == null:
		return
	var hp := xr_cam.global_position
	var want := Vector3(hp.x - global_position.x, 0, hp.z - global_position.z)
	if want.length() < 0.02:
		return
	var before := global_position
	velocity = want / dt
	move_and_slide()
	velocity = Vector3.ZERO
	global_position.y = 0.0
	var moved := global_position - before
	moved.y = 0.0
	origin.global_position -= moved            # la tête reste là où elle est physiquement
	var blocked := want - moved
	var over := blocked.length() - VR_LEAN
	if over > 0.0:
		origin.global_position -= blocked.normalized() * over


var _vr_centered := 0   # 0 : pas encore de suivi ; 1 : recentrage demandé ; 2 : prêt

func _vr_update(dt: float) -> void:
	# Au démarrage, la tête est placée par rapport au centre de la zone de jeu Meta : si le joueur se tient loin
	# de ce centre, il apparaît hors de la boutique. Dès que le casque transmet sa position, on recentre la vue
	# sur le point d'apparition ; le corps ne suit la tête qu'ensuite.
	if _vr_centered < 2:
		if _vr_centered == 0 and xr_cam.position.length() > 0.05:
			XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)
			_vr_centered = 1
		elif _vr_centered == 1 and Vector2(xr_cam.position.x, xr_cam.position.z).length() < 0.25:
			_vr_centered = 2
	else:
		_follow_head(dt)
	# lacet de la tête (utilisé par le déplacement, le clone, la dépose au sol)
	var fz := -xr_cam.global_basis.z
	yaw = atan2(-fz.x, -fz.z)
	pitch = asin(clampf(fz.y, -1.0, 1.0))
	# rotation continue et fluide (stick droit), autour de la tête ; vitesse ∝ inclinaison du stick
	# (remplace l'ancienne rotation par crans de 30°, jugée saccadée)
	var st := ctl_r.get_vector2("primary")
	var dead := 0.2
	if absf(st.x) > dead:
		var k := (absf(st.x) - dead) / (1.0 - dead)
		var ang := -signf(st.x) * k * k * deg_to_rad(VR_TURN_SPEED) * float(PC.prefs.sens) * dt
		var hp := xr_cam.global_position
		rotate_y(ang)
		var after := xr_cam.global_position
		global_position += Vector3(hp.x - after.x, 0, hp.z - after.z)
	# appui continu de la gâchette (sécurité si le signal « relâché » est manqué)
	var trig := ctl_r.get_float("trigger") > 0.6
	if not trig and down:
		_release_primary()
	if laser:
		laser.visible = mode == "explore"


func update_avatar(dt: float) -> void:
	var a := avatar
	a.position = Vector3(pos.x, 0, pos.z)
	a.rotation.y = yaw + PI
	var walking := velocity.length() > 0.1
	a.set_anim("idle" if frozen else ("walk" if walking else ("order" if held else "idle")))
	a.look = 0.0
	a.update(dt)
	a.head.rotation.x = -pitch * 0.5
