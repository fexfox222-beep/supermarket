extends Node3D
# زبون: يمشي على الرفوف -> يقف في طابور الكاشير -> يدفع -> يمشي

enum S { SHELVES, QUEUEING, LEAVING }

var main
var state: int = S.SHELVES
var targets: Array = []
var cur_target: Vector3 = Vector3.ZERO
var basket_value: int = 0
var reg = null
var at_spot: bool = false
var browse_t: float = 0.0
var speed: float = 1.8
var anim: AnimationPlayer
var basket: Node3D

func setup(m, shelf_targets: Array) -> void:
	main = m
	targets = shelf_targets
	var model: Node3D = main.spawn_model("character-employee", Vector3.ZERO, 0.0, self)
	var s: float = randf_range(0.9, 1.1)
	model.scale = Vector3(s, s, s)
	anim = main.setup_character(model)
	basket = main.spawn_model("shopping-basket", Vector3(0.3, 0.25, 0.1), 0.0, self)
	basket.visible = false
	speed = randf_range(1.5, 2.1)
	_next_target()

func _next_target() -> void:
	if targets.is_empty():
		_join_queue()
	else:
		cur_target = targets.pop_front()

func _join_queue() -> void:
	reg = main.pick_register()
	if reg == null:
		state = S.LEAVING   # كل الطوابير مليانة: الزبون يزهق ويمشي
		return
	reg.queue.append(self)
	state = S.QUEUEING

func leave_paid() -> void:
	state = S.LEAVING
	reg = null
	basket.visible = false

func _process(delta: float) -> void:
	match state:
		S.SHELVES:
			if browse_t > 0.0:
				browse_t -= delta
				_play("idle")
				if browse_t <= 0.0:
					_next_target()
				return
			if _move_to(cur_target, delta):
				basket_value += randi_range(6, 16)
				basket.visible = true
				browse_t = 1.0
		S.QUEUEING:
			at_spot = _move_to(reg.spot(self), delta)
		S.LEAVING:
			if _move_to(main.EXIT_POS, delta):
				queue_free()

func _move_to(target: Vector3, delta: float) -> bool:
	var d: Vector3 = target - position
	d.y = 0.0
	var dist: float = d.length()
	if dist < 0.08:
		_play("idle")
		return true
	position += d.normalized() * min(speed * delta, dist)
	rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), clamp(10.0 * delta, 0.0, 1.0))
	_play("walk")
	return false

func _play(n: String) -> void:
	if anim and anim.current_animation != n and anim.has_animation(n):
		anim.play(n)
