class_name Inter
extends RefCounted
## Élément interactif visé au réticule (ou au rayon de la manette en VR).
## Ses volumes (Area3D, couche 10) portent la métadonnée « inter ».

var id := ""
var node: Node3D
var reach := 2.7
var kind := ""
var item = null            # Item porté par cet élément (objet manipulable)
var npc = null             # personnage (conversation)
var surface := false
var label_fn: Callable     # (held) -> String ou ""
var click_fn: Callable     # (held, hit: Dictionary)
var hold_fn: Callable      # (held, dt, ctx: Dictionary)
var release_fn: Callable   # (held)
var enabled_fn: Callable   # () -> bool


func label(held) -> String:
	if not label_fn.is_valid():
		return ""
	var v = label_fn.call(held)
	return "" if v == null else str(v)


func click(held, hit := {}) -> void:
	if click_fn.is_valid():
		if click_fn.get_argument_count() >= 2:
			click_fn.call(held, hit)
		else:
			click_fn.call(held)


func has_hold() -> bool:
	return hold_fn.is_valid()


func hold(held, dt: float, ctx: Dictionary) -> void:
	if hold_fn.is_valid():
		hold_fn.call(held, dt, ctx)


func release(held) -> void:
	if release_fn.is_valid():
		release_fn.call(held)


func enabled() -> bool:
	return enabled_fn.call() if enabled_fn.is_valid() else true
