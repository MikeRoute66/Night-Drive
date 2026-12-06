extends Node3D

class RoadCar extends CharacterBody3D:
	var direction := 1.0
	var pace := 12.0
	var stopping_for_fuel := false
	var at_pump := false
	var departing := false

const BAY_X := 11.4
const PUMP := Vector3(11.5, 0.0, 27.0)
const GALLONS_PER_SECOND := 2.0
const FUEL_PORT := Vector3(0.91, 0.67, 1.12)
const NOZZLE_DOCK := PUMP + Vector3(0.53, 0.94, 0.0)
const HOSE_START := PUMP + Vector3(0.41, 0.91, 0.0)
const MANAGER_EYE_HEIGHT := 1.64
const MANAGER_MODEL_HEIGHT := MANAGER_EYE_HEIGHT + 0.22
const INTRO: Array[String] = [
	"Evening. I'm the manager.",
	"Talk to each customer to find out how much gas they want.",
	"Grab the nozzle with E. Press E again at the car's fuel port to plug it in.",
	"Once you're done, remove the nozzle and return it to the pump. That's your shift."
]

const UNSETTLING_LINES := [
	"I passed this pump twice without turning around.",
	"If someone in my back seat waves, please don't wave back.",
	"My headlights keep lighting up a road that isn't there.",
	"The radio said you'd be here. It hasn't had a battery in years.",
	"If I come back in a minute, ask me whether this is the first time."
]

enum NozzleState { DOCKED, HELD, CONNECTED }

var world: Node3D
var shop: Node3D
var person_door: Node3D
var garage_door: Node3D
var garage_collider: CollisionShape3D
var garage_switch: MeshInstance3D
var door_open := false
var garage_open := false
var garage_lift := 0.0
var introduced := false
var manager: Node3D
var dialogue: PanelContainer
var dialogue_text: Label
var dialogue_action: Label
var dialogue_speaker: Label
var dialogue_lines: Array[String] = []
var dialogue_page := 0
var hint: Label
var letters := 0.0
var lights: StandardMaterial3D
var traffic_models: Array[ArrayMesh] = []
var traffic_beam: ArrayMesh
var traffic_paints: Dictionary[Material, ShaderMaterial] = {}
var road_cars: Array[RoadCar] = []
var customer: RoadCar
var traffic_timer := 4.0
var customer_timer := 3.0
var notice_timer := 0.0
var fuel := 0.0
var requested_gallons := 0
var order_taken := false
var customer_person: Node3D
var customer_legs: Array[MeshInstance3D] = []
var customer_path: PackedVector3Array
var customer_waypoint := 0
var customer_stride := 0.0
var customer_ready := false
var customer_returning := false
var customer_number := 0
var unsettling_slot := 0
var customer_line := ""
var nozzle: Node3D
var nozzle_state := NozzleState.DOCKED
var hose_segments: Array[MeshInstance3D] = []


func setup(game: Node3D, building: Node3D, ui_root: Control) -> void:
	world = game
	shop = building
	lights = StandardMaterial3D.new()
	lights.albedo_color = Color("#fff0d0")
	lights.emission = Color("#ffdfb0")
	lights.emission_enabled = true
	traffic_models = [_build_traffic_model(false), _build_traffic_model(true)]
	traffic_beam = _build_traffic_beam()
	_make_doors()
	_make_pump()
	_make_interface(ui_root)


func _make_doors() -> void:
	person_door = Node3D.new()
	shop.add_child(person_door)
	person_door.position = Vector3(-1.13, 0.06, -4.03)
	world._box(person_door, Vector3(0.52, 1.00, 0), Vector3(1.04, 2.00, 0.12), "trim", true)
	world._box(person_door, Vector3(0.52, 1.47, -0.068), Vector3(0.67, 0.39, 0.018), "glass")
	for side in [-1, 1]:
		world._box(person_door, Vector3(0.88, 1.00, side * 0.083), Vector3(0.14, 0.04, 0.07), "steel")

	garage_door = Node3D.new()
	shop.add_child(garage_door)
	garage_door.position = Vector3(3.53, 2.73, -4.04)
	for i in range(12):
		world._box(garage_door, Vector3(0, -0.11 - i * 0.22, 0), Vector3(4.47, 0.205, 0.13), "steel")
	garage_collider = world._collision_box(shop, Vector3(3.53, 1.39, -4.04), Vector3(4.47, 2.64, 0.16))
	world._box(shop, Vector3(0.94, 1.35, -3.78), Vector3(0.24, 0.33, 0.12), "trim")
	garage_switch = world._box(shop, Vector3(0.94, 1.39, -3.70), Vector3(0.12, 0.12, 0.07), "paint")
	world._sign(shop, "BAY", Vector3(0.94, 1.61, -3.70), 0, 0.003, 24)


