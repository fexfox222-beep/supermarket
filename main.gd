extends Node3D
# السكريبت الرئيسي: بيبني العالم والكاميرا والواجهة ويدير الفلوس والتوسعة والموظفين

const CustomerScript = preload("res://scripts/customer.gd")
const RegisterScript = preload("res://scripts/register.gd")

const EXIT_POS := Vector3(-3.0, 0.0, 6.0)
const MAX_CUSTOMERS := 12
const MAX_QUEUE := 3
const REG_SLOTS := [Vector3(2.5, 0, 7.5), Vector3(5.5, 0, 7.5), Vector3(8.5, 0, 7.5)]
const SAVE_PATH := "user://save.cfg"

var money: int = 100
var served_total: int = 0
var world: Node3D
var customers_node: Node3D
var cam_pivot: Node3D
var cam: Camera3D
var registers: Array = []
var shelf_spots: Array = []
var spawn_timer: float = 2.0
var save_timer: float = 0.0
var ui_timer: float = 0.0
var model_cache: Dictionary = {}

# الأقسام اللي بتتفتح بالفلوس
var zones: Array = [
	{"name": "Back Hall", "rect": Rect2i(0, 10, 12, 6), "cost": 600, "unlocked": false, "cover": null},
	{"name": "Clothes Section", "rect": Rect2i(12, 0, 6, 10), "cost": 1800, "unlocked": false, "cover": null},
]

var hud_label: Label
var btn_hire: Button
var btn_reg: Button
var btn_expand: Button

func _ready() -> void:
	randomize()
	world = Node3D.new()
	add_child(world)
	customers_node = Node3D.new()
	add_child(customers_node)
	_setup_environment()
	_setup_camera()
	_add_floor(Rect2i(0, 0, 12, 10), "floor")
	_add_walls(Rect2i(0, 0, 12, 10))
	_add_shelves(_layout_base())
	for i in zones.size():
		_make_zone_cover(i)
	add_register()
	_build_ui()
	load_game()
	_refresh_ui()

# ---------------------------------------------------------------- helpers
func spawn_model(model_name: String, pos: Vector3, rot_y: float, parent: Node) -> Node3D:
	if not model_cache.has(model_name):
		model_cache[model_name] = load("res://assets/models/%s.glb" % model_name)
	var inst: Node3D = model_cache[model_name].instantiate()
	inst.position = pos
	inst.rotation.y = rot_y
	parent.add_child(inst)
	return inst

func setup_character(model: Node) -> AnimationPlayer:
	var ap = model.find_child("AnimationPlayer", true, false)
	if ap == null:
		return null
	for n in ["idle", "walk"]:
		if ap.has_animation(n):
			ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	if ap.has_animation("idle"):
		ap.play("idle")
	return ap

# ---------------------------------------------------------------- world
func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.17, 0.18, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -40, 0)
	sun.shadow_enabled = true
	add_child(sun)

func _setup_camera() -> void:
	cam_pivot = Node3D.new()
	cam_pivot.position = Vector3(5.5, 0, 5.0)
	cam_pivot.rotation_degrees.y = 45
	add_child(cam_pivot)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 13.0
	cam.far = 200.0
	cam.position = Vector3(0, 14, 14)
	cam.rotation_degrees.x = -45
	cam_pivot.add_child(cam)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		var k: float = cam.size / 700.0
		cam_pivot.translate(Vector3(-event.relative.x * k, 0, -event.relative.y * k * 1.4))
		cam_pivot.position.x = clamp(cam_pivot.position.x, -4.0, 22.0)
		cam_pivot.position.z = clamp(cam_pivot.position.z, -4.0, 20.0)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(-1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.0)

func _zoom(d: float) -> void:
	cam.size = clamp(cam.size + d, 6.0, 24.0)

func _add_floor(r: Rect2i, model_name: String) -> void:
	for x in range(r.position.x, r.position.x + r.size.x):
		for z in range(r.position.y, r.position.y + r.size.y):
			spawn_model(model_name, Vector3(x + 0.5, 0, z + 0.5), 0.0, world)

func _add_walls(r: Rect2i) -> void:
	# الحيطة الخلفية (على z) والشمال (على x) - فيه فتحة باب للزباين عند z 5..6
	if r.position.y == 0:
		for x in range(r.position.x, r.position.x + r.size.x):
			spawn_model("wall", Vector3(x + 0.5, 0, -0.5), 0.0, world)
	if r.position.x == 0:
		for z in range(r.position.y, r.position.y + r.size.y):
			if z == 5 or z == 6:
				continue
			spawn_model("wall", Vector3(-0.5, 0, z + 0.5), PI / 2.0, world)

