extends Node3D

class RoadCar extends CharacterBody3D:
	var direction := 1.0
	var pace := 12.0
	var stopping_for_fuel := false
	var at_pump := false
	var departing := false

const BAY_X := 11.4
const PUMP := Vector3(11.5, 0.0, 27.0)
const FUEL_SECONDS := 5.0
const INTRO := "Evening. I'm the manager.\n\nWhen a car pulls up to the pump, press E at the pump and stay there until the tank is full. That's your shift."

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
var manager_parts: Array[MeshInstance3D] = []
var dialogue: PanelContainer
var dialogue_text: Label
var hint: Label
var letters := 0.0
var lights: StandardMaterial3D
var road_cars: Array[RoadCar] = []
var customer: RoadCar
var traffic_timer := 4.0
var customer_timer := 3.0
var notice_timer := 0.0
var fuel := 0.0
var fueling := false


func setup(game: Node3D, building: Node3D, ui_root: Control) -> void:
	world = game
	shop = building
	lights = StandardMaterial3D.new()
	lights.albedo_color = Color("#fff0d0")
	lights.emission = Color("#ffdfb0")
	lights.emission_enabled = true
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
	world._box(pump, Vector3(0.44, 0.48, 0), Vector3(0.046, 0.84, 0.058), "tire")
	world._box(pump, Vector3(0.52, 0.14, 0), Vector3(0.18, 0.047, 0.058), "tire")
	world._box(pump, Vector3(0.60, 0.52, 0), Vector3(0.046, 0.78, 0.058), "tire")
	world._box(pump, Vector3(0.52, 0.93, 0), Vector3(0.21, 0.12, 0.09), "steel")
	_make_canopy(pump)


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
	dialogue.offset_top = -174
	dialogue.offset_bottom = -28
	dialogue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialogue.add_theme_stylebox_override("panel", style)
	dialogue.hide()
	var conversation := VBoxContainer.new()
	dialogue.add_child(conversation)
	conversation.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var conversation_header := HBoxContainer.new()
	conversation.add_child(conversation_header)
	var speaker := Label.new()
	speaker.text = "MANAGER"
	speaker.modulate = Color("#e9c783")
	speaker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	conversation_header.add_child(speaker)
	var dismiss := Label.new()
	dismiss.text = "Look away to end"
	dismiss.modulate = Color("#a7adc0")
	dismiss.add_theme_font_size_override("font_size", 14)
	conversation_header.add_child(dismiss)
	dialogue_text = Label.new()
	dialogue_text.text = INTRO
	dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	return is_instance_valid(manager)


func interact(camera: Camera3D, player: CharacterBody3D) -> bool:
	if in_conversation():
		letters = INTRO.length()
		dialogue_text.visible_characters = INTRO.length()
		return true
	var target := _focus(camera, player)
	match target:
		"door":
			door_open = not door_open
			if not introduced:
				_introduce(camera)
		"garage":
			garage_open = not garage_open
		"pump":
			if is_instance_valid(customer) and customer.at_pump:
				fueling = true
		_:
			return false
	return true


func _focus(camera: Camera3D, player: CharacterBody3D) -> String:
	if _looking_at(camera, shop.to_global(Vector3(-0.61, 1.42, -4.03)), 2.8):
		return "door"
	var inside := shop.to_local(player.global_position)
	if inside.z > -3.82 and inside.z < 3.87 and absf(inside.x) < 6.36:
		if _looking_at(camera, garage_switch.global_position, 2.4):
			return "garage"
	if _looking_at(camera, PUMP + Vector3.UP * 1.22, 2.7):
		return "pump"
	return ""


func _looking_at(camera: Camera3D, target: Vector3, reach: float) -> bool:
	var distance := target - camera.global_position
	return distance.length_squared() < reach * reach and -camera.global_basis.z.dot(distance.normalized()) > 0.82