func _make_pump() -> void:
	var pump := Node3D.new()
	add_child(pump)
	pump.position = PUMP
	world._box(pump, Vector3(0, 0.06, 0), Vector3(1.30, 0.12, 0.96), "concrete")
	world._box(pump, Vector3(0, 0.85, 0), Vector3(0.74, 1.52, 0.48), "tool", true)
	world._box(pump, Vector3(0, 1.51, 0), Vector3(0.84, 0.19, 0.55), "white")
	world._box(pump, Vector3(0, 1.20, -0.245), Vector3(0.50, 0.34, 0.04), "trim")
	world._box(pump, Vector3(0, 1.26, -0.275), Vector3(0.36, 0.11, 0.02), "light").material_override = lights
	world._sign(pump, "FUEL", Vector3(0, 1.51, -0.29), PI, 0.004, 26)
	_make_canopy(pump)
	_make_nozzle()


func _make_nozzle() -> void:
	nozzle = Node3D.new()
	add_child(nozzle)
	world._box(nozzle, Vector3(0, 0, 0.035), Vector3(0.095, 0.10, 0.155), "tool")
	world._box(nozzle, Vector3(0, -0.071, 0.064), Vector3(0.06, 0.060, 0.055), "trim")
	var spout: MeshInstance3D = world._cylinder(nozzle, Vector3(0, 0.01, -0.101), 0.016, 0.15, "steel")
	spout.rotation.x = PI / 2.0

	var segment_mesh := CylinderMesh.new()
	segment_mesh.top_radius = 1.0
	segment_mesh.bottom_radius = 1.0
	segment_mesh.height = 1.0
	segment_mesh.radial_segments = 6
	segment_mesh.rings = 0
	for i in range(10):
		var segment: MeshInstance3D = world._instance(self, segment_mesh, world.materials["tire"])
		hose_segments.append(segment)
	_dock_nozzle()



func _make_canopy(pump: Node3D) -> void:
	var roof := Node3D.new()
	pump.add_child(roof)
	roof.position.z = -1.2
	world._box(roof, Vector3(0, 3.69, 0), Vector3(7.2, 0.29, 6.2), "roof", true)
	world._box(roof, Vector3(0, 3.54, 0), Vector3(7.08, 0.08, 6.04), "white")
	for side in [-1.0, 1.0]:
		world._box(roof, Vector3(0, 3.71, side * 3.10), Vector3(7.27, 0.32, 0.08), "trim")
		world._box(roof, Vector3(0, 3.72, side * 3.15), Vector3(7.22, 0.075, 0.028), "tool")
		world._box(roof, Vector3(side * 3.59, 3.71, 0), Vector3(0.08, 0.32, 6.22), "trim")

		var post := Vector3(side * 2.76, 0, 2.22)
		world._box(roof, post + Vector3.UP * 1.78, Vector3(0.23, 3.56, 0.23), "steel", true)
		world._box(roof, post + Vector3.UP * 0.25, Vector3(0.40, 0.50, 0.40), "concrete", true)
		var housing: MeshInstance3D = world._box(roof, Vector3(side * 1.80, 3.47, -0.36), Vector3(0.55, 0.08, 0.36), "light")
		housing.material_override = lights
		var lamp := OmniLight3D.new()
		roof.add_child(lamp)
		lamp.position = Vector3(side * 1.80, 3.39, -0.36)
		lamp.light_color = Color("#ffe7c4")
		lamp.light_energy = 1.05
		lamp.omni_range = 6.6


