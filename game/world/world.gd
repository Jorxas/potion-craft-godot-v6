extends Node3D
## Le décor : boutique (coque et mobilier fixe, mêmes cotes que la version 3), rue vue de l'intérieur
## (façades, étals, pavés — décor inaccessible), jardin clos derrière la boutique avec un paysage au-delà,
## ciel, lumières, collisions, zones et repères de navigation des personnages.
## Coordonnées (m) : x vers l'est, z vers le sud (rue au sud), porte de la boutique en (0, 0).

const SH := {"x0": -5.0, "x1": 5.0, "z0": -8.0, "z1": 0.0, "h": 3.4}
const FWIN := [[-3.6, -2.2], [2.2, 3.6]]
const GARDEN := {"x0": -7.0, "x1": 8.0, "z0": -18.5, "z1": -8.0}

var COUNTER_TOP := 1.02
var BENCH_TOP := 0.95
var CAULDRON := Vector3(0, 0, -5.8)
var FOUNTAIN := Vector3(-4.4, 0.9, -4.3)
var SALE_SLOTS: Array = []
var STAND_SLOTS: Array = [Vector3(2.05, 0.92, -1.15), Vector3(2.5, 0.92, -1.15), Vector3(2.95, 0.92, -1.15)]
var RACK_SLOTS: Array = []
var CABINET := {"x0": -4.6, "x1": -1.4, "z": -7.32, "rows": [1.0, 1.45, 1.9]}   # v6.2 : rangées au-dessus de l'établi
var LECTERN := Vector3(3.2, 1.08, -3.9)
var CRATE := Vector3(-2.1, 0.78, -4.05)
var MANNEQUIN := Vector3(3.75, 0, -6.55)
var BRAZIER := Vector3(4.45, 0, -7.25)
var PLOTS: Array = [Vector3(-4.2, 0, -11.2), Vector3(-1.8, 0, -11.2), Vector3(0.6, 0, -11.2), Vector3(-4.2, 0, -13.8), Vector3(-1.8, 0, -13.8), Vector3(0.6, 0, -13.8)]
var WELL := Vector3(5.4, 0, -11.6)
var GRAFTER := Vector3(2.8, 0, -13.6)
var MIRROR := Vector3(4.72, 1.55, -1.6)
var spots := {}
var street_loop: Array = []

var env: Environment
var sun: DirectionalLight3D
var hearth_light: OmniLight3D
var lamp_light: OmniLight3D
var work_light: OmniLight3D
var window_lights: Array = []   # vide depuis v6.2 (rayons retirés)
var shafts: Array = []
var anim: Array = []              # callables (dt, t) appelées chaque image
var city_banners: Array = []
var B := Batch.new()

# matériaux des lots
var M := {}


func _mats() -> void:
	M = {
		"plaster": Mk.proc(0, 0xf0e4cc, 1.0, 0.95), "wood": Mk.proc(1, 0xb48458, 1.0, 0.8), "darkwood": Mk.proc(7, 0x8a5c3c, 1.0, 0.85),
		"stone": Mk.proc(2, 0xc4bcae, 0.9, 0.95), "cobble": Mk.proc(3, 0x9a948a, 1.0, 0.95), "roof": Mk.proc(4, 0xb0503a, 1.0, 0.9),
		"slate": Mk.proc(4, 0x6a7484, 1.0, 0.8), "grass": Mk.proc(5, 0x6a9a44, 2.0, 1.0), "soil": Mk.proc(6, 0x5a4030, 1.0, 1.0),
		"cloth": Mk.mat(0xffffff, {"vcol": true, "rough": 1.0, "double": true}), "color": Mk.mat(0xffffff, {"vcol": true, "rough": 0.8}),
		"iron": Mk.mat(0x3a3a40, {"metal": 0.6, "rough": 0.5}), "metal": Mk.mat(0x8a8c94, {"metal": 0.75, "rough": 0.35}),
		"glass": Mk.mat(0x1c2a3a, {"metal": 0.3, "rough": 0.15}), "leaf": Mk.mat(0xffffff, {"vcol": true, "rough": 0.9}),
		"dirt": Mk.proc(5, 0x9a7f5e, 1.5, 1.0),
	}


func bx(key: String, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, tint := 0xffffff, collide := false, view := false) -> void:
	B.box(key, M[key], x0, y0, z0, x1, y1, z1, PC.col(tint))
	if collide:
		Mk.solid(self, x0, maxf(y0, 0.0), z0, x1, maxf(y1, 0.5), z1, Mk.LAYER_WORLD | (Mk.LAYER_VIEW if view else 0))


func cy(key: String, x: float, y: float, z: float, rt: float, rb: float, h: float, seg := 12, tint := 0xffffff) -> void:
	B.mesh_at(key, M[key], Mk.cyl(rt, rb, h, seg), Vector3(x, y + h / 2.0, z), Vector3.ZERO, Vector3.ONE, PC.col(tint))


func wall_block(x0: float, z0: float, x1: float, z1: float, h := 3.0) -> void:
	Mk.solid(self, x0, 0, z0, x1, h, z1, Mk.LAYER_WORLD | Mk.LAYER_VIEW)


func build() -> void:
	_mats()
	_environment()
	_shop()
	_street()
	_garden()
	_landscape()
	B.build(self)
	_lights()
	_spots()


# ------------------------------------------------------------------ Ciel, soleil, environnement
func _environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = PC.col(0x3f78c8)
	sm.sky_horizon_color = PC.col(0xbcd6ec)
	sm.ground_horizon_color = PC.col(0xbcd0dc)
	sm.ground_bottom_color = PC.col(0x6a7a5a)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = float(PC.prefs.get("brightness", 0.85))   # luminosité réglable (Réglages)
	env.fog_enabled = true
	env.fog_light_color = PC.col(0xcfe0ee)
	env.fog_density = 0.004
	env.fog_aerial_perspective = 0.4
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = PC.col(0xffe8c8)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.rotation_degrees = Vector3(-48, 152, 0)
	add_child(sun)
	apply_shadow_quality()