# ---------------------------------------------------------------- shelves / zones
func _layout_base() -> Array:
	var out: Array = []
	var row1 := ["shelf-boxes", "shelf-bags"]
	var row2 := ["display-cans", "display-bread", "display-fruit"]
	for i in 5:
		var x: float = 1.5 + 2.0 * i
		out.append([row1[i % 2], x, 1.5])
		out.append([row2[i % 3], x, 3.2])
	return out

func _layout_zone(i: int) -> Array:
	var out: Array = []
	if i == 0:
		var a := ["freezers-standing", "shelf-boxes"]
		var b := ["display-flowers", "shelf-bags", "display-fruit"]
		for k in 5:
			var x: float = 1.5 + 2.0 * k
			out.append([a[k % 2], x, 11.5])
			out.append([b[k % 3], x, 13.5])
	else:
		var m := ["clothing-rack", "clothing-table", "mannequin", "gacha-machine", "clothing-rack", "clothing-table"]
		var n: int = 0
		for x in [13.5, 16.0]:
			for z in [1.5, 3.5, 5.5]:
				out.append([m[n % m.size()], x, z])
				n += 1
	return out

func _add_shelves(layout: Array) -> void:
	for e in layout:
		spawn_model(e[0], Vector3(e[1], 0, e[2]), 0.0, world)
		shelf_spots.append(Vector3(e[1], 0, e[2] + 0.9))

func _make_zone_cover(i: int) -> void:
	var z: Dictionary = zones[i]
	var r: Rect2i = z["rect"]
	var root := Node3D.new()
	root.position = Vector3(r.position.x + r.size.x / 2.0, 0.05, r.position.y + r.size.y / 2.0)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(r.size.x, r.size.y)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0, 0, 0, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	root.add_child(mi)
	var lb := Label3D.new()
	lb.text = "LOCKED\n%s\n$%d" % [z["name"], z["cost"]]
	lb.font_size = 96
	lb.pixel_size = 0.01
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.position.y = 1.0
	root.add_child(lb)
	add_child(root)
	z["cover"] = root
	# أرضية القسم المقفول (بتظهر تحت الغطا الغامق)
	_add_floor(r, "floor-wood")

func unlock_zone(i: int) -> void:
	var z: Dictionary = zones[i]
	if z["unlocked"]:
		return
	z["unlocked"] = true
	if z["cover"]:
		z["cover"].queue_free()
		z["cover"] = null
	_add_walls(z["rect"])
	_add_shelves(_layout_zone(i))

func next_zone_index() -> int:
	for i in zones.size():
		if not zones[i]["unlocked"]:
			return i
	return -1

# ---------------------------------------------------------------- registers / employees
func add_register() -> void:
	var r = RegisterScript.new()
	r.position = REG_SLOTS[registers.size()]
	add_child(r)
	r.setup(self)
	registers.append(r)

func pick_register():
	var best = null
	for r in registers:
		if r.queue.size() < MAX_QUEUE and (best == null or r.queue.size() < best.queue.size()):
			best = r
	return best

func free_register():
	for r in registers:
		if not r.has_cashier:
			return r
	return null

func cashier_count() -> int:
	var n: int = 0
	for r in registers:
		if r.has_cashier:
			n += 1
	return n

func cashier_cost() -> int:
	return 150 * (cashier_count() + 1)

func register_cost() -> int:
	return 300 * registers.size()

# ---------------------------------------------------------------- customers / money
func _process(delta: float) -> void:
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = max(1.5, 5.0 - 0.15 * shelf_spots.size()) + randf()
		if customers_node.get_child_count() < MAX_CUSTOMERS:
			_spawn_customer()
	ui_timer += delta
	if ui_timer > 0.25:
		ui_timer = 0.0
		_refresh_ui()
	save_timer += delta
	if save_timer > 15.0:
		save_timer = 0.0
		save_game()

func _spawn_customer() -> void:
	var c = CustomerScript.new()
	c.position = EXIT_POS
	customers_node.add_child(c)
	var t: Array = []
	for i in randi_range(1, 3):
		t.append(shelf_spots[randi() % shelf_spots.size()])
	c.setup(self, t)

func add_money(amount: int, at: Vector3) -> void:
	money += amount
	served_total += 1
	var l := Label3D.new()
	l.text = "+$%d" % amount
	l.font_size = 96
	l.pixel_size = 0.008
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = Color(0.3, 1.0, 0.4)
	l.outline_size = 24
	l.position = at
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "position:y", at.y + 1.5, 1.0)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 1.0)
	tw.tween_callback(l.queue_free)