func _make_interface(ui_root: Control) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	ui_root.add_child.call_deferred(layer)
	var canvas := Control.new()
	layer.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Courier New", "Liberation Mono"])
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 17
	canvas.theme = theme
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#11171e")
	style.border_color = Color("#e9c783")
	style.set_border_width_all(2)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 12
	style.content_margin_bottom = 12

	dialogue = PanelContainer.new()
	canvas.add_child(dialogue)
	dialogue.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dialogue.offset_left = 34
	dialogue.offset_right = -34
	dialogue.offset_top = -142
	dialogue.offset_bottom = -28
	dialogue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialogue.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dialogue.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var dialogue_style := StyleBoxFlat.new()
	dialogue_style.bg_color = Color.BLACK
	dialogue_style.content_margin_left = 18
	dialogue_style.content_margin_right = 18
	dialogue_style.content_margin_top = 14
	dialogue_style.content_margin_bottom = 14
	dialogue.add_theme_stylebox_override("panel", dialogue_style)
	var dialogue_theme := Theme.new()
	dialogue_theme.default_font = preload("res://assets/PressStart2P-Regular.ttf")
	dialogue_theme.default_font_size = 16
	dialogue_theme.set_color("font_color", "Label", Color.WHITE)
	dialogue.theme = dialogue_theme
	dialogue.hide()
	var conversation := VBoxContainer.new()
	dialogue.add_child(conversation)
	conversation.mouse_filter = Control.MOUSE_FILTER_IGNORE
	conversation.add_theme_constant_override("separation", 12)
	var conversation_header := HBoxContainer.new()
	conversation_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	conversation.add_child(conversation_header)
	dialogue_speaker = Label.new()
	dialogue_speaker.add_theme_font_size_override("font_size", 8)
	dialogue_speaker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	conversation_header.add_child(dialogue_speaker)
	dialogue_action = Label.new()
	dialogue_action.add_theme_font_size_override("font_size", 8)
	conversation_header.add_child(dialogue_action)
	dialogue_text = Label.new()
	dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_text.add_theme_constant_override("line_spacing", 8)
	conversation.add_child(dialogue_text)

	var prompt := PanelContainer.new()
	canvas.add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	prompt.offset_top = -36
	prompt.offset_bottom = -36
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.add_theme_stylebox_override("panel", style)
	hint = Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_child(hint)
	prompt.hide()


func in_conversation() -> bool:
	return is_instance_valid(dialogue) and dialogue.visible


func advance_conversation() -> void:
	var length := dialogue_text.text.length()
	if dialogue_text.visible_characters < length:
		letters = length
		dialogue_text.visible_characters = length
	elif dialogue_page + 1 < dialogue_lines.size():
		_show_dialogue_page(dialogue_page + 1)
	else:
		if is_instance_valid(manager):
			manager.queue_free()
			manager = null
		dialogue.hide()


func _start_dialogue(speaker: String, lines: Array[String]) -> void:
	dialogue_speaker.text = speaker
	dialogue_lines = lines
	_show_dialogue_page(0)
	dialogue.show()


func _show_dialogue_page(page: int) -> void:
	dialogue_page = page
	letters = 0
	dialogue_text.text = dialogue_lines[page]
	dialogue_text.visible_characters = 0
	dialogue_action.text = "CLICK TO END" if page == dialogue_lines.size() - 1 else "CLICK TO CONTINUE"


func interact(camera: Camera3D, player: CharacterBody3D) -> bool:
	if in_conversation():
		return true
	var target := _focus(camera, player)
	match target:
		"door":
			door_open = not door_open
			if not introduced:
				_introduce(camera, player)
		"garage":
			garage_open = not garage_open
		"customer":
			_take_customer_order(player)
		"pump":
			if nozzle_state == NozzleState.HELD:
				_return_nozzle()
			elif nozzle_state == NozzleState.DOCKED and order_taken and customer_ready:
				nozzle_state = NozzleState.HELD
		"fuel_port":
			nozzle_state = NozzleState.CONNECTED if nozzle_state == NozzleState.HELD else NozzleState.HELD
		_:
			return false
	return true


func _focus(camera: Camera3D, player: CharacterBody3D) -> String:
	if _looking_at_door(camera):
		return "door"
	var inside := shop.to_local(player.global_position)
	if inside.z > -3.82 and inside.z < 3.87 and absf(inside.x) < 6.36:
		if _looking_at(camera, garage_switch.global_position, 2.4):
			return "garage"
	if nozzle_state != NozzleState.DOCKED and is_instance_valid(customer) and customer.at_pump:
		if _looking_at(camera, customer.to_global(FUEL_PORT), 1.8):
			return "fuel_port"
	if customer_ready and nozzle_state == NozzleState.DOCKED:
		if _looking_at(camera, customer_person.global_position + Vector3.UP * 1.48, 2.6):
			return "customer"
	if _looking_at(camera, PUMP + Vector3.UP * 1.22, 2.7):
		return "pump"
	return ""


func _looking_at_door(camera: Camera3D) -> bool:
	var eye := shop.to_local(camera.global_position)
	var direction := shop.global_basis.inverse() * -camera.global_basis.z
	if absf(direction.z) < 0.001:
		return false
	var distance := (-4.03 - eye.z) / direction.z
	if distance <= 0.0 or distance > 2.8:
		return false
	var at := eye + direction * distance
	return absf(at.x + 0.61) < 0.63 and at.y > 0.06 and at.y < 2.15