## Luminosité générale (exposition), réglable dans les Réglages
func apply_brightness() -> void:
	env.tonemap_exposure = clampf(float(PC.prefs.get("brightness", 0.85)), 0.4, 1.4)


## Ombres du soleil : détaillées (deux cascades, 32 m) ou légères (une seule, 18 m) pour les petites cartes graphiques
func apply_shadow_quality() -> void:
	var hq: bool = PC.prefs.get("shadows_hq", true) and PC.args.get("shadows", "") != "low"
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if hq else DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 32.0 if hq else 18.0


# ------------------------------------------------------------------ Boutique : coque et mobilier fixe
func _shop() -> void:
	var t := 0.25
	var h: float = SH.h
	# façade sud : porte (x ±0.7) et deux fenêtres
	# soubassement de pierre de part et d'autre de la porte (v6.2 : il ne barre plus le bas de la porte)
	bx("stone", SH.x0, 0, -t, -0.7, 0.5, 0, 0xc8c0b0)
	bx("stone", 0.7, 0, -t, SH.x1, 0.5, 0, 0xc8c0b0)
	var segs := [[SH.x0, FWIN[0][0]], [FWIN[0][1], -0.7], [0.7, FWIN[1][0]], [FWIN[1][1], SH.x1]]
	for s in segs:
		bx("plaster", s[0], 0.5, -t, s[1], h, 0, 0xf2e2c4)
		wall_block(s[0], -t, s[1], 0)
	for w in FWIN:
		bx("plaster", w[0], 0.5, -t, w[1], 1.0, 0, 0xf2e2c4)
		bx("plaster", w[0], 2.3, -t, w[1], h, 0, 0xf2e2c4)
		Mk.solid(self, w[0], 0, -t, w[1], 3.0, 0)          # fenêtre : on voit au travers, on ne passe pas
		bx("darkwood", w[0] - 0.08, 0.92, -0.3, w[1] + 0.08, 1.02, 0.12, 0x4a3020)
		bx("darkwood", w[0] - 0.08, 2.3, -0.3, w[1] + 0.08, 2.4, 0.05, 0x4a3020)
		# croisillons de la fenêtre (le verre reste transparent)
		bx("darkwood", (w[0] + w[1]) / 2.0 - 0.03, 1.0, -0.14, (w[0] + w[1]) / 2.0 + 0.03, 2.3, -0.1, 0x4a3020)
		bx("darkwood", w[0], 1.62, -0.14, w[1], 1.68, -0.1, 0x4a3020)
	bx("plaster", -0.7, 2.3, -t, 0.7, h, 0, 0xf2e2c4)
	bx("darkwood", -0.82, 0, -0.3, -0.7, 2.42, 0.06, 0x4a3020)
	bx("darkwood", 0.7, 0, -0.3, 0.82, 2.42, 0.06, 0x4a3020)
	bx("darkwood", -0.82, 2.3, -0.3, 0.82, 2.45, 0.06, 0x4a3020)
	for x in [-5.0, -2.9, 2.9, 5.0]:
		bx("darkwood", x - 0.09, 0.5, 0.0, x + 0.09, h, 0.08, 0x4a3020)
	bx("darkwood", SH.x0, h - 0.12, 0, SH.x1, h, 0.08, 0x4a3020)
	# Limite physique : le joueur ne sort pas par la porte d'entrée (les clients, eux, passent : ils ne sont pas soumis à la physique)
	var bar := Mk.solid(self, -0.75, 0, -0.34, 0.75, 3.0, 0.6, Mk.LAYER_WORLD)
	bar.name = "FrontDoorBarrier"
	# façade nord avec porte arrière (x 1.6..2.8) vers le jardin
	bx("plaster", SH.x0, 0, SH.z0, 1.6, h, SH.z0 + t, 0xeadbc0)
	wall_block(SH.x0, SH.z0, 1.6, SH.z0 + t)
	bx("plaster", 2.8, 0, SH.z0, SH.x1, h, SH.z0 + t, 0xeadbc0)
	wall_block(2.8, SH.z0, SH.x1, SH.z0 + t)
	bx("plaster", 1.6, 2.3, SH.z0, 2.8, h, SH.z0 + t, 0xeadbc0)
	bx("darkwood", 1.48, 0, SH.z0 - 0.05, 1.6, 2.4, SH.z0 + 0.3, 0x4a3020)
	bx("darkwood", 2.8, 0, SH.z0 - 0.05, 2.92, 2.4, SH.z0 + 0.3, 0x4a3020)
	# murs latéraux
	bx("plaster", SH.x0, 0, SH.z0, SH.x0 + t, h, 0, 0xeadbc0)
	wall_block(SH.x0, SH.z0, SH.x0 + t, 0)
	bx("plaster", SH.x1 - t, 0, SH.z0, SH.x1, h, 0, 0xeadbc0)
	wall_block(SH.x1 - t, SH.z0, SH.x1, 0)
	# plancher, plafond, poutres, toit, cheminée
	bx("wood", SH.x0 + 0.01, -0.05, SH.z0 + 0.01, SH.x1 - 0.01, 0.03, -0.01, 0xd8b890)
	bx("wood", SH.x0, h, SH.z0, SH.x1, h + 0.08, 0, 0x8a6040)
	for x in [-4.0, -2.0, 0.0, 2.0, 4.0]:
		bx("darkwood", x - 0.1, h - 0.22, SH.z0, x + 0.1, h, 0, 0x3a2416)
	gable_roof(SH.x0, SH.z0, SH.x1, SH.z1, h + 0.08, 2.0, "roof", 0xffffff)
	bx("stone", -0.5, h, -6.3, 0.5, h + 2.6, -5.3, 0xa09888)

	# Comptoir de vente (z -3.35..-2.75), passage à l'est (x > 1.3)
	bx("wood", -4.0, 0, -3.35, 1.3, 0.95, -2.75, 0xa27a52, true)
	bx("darkwood", -4.08, 0.95, -3.42, 1.38, 1.02, -2.68, 0x5a3a24)
	bx("darkwood", -4.0, 0, -2.78, 1.3, 0.12, -2.7, 0x3a2416)
	# Établi (poste de préparation, ouest)
	bx("wood", -3.95, 0.88, -6.25, -1.55, 0.95, -5.35, 0xb08a60)
	for p in [[-3.85, -6.15], [-1.65, -6.15], [-3.85, -5.45], [-1.65, -5.45]]:
		bx("darkwood", p[0] - 0.05, 0, p[1] - 0.05, p[0] + 0.05, 0.88, p[1] + 0.05, 0x4a3020)
	bx("darkwood", -3.9, 0.25, -6.2, -1.6, 0.3, -5.4, 0x4a3020)
	Mk.solid(self, -3.95, 0, -6.25, -1.55, 0.95, -5.35)
	# Foyer de pierre et support du chaudron
	cy("stone", 0, 0, -5.8, 0.82, 0.9, 0.38, 20, 0xb0a898)
	for i in range(3):
		var a := i * TAU / 3.0 + 0.4
		bx("iron", cos(a) * 0.62 - 0.03, 0.36, -5.8 + sin(a) * 0.62 - 0.03, cos(a) * 0.62 + 0.03, 0.62, -5.8 + sin(a) * 0.62 + 0.03, 0x303030)
	Mk.solid_cyl(self, 0, -5.8, 0.95)
	# hotte de pierre au-dessus du chaudron (v6.2 : fermée, sinon on voyait au travers par-dessous)
	B.mesh_at("stone", M.stone, Mk.cyl(0.55, 1.05, 0.9, 16, true), Vector3(0, h - 0.45, -5.8), Vector3.ZERO, Vector3.ONE, PC.col(0x9a9284))
	B.mesh_at("color", M.color, Mk.cyl(0.98, 0.98, 0.012, 16), Vector3(0, h - 0.906, -5.8), Vector3.ZERO, Vector3.ONE, PC.col(0x0c0907))
	B.mesh_at("darkwood", M.darkwood, Mk.cyl(1.07, 1.07, 0.06, 16), Vector3(0, h - 0.87, -5.8), Vector3.ZERO, Vector3.ONE, PC.col(0x4a3020))
	# Fontaine d'eau (mur ouest)
	bx("stone", -4.75, 0, -4.8, -4.15, 0.85, -3.8, 0xb4aca0, true)
	bx("stone", -4.75, 0.85, -4.75, -4.35, 1.9, -3.85, 0xa49c90)
	# Étagère de vente (mur ouest, côté clients) : l'étagère est un objet animable (items.gd)
	for y in [0.55, 1.05, 1.55]:
		for z in [-2.05, -1.15]:
			SALE_SLOTS.append(Vector3(-4.52, y, z))
	Mk.solid(self, -4.75, 0, -2.65, -4.3, 2.0, -0.55)
	# Banc d'attente (mur est)
	bx("wood", 4.3, 0.42, -2.6, 4.75, 0.5, -0.7, 0xa27a52)
	bx("darkwood", 4.35, 0, -2.55, 4.7, 0.42, -0.75, 0x4a3020)
	Mk.solid(self, 4.3, 0, -2.6, 4.75, 0.5, -0.7)
	# Armoire à ingrédients OUVERTE (mur nord) : bocaux visibles de face
	bx("darkwood", -4.7, 0, -7.75, -1.3, 2.4, -7.7, 0x5a3a24)
	bx("darkwood", -4.7, 0, -7.75, -4.62, 2.4, -7.28, 0x5a3a24)
	bx("darkwood", -1.38, 0, -7.75, -1.3, 2.4, -7.28, 0x5a3a24)
	bx("darkwood", -4.7, 2.36, -7.75, -1.3, 2.44, -7.26, 0x4a2e1c)
	bx("darkwood", -4.7, 0, -7.75, -1.3, 0.12, -7.28, 0x4a2e1c)
	Mk.solid(self, -4.7, 0, -7.75, -1.3, 2.4, -7.28)
	for y in CABINET.rows:
		bx("wood", -4.62, y - 0.04, -7.7, -1.38, y, -7.3, 0xb08a60)
	# bas de l'armoire (sous les bocaux, caché par l'établi) : sacs de toile et caisse, pur décor
	for sk in [[-4.2, 0x7a6444], [-3.55, 0x6e5a3c], [-2.9, 0x846c4a]]:
		Mk.mi(self, Mk.sph(0.24, 10, 8), Mk.mat(sk[1], {"rough": 1.0}), Vector3(sk[0], 0.36, -7.5), Vector3.ZERO, Vector3(1.0, 1.0, 0.8))
	bx("wood", -2.3, 0.12, -7.66, -1.45, 0.62, -7.32, 0x9a7048)
	# Mur est (ancien miroir) : tableau, étagère murale de livres et de flacons, appliques
	bx("darkwood", 4.69, 1.15, -2.35, 4.75, 2.15, -0.95, 0x4a3020)
	bx("color", 4.686, 1.6, -2.27, 4.69, 2.07, -1.03, 0x86b4d8)
	bx("color", 4.686, 1.23, -2.27, 4.69, 1.62, -1.03, 0x7a9a58)
	B.mesh_at("color", M.color, Mk.sph(0.34, 12, 8), Vector3(4.684, 1.42, -1.95), Vector3.ZERO, Vector3(0.02, 0.7, 0.95), PC.col(0x557a3c))
	B.mesh_at("color", M.color, Mk.sph(0.28, 12, 8), Vector3(4.682, 1.45, -1.32), Vector3.ZERO, Vector3(0.02, 0.8, 0.95), PC.col(0x4a6a34))
	B.mesh_at("color", M.color, Mk.cyl(0.08, 0.08, 0.004, 14), Vector3(4.683, 1.9, -1.35), Vector3(0, 0, PI / 2), Vector3.ONE, PC.col(0xf8e8a0))
	bx("color", 4.672, 1.58, -1.78, 4.68, 1.8, -1.6, 0xe8dcc4)
	B.mesh_at("color", M.color, Mk.cone(0.13, 0.14, 4), Vector3(4.674, 1.87, -1.69), Vector3(0, PI / 4, 0), Vector3(0.1, 1, 1), PC.col(0x8a4a3a))
	bx("darkwood", 4.45, 2.4, -2.5, 4.75, 2.45, -0.8, 0x5a3a24)
	for bk in range(9):
		var bz := -2.42 + bk * 0.1
		var bh: float = [0.26, 0.3, 0.22, 0.28, 0.24, 0.3, 0.2, 0.27, 0.25][bk]
		bx("color", 4.5, 2.45, bz, 4.7, 2.45 + bh, bz + 0.08, [0x7a2a2a, 0x2a4a7a, 0x3a6a3a, 0x8a6a2a, 0x5a2a6a, 0x2a5a5a][bk % 6])
	for fl in [[-1.35, 0x5aa8ff], [-1.15, 0xff8a5a], [-0.95, 0x8adf7a]]:
		B.mesh_at("color", M.color, Mk.cyl(0.035, 0.05, 0.16, 10), Vector3(4.6, 2.53, fl[0]), Vector3.ZERO, Vector3.ONE, PC.col(fl[1]))
	for sz in [-2.7, -0.6]:
		bx("iron", 4.68, 1.5, sz - 0.04, 4.75, 1.58, sz + 0.04, 0x303030)
		cy("color", 4.62, 1.58, sz, 0.03, 0.03, 0.16, 8, 0xf0e8d0)
		B.mesh_at("color", M.color, Mk.sph(0.022, 8, 6), Vector3(4.62, 1.78, sz), Vector3.ZERO, Vector3(1, 1.6, 1), PC.col(0xffc860))
	# Râtelier de potions (stockage, mur nord derrière le chaudron)
	# étagère OUVERTE (v6.2 : c'était un bloc plein qui ressemblait à une armoire fermée et cachait les potions)
	bx("darkwood", -1.0, 0, -7.75, 1.0, 1.7, -7.7, 0x5a3a24)
	bx("darkwood", -1.0, 0, -7.75, -0.95, 1.7, -7.4, 0x5a3a24)
	bx("darkwood", 0.95, 0, -7.75, 1.0, 1.7, -7.4, 0x5a3a24)
	bx("darkwood", -1.0, 1.66, -7.75, 1.0, 1.72, -7.38, 0x4a2e1c)
	bx("darkwood", -1.0, 0, -7.75, 1.0, 0.1, -7.4, 0x4a2e1c)
	bx("wood", -0.95, 0.2, -7.72, 0.95, 0.24, -7.42, 0xb08a60)
	Mk.solid(self, -1.0, 0, -7.75, 1.0, 1.72, -7.4)
	for y in [0.75, 1.3]:
		bx("wood", -0.98, y - 0.04, -7.72, 0.98, y, -7.42, 0xb08a60)
		for x in [-0.7, -0.24, 0.24, 0.7]:
			RACK_SLOTS.append(Vector3(x, y, -7.57))
	# Lutrin du grimoire
	bx("darkwood", 3.05, 0, -4.05, 3.35, 1.0, -3.75, 0x4a3020, true)
	# Table à bouteilles (caisse à trois compartiments)
	bx("wood", -2.6, 0, -4.35, -1.6, 0.78, -3.75, 0x7a5a3a, true)
	# Coin d'essai : tapis rond, socle de la marionnette, brasero
	B.mesh_at("cloth", M.cloth, Mk.cyl(1.0, 1.0, 0.02, 28), Vector3(3.75, 0.035, -6.55), Vector3.ZERO, Vector3.ONE, PC.col(0x8a3a4a))
	cy("stone", 3.75, 0, -6.55, 0.32, 0.38, 0.12, 16, 0x9a9284)
	Mk.solid_cyl(self, 3.75, -6.55, 0.5)
	cy("iron", 4.45, 0, -7.25, 0.05, 0.08, 0.9, 8, 0x303030)
	B.mesh_at("iron", M.iron, Mk.cyl(0.24, 0.12, 0.18, 12, false), Vector3(4.45, 0.99, -7.25))
	Mk.solid_cyl(self, 4.45, -7.25, 0.3)
	# Décor : tonneaux, tapis d'entrée, plantes suspendues
	for p in [[4.3, -4.6], [4.4, -5.2]]:
		cy("wood", p[0], 0, p[1], 0.3, 0.3, 0.8, 14, 0x9a7048)
		Mk.solid_cyl(self, p[0], p[1], 0.33)
	B.mesh_at("cloth", M.cloth, Mk.box(1.6, 0.015, 1.0), Vector3(0, 0.035, -1.0), Vector3.ZERO, Vector3.ONE, PC.col(0x9a4a3a))
	for i in range(6):
		var x := -4.0 + i * 0.5
		B.mesh_at("leaf", M.leaf, Mk.cone(0.12, 0.35, 6), Vector3(x, 2.95, -7.0), Vector3(PI, 0, 0), Vector3.ONE, PC.col([0x7a9a4a, 0x9a8a4a, 0x6a8a3a][i % 3]))
		B.mesh_at("color", M.color, Mk.cyl(0.004, 0.004, 0.3, 4), Vector3(x, 3.25, -7.0), Vector3.ZERO, Vector3.ONE, PC.col(0x806040))