# ---------------------------------------------------------------- UI
func _make_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 90)
	b.add_theme_font_size_override("font_size", 26)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	return b

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud_label = Label.new()
	hud_label.position = Vector2(20, 12)
	hud_label.add_theme_font_size_override("font_size", 36)
	hud_label.add_theme_constant_override("outline_size", 8)
	hud_label.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(hud_label)
	var hb := HBoxContainer.new()
	hb.anchor_left = 0.0
	hb.anchor_right = 1.0
	hb.anchor_top = 1.0
	hb.anchor_bottom = 1.0
	hb.offset_left = 10
	hb.offset_right = -10
	hb.offset_top = -110
	hb.offset_bottom = -10
	hb.add_theme_constant_override("separation", 12)
	layer.add_child(hb)
	btn_hire = _make_button("", _on_hire)
	btn_reg = _make_button("", _on_buy_register)
	btn_expand = _make_button("", _on_expand)
	hb.add_child(btn_hire)
	hb.add_child(btn_reg)
	hb.add_child(btn_expand)
	var zb := HBoxContainer.new()
	zb.anchor_left = 1.0
	zb.anchor_right = 1.0
	zb.offset_left = -190
	zb.offset_right = -10
	zb.offset_top = 10
	zb.offset_bottom = 90
	layer.add_child(zb)
	var zi := _make_button("+", func(): _zoom(-1.5))
	var zo := _make_button("-", func(): _zoom(1.5))
	zb.add_child(zi)
	zb.add_child(zo)

func _refresh_ui() -> void:
	hud_label.text = "$%d    Served: %d    Customers: %d" % [money, served_total, customers_node.get_child_count()]
	# Hire
	if free_register() == null:
		btn_hire.text = "Hire Cashier\n(need a free register)"
		btn_hire.disabled = true
	else:
		btn_hire.text = "Hire Cashier  $%d" % cashier_cost()
		btn_hire.disabled = money < cashier_cost()
	# Register
	if registers.size() >= REG_SLOTS.size():
		btn_reg.text = "Registers: MAX"
		btn_reg.disabled = true
	else:
		btn_reg.text = "Buy Register  $%d" % register_cost()
		btn_reg.disabled = money < register_cost()
	# Expand
	var zi: int = next_zone_index()
	if zi == -1:
		btn_expand.text = "Store fully expanded"
		btn_expand.disabled = true
	else:
		btn_expand.text = "Unlock %s  $%d" % [zones[zi]["name"], zones[zi]["cost"]]
		btn_expand.disabled = money < zones[zi]["cost"]

func _on_hire() -> void:
	var r = free_register()
	if r and money >= cashier_cost():
		money -= cashier_cost()
		r.hire_cashier()
		save_game()

func _on_buy_register() -> void:
	if registers.size() < REG_SLOTS.size() and money >= register_cost():
		money -= register_cost()
		add_register()
		save_game()

func _on_expand() -> void:
	var zi: int = next_zone_index()
	if zi != -1 and money >= zones[zi]["cost"]:
		money -= zones[zi]["cost"]
		unlock_zone(zi)
		save_game()

# ---------------------------------------------------------------- save / load
func save_game() -> void:
	var cf := ConfigFile.new()
	cf.set_value("game", "money", money)
	cf.set_value("game", "served", served_total)
	cf.set_value("game", "registers", registers.size())
	var cashiers: Array = []
	for r in registers:
		cashiers.append(r.has_cashier)
	cf.set_value("game", "cashiers", cashiers)
	var unlocked: Array = []
	for z in zones:
		unlocked.append(z["unlocked"])
	cf.set_value("game", "zones", unlocked)
	cf.save(SAVE_PATH)

func load_game() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	money = cf.get_value("game", "money", money)
	served_total = cf.get_value("game", "served", 0)
	var nreg: int = cf.get_value("game", "registers", 1)
	while registers.size() < min(nreg, REG_SLOTS.size()):
		add_register()
	var cashiers: Array = cf.get_value("game", "cashiers", [])
	for i in min(cashiers.size(), registers.size()):
		if cashiers[i] and not registers[i].has_cashier:
			registers[i].hire_cashier()
	var unlocked: Array = cf.get_value("game", "zones", [])
	for i in min(unlocked.size(), zones.size()):
		if unlocked[i]:
			unlock_zone(i)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()