func _looking_at(camera: Camera3D, target: Vector3, reach: float) -> bool:
	var distance := target - camera.global_position
	return distance.length_squared() < reach * reach and -camera.global_basis.z.dot(distance.normalized()) > 0.82


func _introduce(camera: Camera3D, player: CharacterBody3D) -> void:
	introduced = true
	manager = Node3D.new()
	add_child(manager)
	var ahead := -camera.global_basis.z
	ahead.y = 0
	manager.global_position = player.global_position + ahead.normalized() * 0.49
	var camera_at_floor_height := Vector3(camera.global_position.x, manager.global_position.y, camera.global_position.z)
	manager.look_at(camera_at_floor_height, Vector3.UP, true)
	manager.scale = Vector3.ONE * (world.PLAYER_HEIGHT / MANAGER_MODEL_HEIGHT)
	_make_person_model(manager, preload("res://assets/manager_face.png"), "uniform")

	var face_light := OmniLight3D.new()
	manager.add_child(face_light)
	face_light.position = Vector3(-0.13, 1.77, 0.41)
	face_light.light_color = Color("#e8dcc6")
	face_light.light_energy = 0.36
	face_light.omni_range = 1.45
	_start_dialogue("MANAGER", INTRO)


func _make_person_model(parent: Node3D, face: Texture2D, clothes: String) -> Array[MeshInstance3D]:
	var oval := SphereMesh.new()
	oval.radius = 1.0
	oval.height = 2.0
	oval.radial_segments = 18
	oval.rings = 9
	_manager_oval(parent, oval, Vector3(0, 1.00, 0), Vector3(0.27, 0.34, 0.138), clothes)
	_manager_oval(parent, oval, Vector3(0, 1.37, -0.024), Vector3(0.072, 0.16, 0.075), "skin")
	if clothes == "uniform":
		world._box(parent, Vector3(-0.115, 1.12, 0.13), Vector3(0.085, 0.031, 0.010), "white")
	var legs: Array[MeshInstance3D] = []
	for side in [-1.0, 1.0]:
		legs.append(_manager_oval(parent, oval, Vector3(side * 0.124, 0.39, 0), Vector3(0.105, 0.39, 0.105), "trim"))
		var arm := _manager_oval(parent, oval, Vector3(side * 0.274, 1.04, 0), Vector3(0.089, 0.25, 0.090), clothes)
		arm.rotation.z = -side * 0.15
		_manager_oval(parent, oval, Vector3(side * 0.308, 0.79, 0.02), Vector3(0.054, 0.14, 0.055), "skin")
		_manager_oval(parent, oval, Vector3(side * 0.332, 0.64, 0.024), Vector3(0.044, 0.083, 0.029), "skin")
		var collar: MeshInstance3D = world._box(parent, Vector3(side * 0.045, 1.275, 0.088), Vector3(0.068, 0.090, 0.022), "trim")
		collar.rotation.z = -side * 0.36

	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/manager_face.gdshader")
	material.set_shader_parameter("face_texture", face)
	world._instance(parent, _manager_head_mesh(), material).position.y = MANAGER_EYE_HEIGHT
	return legs


func _manager_head_mesh() -> ArrayMesh:
	# Each profile ring describes height, half width, front depth and back depth.
	var profile: Array[Vector4] = [
		Vector4(0.220, 0.0, 0.0, 0.0), Vector4(0.200, 0.083, 0.064, 0.080),
		Vector4(0.164, 0.117, 0.093, 0.113), Vector4(0.112, 0.140, 0.109, 0.122),
		Vector4(0.060, 0.144, 0.115, 0.124), Vector4(0.010, 0.150, 0.107, 0.128),
		Vector4(-0.044, 0.156, 0.112, 0.124), Vector4(-0.095, 0.146, 0.111, 0.113),
		Vector4(-0.148, 0.133, 0.102, 0.094), Vector4(-0.186, 0.112, 0.080, 0.074),
		Vector4(-0.212, 0.075, 0.045, 0.054), Vector4(-0.222, 0.0, 0.0, 0.0)
	]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 48
	for row in range(profile.size() - 1):
		for slice in range(3):
			var upper := profile[row].lerp(profile[row + 1], slice / 3.0)
			var lower := profile[row].lerp(profile[row + 1], (slice + 1) / 3.0)
			for i in SIDES:
				var angle := TAU * i / SIDES
				var next := TAU * (i + 1) / SIDES
				_head_vertex(surface, upper, angle)
				_head_vertex(surface, upper, next)
				_head_vertex(surface, lower, next)
				_head_vertex(surface, upper, angle)
				_head_vertex(surface, lower, next)
				_head_vertex(surface, lower, angle)
	surface.generate_normals()
	surface.index()
	return surface.commit()


