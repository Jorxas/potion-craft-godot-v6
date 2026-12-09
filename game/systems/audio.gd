extends Node
## Son (port de audio.js, version 3), deux sources :
## - fond sonore ENREGISTRÉ issu de bibliothèques libres (res://audio, voir CREDITS.md) : musiques de Kevin MacLeod
##   (CC BY 4.0) selon le lieu et la situation, ambiances CC0 (oiseaux, vent, feu, bouillonnement, foule) ;
## - bruitages d'actions SYNTHÉTISÉS (tampons calculés à la première utilisation, 3 variantes chacun, mis en cache).
## Bus : Music, Amb, Sfx, Voice et Street (rue, passe-bas) ; depuis l'intérieur, la rumeur de la rue est étouffée
## et devient plus présente (filtre qui s'ouvre) quand les volets ou la porte d'entrée s'ouvrent.

const RATE := 22050
const LIB := {"music_shop": 0.42, "music_garden": 0.42, "music_tension": 0.5, "amb_birds": 0.9, "amb_wind": 0.22,
	"amb_fire": 0.75, "amb_crowd": 0.5, "amb_bubbles": 0.3}
const LIB_BUS := {"music_shop": "Music", "music_garden": "Music", "music_tension": "Music", "amb_birds": "Street",
	"amb_wind": "Amb", "amb_fire": "Sfx", "amb_crowd": "Street", "amb_bubbles": "Sfx"}

var lib := {}            # nom -> {p: AudioStreamPlayer, v: float, failed: bool}
var cache := {}          # nom -> Array[AudioStreamWAV]
var pool3d: Array = []
var pool2d: Array = []
var loops := {}          # nom -> {p: AudioStreamPlayer3D, level}
var zone_w := {"shop": 1.0, "street": 0.0, "garden": 0.0}
var street_open := 0.0
var stir_level := 0.0
var stir_pos := Vector3.ZERO
var pour_t := 0.0
var pour_pos := Vector3.ZERO
var lpf: AudioEffectLowPassFilter
var played := 0
var _next3 := 0
var _next2 := 0
var _babble_t := 3.0
var silenced := false   # vrai pendant la fermeture : plus aucun son ne démarre


func _ready() -> void:
	PC.audio = self


## À la fermeture : arrêter les boucles et lâcher les flux (sinon Godot les signale comme non libérés)
func silence() -> void:
	silenced = true
	set_process(false)
	for k in lib:
		lib[k].p.stop()
		lib[k].p.stream = null
	for c in get_children():
		if c is AudioStreamPlayer or c is AudioStreamPlayer3D:
			c.stop()
			c.stream = null
	for a in pool3d + pool2d:
		a.stop()
		a.stream = null


func _exit_tree() -> void:
	for k in lib:
		var p: AudioStreamPlayer = lib[k].p
		p.stop()
		p.stream = null
	lib.clear()
	for a in pool3d + pool2d:
		a.stop()
		a.stream = null
	cache.clear()
	loops.clear()


func setup() -> void:
	_buses()
	for k in LIB:
		var p := AudioStreamPlayer.new()
		p.bus = LIB_BUS[k]
		var s = load("res://audio/%s.ogg" % k)
		var failed := s == null
		if s is AudioStreamOggVorbis:
			s.loop = true
		p.stream = s
		p.volume_db = -80.0
		add_child(p)
		lib[k] = {"p": p, "v": 0.0, "failed": failed}
	for i in range(18):
		var a := AudioStreamPlayer3D.new()
		a.bus = "Sfx"
		a.unit_size = 3.0
		a.max_distance = 40.0
		a.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(a)
		pool3d.append(a)
	for i in range(4):
		var b := AudioStreamPlayer.new()
		b.bus = "Sfx"
		add_child(b)
		pool2d.append(b)
	_wire()


