extends Node
## Sorts (port de spells.js) lancés par le MENU (touche G, ou bouton B de la manette droite en VR) ou par la
## VOIX (touche V). Les deux passent par cast() : mêmes conditions, même portée, même délai.
## Un sort d'invocation fait léviter un objet EXISTANT (aucun ingrédient créé). « Mélange doucement »
## passe par Craft.stir (mêmes règles que le mélange manuel).
## Voix : reconnaissance vocale hors ligne de Windows (System.Speech, grammaire limitée aux formules),
## lancée dans un processus PowerShell séparé. v6.2 : les formules FR et DE sont TOUJOURS acceptées ; si le
## reconnaisseur de la langue du jeu manque (souvent l'allemand), on prend un autre reconnaisseur installé
## (français) avec, en plus, les formules allemandes écrites « à la française » (clés sp_<id>_phfr).

var cd := {}
var stir_tw = null
var voice := {"supported": false, "listening": false, "status": "idle", "heard": "", "langs": [], "err": ""}
var _thread: Thread
var _voice_result = null
var _mutex := Mutex.new()
const VOICE_SCRIPT := """param([string]$culture, [string]$phrasesFile, [int]$timeout = 6, [string]$wav = "")
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
try { Add-Type -AssemblyName System.Speech } catch { Write-Output 'ERR|nospeech'; exit }
$rec = [System.Speech.Recognition.SpeechRecognitionEngine]::InstalledRecognizers() | Where-Object { $_.Culture.Name -eq $culture } | Select-Object -First 1
if ($culture -eq 'list') { [System.Speech.Recognition.SpeechRecognitionEngine]::InstalledRecognizers() | ForEach-Object { Write-Output ('LANG|' + $_.Culture.Name) }; exit }
if (-not $rec) { Write-Output 'ERR|nolang'; exit }
$eng = New-Object System.Speech.Recognition.SpeechRecognitionEngine($rec)
$lines = Get-Content -LiteralPath $phrasesFile -Encoding UTF8 | Where-Object { $_.Trim() -ne '' }
$ch = New-Object System.Speech.Recognition.Choices
foreach ($l in $lines) { $ch.Add($l) }
$gb = New-Object System.Speech.Recognition.GrammarBuilder
$gb.Culture = $rec.Culture
$gb.Append($ch)
$eng.LoadGrammar((New-Object System.Speech.Recognition.Grammar($gb)))
if ($wav -ne '') { $eng.SetInputToWaveFile($wav) } else { try { $eng.SetInputToDefaultAudioDevice() } catch { Write-Output 'ERR|nomic'; exit } }
$r = $eng.Recognize([TimeSpan]::FromSeconds($timeout))
if ($r -eq $null) { Write-Output 'ERR|nothing'; exit }
Write-Output ('OK|' + $r.Text + '|' + $r.Confidence)
"""


func say(t: String, k := "info") -> void:
	PC.toast(t, k)


func get_spell(id: String) -> Dictionary:
	for s in Data.SPELLS:
		if s.id == id:
			return s
	return {}


func spell_ready(id: String) -> bool:
	return not cd.has(id) or PC.time >= cd[id]


func cd_left(id: String) -> int:
	return maxi(0, ceili(cd.get(id, 0.0) - PC.time))


# ------------------------------------------------------------------ Lévitation d'un objet existant vers la main
func _levitate(it: Item, on_arrive: Callable) -> void:
	it.holder = "spell"
	if it.container:
		it.container.release(it)
	PC.items.reparent_world(it.obj)
	var from := it.obj.global_position
	var step := func(k: float) -> void:
		var P = PC.player
		var to: Vector3 = P.pos + Vector3(-sin(P.yaw) * 0.5, 1.25, -cos(P.yaw) * 0.5)
		var p := from.lerp(to, PC.ease_io(k))
		p.y += sin(k * PI) * 0.6
		it.obj.global_position = p
		it.obj.rotation.y += 0.2
		if randf() < 0.6:
			PC.items.fx_spawn(p, Vector3((randf() - 0.5) * 0.2, 0.1, (randf() - 0.5) * 0.2), 0.6, 0.01, 0xb8f0ff, 0.0)
	var done := func():
		it.holder = ""
		on_arrive.call(it)
	PC.tween(0.85, step, done, "game")