func _head_vertex(surface: SurfaceTool, ring: Vector4, angle: float) -> void:
	var front := cos(angle)
	var x := ring.y * sin(angle)
	var y := ring.x
	var depth := (ring.z if front > 0.0 else ring.w) * signf(front) * pow(absf(front), 0.65)
	if front > 0.0:
		var nose := 0.039 * exp(-pow(x / 0.025, 2.0) - pow((y + 0.054) / 0.052, 2.0))
		var sockets := 0.009 * exp(-pow((absf(x) - 0.053) / 0.030, 2.0) - pow(y / 0.027, 2.0))
		depth += (nose - sockets) * front
	surface.set_uv(Vector2(0.50 + x / 0.45, 0.493 - y / 0.47))
	surface.set_uv2(Vector2(smoothstep(0.10, 0.61, front), 0))
	surface.add_vertex(Vector3(x, y, depth))


func _manager_oval(parent: Node3D, mesh: SphereMesh, at: Vector3, size: Vector3, key: String) -> MeshInstance3D:
	var piece: MeshInstance3D = world._instance(parent, mesh, world.materials[key])
	piece.position = at
	piece.scale = size
	return piece


func tick(delta: float, camera: Camera3D, player: CharacterBody3D, driving: bool) -> void:
	person_door.rotation.y = move_toward(person_door.rotation.y, -PI * 0.55 if door_open else 0.0, delta * 4.0)
	_update_garage(delta, player, driving)
	var at: Vector3 = world.car.position if driving else player.position
	_update_traffic(delta, at)
	_update_customer_person(delta)
	_update_fuel(delta, camera, player.position, driving)
	if in_conversation():
		letters = minf(letters + delta * 74.0, dialogue_text.text.length())
		dialogue_text.visible_characters = floori(letters)
	_update_prompt(camera, player, driving)


func _update_garage(delta: float, player: CharacterBody3D, driving: bool) -> void:
	var at: Vector3 = shop.to_local(world.car.position if driving else player.position)
	var parked: Vector3 = shop.to_local(world.car.position)
	if not garage_open and garage_lift > 0.0:
		if (absf(at.x - 3.53) < 2.5 and absf(at.z + 4.04) < 1.0) or (absf(parked.x - 3.53) < 3.0 and absf(parked.z + 4.04) < 2.25):
			garage_open = true
	var lift := move_toward(garage_lift, 2.64 if garage_open else 0.0, delta * 1.55)
	if is_equal_approx(lift, garage_lift):
		return
	garage_lift = lift
	var height := 2.64 - lift
	for i in garage_door.get_child_count():
		var slat := garage_door.get_child(i) as MeshInstance3D
		var bottom := -0.2125 - i * 0.22 + lift
		var top := minf(bottom + 0.205, 0.0)
		slat.visible = bottom < top
		slat.position.y = (top + bottom) * 0.5
		slat.scale.y = maxf((top - bottom) / 0.205, 0.001)
	garage_collider.get_parent().position.y = 2.73 - height * 0.5
	var shape := garage_collider.shape as BoxShape3D
	shape.size.y = maxf(height, 0.01)
	garage_collider.set_deferred("disabled", height <= 0.01)


func _update_fuel(delta: float, camera: Camera3D, at: Vector3, driving: bool) -> void:
	notice_timer = maxf(0.0, notice_timer - delta)
	match nozzle_state:
		NozzleState.HELD:
			if driving or at.distance_to(PUMP) > 5.5:
				_return_nozzle()
			else:
				var grip := Transform3D(Basis.from_euler(Vector3(-0.18, 0.20, -0.28)), Vector3(0.26, -0.24, -0.47))
				nozzle.global_transform = camera.global_transform * grip
		NozzleState.CONNECTED:
			var fitting := Transform3D(Basis(Vector3.UP, PI / 2), FUEL_PORT + Vector3(0.17, 0.0, 0.0))
			nozzle.global_transform = customer.global_transform * fitting
			fuel = minf(fuel + delta * GALLONS_PER_SECOND, requested_gallons)
	if nozzle_state != NozzleState.DOCKED:
		_update_hose()


