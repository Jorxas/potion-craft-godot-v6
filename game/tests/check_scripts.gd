extends Node
## Outil de développement : compile tous les scripts du jeu et signale ceux qui échouent.
## godot --headless --path . res://game/tests/check_scripts.tscn

func _ready() -> void:
	var bad := 0
	var n := 0
	for p in _walk("res://game"):
		n += 1
		var s = load(p)
		if s == null or (s is GDScript and not s.can_instantiate()):
			bad += 1
			print("ÉCHEC : ", p)
	print("scripts vérifiés : %d, en échec : %d" % [n, bad])
	get_tree().quit(1 if bad > 0 else 0)


func _walk(dir: String) -> Array:
	var out := []
	var d := DirAccess.open(dir)
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for sub in d.get_directories():
		out.append_array(_walk(dir + "/" + sub))
	return out