# ------------------------------------------------------------------ Lancement (logique commune voix / menu)
func cast(id: String, source := "menu") -> Dictionary:
	var sp := get_spell(id)
	if sp.is_empty():
		return {"ok": false, "key": "unknown"}
	var fail := func(key: String, p: Dictionary) -> Dictionary:
		var text := PC.ts(key, p)
		PC.ev("spell", {"id": id, "source": source, "ok": false, "text": text})
		say(PC.ts("sp_failed", {"n": PC.ts("sp_" + id), "r": text}), "warn")
		return {"ok": false, "key": key, "text": text}
	if PC.game.mode() != "normal":
		return fail.call("sp_notNow", {})
	if not spell_ready(id):
		return fail.call("sp_cooldown", {"s": cd_left(id)})
	var P = PC.player
	if sp.target in ["jug", "knife", "spoon"]:
		var it: Item = PC.items.tools.get(sp.target)
		if it == null or it.dead:
			return fail.call("sp_noObject", {})
		if it.holder == "player":
			return fail.call("sp_alreadyHeld", {})
		if it.holder == "clone":
			return fail.call("sp_cloneHolds", {})
		if it.holder == "spell":
			return fail.call("sp_busy", {})
		var d := it.obj.global_position.distance_to(Vector3(P.pos.x, 1.0, P.pos.z))
		if d > sp.range:
			return fail.call("sp_tooFar", {"m": roundi(d), "r": sp.range})
		if P.held != null:
			return fail.call("sp_handsFull", {})
		cd[id] = PC.time + sp.cooldown
		PC.ev("spell", {"id": id, "source": source, "ok": true, "pos": it.obj.global_position})
		var arrive := func(x: Item):
			if PC.player.held == null:
				PC.player.take(x)
			else:
				PC.items.tool_place(x)
		_levitate(it, arrive)
		say(PC.ts("sp_cast", {"n": PC.ts("sp_" + id)}), "magic")
		return {"ok": true}
	if sp.target == "stir":
		var C: Craft = PC.craft
		var s = C.current_step()
		var spoon: Item = PC.items.tools.spoon
		var CP: Vector3 = PC.world.CAULDRON
		var d2 := Vector2(P.pos.x - CP.x, P.pos.z - CP.z).length()
		if d2 > sp.range:
			return fail.call("sp_tooFarCauldron", {"r": sp.range})
		if C.recipe == null:
			return fail.call("rj_noRecipe", {})
		if C.ruined != null:
			return fail.call("rj_ruined", {})
		if s == null or s.type != "stir":
			return fail.call("sp_noStirStep", {"step": C.describe(s)})
		if s.heat == true and not C.heat:
			return fail.call("sp_needHeat", {})
		if s.heat == false and C.heat:
			return fail.call("sp_needNoHeat", {})
		if spoon.holder == "player":
			return fail.call("sp_releaseSpoon", {})
		if spoon.holder == "clone":
			return fail.call("sp_cloneHolds", {})
		if spoon.holder == "spell":
			return fail.call("sp_busy", {})
		cd[id] = PC.time + sp.cooldown
		PC.ev("spell", {"id": id, "source": source, "ok": true, "pos": PC.items.CAULDRON_TOP})
		say(PC.ts("sp_cast", {"n": PC.ts("sp_" + id)}), "magic")
		_magic_stir(s)
		return {"ok": true}
	if sp.target == "tidy":
		cd[id] = PC.time + sp.cooldown
		PC.ev("spell", {"id": id, "source": source, "ok": true, "pos": P.pos})
		var n: int = PC.items.tidy(true)
		say(PC.ts("sp_tidy", {"n": n}), "magic")
		return {"ok": true}
	return fail.call("sp_noObject", {})