func _dock_nozzle() -> void:
	nozzle_state = NozzleState.DOCKED
	nozzle.global_transform = Transform3D(Basis(Vector3.RIGHT, -1.25), NOZZLE_DOCK)
	_update_hose()


func _return_nozzle() -> void:
	_dock_nozzle()
	if is_instance_valid(customer) and customer.at_pump and order_taken and fuel >= requested_gallons:
		_finish_customer()


func _update_hose() -> void:
	var end := nozzle.to_global(Vector3(0.0, -0.095, 0.088))
	var sag := 0.66 if nozzle_state == NozzleState.DOCKED else minf(0.68, HOSE_START.distance_to(end) * 0.32)
	var start := HOSE_START
	for i in hose_segments.size():
		var t := float(i + 1) / hose_segments.size()
		var next := HOSE_START.lerp(end, t)
		next.y = maxf(next.y - sin(t * PI) * sag, 0.06)
		var span := next - start
		var segment := hose_segments[i]
		segment.visible = span.length_squared() > 0.000001
		if segment.visible:
			var orientation := Basis(Quaternion(Vector3.UP, span.normalized())).scaled_local(Vector3(0.021, span.length(), 0.021))
			segment.global_transform = Transform3D(orientation, (start + next) * 0.5)
		start = next


func _update_prompt(camera: Camera3D, player: CharacterBody3D, driving: bool) -> void:
	var text := ""
	if not driving and not in_conversation():
		var target := _focus(camera, player)
		match target:
			"door": text = "E  Close door" if door_open else "E  Open door"
			"garage": text = "E  Close garage door" if garage_open else "E  Open garage door"
			"customer": text = "E  Talk to customer"
			"pump":
				if nozzle_state == NozzleState.HELD:
					text = "E  Return nozzle"
				elif nozzle_state == NozzleState.DOCKED and is_instance_valid(customer) and customer.at_pump:
					if customer_ready:
						text = "E  Pick up nozzle" if order_taken else "Ask the customer how much they want"
				elif nozzle_state == NozzleState.DOCKED and introduced:
					text = "Waiting for a car"
			"fuel_port":
				text = "E  Insert nozzle" if nozzle_state == NozzleState.HELD else "E  Remove nozzle"
		if nozzle_state == NozzleState.CONNECTED and player.position.distance_to(PUMP) < 5.0:
			var meter := "%.1f / %d gal" % [fuel, requested_gallons]
			if fuel >= requested_gallons:
				meter += "  Order complete"
			text = meter if text.is_empty() else text + "   /   " + meter
		elif notice_timer > 0 and player.position.distance_to(PUMP) < 5.0:
			text = "Order complete. Vehicle ready."
	hint.text = text
	hint.get_parent().visible = not text.is_empty()


func _update_traffic(delta: float, at: Vector3) -> void:
	traffic_timer -= delta
	if traffic_timer <= 0.0 and road_cars.size() < 5:
		var direction := 1.0 if world.rng.randf() < 0.5 else -1.0
		if absf(at.z - world._road_z(at.x)) < 95:
			_spawn_road_car(at.x - 103.0 * direction, direction, false)
		traffic_timer = world.rng.randf_range(10.0, 18.0)
	if introduced and not is_instance_valid(customer) and at.distance_to(PUMP) < 48:
		customer_timer -= delta
		if customer_timer <= 0.0:
			customer = _spawn_road_car(-108.0, 1.0, true)
			fuel = 0.0
			order_taken = false
			_choose_customer_order()

	for index in range(road_cars.size() - 1, -1, -1):
		var vehicle := road_cars[index]
		var x := vehicle.position.x
		if vehicle != customer and absf(x - at.x) > 144.0:
			vehicle.queue_free()
			road_cars.remove_at(index)
			continue
		if vehicle.at_pump:
			continue
		var next_x := x + vehicle.direction * vehicle.pace * delta
		if vehicle.stopping_for_fuel and not vehicle.departing:
			next_x = minf(next_x, BAY_X)
		var next := Vector3(next_x, vehicle.position.y, _lane_z(vehicle, next_x))
		var motion := next - vehicle.position
		if motion.length_squared() > 0.000001:
			vehicle.rotation.y = atan2(-motion.x, -motion.z)
			vehicle.move_and_collide(motion)
		if vehicle.stopping_for_fuel and not vehicle.departing and vehicle.position.x >= BAY_X - 0.02:
			vehicle.at_pump = true
			_customer_steps_out()
		if vehicle.departing and vehicle.position.x > 36.0 and vehicle == customer:
			customer = null