func _introduce(camera: Camera3D) -> void:
	introduced = true
	manager = Node3D.new()
	add_child(manager)
	var toward_view := -camera.global_basis.z
	var manager_eyes := camera.global_position + toward_view * 0.49
	manager.global_position = manager_eyes - Vector3.UP * 1.64
	var camera_at_floor_height := Vector3(camera.global_position.x, manager.global_position.y, camera.global_position.z)
	manager.look_at(camera_at_floor_height, Vector3.UP, true)
	_make_manager_model()
	for part: MeshInstance3D in manager.find_children("*", "MeshInstance3D", true, false):
		manager_parts.append(part)

	var face_light := OmniLight3D.new()
	manager.add_child(face_light)
	face_light.position = Vector3(-0.13, 1.77, 0.41)
	face_light.light_color = Color("#e8dcc6")
	face_light.light_energy = 0.36
	face_light.omni_range = 1.45
	letters = 0.0
	dialogue_text.visible_characters = 0
	dialogue.show()


func _make_manager_model() -> void:
	var oval := SphereMesh.new()
	oval.radius = 1.0
	oval.height = 2.0
	oval.radial_segments = 24
	oval.rings = 12
	_manager_oval(manager, oval, Vector3(0, 1.03, 0), Vector3(0.29, 0.33, 0.15), "uniform")
	_manager_oval(manager, oval, Vector3(0, 1.34, 0), Vector3(0.071, 0.13, 0.076), "skin")
	world._box(manager, Vector3(-0.12, 1.12, 0.142), Vector3(0.10, 0.035, 0.018), "white")

	var head := Node3D.new()
	manager.add_child(head)
	head.position.y = 1.64
	_manager_oval(head, oval, Vector3(0, 0.035, -0.033), Vector3(0.163, 0.224, 0.142), "skin")
	_manager_oval(head, oval, Vector3(-0.009, -0.143, 0.013), Vector3(0.126, 0.105, 0.105), "skin")
	_manager_oval(head, oval, Vector3(0.003, 0.173, -0.056), Vector3(0.166, 0.094, 0.137), "hair")

	for side in [-1.0, 1.0]:
		_manager_oval(manager, oval, Vector3(side * 0.13, 0.36, 0), Vector3(0.106, 0.40, 0.105), "trim")
		var arm := _manager_oval(manager, oval, Vector3(side * 0.31, 0.98, 0), Vector3(0.086, 0.27, 0.094), "uniform")
		arm.rotation.z = side * 0.12
		_manager_oval(manager, oval, Vector3(side * 0.35, 0.72, 0.02), Vector3(0.055, 0.097, 0.044), "skin")

		_manager_oval(head, oval, Vector3(side * 0.157, -0.035, -0.028), Vector3(0.032, 0.059, 0.044), "skin")
		_manager_oval(head, oval, Vector3(side * 0.096, -0.076, 0.074), Vector3(0.064, 0.055, 0.052), "skin")
		var eye := Vector3(side * 0.072, side * 0.009, 0.106)
		_manager_oval(head, oval, eye, Vector3(0.057, 0.039, 0.033), "skin_shadow")
		_manager_oval(head, oval, eye + Vector3(0, 0, 0.024), Vector3(0.043, 0.021 + side * 0.003, 0.022), "sclera")
		_manager_oval(head, oval, eye + Vector3(-side * 0.008, 0, 0.043), Vector3(0.014, 0.016, 0.005), "iris")
		_manager_oval(head, oval, eye + Vector3(-side * 0.008, 0, 0.047), Vector3(0.006, 0.009, 0.003), "tire")
		_manager_oval(head, oval, eye + Vector3(-side * 0.008 - 0.003, 0.005, 0.050), Vector3(0.0028, 0.0028, 0.0025), "sclera")
		var brow := _manager_oval(head, oval, eye + Vector3(0, 0.045, 0.008), Vector3(0.050, 0.009, 0.012), "hair")
		brow.rotation.z = side * 0.19

	_manager_oval(head, oval, Vector3(0.001, -0.032, 0.113), Vector3(0.027, 0.064, 0.042), "skin")
	_manager_oval(head, oval, Vector3(0.004, -0.063, 0.153), Vector3(0.035, 0.026, 0.039), "skin")
	var mouth := _manager_oval(head, oval, Vector3(0.011, -0.129, 0.118), Vector3(0.077, 0.022, 0.023), "lip")
	mouth.rotation.z = 0.09
	var smile := _manager_oval(head, oval, Vector3(0.014, -0.128, 0.139), Vector3(0.063, 0.010, 0.006), "skin_shadow")
	smile.rotation.z = 0.09
	for tooth in range(6):
		var x := (tooth - 2.5) * 0.014
		world._box(head, Vector3(0.015 + x, -0.126 + x * 0.09, 0.145), Vector3(0.012, 0.008, 0.006), "sclera")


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
	_update_fuel(delta, player.position, driving)
	if in_conversation():
		if not _manager_in_view(camera):
			manager.queue_free()
			manager = null
			manager_parts.clear()
			dialogue.hide()
		else:
			letters += delta * 74.0
			dialogue_text.visible_characters = floori(letters)
	_update_prompt(camera, player, driving)