## La cuillère remue seule, doucement, en passant par Craft.stir (mêmes conditions)
func _magic_stir(step: Dictionary) -> void:
	var spoon: Item = PC.items.tools.spoon
	var C: Craft = PC.craft
	var CP: Vector3 = PC.world.CAULDRON
	if spoon.container:
		spoon.container.release(spoon)
	spoon.holder = "spell"
	spoon.at_home = false
	PC.items.reparent_world(spoon.obj)
	var dir := -1.0 if step.dir == "cw" else 1.0
	var w := 3.2
	var rid = C.recipe
	var st := {"ang": 0.0, "last": 0.0, "tw": null}
	var finish := func():
		if spoon.holder == "spell":
			spoon.holder = ""
			PC.items.tool_place(spoon)
	var tick := func(k: float) -> void:
		if st.tw != null and st.tw.dead:
			return
		var dt := maxf(1e-4, (k - st.last) * 30.0)
		st.last = k
		st.ang += dir * w * dt
		spoon.obj.global_position = Vector3(CP.x + cos(st.ang) * 0.2, PC.items.LIQ_Y - 0.02, CP.z - sin(st.ang) * 0.2)
		spoon.obj.rotation = Vector3(0.25, 0, 0.35)
		var s = C.current_step()
		if s == null or s != step or C.recipe != rid:
			st.tw.dead = true
			finish.call()
			return
		var r := C.stir("spell", dir * w * dt, dt)
		PC.items.liq_ang += dir * w * dt
		PC.ev("stirring", {"actor": "spell", "w": w, "counted": r.counted, "pos": spoon.obj.global_position})
		if not r.counted and r.reason in ["needHeat", "needNoHeat", "ruined"]:
			say(PC.ts("sp_stirStopped", {"r": PC.ts("rj_" + r.reason)}), "warn")
			st.tw.dead = true
			finish.call()
	st.tw = PC.tween(30.0, tick, finish, "game")
	stir_tw = st.tw


func reset() -> void:
	cd = {}
	if stir_tw != null:
		stir_tw.dead = true
	var s: Item = PC.items.tools.get("spoon")
	if s and s.holder == "spell":
		s.holder = ""
		PC.items.tool_place(s)


# ------------------------------------------------------------------ Reconnaissance des formules (texte → sort)
static func norm(s: String) -> String:
	var t := s.to_lower()
	var rep := {"à": "a", "â": "a", "ä": "ae", "é": "e", "è": "e", "ê": "e", "ë": "e", "î": "i", "ï": "i", "ô": "o", "ö": "oe", "ù": "u", "û": "u", "ü": "ue", "ç": "c", "ß": "ss", "œ": "oe", "’": " ", "'": " "}
	for k in rep:
		t = t.replace(k, rep[k])
	var out := ""
	for ch in t:
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else " "
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges()


static func lev(a: String, b: String) -> int:
	var m := a.length()
	var n := b.length()
	if m == 0:
		return n
	if n == 0:
		return m
	var prev := []
	for j in range(n + 1):
		prev.append(j)
	for i in range(1, m + 1):
		var cur := [i]
		for j in range(1, n + 1):
			cur.append(mini(mini(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + (0 if a[i - 1] == b[j - 1] else 1)))
		prev = cur
	return prev[n]


func phrases(lang: String, suffix := "_ph") -> Array:
	var out := []
	for sp in Data.SPELLS:
		var tb: Dictionary = PC.lang_tables.get(lang, {})
		for ph in tb.get("sp_" + sp.id + suffix, []):
			out.append({"id": sp.id, "ph": ph})
	return out


## Toutes les formules reconnues, quelle que soit la langue de l'interface (français + allemand),
## plus les formules allemandes « à la française » pour un reconnaisseur français
func all_phrases(culture := "") -> Array:
	var out := phrases("fr")
	out.append_array(phrases("de"))
	if culture == "" or culture.begins_with("fr"):
		out.append_array(phrases("de", "_phfr"))
	return out


func match_text(transcript: String):
	var t := norm(transcript)
	if t == "":
		return null
	var best = null
	var bs := 0.0
	var cands := all_phrases()
	for c in cands:
		var p := norm(c.ph)
		var score := 0.0
		if t == p:
			score = 1.0
		elif t.contains(p):
			score = 0.95 * (float(p.length()) / maxf(p.length(), t.length())) + 0.05
		else:
			score = 1.0 - float(lev(t, p)) / maxf(t.length(), p.length())
		if score > bs:
			bs = score
			best = c.id
	return {"id": best, "score": bs} if bs >= 0.72 else null


func handle_transcript(text: String, source := "voice"):
	voice.heard = text
	var m = match_text(text)
	PC.ev("voiceResult", {"text": text, "match": m})
	if m == null:
		say(PC.ts("vo_notRecognized", {"t": text if text != "" else "…"}), "warn")
		return null
	say(PC.ts("vo_heard", {"t": text}), "info")
	return cast(m.id, source)


# ------------------------------------------------------------------ Voix : processus PowerShell (System.Speech, hors ligne)
func voice_init() -> void:
	voice.supported = OS.get_name() == "Windows" and not PC.test_mode
	if not voice.supported:
		return
	_write_script()
	_thread = Thread.new()
	_thread.start(_run_list)


func _script_path() -> String:
	return ProjectSettings.globalize_path("user://voice_v6.ps1")


func _write_script() -> void:
	var f := FileAccess.open("user://voice_v6.ps1", FileAccess.WRITE)
	if f:
		f.store_string(VOICE_SCRIPT)
		f.close()


func _run_list() -> void:
	var out := []
	OS.execute("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", _script_path(), "-culture", "list"], out, true)
	var langs := []
	for block in out:
		for line in str(block).split("\n"):
			if line.begins_with("LANG|"):
				langs.append(line.substr(5).strip_edges())
	_mutex.lock()
	_voice_result = {"kind": "list", "langs": langs}
	_mutex.unlock()