## Toit à deux pans (faîtage selon x) et pignons
func gable_roof(x0: float, z0: float, x1: float, z1: float, y: float, hh: float, key: String, tint: int) -> void:
	var ov := 0.45
	var zm := (z0 + z1) / 2.0
	var a := Vector3(x0 - ov, y, z1 + ov)
	var b := Vector3(x1 + ov, y, z1 + ov)
	var c := Vector3(x1 + ov, y + hh, zm)
	var d := Vector3(x0 - ov, y + hh, zm)
	var e := Vector3(x0 - ov, y, z0 - ov)
	var f := Vector3(x1 + ov, y, z0 - ov)
	B.tris(key, M[key], [a, b, c, a, c, d, f, e, d, f, d, c], PC.col(tint))
	B.tris("plaster", M.plaster, [Vector3(x0, y, z1), Vector3(x0, y + hh, zm), Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y + hh, zm), Vector3(x1, y, z1)], PC.col(0xf0e6d0))


## Maison à colombages ; front « n » (façade vers le nord) ou « s »
func house(x0: float, z0: float, x1: float, z1: float, h: float, front: String, door: float, tint: int, slate := false) -> void:
	bx("stone", x0, 0, z0, x1, 0.6, z1, 0xc8c0b0)
	bx("plaster", x0 + 0.05, 0.6, z0 + 0.05, x1 - 0.05, h, z1 - 0.05, tint)
	var fz := (z0 if front == "n" else z1)
	var sg := -1.0 if front == "n" else 1.0
	fz += sg * 0.02
	var nb := maxi(2, roundi((x1 - x0) / 2.2))
	for i in range(nb + 1):
		var x := x0 + 0.05 + (x1 - x0 - 0.1) * i / nb
		bx("darkwood", x - 0.09, 0.6, fz - 0.06, x + 0.09, h, fz + 0.06, 0x4a3020)
	for y in [0.6, h * 0.55, h - 0.05]:
		bx("darkwood", x0, y - 0.08, fz - 0.06, x1, y + 0.08, fz + 0.06, 0x4a3020)
	var nw := maxi(1, roundi((x1 - x0) / 3.0))
	for i in range(nw):
		var cx := x0 + (i + 0.5) * (x1 - x0) / nw
		if absf(cx - door) < 1.2:
			continue
		for wy in [1.4, h * 0.55 + 0.9]:
			if wy + 1.0 > h:
				continue
			bx("glass", cx - 0.45, wy, fz - 0.03, cx + 0.45, wy + 0.85, fz + 0.03)
			bx("darkwood", cx - 0.55, wy - 0.08, fz - 0.07, cx + 0.55, wy, fz + 0.12, 0x4a3020)
			B.mesh_at("cloth", M.cloth, Mk.box(0.9, 0.18, 0.22), Vector3(cx, wy - 0.15, fz + sg * 0.16), Vector3.ZERO, Vector3.ONE, PC.col(PC.pick([0xd04a4a, 0xe8b040, 0xb050c0, 0x5a9ad8])))
	bx("darkwood", door - 0.6, 0.0, fz - 0.05, door + 0.6, 2.2, fz + 0.08, 0x5a3a24)
	gable_roof(x0, z0, x1, z1, h, 1.8, "slate" if slate else "roof", PC.pick([0xffffff, 0xe8d0c8, 0xd8c0b0]))