func _choose_customer_order() -> void:
	requested_gallons = world.rng.randi_range(4, 12)
	if customer_number % 5 == 0:
		unsettling_slot = world.rng.randi_range(0, 4)
	customer_line = ""
	if customer_number % 5 == unsettling_slot:
		customer_line = UNSETTLING_LINES[world.rng.randi_range(0, UNSETTLING_LINES.size() - 1)]
	customer_number += 1


func _customer_steps_out() -> void:
	customer_person = Node3D.new()
	add_child(customer_person)
	customer_person.global_position = _customer_seat()
	customer_person.scale = Vector3.ONE * 0.90
	customer_legs = _make_person_model(customer_person, preload("res://assets/customer_face.png"), "pickup")
	customer_path = PackedVector3Array([_customer_step(), customer.to_global(Vector3(1.91, -0.04, -1.25))])
	customer_waypoint = 0
	customer_stride = 0.0
	customer_ready = false
	customer_returning = false


func _customer_seat() -> Vector3:
	return customer.to_global(Vector3(0.40, -0.41, 0.06))


func _customer_step() -> Vector3:
	return customer.to_global(Vector3(1.35, -0.04, 0.06))


func _take_customer_order(player: CharacterBody3D) -> void:
	order_taken = true
	var facing := Vector3(player.global_position.x, customer_person.global_position.y, player.global_position.z)
	customer_person.look_at(facing, Vector3.UP, true)
	var lines: Array[String] = ["%d gallons, please." % requested_gallons]
	if not customer_line.is_empty():
		lines.append(customer_line)
	_start_dialogue("CUSTOMER", lines)


func _finish_customer() -> void:
	customer_ready = false
	customer_returning = true
	customer_path = PackedVector3Array([_customer_step(), _customer_seat()])
	customer_waypoint = 0
	notice_timer = 4.0


func _update_customer_person(delta: float) -> void:
	if not is_instance_valid(customer_person) or customer_waypoint >= customer_path.size():
		return

	var target := customer_path[customer_waypoint]
	var original := customer_person.global_position
	var next := original.move_toward(target, delta * 1.75)
	customer_person.global_position = next
	var motion := next - original
	motion.y = 0.0
	if motion.length_squared() > 0.00001:
		var target_yaw := atan2(motion.x, motion.z)
		customer_person.rotation.y = lerp_angle(customer_person.rotation.y, target_yaw, minf(delta * 12.0, 1.0))
	customer_stride += delta * 10.5
	for i in customer_legs.size():
		customer_legs[i].rotation.x = sin(customer_stride + i * PI) * 0.25
	if not next.is_equal_approx(target):
		return
	customer_waypoint += 1
	if customer_waypoint < customer_path.size():
		return

	if customer_returning:
		customer_person.queue_free()
		customer_person = null
		customer_legs.clear()
		customer.at_pump = false
		customer.departing = true
		customer_timer = world.rng.randf_range(12.0, 20.0)
	else:
		customer_ready = true
		for leg in customer_legs:
			leg.rotation.x = 0.0
		customer_person.look_at(Vector3(PUMP.x, target.y, PUMP.z), Vector3.UP, true)


func _lane_z(vehicle: RoadCar, x: float) -> float:
	var lane: float = world._road_z(x) + vehicle.direction * 1.26
	if vehicle.stopping_for_fuel:
		var pull_in := smoothstep(-5.0, BAY_X, x)
		var merge := 1.0 - smoothstep(BAY_X, 33.0, x)
		lane += 2.20 * pull_in * merge
	return lane


func _spawn_road_car(x: float, direction: float, for_fuel: bool) -> RoadCar:
	var vehicle := RoadCar.new()
	add_child(vehicle)
	vehicle.direction = direction
	vehicle.pace = 15.0 if for_fuel else world.rng.randf_range(13.0, 18.0)
	vehicle.stopping_for_fuel = for_fuel
	vehicle.position = Vector3(x, 0.04, _lane_z(vehicle, x))
	vehicle.rotation.y = -direction * PI / 2.0
	_add_traffic_visuals(vehicle, world.rng.randi_range(0, traffic_models.size() - 1))
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.78, 1.28, 4.12)
	collider.shape = shape
	vehicle.add_child(collider)
	collider.position.y = 0.78
	road_cars.append(vehicle)
	return vehicle


func _add_traffic_visuals(parent: Node3D, model_index: int) -> void:
	var model := MeshInstance3D.new()
	model.mesh = traffic_models[model_index]
	parent.add_child(model)
	var beam := MeshInstance3D.new()
	beam.mesh = traffic_beam
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(beam)