## Reconnaisseur à utiliser : celui de la langue du jeu s'il est installé, sinon un autre (français, allemand,
## puis n'importe lequel) — les formules des deux langues sont dans la grammaire.
func lang_culture() -> String:
	var want := "fr-FR" if PC.prefs.lang == "fr" else "de-DE"
	var langs: Array = voice.langs
	if langs.is_empty() or langs.has(want):
		return want
	for c in ["fr-FR", "de-DE"]:
		if langs.has(c):
			return c
	return str(langs[0])


func voice_available() -> bool:
	return voice.supported and not voice.langs.is_empty()


func start_listening() -> void:
	if not voice.supported:
		say(PC.ts("vo_unsupported"), "warn")
		return
	if voice.listening:
		return
	if voice.langs.is_empty():
		say(PC.ts("vo_noLang"), "warn")
		return
	var cul := lang_culture()
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
	var pf := FileAccess.open("user://voice_phrases.txt", FileAccess.WRITE)
	for c in all_phrases(cul):
		pf.store_line(str(c.ph))
	pf.close()
	voice.listening = true
	voice.status = "listening"
	PC.ev("voice", {"status": "listening"})
	_thread = Thread.new()
	_thread.start(_run_recognize.bind(cul, ProjectSettings.globalize_path("user://voice_phrases.txt")))


func _run_recognize(culture: String, pfile: String) -> void:
	var out := []
	OS.execute("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", _script_path(), "-culture", culture, "-phrasesFile", pfile, "-timeout", "6"], out, true)
	var res := {"kind": "rec", "ok": false, "text": "", "err": "other"}
	for block in out:
		for line in str(block).split("\n"):
			line = line.strip_edges()
			if line.begins_with("OK|"):
				var p := line.split("|")
				res.ok = true
				res.text = p[1] if p.size() > 1 else ""
			elif line.begins_with("ERR|"):
				res.err = line.substr(4)
	_mutex.lock()
	_voice_result = res
	_mutex.unlock()


func update(_dt: float) -> void:
	_mutex.lock()
	var r = _voice_result
	_voice_result = null
	_mutex.unlock()
	if r == null:
		return
	if r.kind == "list":
		voice.langs = r.langs
		PC.ev("voice", {"status": "ready", "langs": r.langs})
		return
	voice.listening = false
	voice.status = "ended"
	PC.ev("voice", {"status": "ended", "text": r.text, "error": r.err})
	if r.ok:
		handle_transcript(r.text, "voice")
	else:
		var key: String = {"nolang": "vo_noLang", "nomic": "vo_error_audio_capture", "nothing": "vo_nothing", "nospeech": "vo_unsupported"}.get(r.err, "vo_error_other")
		say(PC.ts(key), "warn")


func _exit_tree() -> void:
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