# ------------------------------------------------------------------ Rue : décor vu par les fenêtres et la porte (inaccessible)
func _street() -> void:
	var g := MeshInstance3D.new()
	g.mesh = Mk.box(56.0, 0.02, 11.0)
	g.material_override = M.cobble
	g.position = Vector3(1.25, 0.0, 5.3)
	add_child(g)
	# voisins (même côté que la boutique)
	house(-15.0, -9.0, -5.05, -0.2, 6.0, "s", -10.0, 0xf3e6cc)
	house(-23.5, -9.0, -15.5, -0.2, 5.4, "s", -19.5, 0xe9d7b8, true)
	house(7.5, -9.0, 19.0, -0.2, 6.6, "s", 13.0, 0xe2d4be, true)
	house(19.5, -9.0, 27.0, -0.2, 6.2, "s", 23.0, 0xf0dcc4)
	# ruelle fermée entre la boutique et la maison est (portail de bois, jamais ouvert)
	bx("darkwood", 5.0, 0, -0.25, 7.5, 2.2, -0.1, 0x5a3a24)
	# façades sud (en face, derrière les étals)
	var spans := [[-23.5, -14.5], [-14.0, -6.0], [-5.5, 2.0], [2.5, 10.0], [10.5, 18.0], [18.5, 27.0]]
	for i in range(spans.size()):
		var s: Array = spans[i]
		house(s[0], 11.2, s[1], 19.0, 5.0 + (i % 3) * 0.7, "n", (s[0] + s[1]) / 2.0 + 1.5, [0xf3e6cc, 0xe9d7b8, 0xf0dcc4, 0xe2d4be, 0xf2e2b8, 0xe9c9a0][i], i % 2 == 0)
	# étals du marché (décor)
	for st in [[-10.0, 0x5a9a4a], [-4.0, 0x4a6aa8], [2.5, 0x8a4aa8], [8.5, 0xc0703a]]:
		_stall(st[0], st[1])
	# fontaine de la place, lanternes, tonneaux
	cy("stone", 14, 0, 5.4, 1.6, 1.7, 0.6, 24, 0xc0b8a8)
	cy("stone", 14, 0.6, 5.4, 0.3, 0.4, 1.4, 12, 0xb0a898)
	cy("stone", 14, 1.9, 5.4, 0.7, 0.3, 0.25, 16, 0xb0a898)
	for p in [[-8.0, 1.0], [6.2, 1.0], [20.0, 1.0], [-18.0, 1.0]]:
		cy("iron", p[0], 0, p[1], 0.05, 0.07, 3.0, 8, 0x303030)
		bx("iron", p[0] - 0.15, 3.0, p[1] - 0.15, p[0] + 0.15, 3.35, p[1] + 0.15, 0x303030)
	for p in [[-6.2, 9.8], [-1.4, 9.9], [5.2, 9.8], [11.6, 10.0], [21.0, 9.8], [-13.0, 9.9]]:
		cy("wood", p[0], 0, p[1], 0.32, 0.32, 0.85, 14, 0x8a6040)
	# bannières d'Astréval (visibles après l'acquisition des établissements)
	for i in range(6):
		var x: float = [-18.0, -10.0, -2.0, 6.0, 14.0, 22.0][i]
		var bn := Mk.mi(self, Mk.quad(1.0, 2.0), Mk.mat(0x1f6f6a, {"double": true, "emissive": 0x0a2a28}), Vector3(x, 4.2, 11.05 if i % 2 else -0.1 + 9.0 * 0.0), Vector3.ZERO, Vector3.ONE, false)
		if i % 2 == 0:
			bn.position.z = 11.05
			bn.position.x = x + 3.0
		Mk.mi(bn, Mk.sph(0.3, 12, 1, true), Mk.mat(0xe8c060, {"double": true}), Vector3(0, 0, 0.01), Vector3(PI / 2, 0, 0), Vector3(1, 0.05, 1), false)
		bn.visible = false
		city_banners.append(bn)