func _manager_in_view(camera: Camera3D) -> bool:
	var frustum := camera.get_frustum()
	for piece in manager_parts:
		var bounds := piece.get_aabb()
		var pose := piece.global_transform
		var center := pose * bounds.get_center()
		var half := bounds.size * 0.5
		var outside := false
		for plane in frustum:
			# Check each mesh's transformed bounds against the viewing volume.
			var extent := absf(plane.normal.dot(pose.basis.x)) * half.x
			extent += absf(plane.normal.dot(pose.basis.y)) * half.y
			extent += absf(plane.normal.dot(pose.basis.z)) * half.z
			if plane.distance_to(center) > extent:
				outside = true
				break
		if not outside:
			return true
	return false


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


func _update_fuel(delta: float, at: Vector3, driving: bool) -> void:
	notice_timer = maxf(0.0, notice_timer - delta)
	if not fueling:
		return
	if driving or at.distance_to(PUMP) > 2.8:
		fueling = false
		return
	fuel = minf(fuel + delta, FUEL_SECONDS)
	if fuel >= FUEL_SECONDS:
		fueling = false
		customer.at_pump = false
		customer.departing = true
		notice_timer = 4.0
		customer_timer = world.rng.randf_range(12.0, 20.0)


func _update_prompt(camera: Camera3D, player: CharacterBody3D, driving: bool) -> void:
	var text := ""
	if not driving and not in_conversation():
		if fueling:
			text = "Filling tank… %d%%" % floori(fuel / FUEL_SECONDS * 100.0)
		elif notice_timer > 0 and player.position.distance_to(PUMP) < 5.0:
			text = "Tank full. Vehicle ready."
		else:
			match _focus(camera, player):
				"door": text = "E  Close door" if door_open else "E  Open door"
				"garage": text = "E  Close garage door" if garage_open else "E  Open garage door"
				"pump":
					if is_instance_valid(customer) and customer.at_pump:
						text = "E  Resume fueling" if fuel > 0.0 else "E  Fill tank"
					elif introduced:
						text = "Waiting for a car"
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
		if vehicle.departing and vehicle.position.x > 36.0 and vehicle == customer:
			customer = null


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
	var pickup: bool = world.rng.randf() < 0.5
	_make_road_car_model(vehicle, pickup)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.78, 1.28, 4.12)
	collider.shape = shape
	vehicle.add_child(collider)
	collider.position.y = 0.78
	road_cars.append(vehicle)
	return vehicle


func _make_road_car_model(vehicle: RoadCar, pickup: bool) -> void:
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
	var beam := SpotLight3D.new()
	vehicle.add_child(beam)
	beam.position = Vector3(0, 0.65, -2.20)
	beam.rotation_degrees.x = -7
	beam.light_color = Color("#ffe7c4")
	beam.light_energy = 1.4
	beam.spot_range = 25.0
	beam.spot_angle = 26.0
