class_name Slot
extends RefCounted
## Emplacement qui reçoit un seul objet (planche, mortier, coupelle, rayon, râtelier…).

var pos := Vector3.ZERO
var item = null
var opts := {}
var index := 0
var stand := false
var extra := false
var browse := Vector3.ZERO
var tag: Label3D
var tag_bg: MeshInstance3D
var node: Node3D
var label_fn: Callable
var click_fn: Callable
var take_label_fn: Callable
var take_fn: Callable
var enabled_fn: Callable
var on_release: Callable


func _init(p: Vector3, o := {}) -> void:
	pos = p
	opts = o


func put(it) -> void:
	item = it
	it.container = self
	if it.holder == "player" and PC.player:
		PC.player.release(it)
	it.holder = ""
	PC.items.reparent_world(it.obj)
	PC.move_to(it.obj, pos + Vector3(0, opts.get("dy", 0.0), 0), 0.25, null, 0.05)
	it.obj.rotation = Vector3(0, opts.get("rot_y", 0.0), 0)
	PC.ev("place", {"it": it, "where": opts.get("kind", "container"), "pos": pos})


func release(it) -> void:
	if item == it:
		item = null
		it.container = null
		if on_release.is_valid():
			on_release.call()


func enabled() -> bool:
	return enabled_fn.call() if enabled_fn.is_valid() else true