func _stall(cx: float, canopy: int) -> void:
	var z := 8.2
	bx("wood", cx - 1.4, 0, z - 0.45, cx + 1.4, 0.9, z + 0.45, 0xa27a52)
	bx("darkwood", cx - 1.45, 0.9, z - 0.5, cx + 1.45, 0.96, z + 0.5, 0x5a3a24)
	for p in [[-1.4, -0.45], [1.4, -0.45], [-1.4, 1.3], [1.4, 1.3]]:
		bx("darkwood", cx + p[0] - 0.05, 0, z + p[1] - 0.05, cx + p[0] + 0.05, 2.5, z + p[1] + 0.05, 0x4a3020)
	B.mesh_at("cloth", M.cloth, Mk.box(3.1, 0.03, 2.1), Vector3(cx, 2.55, z + 0.4), Vector3(0.25, 0, 0), Vector3.ONE, PC.col(canopy))
	for i in range(6):
		B.mesh_at("cloth", M.cloth, Mk.box(0.5, 0.3, 0.02), Vector3(cx - 1.25 + i * 0.5, 2.3, z - 0.55), Vector3.ZERO, Vector3.ONE, PC.col(canopy if i % 2 else 0xf4ecd8))
	# marchandises
	for i in range(7):
		var c: int = [0xd84a4a, 0xf0c040, 0x7ab84a, 0x9b5cff, 0xe8d6a8, 0xff8a3a, 0x9fe6ff][(i + int(cx)) % 7]
		B.mesh_at("color", M.color, Mk.sph(0.13, 8, 5), Vector3(cx - 1.1 + i * 0.36, 1.02, z - 0.1 + (i % 2) * 0.15), Vector3.ZERO, Vector3(1, 0.7, 1), PC.col(c))


