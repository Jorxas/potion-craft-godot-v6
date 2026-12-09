class_name NPC
extends RefCounted
## Personnage non joueur : déplacement le long d'un trajet de repères (sans physique : les clients passent
## la porte d'entrée, que le joueur ne peut pas franchir), orientation, évitement simple, volume de sélection.

var c: Chara
var def := {}
var pos := Vector3.ZERO
var yaw := 0.0
var path: Array = []
var speed := 1.35
var on_arrive: Callable
var face_target = null
var id := ""
var alive := true
var state := "idle"
var kind := "npc"
var name := ""
var char_id := ""
var spot := ""
var entry: Inter
var carry = null
var order = null
var reserve = null
var tick_fn: Callable
var label_fn: Callable
var click_fn: Callable
var ghost := 0.0
var blocked_t := 0.0
var loop_i := 0
var wait := 0.0
var extra := {}


func _init(d: Dictionary, p: Vector3, parent: Node3D) -> void:
	def = d
	pos = p
	id = PC.uid("npc")
	speed = d.get("speed", 1.35)
	c = Chara.new(d)
	parent.add_child(c)
	c.position = pos
	c.on_step = func(): PC.ev("step", {"pos": pos, "who": self})


func walk(points: Array, arrive := Callable()) -> void:
	path = points.duplicate()
	on_arrive = arrive
	c.set_anim("walk")


func face(p) -> void:
	face_target = p


func stop() -> void:
	path = []
	on_arrive = Callable()
	c.set_anim("idle")


func update(dt: float, others: Array) -> void:
	if path.size() > 0:
		var tgt: Vector3 = path[0]
		var dx := tgt.x - pos.x
		var dz := tgt.z - pos.z
		var d := sqrt(dx * dx + dz * dz)
		var side := 0.0
		ghost = maxf(0.0, ghost - dt)
		if ghost <= 0.0 and d > 0.6:
			for o in others:
				if o == self or not o.alive:
					continue
				var ox: float = o.pos.x - pos.x
				var oz: float = o.pos.z - pos.z
				var od := sqrt(ox * ox + oz * oz)
				if od < 0.7 and (ox * dx + oz * dz) > 0:
					side = -1.0 if (ox * dz - oz * dx) > 0 else 1.0
					blocked_t += dt
		if side == 0.0:
			blocked_t = 0.0
		elif blocked_t > 1.0:
			ghost = 2.0
			side = 0.0
		if d < 0.08:
			path.pop_front()
			if path.is_empty():
				c.set_anim("idle")
				var cb := on_arrive
				on_arrive = Callable()
				if cb.is_valid():
					cb.call(self)
		else:
			var st := minf(d, speed * dt)
			pos.x += dx / d * st + side * (dz / d) * speed * dt * 0.6
			pos.z += dz / d * st - side * (dx / d) * speed * dt * 0.6
			var ty := atan2(dx, dz)
			yaw += PC.wrap_angle(ty - yaw) * minf(1.0, dt * 8.0)
			if c.anim != "walk":
				c.set_anim("walk")
	elif face_target != null:
		var ft: Vector3 = face_target
		var ty := atan2(ft.x - pos.x, ft.z - pos.z)
		yaw += PC.wrap_angle(ty - yaw) * minf(1.0, dt * 5.0)
	c.position = Vector3(pos.x, pos.y, pos.z)
	c.rotation.y = yaw
	c.update(dt)


func remove() -> void:
	alive = false
	if is_instance_valid(c):
		c.queue_free()