func _build_traffic_model(pickup: bool) -> ArrayMesh:
	var vehicle := Node3D.new()
	var paint := "pickup" if pickup else "sedan"
	world._shell(vehicle, paint, [
		[-2.05, 0.80, 0.36, 0.72], [-1.76, 0.88, 0.32, 0.83],
		[-0.85, 0.90, 0.31, 0.85], [1.74, 0.87, 0.32, 0.79],
		[2.13, 0.81, 0.36, 0.69]
	], 0.12)
	if pickup:
		world._shell(vehicle, "glass", [[-0.94, 0.74, 0.80, 0.91], [-0.48, 0.68, 0.82, 1.49], [0.61, 0.68, 0.82, 1.49]], 0.04)
		world._box(vehicle, Vector3(0, 1.50, 0.08), Vector3(1.43, 0.09, 1.17), paint)
		world._box(vehicle, Vector3(0, 0.83, 1.41), Vector3(1.42, 0.062, 1.41), "trim")
		for side in [-1, 1]:
			world._box(vehicle, Vector3(side * 0.78, 0.91, 1.38), Vector3(0.15, 0.26, 1.46), paint)
		world._box(vehicle, Vector3(0, 0.93, 2.07), Vector3(1.72, 0.30, 0.12), paint)
	else:
		world._shell(vehicle, "glass", [[-0.93, 0.76, 0.81, 0.88], [-0.36, 0.66, 0.81, 1.36], [0.72, 0.66, 0.81, 1.36], [1.35, 0.75, 0.76, 0.86]], 0.05)
		world._box(vehicle, Vector3(0, 1.36, 0.17), Vector3(1.36, 0.065, 1.13), paint)
	for side in [-1.0, 1.0]:
		for z in [-1.27, 1.35]:
			var tire: MeshInstance3D = world._cylinder(vehicle, Vector3(side * 0.84, 0.34, z), 0.34, 0.24, "tire")
			tire.rotation.z = PI / 2
			var hub: MeshInstance3D = world._cylinder(vehicle, Vector3(side * 0.969, 0.34, z), 0.19, 0.027, "steel")
			hub.rotation.z = PI / 2
		var lamp: MeshInstance3D = world._box(vehicle, Vector3(side * 0.57, 0.65, -2.067), Vector3(0.34, 0.10, 0.05), "light")
		lamp.material_override = lights
		world._box(vehicle, Vector3(side * 0.61, 0.67, 2.134), Vector3(0.24, 0.12, 0.035), "red")
	world._box(vehicle, Vector3(0, 0.45, -2.04), Vector3(1.59, 0.12, 0.15), "steel")
	var port: MeshInstance3D = world._cylinder(vehicle, FUEL_PORT, 0.085, 0.034, "steel")
	port.rotation.z = PI / 2.0
	var inlet: MeshInstance3D = world._cylinder(vehicle, FUEL_PORT + Vector3.RIGHT * 0.018, 0.049, 0.018, "tire")
	inlet.rotation.z = PI / 2.0
	# Each material becomes one surface, shared by all cars of this model.
	var surfaces: Dictionary[Material, SurfaceTool] = {}
	for part: MeshInstance3D in vehicle.get_children():
		var material := part.material_override
		if not surfaces.has(material):
			surfaces[material] = SurfaceTool.new()
		var surface := surfaces[material]
		surface.append_from(part.mesh, 0, part.transform)
	var result := ArrayMesh.new()
	for material in surfaces:
		var surface := surfaces[material]
		surface.set_material(_traffic_paint(material))
		surface.commit(result)
	vehicle.free()
	return result


func _traffic_paint(source: StandardMaterial3D) -> ShaderMaterial:
	if traffic_paints.has(source):
		return traffic_paints[source]
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/traffic_body.gdshader")
	material.set_shader_parameter("paint", source.albedo_color)
	material.set_shader_parameter("lamp", source.emission_enabled)
	traffic_paints[source] = material
	return material


func _build_traffic_beam() -> ArrayMesh:
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/traffic_headlight.gdshader")
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	var corners := PackedVector3Array([
		Vector3(-3.2, 0.012, -2.20), Vector3(3.2, 0.012, -2.20),
		Vector3(-3.2, 0.012, -25.0), Vector3(3.2, 0.012, -25.0)
	])
	var uv := PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE])
	for index in [0, 2, 1, 2, 3, 1]:
		surface.set_uv(uv[index])
		surface.set_normal(Vector3.UP)
		surface.add_vertex(corners[index])
	return surface.commit()