# ------------------------------------------------------------------ Jardin clos derrière la boutique
func _garden() -> void:
	var g := MeshInstance3D.new()
	g.mesh = Mk.box(GARDEN.x1 - GARDEN.x0, 0.02, GARDEN.z1 - GARDEN.z0)
	g.material_override = Mk.proc(5, 0x8ac06a, 2.0, 1.0)
	g.position = Vector3((GARDEN.x0 + GARDEN.x1) / 2.0, 0.005, (GARDEN.z0 + GARDEN.z1) / 2.0)
	add_child(g)
	# allée de dalles de la porte arrière
	for i in range(5):
		bx("stone", 1.75, 0.0, -8.6 - i * 0.7, 2.65, 0.03, -8.1 - i * 0.7, 0xb8b0a0)
	# murs de pierre (ouest et est) et clôture + haie (nord) ; la ruelle est fermée (aucune sortie)
	bx("stone", GARDEN.x0 - 0.35, 0, GARDEN.z0, GARDEN.x0, 2.3, GARDEN.z1, 0xb8b0a0)
	bx("stone", GARDEN.x1, 0, GARDEN.z0, GARDEN.x1 + 0.35, 2.3, GARDEN.z1, 0xb8b0a0)
	bx("stone", GARDEN.x0 - 0.35, 0, GARDEN.z1 - 0.2, SH.x0, 2.3, GARDEN.z1, 0xb8b0a0)
	bx("stone", SH.x1, 0, GARDEN.z1 - 0.2, GARDEN.x1 + 0.35, 2.3, GARDEN.z1, 0xb8b0a0)
	_fence(GARDEN.x0, GARDEN.z0, GARDEN.x1, GARDEN.z0)
	for i in range(16):
		var x: float = GARDEN.x0 + 0.5 + i * 0.95
		B.mesh_at("leaf", M.leaf, Mk.sph(0.6, 8, 5), Vector3(x, 0.55, GARDEN.z0 - 0.55), Vector3(0, i, 0), Vector3(1.0, 0.9, 0.8), PC.col([0x4f7a32, 0x5a8a3a, 0x4a7030][i % 3]))
	# limites physiques (rien n'est accessible au-delà)
	Mk.solid(self, GARDEN.x0 - 0.4, 0, GARDEN.z0 - 1.0, GARDEN.x1 + 0.4, 3.0, GARDEN.z0 + 0.1)
	Mk.solid(self, GARDEN.x0 - 0.4, 0, GARDEN.z0, GARDEN.x0, 3.0, GARDEN.z1)
	Mk.solid(self, GARDEN.x1, 0, GARDEN.z0, GARDEN.x1 + 0.4, 3.0, GARDEN.z1)
	Mk.solid(self, GARDEN.x0, 0, GARDEN.z1 - 0.2, SH.x0, 3.0, GARDEN.z1 + 0.2)
	Mk.solid(self, SH.x1, 0, GARDEN.z1 - 0.2, GARDEN.x1, 3.0, GARDEN.z1 + 0.2)
	# lierre sur les murs
	for i in range(10):
		B.mesh_at("leaf", M.leaf, Mk.sph(0.35, 6, 4), Vector3(GARDEN.x0 + 0.05, 1.2 + (i % 3) * 0.35, -9.0 - i * 0.9), Vector3.ZERO, Vector3(0.3, 1.2, 1.0), PC.col(0x3f6a2a))
		B.mesh_at("leaf", M.leaf, Mk.sph(0.35, 6, 4), Vector3(GARDEN.x1 - 0.05, 1.0 + (i % 2) * 0.4, -9.4 - i * 0.85), Vector3.ZERO, Vector3(0.3, 1.1, 1.0), PC.col(0x46702e))
	# parcelles (6)
	for p in PLOTS:
		bx("darkwood", p.x - 0.95, 0, p.z - 0.85, p.x + 0.95, 0.16, p.z + 0.85, 0x6a4a30)
		Mk.solid(self, p.x - 0.95, 0, p.z - 0.85, p.x + 0.95, 0.16, p.z + 0.85)
	# puits
	cy("stone", WELL.x, 0, WELL.z, 0.75, 0.8, 0.85, 18, 0xb0a898)
	Mk.solid_cyl(self, WELL.x, WELL.z, 0.85)
	for d in [-0.65, 0.65]:
		bx("darkwood", WELL.x + d - 0.06, 0.85, WELL.z - 0.06, WELL.x + d + 0.06, 2.2, WELL.z + 0.06, 0x4a3020)
	gable_roof(WELL.x - 0.85, WELL.z - 0.5, WELL.x + 0.85, WELL.z + 0.5, 2.2, 0.6, "roof", 0xffffff)
	# greffoir (socle)
	cy("stone", GRAFTER.x, 0, GRAFTER.z, 0.45, 0.55, 0.9, 16, 0xb8b0c8)
	Mk.solid_cyl(self, GRAFTER.x, GRAFTER.z, 0.6)
	# banc, parterre de fleurs, arbustes
	bx("wood", 1.6, 0.42, -17.2, 3.4, 0.5, -16.8, 0xa27a52)
	bx("darkwood", 1.7, 0, -17.15, 1.8, 0.42, -16.85, 0x4a3020)
	bx("darkwood", 3.2, 0, -17.15, 3.3, 0.42, -16.85, 0x4a3020)
	Mk.solid(self, 1.6, 0, -17.2, 3.4, 0.5, -16.8)
	bx("stone", 4.0, 0, -16.6, 6.6, 0.25, -14.8, 0xa8a090)
	bx("soil", 4.1, 0.25, -16.5, 6.5, 0.28, -14.9)
	Mk.solid(self, 4.0, 0, -16.6, 6.6, 0.3, -14.8)
	for i in range(14):
		var c: int = [0xd84a6a, 0xf0c040, 0x8a5ad8, 0xffffff, 0xff8a3a][i % 5]
		B.mesh_at("color", M.color, Mk.sph(0.09, 6, 4), Vector3(4.25 + (i % 7) * 0.33, 0.42, -16.2 + floorf(i / 7.0) * 0.8), Vector3.ZERO, Vector3.ONE, PC.col(c))
		B.mesh_at("leaf", M.leaf, Mk.cyl(0.01, 0.01, 0.16, 4), Vector3(4.25 + (i % 7) * 0.33, 0.34, -16.2 + floorf(i / 7.0) * 0.8), Vector3.ZERO, Vector3.ONE, PC.col(0x4f8a3a))
	for p in [[-6.0, -17.5, 0.9], [7.1, -17.6, 0.8], [-6.2, -9.0, 0.7]]:
		_tree(p[0], p[1], p[2], 1)
		Mk.solid_cyl(self, p[0], p[1], 0.3 * p[2])


