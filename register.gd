extends Node3D
# كاشير: فيه طابور، ولو فيه موظف بيحاسب لوحده، ولو مفيش اللاعب بيدوس عليه يحاسب

var main
var queue: Array = []
var has_cashier: bool = false
var serve_timer: float = 0.0
var serve_time: float = 1.4
var hint: Label3D
var cashier: Node3D

func setup(m) -> void:
	main = m
	main.spawn_model("cash-register", Vector3.ZERO, 0.0, self)
	var area := Area3D.new()
	area.input_ray_pickable = true
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.6, 1.4, 1.6)
	cs.shape = box
	cs.position.y = 0.6
	area.add_child(cs)
	add_child(area)
	area.input_event.connect(_on_input)
	hint = Label3D.new()
	hint.text = "TAP!"
	hint.font_size = 96
	hint.pixel_size = 0.008
	hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hint.no_depth_test = true
	hint.modulate = Color(1.0, 0.9, 0.2)
	hint.outline_size = 24
	hint.position = Vector3(0, 1.7, 0)
	hint.visible = false
	add_child(hint)

func spot(c) -> Vector3:
	var i: int = queue.find(c)
	if i < 0:
		i = 0
	return Vector3(position.x, 0.0, position.z - 1.0 * (i + 1))

func hire_cashier() -> void:
	has_cashier = true
	cashier = main.spawn_model("character-employee", Vector3(0, 0, 0.95), PI, self)
	main.setup_character(cashier)

func front_ready() -> bool:
	return queue.size() > 0 and queue[0].at_spot

func _on_input(_cam, event, _pos, _normal, _idx) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if front_ready():
			serve()

func serve() -> void:
	var c = queue.pop_front()
	serve_timer = 0.0
	main.add_money(c.basket_value, global_position + Vector3(0, 1.2, 0))
	c.leave_paid()

func _process(delta: float) -> void:
	var is_ready: bool = front_ready()
	hint.visible = is_ready and not has_cashier
	if is_ready and has_cashier:
		serve_timer += delta
		if serve_timer >= serve_time:
			serve()
	else:
		serve_timer = 0.0