func _buses() -> void:
	for nm in ["Music", "Amb", "Sfx", "Voice", "Street"]:
		if AudioServer.get_bus_index(nm) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, nm)
			AudioServer.set_bus_send(i, "Amb" if nm == "Street" else "Master")
	var si := AudioServer.get_bus_index("Street")
	if AudioServer.get_bus_effect_count(si) == 0:
		lpf = AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = 700.0
		AudioServer.add_bus_effect(si, lpf)
	else:
		lpf = AudioServer.get_bus_effect(si, 0)
	if AudioServer.get_bus_effect_count(0) == 0:
		var c := AudioEffectCompressor.new()
		c.threshold = -14.0
		c.ratio = 3.5
		AudioServer.add_bus_effect(0, c)
	apply_volumes()


func apply_volumes() -> void:
	var pv := PC.prefs
	AudioServer.set_bus_mute(0, pv.muted)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, pv.vol_master)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(0.0001, pv.vol_music)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Amb"), linear_to_db(maxf(0.0001, pv.vol_amb)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Sfx"), linear_to_db(maxf(0.0001, pv.vol_sfx)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Voice"), linear_to_db(maxf(0.0001, pv.get("vol_voice", 0.8))))


# ------------------------------------------------------------------ Synthèse (tampons pré-calculés)
static func _R(a: float, b: float) -> float:
	return a + randf() * (b - a)


func _t(f0: float, f1 := 0.0, dur := 0.2, vol := 0.1, type := "sine", at := 0.0, attack := 0.004) -> Dictionary:
	return {"k": "t", "f0": f0, "f1": f1 if f1 > 0 else f0, "dur": dur, "vol": vol, "type": type, "at": at, "attack": attack}


func _n(dur := 0.2, vol := 0.1, ft := "bandpass", f0 := 1000.0, f1 := 0.0, q := 1.0, at := 0.0, attack := 0.003) -> Dictionary:
	return {"k": "n", "dur": dur, "vol": vol, "ft": ft, "f0": f0, "f1": f1 if f1 > 0 else f0, "q": q, "at": at, "attack": attack}


func _bell(f: float, dur: float, vol: float, at := 0.0) -> Array:
	return [_t(f, f * 0.998, dur, vol, "sine", at, 0.003), _t(f * 2.76, f * 2.76 * 0.998, dur * 0.5, vol * 0.3, "sine", at, 0.003), _t(f * 5.4, f * 5.4 * 0.998, dur * 0.5, vol * 0.1, "sine", at, 0.003)]


func _def(nm: String) -> Array:
	match nm:
		"glass":
			var f := randf_range(2400.0, 3400.0)
			return [_t(f, f * 0.98, 0.25, 0.05), _t(f * 1.47, 0, 0.18, 0.025), _n(0.06, 0.06, "lowpass", 500)]
		"corkOut":
			return [_t(randf_range(520.0, 640.0), 180, 0.09, 0.12), _n(0.05, 0.08, "bandpass", 1800, 0, 2)]
		"corkIn":
			return [_n(0.12, 0.06, "bandpass", randf_range(1100.0, 1400.0), 0, 6), _n(0.05, 0.06, "lowpass", 400, 0, 1, 0.1)]
		"metal":
			var b := randf_range(1100.0, 1400.0)
			return [_t(b, b * 0.99, 0.45, 0.04), _t(b * 1.37, b * 1.37 * 0.99, 0.35, 0.04), _t(b * 2.41, b * 2.41 * 0.99, 0.25, 0.04), _n(0.05, 0.05, "lowpass", 600)]
		"wood":
			return [_t(randf_range(160.0, 220.0), 90, 0.12, 0.12), _n(0.05, 0.05, "bandpass", 900, 0, 1.2)]
		"soft":
			return [_n(0.08, 0.06, "lowpass", 700)]
		"cut":
			return [_n(0.06, 0.08, "bandpass", randf_range(1300.0, 1800.0), 0, 2), _t(150, 70, 0.09, 0.12)]
		"cutHard":
			return [_n(0.03, 0.09, "bandpass", randf_range(1600.0, 2600.0), 0, 3), _n(0.03, 0.09, "bandpass", randf_range(1600.0, 2600.0), 0, 3, 0.025), _n(0.03, 0.09, "bandpass", randf_range(1600.0, 2600.0), 0, 3, 0.05), _t(180, 90, 0.08, 0.12)]
		"cutSoft":
			return [_n(0.08, 0.08, "lowpass", 1200, 500), _t(150, 70, 0.09, 0.12)]
		"crush":
			return [_t(110, 50, 0.15, 0.18), _n(0.07, 0.09, "bandpass", 1800, 0, 1.5)]
		"crushCrystal":
			return [_t(110, 50, 0.15, 0.18), _n(0.08, 0.12, "highpass", 3000), _t(randf_range(2500.0, 5200.0), 0, 0.12, 0.025, "sine", randf_range(0.0, 0.06)), _t(randf_range(2500.0, 5200.0), 0, 0.12, 0.025, "sine", randf_range(0.0, 0.06))]
		"powder":
			return [_n(0.7, 0.06, "bandpass", 3200, 0, 0.7, 0, 0.15)]
		"plop":
			return [_t(560, 150, 0.22, 0.14), _n(0.15, 0.05, "bandpass", 1600, 600, 1.2)]
		"plopBig":
			return [_t(380, 150, 0.22, 0.14), _n(0.15, 0.05, "bandpass", 1600, 600, 1.2)]
		"bubble":
			var f2 := randf_range(260.0, 520.0)
			return [_t(f2, f2 * 2.2, randf_range(0.05, 0.1), 0.03)]
		"bubbleHot":
			var f3 := randf_range(160.0, 360.0)
			return [_t(f3, f3 * 2.2, randf_range(0.05, 0.1), 0.045)]
		"lever":
			return [_t(120, 55, 0.25, 0.18), _t(1700, 0, 0.12, 0.025, "sine", 0.02), _n(0.05, 0.07, "bandpass", 1400, 0, 2)]
		"ignite":
			return [_n(0.5, 0.1, "bandpass", 300, 1500, 0.8, 0, 0.08)]
		"doorOpen":
			return [_n(0.45, 0.05, "bandpass", 500, 900, 6, 0, 0.05), _t(95, 60, 0.15, 0.08, "sine", 0.35)]
		"doorClose":
			return [_n(0.45, 0.05, "bandpass", 380, 260, 6, 0, 0.05), _t(95, 60, 0.15, 0.08, "sine", 0.3)]
		"shutter":
			return [_n(0.6, 0.06, "bandpass", 700, 1200, 5, 0, 0.05), _t(110, 60, 0.2, 0.12, "sine", 0.55)]
		"stepWood":
			return [_t(randf_range(130.0, 170.0), 80, 0.09, 0.08), _n(0.04, 0.03, "lowpass", 800)]
		"stepCobble":
			return [_n(0.05, 0.06, "highpass", randf_range(1800.0, 2600.0)), _t(90, 60, 0.06, 0.05)]
		"stepDirt":
			return [_n(0.1, 0.05, "lowpass", randf_range(600.0, 900.0))]
		"coins":
			var out := []
			for i in range(5):
				out.append(_t(randf_range(3000.0, 5200.0), randf_range(2800.0, 5000.0), 0.18, 0.03, "sine", i * randf_range(0.04, 0.08)))
			return out
		"success":
			var o2 := []
			var fs := [523.25, 659.25, 784.0, 1046.5]
			for i in range(4):
				o2.append_array(_bell(fs[i], 1.1, 0.05, i * 0.09))
			return o2
		"error":
			return [_t(196, 150, 0.35, 0.06, "triangle"), _t(207, 160, 0.35, 0.05, "triangle")]
		"ui":
			return [_t(660, 600, 0.12, 0.03, "triangle")]
		"ruin":
			return [_n(0.9, 0.08, "lowpass", 900, 120, 1, 0, 0.05), _t(140, 70, 0.8, 0.08, "sawtooth")]
		"stepDone":
			return _bell(1318.5, 0.5, 0.03)
		"magic":
			var o3 := []
			var fm := [880.0, 1108.7, 1318.5, 1760.0]
			for i in range(4):
				o3.append_array(_bell(fm[i], 0.8, 0.035, i * 0.06))
			o3.append(_n(0.6, 0.04, "bandpass", 2000, 6000, 1, 0, 0.1))
			return o3
		"cloneIn":
			var o4 := [_n(1.2, 0.08, "bandpass", 400, 4000, 2, 0, 0.3)]
			var fc := [392.0, 493.9, 587.3, 784.0]
			for i in range(4):
				o4.append(_t(fc[i], 0, 1.6, 0.03, "sine", 0.2 + i * 0.05, 0.3))
				o4.append(_t(fc[i] * 1.006, 0, 1.6, 0.025, "sine", 0.2 + i * 0.05, 0.3))
			return o4
		"cloneOut":
			return [_n(1.0, 0.06, "bandpass", 4000, 300, 2, 0, 0.05), _t(784, 0, 0.6, 0.03), _t(587.3, 0, 0.6, 0.03, "sine", 0.1), _t(392, 0, 0.6, 0.03, "sine", 0.2)]
		"chirp":
			var fb := randf_range(2600.0, 4200.0)
			var o5 := []
			for i in range(2 if randf() < 0.5 else 3):
				o5.append(_t(fb, fb * randf_range(1.15, 1.4), 0.08, 0.03, "sine", i * 0.11))
			return o5
		"harvest":
			var o6 := [_n(0.25, 0.07, "bandpass", 2200, 0, 1, 0, 0.02), _t(300, 160, 0.12, 0.06)]
			o6.append_array(_bell(1568, 0.4, 0.02, 0.1))
			return o6
		"water":
			var o7 := []
			for i in range(6):
				o7.append(_n(0.1, 0.04, "bandpass", randf_range(1200.0, 3000.0), 0, 4, i * 0.06))
			return o7
		"plant":
			var o8 := [_n(0.3, 0.06, "lowpass", 600)]
			o8.append_array(_bell(988, 0.5, 0.02, 0.2))
			return o8
		"fuse":
			var o9 := [_n(1.4, 0.04, "bandpass", 800, 5000, 2, 0, 0.5)]
			var ff := [523.25, 784.0, 1046.5, 1568.0]
			for i in range(4):
				o9.append_array(_bell(ff[i], 1.0, 0.04, i * 0.15))
			return o9
		"breakGlass":
			var oa := [_n(0.25, 0.16, "highpass", 2500)]
			for i in range(6):
				oa.append(_t(randf_range(2500.0, 6000.0), 0, randf_range(0.1, 0.3), 0.04, "sine", randf_range(0.0, 0.15)))
			return oa
		"breakWood":
			var ob := [_n(0.4, 0.18, "lowpass", 1200, 300), _t(90, 40, 0.4, 0.2)]
			for i in range(4):
				ob.append(_n(0.04, 0.08, "bandpass", randf_range(800.0, 2000.0), 0, 3, randf_range(0.0, 0.3)))
			return ob
		"hit":
			return [_t(80, 35, 0.3, 0.25), _n(0.12, 0.12, "bandpass", 900)]
		"paper":
			return [_n(0.3, 0.05, "bandpass", 4000, 0, 0.6, 0, 0.05)]
		"babble", "babbleAngry":
			var angry := nm == "babbleAngry"
			var oc := []
			var base := 170.0 * randf_range(0.8, 1.3)
			var at := 0.0
			for i in range(6 if not angry else 9):
				var fv := base * randf_range(0.85, 1.25) * (0.9 if angry else 1.0)
				oc.append(_t(fv, fv * randf_range(0.8, 1.15), randf_range(0.07, 0.12), 0.06 if angry else 0.035, "sawtooth" if angry else "triangle", at, 0.015))
				at += randf_range(0.09, 0.14)
			return oc
	return [_t(440, 0, 0.1, 0.03)]


func _render(parts: Array, loop_len := 0.0) -> AudioStreamWAV:
	var total := loop_len
	if total <= 0.0:
		for p in parts:
			total = maxf(total, p.at + p.dur + 0.02)
	var n := int(total * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for p in parts:
		var s0 := int(p.at * RATE)
		var len := mini(n - s0, int(p.dur * RATE))
		if len <= 0:
			continue
		var vol: float = p.vol
		var a := maxf(0.001, p.attack)
		var ph := 0.0
		# biquad (RBJ) pour le bruit filtré
		var b0 := 0.0
		var b1 := 0.0
		var b2 := 0.0
		var a1 := 0.0
		var a2 := 0.0
		var x1 := 0.0
		var x2 := 0.0
		var y1 := 0.0
		var y2 := 0.0
		for i in range(len):
			var t := float(i) / RATE
			var k: float = t / p.dur
			var env := t / a if t < a else pow(0.0001 / maxf(vol, 0.0002), (t - a) / maxf(0.001, p.dur - a)) * 1.0
			if loop_len > 0.0:
				env = 1.0
			var v := 0.0
			if p.k == "t":
				var f: float = p.f0 * pow(p.f1 / p.f0, k) if p.f1 != p.f0 else p.f0
				ph += f / RATE
				ph -= floorf(ph)
				match p.type:
					"sine":
						v = sin(ph * TAU)
					"triangle":
						v = 4.0 * absf(ph - 0.5) - 1.0
					"sawtooth":
						v = 2.0 * ph - 1.0
					_:
						v = 1.0 if ph < 0.5 else -1.0
			else:
				if i % 32 == 0:
					var fc: float = p.f0 * pow(p.f1 / p.f0, k) if p.f1 != p.f0 else p.f0
					fc = clampf(fc, 20.0, RATE * 0.45)
					var w0 := TAU * fc / RATE
					var al := sin(w0) / (2.0 * maxf(0.1, p.q))
					var cw := cos(w0)
					var a0 := 1.0 + al
					match p.ft:
						"lowpass":
							b0 = (1.0 - cw) / 2.0 / a0
							b1 = (1.0 - cw) / a0
							b2 = b0
						"highpass":
							b0 = (1.0 + cw) / 2.0 / a0
							b1 = -(1.0 + cw) / a0
							b2 = b0
						_:
							b0 = al / a0
							b1 = 0.0
							b2 = -al / a0
					a1 = -2.0 * cw / a0
					a2 = (1.0 - al) / a0
				var x := randf() * 2.0 - 1.0
				var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
				x2 = x1
				x1 = x
				y2 = y1
				y1 = y
				v = y
			buf[s0 + i] += v * vol * env * (1.0 if p.k == "t" else 1.6)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in range(n):
		bytes.encode_s16(i * 2, int(clampf(buf[i] * 3.2, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop_len > 0.0:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w


func stream(nm: String) -> AudioStreamWAV:
	if not cache.has(nm):
		cache[nm] = []
	var arr: Array = cache[nm]
	if arr.size() < 3:
		var w := _render(_def(nm))
		arr.append(w)
		return w
	return arr[randi() % arr.size()]


## Joue un bruitage synthétique (spatialisé si pos est fourni)
func play(nm: String, pos = null, bus := "Sfx", vol_db := 0.0) -> void:
	if PC.prefs.muted or silenced:
		return
	played += 1
	var s := stream(nm)
	if pos is Vector3:
		var a: AudioStreamPlayer3D = pool3d[_next3]
		_next3 = (_next3 + 1) % pool3d.size()
		a.stop()
		a.stream = s
		a.bus = bus
		a.volume_db = vol_db
		a.global_position = pos
		a.pitch_scale = randf_range(0.96, 1.04)
		a.play()
	else:
		var b: AudioStreamPlayer = pool2d[_next2]
		_next2 = (_next2 + 1) % pool2d.size()
		b.stop()
		b.stream = s
		b.bus = bus
		b.volume_db = vol_db
		b.play()


# ------------------------------------------------------------------ Boucles synthétiques (remuer, verser, présence du clone)
func _loop_stream(kind: String) -> AudioStreamWAV:
	var key := "loop_" + kind
	if cache.has(key):
		return cache[key][0]
	var parts := []
	match kind:
		"stir":
			parts = [_n(2.0, 0.09, "lowpass", 650, 0, 2)]
		"pour":
			parts = [_n(2.0, 0.11, "bandpass", 1100, 0, 0.9)]
		"clone":
			parts = [_t(523.0, 0, 2.0, 0.02), _t(784.5, 0, 2.0, 0.015)]
	var w := _render(parts, 2.0)
	cache[key] = [w]
	return w


func _loop(kind: String, level: float, pos: Vector3) -> void:
	var h = loops.get(kind)
	if h == null:
		if level <= 0.003:
			return
		var a := AudioStreamPlayer3D.new()
		a.bus = "Sfx"
		a.unit_size = 3.0
		a.max_distance = 30.0
		a.stream = _loop_stream(kind)
		add_child(a)
		h = {"p": a, "level": 0.0}
		loops[kind] = h
	h.level = level
	var p: AudioStreamPlayer3D = h.p
	p.global_position = pos
	if level <= 0.003:
		if p.playing:
			p.stop()
		return
	p.volume_db = linear_to_db(maxf(0.0001, level))
	if not p.playing:
		p.play()


# ------------------------------------------------------------------ Liaison avec les événements de jeu
func _surface(z: String) -> String:
	return "stepWood" if z == "shop" else ("stepCobble" if z == "street" else "stepDirt")


func _cpos() -> Vector3:
	return PC.items.CAULDRON_TOP if PC.items else Vector3(0, 1, -5.8)


func _p(e: Dictionary, dflt := Vector3.ZERO) -> Vector3:
	var p = e.get("pos")
	return p if p is Vector3 else dflt


const EVENTS := ["step", "grab", "place", "cut", "crush", "craft:add", "craft:pour", "craft:heat", "craft:step", "craft:bottled",
	"craft:ruined", "reject", "cork", "door", "shutter", "buy", "delivery", "shelfSale", "harvest", "water", "fill", "plant",
	"fused", "fuseFail", "spell", "clone:summon", "clone:dismiss", "clone:grab", "clone:place", "clone:lever", "potionEffect",
	"lever", "drink", "complaint", "break", "playerHit", "dialogLine", "openBook", "openLedger", "crate", "merchant", "ui",
	"stirring", "pouring", "bubble"]


func _wire() -> void:
	for nm in EVENTS:
		PC.on(nm, _ev.bind(nm))


func _ev(e: Dictionary, nm: String) -> void:
	var pp: Vector3 = PC.player.pos if PC.player else Vector3.ZERO
	match nm:
		"step":
			var p := _p(e)
			if e.get("player", false):
				play(_surface(e.get("zone", "shop")), p + Vector3(0, 0.1, 0), "Sfx", -2.0)
			elif p.distance_to(pp) < 12.0:
				play(_surface(PC.world.zone_at(p)), p + Vector3(0, 0.1, 0), "Sfx", -7.0)
		"grab":
			var t: String = e.it.type
			play("glass" if t == "bottle" else ("metal" if t in ["knife", "spoon", "can"] else "soft"), pp + Vector3(0, 1.2, 0))
		"place":
			var t2: String = e.it.type
			var w: String = e.get("where", "")
			var snd := "soft"
			if t2 == "bottle" or w in ["shelf", "rack"]:
				snd = "glass"
			elif t2 in ["knife", "pestle", "spoon", "can"]:
				snd = "metal"
			elif t2 == "jug":
				snd = "wood"
			play(snd, _p(e, pp))
		"cut":
			var ing: String = e.get("ing", "")
			play("cutHard" if ing == "racine" else ("cutSoft" if ing == "champignon" else "cut"), _p(e, PC.items.BOARD_TOP))
		"crush":
			var ing2: String = e.get("ing", "")
			play("crushCrystal" if ing2 in ["cristal", "lichen"] else "crush", _p(e, PC.items.MORTAR_TOP))
			if e.get("n", 0) >= 6:
				play("powder", _p(e, PC.items.MORTAR_TOP))
		"craft:add":
			play("powder" if e.get("state", "") == "crushed" else ("plopBig" if e.get("ing", "") == "racine" else "plop"), _cpos())
		"craft:pour":
			play("plopBig", _cpos())
		"craft:heat":
			play("lever", PC.world.CAULDRON + Vector3(1.0, 0.9, 0.4))
			if e.get("on", false):
				play("ignite", _cpos())
		"craft:step":
			var s = e.get("step")
			if s is Dictionary and not (s.type in ["pour", "add", "heat_on", "heat_off"]):
				play("stepDone", _cpos())
		"craft:bottled":
			play("error" if e.potion.quality == "ruined" else "success", _cpos())
			play("glass", _cpos())
		"craft:ruined":
			play("ruin", _cpos())
		"reject", "fuseFail":
			play("error")
		"cork":
			play("corkOut" if e.get("out", false) else "corkIn", _p(e, pp))
		"door":
			play("doorOpen" if e.get("open", false) else "doorClose", _p(e))
		"shutter":
			play("shutter", _p(e))
		"buy":
			play("coins", _p(e, pp + Vector3(0, 1, 0)))
		"delivery", "shelfSale":
			if e.get("n") != null:
				play("coins", e.n.pos + Vector3(0, 1, 0))
		"harvest":
			play("harvest", _p(e))
		"water", "fill":
			play("water", _p(e))
		"plant":
			play("plant", _p(e))
		"fused":
			play("fuse", _p(e, PC.world.GRAFTER + Vector3(0, 1, 0)))
		"spell":
			if e.get("ok", false):
				play("magic", _p(e, pp + Vector3(0, 1.4, 0)))
			else:
				play("error")
		"clone:summon":
			play("cloneIn", _p(e))
		"clone:dismiss":
			play("cloneOut", _p(e))
		"clone:grab", "clone:place":
			play("metal", _p(e) + Vector3(0, 1, 0))
		"clone:lever", "lever":
			play("lever", _p(e))
		"potionEffect":
			play("magic", PC.world.MANNEQUIN + Vector3(0, 1, 0))
		"drink":
			play("powder")
		"complaint":
			play("babbleAngry", _p(e) + Vector3(0, 1.6, 0), "Voice")
		"break":
			play("breakGlass" if e.get("what", "") == "bottle" else "breakWood", _p(e))
		"playerHit":
			play("hit", _p(e) + Vector3(0, 1.4, 0.3))
		"dialogLine":
			if e.get("pos") is Vector3:
				play("babbleAngry" if e.get("angry", false) else "babble", e.pos + Vector3(0, 1.6, 0), "Voice")
		"openBook", "openLedger":
			play("paper")
		"crate":
			if e.get("phase", "") in ["arrived", "unpacked"]:
				play("wood", _p(e, PC.world.spots.crateDrop))
		"merchant":
			if e.get("phase", "") == "arrived":
				play("babble", _p(e) + Vector3(0, 1.6, 0), "Voice")
		"ui":
			play("ui")
		"stirring":
			stir_level = minf(1.0, float(e.get("w", 3.0)) / 5.0)
			stir_pos = _p(e, _cpos())
		"pouring":
			pour_t = 0.12
			pour_pos = _p(e, _cpos())
		"bubble":
			play("bubbleHot" if e.get("heat", false) else "bubble", _cpos(), "Sfx", -4.0)


# ------------------------------------------------------------------ Bibliothèque : niveaux pilotés à chaque image
func _lib_set(k: String, want: float, dt: float) -> void:
	var L = lib.get(k)
	if L == null or L.failed:
		return
	L.v += (want - L.v) * minf(1.0, dt * (0.7 if want > L.v else 1.4))
	var vol := clampf(L.v * LIB[k], 0.0, 1.0)
	var p: AudioStreamPlayer = L.p
	if vol > 0.003:
		if not p.playing:
			p.play()
		p.volume_db = linear_to_db(vol)
	elif p.playing:
		p.stop()


func _near(a: Vector3, b: Vector3, k: float) -> float:
	return 1.0 / (1.0 + a.distance_squared_to(b) / k)


func update(dt: float) -> void:
	if silenced or lib.is_empty() or PC.player == null:
		return
	var zone: String = PC.player.zone
	var tgt := {"shop": 1.0 if zone == "shop" else 0.0, "street": 1.0 if zone == "street" else 0.0, "garden": 1.0 if zone == "garden" else 0.0}
	var k := minf(1.0, dt * 0.8)
	for z in tgt:
		zone_w[z] += (tgt[z] - zone_w[z]) * k
	var Z := zone_w
	var tension: int = PC.G.get("flags", {}).get("tension", 0) if PC.G else 0
	var danger: bool = (PC.game and (PC.game.attack or PC.game.attack_pending)) or tension >= 2
	var calm := 0.0 if danger else (0.6 if tension >= 1 else 1.0)
	_lib_set("music_shop", Z.shop * calm, dt)
	_lib_set("music_garden", Z.garden * calm, dt)
	_lib_set("music_tension", (1.0 if danger else (0.45 if tension >= 1 else 0.0)), dt)
	# rue : rumeur étouffée depuis l'intérieur ; volets / porte ouverts = plus présente et plus claire
	var sh: float = PC.items.shutters_open() / 2.0 if PC.items else 0.0
	var door: float = PC.items.door_openness() if PC.items else 0.0
	street_open += (maxf(sh * 0.8, door) - street_open) * minf(1.0, dt * 2.0)
	var in_shop: float = Z.shop
	if lpf:
		lpf.cutoff_hz = lerpf(14000.0, 450.0 + 3600.0 * street_open, in_shop)
	var cam: Vector3 = PC.player.cam_pos()
	var crowd_attack: bool = PC.game != null and PC.game.attack
	_lib_set("amb_crowd", 1.0 if crowd_attack else (Z.shop * (0.18 + 0.55 * street_open) + Z.garden * 0.08) * (0.4 if tension >= 2 else 1.0), dt)
	_lib_set("amb_birds", Z.garden * 0.9 + Z.shop * (0.06 + 0.3 * street_open), dt)
	_lib_set("amb_wind", Z.garden * 0.45 + Z.shop * 0.05 * street_open, dt)
	var C: Craft = PC.craft
	var cp := _cpos()
	var brazier := 0.0
	if PC.effects and PC.effects.state.get("fire_t", 0.0) > 0:
		brazier = _near(cam, PC.world.BRAZIER + Vector3(0, 1, 0), 5.0) * 0.7
	_lib_set("amb_fire", maxf(_near(cam, cp, 7.0) if C.heat else 0.0, brazier), dt)
	_lib_set("amb_bubbles", ((1.0 if C.heat else 0.3) * _near(cam, cp, 4.0)) if (C.doses > 0 or C.ruined != null) else 0.0, dt)
	# murmures de passants dans la rue (étouffés par le bus Street)
	_babble_t -= dt
	if _babble_t <= 0:
		_babble_t = randf_range(5.0, 12.0)
		if Z.shop > 0.5 or Z.street > 0.5:
			play("babble", Vector3(randf_range(-6.0, 6.0), 1.6, randf_range(2.5, 8.0)), "Street", -6.0)
	if Z.garden > 0.5 and randf() < dt * 0.4:
		play("chirp", PC.player.pos + Vector3(randf_range(-10.0, 10.0), randf_range(3.0, 7.0), randf_range(-10.0, 10.0)), "Amb")
	stir_level = maxf(0.0, stir_level - dt * 2.5)
	_loop("stir", stir_level * 0.6, stir_pos if stir_pos != Vector3.ZERO else cp)
	pour_t = maxf(0.0, pour_t - dt)
	_loop("pour", 0.7 if pour_t > 0 else 0.0, pour_pos if pour_pos != Vector3.ZERO else cp)
	var cl = PC.clone
	_loop("clone", 0.35 if cl and cl.active else 0.0, (cl.npc.pos + Vector3(0, 1.2, 0)) if cl and cl.npc else cp)


func stats() -> Dictionary:
	var playing := []
	for k in lib:
		if lib[k].p.playing:
			playing.append(k)
	playing.sort()
	var failed := []
	for k in lib:
		if lib[k].failed:
			failed.append(k)
	return {"library": playing, "failed": failed, "synth_cached": cache.size(), "played": played, "street_open": snappedf(street_open, 0.01), "lpf": roundi(lpf.cutoff_hz) if lpf else 0}