func _fence(x0: float, z0: float, x1: float, z1: float) -> void:
	var length := Vector2(x1 - x0, z1 - z0).length()
	var n := maxi(1, roundi(length / 1.5))
	for i in range(n + 1):
		var x := x0 + (x1 - x0) * i / n
		var z := z0 + (z1 - z0) * i / n
		bx("wood", x - 0.06, 0, z - 0.06, x + 0.06, 1.1, z + 0.06, 0xc8a878)
	for y in [0.45, 0.9]:
		bx("wood", minf(x0, x1), y - 0.035, minf(z0, z1) - 0.02, maxf(x0, x1), y + 0.035, maxf(z0, z1) + 0.02, 0xd8b888)


var _trees: Array = []
func _tree(x: float, z: float, s: float, kind := 0) -> void:
	_trees.append([x, z, s, kind])


# ------------------------------------------------------------------ Paysage au-delà du jardin (décor lointain, inaccessible)
func _landscape() -> void:
	var meadow := MeshInstance3D.new()
	meadow.mesh = Mk.box(160.0, 0.02, 90.0)
	meadow.material_override = Mk.proc(5, 0x7aa64e, 3.0, 1.0)
	meadow.position = Vector3(0, -0.01, -64.0)
	add_child(meadow)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# collines
	for i in range(9):
		var x := -70.0 + i * 17.0 + rng.randf_range(-4, 4)
		var z := rng.randf_range(-75, -55)
		B.mesh_at("leaf", M.leaf, Mk.sph(1.0, 14, 7), Vector3(x, -2.0, z), Vector3.ZERO, Vector3(rng.randf_range(14, 22), rng.randf_range(6, 11), rng.randf_range(10, 16)), PC.col([0x6a9a4a, 0x5f8f42, 0x76a652][i % 3]))
	for i in range(5):
		B.mesh_at("leaf", M.leaf, Mk.cone(1.0, 1.0, 10), Vector3(-80.0 + i * 40.0, 0, -125.0), Vector3.ZERO, Vector3(rng.randf_range(26, 36), rng.randf_range(22, 34), 20), PC.col(0x8aa0b8))
	# bosquets et vergers
	for i in range(70):
		var x := rng.randf_range(-60, 60)
		var z := rng.randf_range(-58, -21)
		if absf(x) < 9 and z > -26:
			continue
		_tree(x, z, rng.randf_range(0.8, 1.6), 1 if rng.randf() < 0.4 else 0)
	# arbres instanciés (troncs + houppiers)
	var trunk := Mk.cyl(0.16, 0.26, 1.0, 7)
	var crown := Mk.sph(1.0, 8, 5)
	var mt := MultiMesh.new()
	mt.transform_format = MultiMesh.TRANSFORM_3D
	mt.mesh = trunk
	mt.instance_count = _trees.size()
	var mc := MultiMesh.new()
	mc.transform_format = MultiMesh.TRANSFORM_3D
	mc.use_colors = true
	mc.mesh = crown
	mc.instance_count = _trees.size() * 2
	for i in range(_trees.size()):
		var tr: Array = _trees[i]
		var hh: float = (2.4 if tr[3] == 1 else 3.6) * tr[2]
		mt.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(tr[2], hh, tr[2])), Vector3(tr[0], hh / 2.0, tr[1])))
		for k in range(2):
			var r: float = (1.2 if tr[3] == 1 else 1.5) * tr[2] * (1.0 - k * 0.2)
			mc.set_instance_transform(i * 2 + k, Transform3D(Basis.from_euler(Vector3(k, i, 0)).scaled(Vector3(r, r * 0.95, r)), Vector3(tr[0] + sin(i + k * 2) * 0.3, hh * 0.9 + k * 0.7 * tr[2], tr[1])))
			mc.set_instance_color(i * 2 + k, Color.from_hsv(0.26 + (i % 7) * 0.01, 0.5, 0.42 + k * 0.06))
	var it := MultiMeshInstance3D.new()
	it.multimesh = mt
	it.material_override = Mk.mat(0x5a4230, {"rough": 1.0})
	add_child(it)
	var ic := MultiMeshInstance3D.new()
	ic.multimesh = mc
	ic.material_override = Mk.mat(0xffffff, {"vcol": true, "rough": 0.9})
	add_child(ic)


# ------------------------------------------------------------------ Lumières intérieures
func _lights() -> void:
	hearth_light = OmniLight3D.new()
	hearth_light.light_color = PC.col(0xff8a3a)
	hearth_light.light_energy = 0.0
	hearth_light.omni_range = 5.5
	hearth_light.position = Vector3(0, 0.6, -5.8)
	add_child(hearth_light)
	lamp_light = OmniLight3D.new()
	lamp_light.light_color = PC.col(0xffc888)
	lamp_light.light_energy = 1.0
	lamp_light.omni_range = 9.0
	lamp_light.position = Vector3(-1.2, 2.9, -2.6)
	add_child(lamp_light)
	work_light = OmniLight3D.new()
	work_light.light_color = PC.col(0xfff0dd)
	work_light.light_energy = 0.8
	work_light.omni_range = 7.0
	work_light.position = Vector3(-1.2, 2.8, -5.8)
	add_child(work_light)
	var back := OmniLight3D.new()
	back.light_color = PC.col(0xffe0c0)
	back.light_energy = 0.6
	back.omni_range = 6.0
	back.position = Vector3(3.6, 2.8, -5.6)
	add_child(back)
	# lanterne visible
	Mk.mi(self, Mk.box(0.22, 0.3, 0.22), Mk.mat(0xffd890, {"emissive": 0xffc060, "emi": 2.0}), Vector3(-1.2, 2.95, -2.6))
	# (v6.2 : rayons de soleil des fenêtres retirés — projecteurs + faisceaux additifs)


# ------------------------------------------------------------------ Repères de navigation des personnages
func _spots() -> void:
	var S := func(n: String, x: float, z: float) -> void: spots[n] = Vector3(x, 0, z)
	S.call("streetW", -20, 5); S.call("streetE", 25, 5); S.call("shopFront", 0, 1.8); S.call("doorOut", 0, 0.7); S.call("doorIn", 0, -0.8)
	S.call("counterA", -2.5, -2.3); S.call("counterB", -0.6, -2.3); S.call("waitW1", 3.9, -1.0); S.call("waitW2", 3.9, -2.05); S.call("waitW3", 3.2, -0.45)
	S.call("shelfSpot", -3.75, -1.6); S.call("standSpot", 2.5, -0.45); S.call("shopFrontL", -2.6, 2.4); S.call("shopFrontR", 2.6, 2.4)
	S.call("merchantSpot", -2.3, -0.75); S.call("merchantCart", -3.35, -0.6); S.call("courierStand", -1.55, -2.3)
	spots["crateDrop"] = Vector3(-1.55, COUNTER_TOP, -3.05)   # v6.3 : la caisse est posée SUR le comptoir
	street_loop = [Vector3(-18, 0, 3.2), Vector3(-8, 0, 5.5), Vector3(4, 0, 4.2), Vector3(10, 0, 3.0), Vector3(20, 0, 5.8), Vector3(10, 0, 7.0), Vector3(-2, 0, 6.2), Vector3(-14, 0, 6.5)]


func zone_at(p: Vector3) -> String:
	if p.x > SH.x0 and p.x < SH.x1 and p.z > SH.z0 and p.z < SH.z1:
		return "shop"
	if p.x > GARDEN.x0 - 1 and p.x < GARDEN.x1 + 1 and p.z > GARDEN.z0 - 1 and p.z <= SH.z0:
		return "garden"
	return "street"


func inside_shop(p: Vector3) -> bool:
	return p.x > SH.x0 and p.x < SH.x1 and p.z > SH.z0 and p.z < SH.z1


func update(dt: float, t: float) -> void:
	for f in anim:
		f.call(dt, t)
