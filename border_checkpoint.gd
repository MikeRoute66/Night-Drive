extends Node3D

class RoadCar extends CharacterBody3D:
	var direction := 1.0
	var pace := 12.0
	var checkpoint_visit := false
	var at_checkpoint := false
	var departing := false
	var turned_back := false
	var pickup := false
	var trunk_lid: Node3D
	var cargo: Node3D
	var plate: String
	var coat: String
	var hostile := false
	var wait_time := 0.0
	var turning := false
	var impounded := false
	var blocked_at := INF

class Pursuer:
	var vehicle: RoadCar
	var body: CharacterBody3D
	var legs: Array[MeshInstance3D]
	var stride := 0.0
	var elapsed := 0.0

const QUEUE_SPACING := 6.8
const QUEUE_PATIENCE := 5.0
const ARRIVAL_X := -108.0

const BAY_X := 11.4
const GATE_X := 16.8
const DISTRICT := "D12"
const LEGAL_CARGO := ["FLOUR", "BLANKETS", "HAND TOOLS"]
const CONTRABAND := ["UNREGISTERED RADIO", "UNMARKED MEDICINE", "RESTRICTED FILM"]
const CHECKPOINT := Vector3(11.5, 0.0, 27.0)
const MANAGER_EYE_HEIGHT := 1.64
const MANAGER_MODEL_HEIGHT := MANAGER_EYE_HEIGHT + 0.22
const INTRO: Array[String] = [
	"Eyes front, comrade. District Border Office 12. You are on inspection duty.",
	"Read the number on the bumper. It must match a current D12 permit. Check the cargo in the back against the manifest.",
	"Only food, clothing, or hand tools may cross. Turn back anyone whose papers or cargo fail inspection.",
	"Admit a traveler only after both checks. The barrier lifts once the driver is back in the car.",
	"Ten travelers each night. The district pays for correct rulings. Sleep in the quarters once your shift is clear.",
	"F for your flashlight. 1 draws or holsters your pistol. If a traveler attacks, shoot, then drive their vehicle off the road and park it. Impounds pay a bonus at the end of the shift."
]

const UNSETTLING_LINES := [
	"The District says this road has one depot. I stopped here twice without turning around.",
	"If someone in my back seat waves, please don't wave back.",
	"My headlights keep lighting up a road that isn't there.",
	"The district broadcast announced my inspection before I arrived.",
	"If I come back in a minute, ask me whether this is the first time."
]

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
var dialogue_action: Label
var dialogue_speaker: Label
var dialogue_lines: Array[String] = []
var dialogue_page := 0
var checking_inspection := false
var inspection_choices: HBoxContainer
var checkpoint_gate: Node3D
var papers_seen := false
var manifest_seen := false
var reading_manifest := false
var vehicle_plate := ""
var permit_plate := ""
var permit_district := ""
var permit_state := ""
var declared_cargo := ""
var actual_cargo := ""
var restore_pointer_capture := false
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
var notice := ""
var customer_person: CharacterBody3D
var customer_legs: Array[MeshInstance3D] = []
var customer_path: PackedVector3Array
var customer_waypoint := 0
var customer_stride := 0.0
var customer_ready := false
var customer_returning := false
var customer_number := 0
var unsettling_slot := 0
var customer_line := ""
var traveler_greeted := false

const SHIFT_SIZE := 10
const RULING_PAY := 20
const IMPOUND_PAY := 100
const BED := Vector3(-4.8, 0.65, 2.9)

enum Threat { NONE, DELAY, LOST }
var sleeping := false
var sleep_timer := 0.0
var sleep_cover: ColorRect
var night_visitor := ""
var traveler_coat := "pickup"
var night := 1
var arrivals := 0
var shift_pay := 0
var impounds := 0
var balance := 0
var ledger: Label
var waiting_cars: Array[RoadCar] = []
var pursuers: Array[Pursuer] = []
var impound_cars: Array[RoadCar] = []
var encounter_rng := RandomNumberGenerator.new()
var threat_state := Threat.NONE
var malicious := false
var malicious_slot := 0
var threat_timer := 0.0
var animal_timer := 5.0
var animal_player: AudioStreamPlayer3D
var scare_player: AudioStreamPlayer


func setup(game: Node3D, building: Node3D, ui_root: Control) -> void:
	encounter_rng.randomize()
	world = game
	shop = building
	lights = StandardMaterial3D.new()
	lights.albedo_color = Color("#fff0d0")
	lights.emission = Color("#ffdfb0")
	lights.emission_enabled = true
	traffic_models = [_build_traffic_model(false), _build_traffic_model(true)]
	traffic_beam = _build_traffic_beam()
	_make_doors()
	_make_checkpoint()
	_make_interface(ui_root)
	_make_ledger()
	_make_sound_players()


func _make_sound_players() -> void:
	scare_player = AudioStreamPlayer.new()
	add_child(scare_player)
	animal_player = AudioStreamPlayer3D.new()
	animal_player.max_distance = 90.0
	animal_player.unit_size = 20.0
	animal_player.volume_db = -7.0
	add_child(animal_player)


func _play_scare(sound: AudioStream, level: float) -> void:
	scare_player.stream = sound
	scare_player.volume_db = level
	scare_player.play()


func _tick_wildlife(delta: float, at: Vector3) -> void:
	animal_timer -= delta
	if animal_timer > 0.0 or animal_player.playing:
		return
	var calls: Array[AudioStream] = [
		preload("res://assets/sounds/owl.wav"),
		preload("res://assets/sounds/coyote.wav"),
		preload("res://assets/sounds/fox.wav")
	]
	var angle: float = world.rng.randf_range(0.0, TAU)
	var radius: float = world.rng.randf_range(21.0, 39.0)
	animal_player.global_position = at + Vector3(cos(angle) * radius, 2.5, sin(angle) * radius)
	animal_player.stream = calls[world.rng.randi_range(0, calls.size() - 1)]
	animal_player.play()
	animal_timer = world.rng.randf_range(11.0, 24.0)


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


func _make_checkpoint() -> void:
	var shelter := Node3D.new()
	add_child(shelter)
	shelter.position = CHECKPOINT + Vector3(0, 0, -1.75)
	world._box(shelter, Vector3(0, 3.66, 0), Vector3(7.3, 0.30, 5.8), "roof", true)
	world._box(shelter, Vector3(0, 3.49, 0), Vector3(7.10, 0.06, 5.6), "concrete")
	for side in [-1.0, 1.0]:
		world._box(shelter, Vector3(side * 3.46, 1.73, 2.62), Vector3(0.25, 3.46, 0.25), "steel", true)
		var housing: MeshInstance3D = world._box(shelter, Vector3(side * 1.75, 3.42, -0.40), Vector3(0.60, 0.08, 0.41), "light")
		housing.material_override = lights
		var lamp := OmniLight3D.new()
		shelter.add_child(lamp)
		lamp.position = Vector3(side * 1.75, 3.35, -0.40)
		lamp.light_color = Color("#ffe7c4")
		lamp.light_energy = 1.0
		lamp.omni_range = 7.0
	world._box(shelter, Vector3(0, 3.62, -2.93), Vector3(7.3, 0.38, 0.09), "trim")
	world._sign(shelter, "DISTRICT 12 / INSPECTION", Vector3(0, 3.62, -2.99), PI, 0.006, 27)
	var booth := Vector3(12.2, 0, 28.85)
	world._box(self, booth + Vector3.UP * 1.11, Vector3(2.15, 2.22, 1.55), "siding", true)
	world._box(self, booth + Vector3(0, 1.60, -0.79), Vector3(1.62, 0.53, 0.06), "glass")
	world._box(self, booth + Vector3(0, 1.29, -0.83), Vector3(1.78, 0.10, 0.24), "trim")
	world._box(self, booth + Vector3.UP * 2.25, Vector3(2.31, 0.15, 1.72), "roof")

	var post := Vector3(GATE_X, 0, 26.35)
	world._box(self, post + Vector3.UP * 0.51, Vector3(0.28, 1.02, 0.32), "steel", true)
	world._box(self, post + Vector3.UP * 0.11, Vector3(0.57, 0.22, 0.55), "concrete")
	checkpoint_gate = Node3D.new()
	add_child(checkpoint_gate)
	checkpoint_gate.position = post + Vector3.UP * 1.02
	world._box(checkpoint_gate, Vector3(0, 0, -2.13), Vector3(0.14, 0.17, 4.27), "white", true)
	for i in range(6):
		world._box(checkpoint_gate, Vector3(-0.005, 0, -0.36 - i * 0.68), Vector3(0.15, 0.174, 0.31), "red")
	var sign_post := Vector3(18.0, 0, 27.0)
	world._box(self, sign_post + Vector3.UP * 1.2, Vector3(0.12, 2.4, 0.12), "steel", true)
	world._box(self, sign_post + Vector3.UP * 2.10, Vector3(0.11, 0.65, 1.9), "trim")
	world._sign(self, "D12  BORDER", sign_post + Vector3(-0.07, 2.1, 0), -PI / 2.0, 0.006, 24)


func _make_interface(ui_root: Control) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	ui_root.add_child.call_deferred(layer)
	var canvas := Control.new()
	layer.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sleep_cover = ColorRect.new()
	sleep_cover.color = Color.BLACK
	sleep_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(sleep_cover)
	sleep_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sleep_cover.hide()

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
	inspection_choices = HBoxContainer.new()
	inspection_choices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inspection_choices.add_theme_constant_override("separation", 18)
	conversation.add_child(inspection_choices)
	_add_form_choice(inspection_choices, "PAPERS", _inspect_papers)
	_add_form_choice(inspection_choices, "MANIFEST", _inspect_manifest)
	_add_form_choice(inspection_choices, "STEP OUT", _close_inspection)
	_add_form_choice(inspection_choices, "ADMIT", _judge_entry.bind(true))
	_add_form_choice(inspection_choices, "TURN BACK", _judge_entry.bind(false))
	inspection_choices.hide()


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


func _make_ledger() -> void:
	ledger = Label.new()
	dialogue_text.get_parent().add_child(ledger)
	dialogue_text.get_parent().move_child(ledger, dialogue_text.get_index())
	ledger.add_theme_font_override("font", preload("res://assets/PressStart2P-Regular.ttf"))
	ledger.add_theme_font_size_override("font_size", 10)
	dialogue.visibility_changed.connect(_refresh_ledger)
	_refresh_ledger()


func _refresh_ledger() -> void:
	ledger.text = "NIGHT %d   TRAVELERS %d/%d   PAY %d" % [night, arrivals, SHIFT_SIZE, shift_pay]
	ledger.visible = introduced and not is_game_lost()


func _shift_ready() -> bool:
	return arrivals == SHIFT_SIZE and customer == null and waiting_cars.is_empty() and pursuers.is_empty() and impound_cars.is_empty()


func _sleep() -> void:
	if not _shift_ready():
		_start_dialogue("QUARTERS", ["Your shift is still open. Process all ten travelers and clear the road."])
		return
	var bonus := impounds * IMPOUND_PAY
	balance += shift_pay + bonus
	_start_dialogue("NIGHT %d PAY STATEMENT" % night, [
		"Correct rulings: %d credits. Impound bonus: %d credits. Balance: %d credits." % [shift_pay, bonus, balance],
		"Click to sleep and begin the next night."
	])
	sleeping = true


func _add_form_choice(row: HBoxContainer, label: String, action: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 8)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color("#313131")
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.pressed.connect(action)
	row.add_child(button)


func in_conversation() -> bool:
	return sleep_timer > 0.0 or (is_instance_valid(dialogue) and dialogue.visible)


func accepts_dialogue_click() -> bool:
	return dialogue.visible and not checking_inspection and not is_game_lost()


func advance_conversation() -> void:
	var length := dialogue_text.text.length()
	if dialogue_text.visible_characters < length:
		letters = length
		dialogue_text.visible_characters = length
	elif dialogue_page + 1 < dialogue_lines.size():
		_show_dialogue_page(dialogue_page + 1)
	else:
		dialogue.hide()
		if sleeping:
			sleeping = false
			sleep_timer = 1.6
			world.pistol.hide()
			world.flashlight.hide()
			sleep_cover.show()


func _start_dialogue(speaker: String, lines: Array[String]) -> void:
	inspection_choices.hide()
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
		"bed":
			_sleep()
		"customer":
			if traveler_greeted:
				_open_inspection()
			else:
				_greet_traveler(player)
		_:
			return false
	return true


func _focus(camera: Camera3D, player: CharacterBody3D) -> String:
	if _looking_at_door(camera):
		return "door"
	var inside := shop.to_local(player.global_position)
	if inside.x < 0.9 and inside.z > -3.8 and _looking_at(camera, shop.to_global(BED), 2.5):
		return "bed"
	if inside.z > -3.82 and inside.z < 3.87 and absf(inside.x) < 6.36:
		if _looking_at(camera, garage_switch.global_position, 2.4):
			return "garage"
	if customer_ready and _looking_at(camera, customer_person.global_position + Vector3.UP * 1.48, 2.6):
		return "customer"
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
	manager.global_position = player.global_position + ahead.normalized() * 0.29
	var camera_at_floor_height := Vector3(camera.global_position.x, manager.global_position.y, camera.global_position.z)
	manager.look_at(camera_at_floor_height, Vector3.UP, true)
	manager.scale = Vector3.ONE * (world.PLAYER_HEIGHT / MANAGER_MODEL_HEIGHT)
	_make_person_model(manager, preload("res://assets/manager_face.png"), "uniform")
	for part: MeshInstance3D in manager.find_children("*", "MeshInstance3D", true, false):
		manager_parts.append(part)
	var eye_y := manager.global_position.y + MANAGER_EYE_HEIGHT * manager.scale.y
	world.pitch = atan2(eye_y - camera.global_position.y, 0.29)
	world._update_camera(0.0)

	var face_light := OmniLight3D.new()
	manager.add_child(face_light)
	face_light.position = Vector3(-0.13, 1.77, 0.41)
	face_light.light_color = Color("#e8dcc6")
	face_light.light_energy = 0.36
	face_light.omni_range = 1.45
	_start_dialogue("DEPOT SUPERVISOR", INTRO)
	_play_scare(preload("res://assets/sounds/manager_appear.wav"), -13.0)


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


func _wake() -> void:
	sleep_cover.hide()
	if not night_visitor.is_empty():
		var intruder := Node3D.new()
		add_child(intruder)
		var ahead: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, world.yaw)
		intruder.global_position = world.player.global_position + ahead * 0.31 + Vector3.UP * 0.15
		intruder.look_at(intruder.global_position - ahead, Vector3.UP, true)
		intruder.scale = Vector3.ONE * 0.90
		_make_person_model(intruder, preload("res://assets/customer_face.png"), night_visitor)
		var face_light := OmniLight3D.new()
		intruder.add_child(face_light)
		face_light.position = Vector3(-0.14, 1.73, 0.40)
		face_light.light_energy = 1.15
		face_light.omni_range = 1.4
		_end_shift(-ahead)
		return
	night += 1
	arrivals = 0
	shift_pay = 0
	impounds = 0
	customer_timer = 3.0


func tick(delta: float, camera: Camera3D, player: CharacterBody3D, driving: bool) -> void:
	if sleep_timer > 0.0:
		sleep_timer = maxf(0.0, sleep_timer - delta)
		if sleep_timer == 0.0:
			_wake()
		return
	notice_timer = maxf(0.0, notice_timer - delta)
	person_door.rotation.y = move_toward(person_door.rotation.y, -PI * 0.55 if door_open else 0.0, delta * 4.0)
	_update_garage(delta, player, driving)
	var at: Vector3 = world._active_vehicle().position if driving else player.position
	_update_traffic(delta, at)
	_update_customer_person(delta)
	var gate_open := is_instance_valid(customer) and customer.departing and not customer.turned_back and customer.position.x < GATE_X + 6.0
	checkpoint_gate.rotation.x = move_toward(checkpoint_gate.rotation.x, PI * 0.48 if gate_open else 0.0, delta * 3.0)
	if accepts_dialogue_click():
		letters = minf(letters + delta * 74.0, dialogue_text.text.length())
		dialogue_text.visible_characters = floori(letters)
	if not in_conversation() and is_instance_valid(manager) and not _manager_in_view(camera):
		manager.queue_free()
		manager = null
		manager_parts.clear()
		_play_scare(preload("res://assets/sounds/manager_vanish.wav"), -13.0)
	_update_threat(delta, at, player, driving)
	_tick_wildlife(delta, at)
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


func _update_prompt(camera: Camera3D, player: CharacterBody3D, driving: bool) -> void:
	var text := ""
	if not driving and not in_conversation():
		match _focus(camera, player):
			"door": text = "E  Close door" if door_open else "E  Open door"
			"garage": text = "E  Close garage door" if garage_open else "E  Open garage door"
			"bed": text = "E  Sleep" if _shift_ready() else "E  Check shift"
			"customer":
				text = "E  Inspect traveler" if traveler_greeted else "E  Speak with traveler"
		if text.is_empty() and notice_timer > 0 and player.position.distance_to(CHECKPOINT) < 22.0:
			text = notice
	hint.text = text
	hint.get_parent().visible = not text.is_empty()


func _random_plate() -> String:
	return "D12-%03d" % world.rng.randi_range(100, 990)


func _make_inspection_record() -> void:
	vehicle_plate = customer.plate
	permit_plate = vehicle_plate
	permit_district = DISTRICT
	permit_state = "CURRENT"
	declared_cargo = LEGAL_CARGO[world.rng.randi_range(0, LEGAL_CARGO.size() - 1)]
	actual_cargo = declared_cargo
	match world.rng.randi_range(0, 10):
		0: permit_state = "EXPIRED"
		1: permit_district = "D09"
		2: permit_plate = "D12-%03d" % (int(vehicle_plate.substr(4)) + 1)
		3: actual_cargo = CONTRABAND[world.rng.randi_range(0, CONTRABAND.size() - 1)]
		4:
			var different := (LEGAL_CARGO.find(declared_cargo) + 1) % LEGAL_CARGO.size()
			actual_cargo = LEGAL_CARGO[different]
		5: permit_state = "MISSING"


func _open_inspection() -> void:
	checking_inspection = true
	restore_pointer_capture = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	dialogue_speaker.text = "DISTRICT BORDER OFFICE 12"
	dialogue_action.text = ""
	inspection_choices.show()
	dialogue.show()
	_inspect_papers()


func _inspect_papers() -> void:
	papers_seen = true
	reading_manifest = false
	_show_inspection()


func _inspect_manifest() -> void:
	manifest_seen = true
	reading_manifest = true
	_show_inspection()


func _show_inspection(note := "") -> void:
	if reading_manifest:
		dialogue_text.text = "DECLARED CARGO: %s\nSTEP OUT TO CHECK THE BACK OF THE CAR." % declared_cargo
	else:
		dialogue_text.text = "PERMIT PLATE: %s\nISSUING DISTRICT: %s    STATUS: %s" % [permit_plate, permit_district, permit_state]
		dialogue_text.text += "\nSTEP OUT TO READ THE PLATE ON THE CAR."
	if not note.is_empty():
		dialogue_text.text += "\n" + note
	dialogue_text.visible_characters = -1


func _close_inspection() -> void:
	checking_inspection = false
	inspection_choices.hide()
	dialogue.hide()
	if restore_pointer_capture:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _can_enter() -> bool:
	return _documents_valid() and declared_cargo == actual_cargo and actual_cargo in LEGAL_CARGO


func _documents_valid() -> bool:
	return permit_state == "CURRENT" and permit_district == DISTRICT and permit_plate == vehicle_plate


func _judge_entry(admit: bool) -> void:
	if not papers_seen or not manifest_seen:
		_show_inspection("READ THE PAPERS AND THE MANIFEST BEFORE RULING.")
		return
	if admit and not malicious and not _documents_valid() and encounter_rng.randi_range(1, 20) == 1 and night_visitor.is_empty():
		night_visitor = traveler_coat
	var correct := admit == _can_enter()
	if correct:
		shift_pay += RULING_PAY
	_close_inspection()
	customer.turned_back = not admit
	var ruling := "ENTRY CLEARED." if admit else "ENTRY DENIED."
	_set_notice("%s  +%d CREDITS" % [ruling, RULING_PAY] if correct else ruling + "  NO PAY.")
	if malicious and not admit:
		customer_ready = false
		threat_state = Threat.DELAY
		threat_timer = encounter_rng.randf_range(3.0, 5.0)
		return
	_finish_customer()


func _set_notice(message: String) -> void:
	notice = message
	notice_timer = 4.0


func _update_traffic(delta: float, at: Vector3) -> void:
	traffic_timer -= delta
	if traffic_timer <= 0.0 and road_cars.size() < 5:
		var direction := signf(at.x)
		if absf(at.x) > 150 and absf(at.z - world._road_z(at.x)) < 95:
			_spawn_road_car(at.x - 103.0 * direction, direction, false)
		traffic_timer = world.rng.randf_range(10.0, 18.0)
	if arrivals < SHIFT_SIZE:
		customer_timer -= delta
		if customer_timer <= 0.0:
			_enqueue_traveler()

	var queue_stop := BAY_X - (QUEUE_SPACING if customer != null else 0.0)
	for vehicle in waiting_cars:
		if not vehicle.at_checkpoint and vehicle != world.seized_vehicle:
			var target_x := maxf(vehicle.position.x, queue_stop)
			_move_traffic(vehicle, minf(target_x, vehicle.position.x + vehicle.pace * delta), delta)
			if vehicle.position.x >= target_x - 0.04:
				if customer == null and vehicle == waiting_cars.front():
					_start_inspection(vehicle)
					break
				_wait_for_inspection(vehicle, delta)
		queue_stop = minf(queue_stop, minf(vehicle.position.x, vehicle.blocked_at)) - QUEUE_SPACING

	if customer != null and customer.at_checkpoint and not traveler_greeted:
		_wait_for_inspection(customer, delta)

	for index in range(road_cars.size() - 1, -1, -1):
		var vehicle := road_cars[index]
		var x := vehicle.position.x
		if vehicle in waiting_cars or vehicle == world.seized_vehicle or (vehicle.at_checkpoint and not vehicle.impounded):
			continue
		if vehicle != customer and absf(x - at.x) > 144.0:
			vehicle.queue_free()
			road_cars.remove_at(index)
			continue
		if vehicle.impounded:
			continue
		if vehicle.turning:
			var lane := _lane_z(vehicle, x)
			var target_z := move_toward(vehicle.position.z, lane, 3.6 * delta)
			vehicle.move_and_collide(Vector3(0, 0, target_z - vehicle.position.z))
			vehicle.turning = absf(vehicle.position.z - lane) > 0.05
			continue
		var movement := -vehicle.direction if vehicle.turned_back else vehicle.direction
		_move_traffic(vehicle, x + movement * vehicle.pace * delta, delta)
		if vehicle == customer and vehicle.departing:
			if vehicle.hostile and not vehicle.turned_back and vehicle.position.x > GATE_X + 4.0:
				_launch_pursuer(vehicle)
			elif (vehicle.turned_back and vehicle.position.x < -40.0) or (not vehicle.turned_back and vehicle.position.x > 36.0):
				customer = null
				_announce_shift_end()


func _move_traffic(vehicle: RoadCar, next_x: float, delta: float) -> void:
	var motion := Vector3(next_x, vehicle.position.y, _lane_z(vehicle, next_x)) - vehicle.position
	if motion.length_squared() <= 0.000001:
		return
	var heading := -motion if vehicle.turned_back else motion
	var yaw := atan2(-heading.x, -heading.z)
	vehicle.rotation.y = lerp_angle(vehicle.rotation.y, yaw, minf(1.0, delta * 18.0))
	vehicle.move_and_collide(motion)


func _enqueue_traveler() -> void:
	if customer_number % 15 == 0:
		malicious_slot = encounter_rng.randi_range(0, 14)
	var vehicle := _spawn_road_car(ARRIVAL_X, 1.0, true)
	vehicle.hostile = customer_number % 15 == malicious_slot
	vehicle.coat = ["pickup", "sedan", "trim", "bark"][world.rng.randi_range(0, 3)]
	waiting_cars.append(vehicle)
	customer_number += 1
	arrivals += 1
	customer_timer = world.rng.randf_range(6.5, 9.0)


func _start_inspection(vehicle: RoadCar) -> void:
	waiting_cars.pop_front()
	customer = vehicle
	vehicle.at_checkpoint = true
	traveler_greeted = false
	papers_seen = false
	manifest_seen = false
	traveler_coat = vehicle.coat
	malicious = vehicle.hostile
	_make_inspection_record()
	_prepare_traveler_line()
	_customer_steps_out()


func _wait_for_inspection(vehicle: RoadCar, delta: float) -> void:
	if not vehicle.hostile:
		return
	vehicle.wait_time += delta
	if vehicle.wait_time >= QUEUE_PATIENCE:
		_launch_pursuer(vehicle)


func _prepare_traveler_line() -> void:
	if (customer_number - 1) % 5 == 0:
		unsettling_slot = world.rng.randi_range(0, 4)
	customer_line = ""
	if (customer_number - 1) % 5 == unsettling_slot:
		customer_line = UNSETTLING_LINES[world.rng.randi_range(0, UNSETTLING_LINES.size() - 1)]


func _customer_steps_out(show_cargo := true) -> void:
	customer_person = _make_traveler_body(_customer_seat())
	if show_cargo:
		_show_vehicle_cargo(customer)
	customer_legs = _make_person_model(customer_person, preload("res://assets/customer_face.png"), traveler_coat)
	customer_path = PackedVector3Array([_customer_step(), customer.to_global(Vector3(1.91, -0.04, -1.25))])
	customer_waypoint = 0
	customer_stride = 0.0
	customer_ready = false
	customer_returning = false


func _make_traveler_body(at: Vector3) -> CharacterBody3D:
	var person := CharacterBody3D.new()
	person.collision_layer = 2
	person.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.24
	capsule.height = 1.79
	collider.shape = capsule
	collider.position.y = 0.87
	person.add_child(collider)
	add_child(person)
	person.global_position = at
	person.scale = Vector3.ONE * 0.90
	return person


func is_game_lost() -> bool:
	return threat_state == Threat.LOST


func _launch_pursuer(vehicle: RoadCar) -> void:
	var pursuer := Pursuer.new()
	pursuer.vehicle = vehicle
	if vehicle == customer and is_instance_valid(customer_person):
		pursuer.body = customer_person
		pursuer.legs.assign(customer_legs)
	else:
		pursuer.body = _make_traveler_body(vehicle.to_global(Vector3(1.42, -0.04, 0.06)))
		pursuer.legs = _make_person_model(pursuer.body, preload("res://assets/customer_face.png"), vehicle.coat)
	vehicle.at_checkpoint = true
	vehicle.blocked_at = vehicle.position.x
	vehicle.departing = false
	if vehicle == customer:
		if checking_inspection:
			_close_inspection()
		customer = null
		customer_person = null
		customer_legs.clear()
		customer_ready = false
		customer_returning = false
		threat_state = Threat.NONE
		if vehicle.position.x <= BAY_X + 0.05:
			waiting_cars.push_front(vehicle)
	if vehicle.cargo != null:
		vehicle.cargo.hide()
	if vehicle.trunk_lid != null:
		vehicle.trunk_lid.rotation.x = 0.0
	var blade: MeshInstance3D = world._box(pursuer.body, Vector3(-0.38, 0.83, 0.23), Vector3(0.035, 0.048, 0.28), "steel")
	blade.rotation.x = -0.32
	pursuers.append(pursuer)


func _update_threat(delta: float, at: Vector3, player: CharacterBody3D, driving: bool) -> void:
	if threat_state == Threat.DELAY:
		threat_timer -= delta
		if threat_timer <= 0.0:
			_launch_pursuer(customer)
	for pursuer in pursuers:
		pursuer.elapsed += delta
		var body := pursuer.body
		var approach := at - body.global_position
		approach.y = 0.0
		if not driving and pursuer.elapsed >= 0.15 and approach.length_squared() < 0.81:
			var sight := PhysicsRayQueryParameters3D.create(
				body.global_position + Vector3.UP, player.global_position + Vector3.UP, 1,
				[body.get_rid(), player.get_rid()]
			)
			if get_world_3d().direct_space_state.intersect_ray(sight).is_empty():
				_end_shift(approach)
				return
		if approach.length_squared() < 0.04:
			continue
		var direction := approach.normalized()
		var pace: float = world.RUN_SPEED * 1.5
		body.velocity = direction * pace
		if body.test_move(body.global_transform, direction * 0.28):
			for side in [-0.9, 0.9, -1.65, 1.65]:
				var detour := direction.rotated(Vector3.UP, side)
				if not body.test_move(body.global_transform, detour * 0.28):
					body.velocity = detour * pace
					break
		body.move_and_slide()
		body.rotation.y = lerp_angle(body.rotation.y, atan2(direction.x, direction.z), minf(1.0, delta * 10.0))
		pursuer.stride += delta * 18.0
		for i in pursuer.legs.size():
			pursuer.legs[i].rotation.x = sin(pursuer.stride + i * PI) * 0.37


func hit_attacker(body: Object) -> void:
	for pursuer in pursuers:
		if body == pursuer.body:
			pursuer.body.queue_free()
			impound_cars.append(pursuer.vehicle)
			pursuers.erase(pursuer)
			_set_notice("E AT THE DRIVER DOOR. PARK THE VEHICLE OFF THE ROAD.")
			return


func available_impound(at: Vector3) -> CharacterBody3D:
	var nearest: RoadCar
	var distance := 3.2
	for vehicle in impound_cars:
		var reach := at.distance_to(vehicle.to_global(Vector3(-0.9, 0, 0)))
		if reach < distance:
			distance = reach
			nearest = vehicle
	return nearest


func parked_impound(vehicle: CharacterBody3D) -> void:
	if vehicle not in impound_cars:
		return
	for corner in [Vector3(-1.0, 0, -2.1), Vector3(1.0, 0, -2.1), Vector3(-1.0, 0, 2.1), Vector3(1.0, 0, 2.1)]:
		if world._distance_from_road(vehicle.to_global(corner)) < world.ROAD_HALF_WIDTH + 0.4:
			_set_notice("MOVE THE ENTIRE VEHICLE OFF THE ROAD.")
			return
	impounds += 1
	impound_cars.erase(vehicle)
	waiting_cars.erase(vehicle)
	vehicle.impounded = true
	_set_notice("VEHICLE IMPOUNDED.")
	_announce_shift_end()


func _announce_shift_end() -> void:
	if _shift_ready():
		_set_notice("SHIFT COMPLETE. SLEEP IN THE QUARTERS.")
		notice_timer = 18.0


func _end_shift(approach: Vector3) -> void:
	threat_state = Threat.LOST
	world.yaw = atan2(approach.x, approach.z)
	world.pitch = -0.10
	world._update_camera(0.0)
	inspection_choices.hide()
	ledger.hide()
	hint.get_parent().hide()
	dialogue_speaker.text = "DISTRICT BORDER OFFICE 12"
	dialogue_action.text = "CLICK TO RESTART"
	dialogue_text.text = "SHIFT TERMINATED"
	dialogue_text.visible_characters = -1
	dialogue.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_play_scare(preload("res://assets/sounds/attack.wav"), -0.5)


func _customer_seat() -> Vector3:
	return customer.to_global(Vector3(0.40, -0.41, 0.06))


func _customer_step() -> Vector3:
	return customer.to_global(Vector3(1.35, -0.04, 0.06))


func _greet_traveler(player: CharacterBody3D) -> void:
	traveler_greeted = true
	var facing := Vector3(player.global_position.x, customer_person.global_position.y, player.global_position.z)
	customer_person.look_at(facing, Vector3.UP, true)
	var lines: Array[String] = ["Papers and cargo manifest, comrade. Everything is in order."]
	if not customer_line.is_empty():
		lines.append(customer_line)
	_start_dialogue("CITIZEN", lines)


func _finish_customer() -> void:
	customer_ready = false
	customer_returning = true
	customer_path = PackedVector3Array([_customer_step(), _customer_seat()])
	customer_waypoint = 0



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
		if is_instance_valid(customer.cargo):
			customer.cargo.hide()
		if is_instance_valid(customer.trunk_lid):
			customer.trunk_lid.rotation.x = 0.0
		customer.at_checkpoint = false
		customer.departing = true
		customer.turning = customer.turned_back
	else:
		customer_ready = true
		for leg in customer_legs:
			leg.rotation.x = 0.0
		customer_person.look_at(Vector3(CHECKPOINT.x, target.y, CHECKPOINT.z), Vector3.UP, true)


func _lane_z(vehicle: RoadCar, x: float) -> float:
	var lane: float = world._road_z(x) + vehicle.direction * 1.26
	if vehicle.checkpoint_visit:
		var pull_in := smoothstep(-5.0, BAY_X, x)
		var merge := 1.0 - smoothstep(BAY_X, 33.0, x)
		lane += 2.20 * pull_in * merge
	if vehicle.turned_back:
		return world._road_z(x) - 1.26
	return lane


func _spawn_road_car(x: float, direction: float, for_checkpoint: bool) -> RoadCar:
	var vehicle := RoadCar.new()
	add_child(vehicle)
	vehicle.direction = direction
	vehicle.pace = 15.0 if for_checkpoint else world.rng.randf_range(13.0, 18.0)
	vehicle.checkpoint_visit = for_checkpoint
	vehicle.position = Vector3(x, 0.04, _lane_z(vehicle, x))
	vehicle.rotation.y = -direction * PI / 2.0
	var model_index: int = world.rng.randi_range(0, traffic_models.size() - 1)
	vehicle.pickup = model_index == 1
	_add_traffic_visuals(vehicle, model_index)
	vehicle.plate = _random_plate()
	_add_vehicle_plate(vehicle, vehicle.plate)
	if for_checkpoint and not vehicle.pickup:
		vehicle.trunk_lid = Node3D.new()
		vehicle.add_child(vehicle.trunk_lid)
		vehicle.trunk_lid.position = Vector3(0, 0.79, 1.08)
		world._box(vehicle.trunk_lid, Vector3(0, 0, 0.51), Vector3(1.62, 0.075, 1.05), "sedan")
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.78, 1.42, 4.12)
	collider.shape = shape
	vehicle.add_child(collider)
	collider.position.y = 0.71
	road_cars.append(vehicle)
	return vehicle


func _white_label(parent: Node3D, words: String, at: Vector3, angle: float, pixel_size: float) -> void:
	var label := Label3D.new()
	label.font = preload("res://assets/PressStart2P-Regular.ttf")
	label.text = words
	label.font_size = 18
	label.pixel_size = pixel_size
	label.outline_size = 0
	label.modulate = Color.WHITE
	label.shaded = false
	parent.add_child(label)
	label.position = at
	label.rotation.y = angle


func _add_vehicle_plate(vehicle: RoadCar, plate: String) -> void:
	for side in [-1.0, 1.0]:
		var at := Vector3(0, 0.54, side * 2.18)
		world._box(vehicle, at, Vector3(0.45, 0.12, 0.028), "tire")
		_white_label(vehicle, plate, at + Vector3.BACK * side * 0.018, 0.0 if side > 0 else PI, 0.0026)


func _show_vehicle_cargo(vehicle: RoadCar) -> void:
	var cargo := Node3D.new()
	vehicle.add_child(cargo)
	vehicle.cargo = cargo
	cargo.position = Vector3(0, 0.86 if vehicle.pickup else 0.70, 1.56)
	if is_instance_valid(vehicle.trunk_lid):
		vehicle.trunk_lid.rotation.x = -1.16
	var material := "bark"
	var size := Vector3(0.87, 0.30, 0.50)
	match actual_cargo:
		"FLOUR": material = "white"
		"BLANKETS":
			material = "uniform"
			for fold in range(3):
				world._box(cargo, Vector3(0, 0.29 + fold * 0.035, 0), Vector3(0.78, 0.035, 0.40), "uniform" if fold != 1 else "white")
		"HAND TOOLS":
			material = "steel"
			world._box(cargo, Vector3(0, 0.33, 0), Vector3(0.28, 0.075, 0.064), "trim")
		"UNREGISTERED RADIO":
			material = "trim"
			world._box(cargo, Vector3(-0.26, 0.36, 0), Vector3(0.022, 0.29, 0.022), "steel")
		"UNMARKED MEDICINE":
			material = "tool"
			for i in range(3):
				world._cylinder(cargo, Vector3((i - 1) * 0.21, 0.37, 0), 0.045, 0.16, "glass")
		"RESTRICTED FILM":
			material = "sedan"
			world._cylinder(cargo, Vector3(0, 0.33, 0), 0.16, 0.08, "steel")
	world._box(cargo, Vector3(0, size.y * 0.5, 0), size, material)
	world._box(cargo, Vector3(0, 0.18, 0.257), Vector3(0.83, 0.12, 0.018), "trim")
	_white_label(cargo, actual_cargo, Vector3(0, 0.18, 0.270), 0.0, 0.0022)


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
	var rear := 0.79 if pickup else 0.64
	world._shell(vehicle, paint, [
		[-2.10, 0.71, 0.34, 0.61], [-1.96, 0.82, 0.32, 0.73],
		[-1.64, 0.90, 0.30, 0.78 if pickup else 0.72],
		[-0.85, 0.90, 0.29, 0.87 if pickup else 0.81],
		[0.54, 0.86, 0.29, 0.84 if pickup else 0.77],
		[1.42, 0.90, 0.30, rear], [1.90, 0.87, 0.32, rear],
		[2.13, 0.78, 0.37, rear - 0.025]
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
		var pillar: MeshInstance3D = world._box(vehicle, Vector3(side * 0.695, 1.13, 0.17 if pickup else 0.25), Vector3(0.039, 0.48 if pickup else 0.40, 0.075), "trim")
		pillar.rotation.z = side * 0.08
		world._box(vehicle, Vector3(side * 0.84, 0.84, -0.52), Vector3(0.18, 0.061, 0.079), paint)
		world._box(vehicle, Vector3(side * 0.93, 0.89, -0.52), Vector3(0.13, 0.082, 0.14), "trim")
		world._box(vehicle, Vector3(side * 0.93, 0.90, -0.448), Vector3(0.095, 0.052, 0.012), "steel")
		world._box(vehicle, Vector3(side * 0.873, 0.70, 0.40), Vector3(0.028, 0.041, 0.15), "steel")
		world._box(vehicle, Vector3(side * 0.87, 0.39, 0.06), Vector3(0.035, 0.09, 1.70), "trim")
		for z in [-1.27, 1.35]:
			var tire: MeshInstance3D = world._cylinder(vehicle, Vector3(side * 0.84, 0.34, z), 0.34, 0.24, "tire")
			tire.rotation.z = PI / 2
			var hub: MeshInstance3D = world._cylinder(vehicle, Vector3(side * 0.969, 0.34, z), 0.19, 0.027, "steel")
			hub.rotation.z = PI / 2
			var inset: MeshInstance3D = world._cylinder(vehicle, Vector3(side * 0.985, 0.34, z), 0.14, 0.025, "trim")
			inset.rotation.z = PI / 2
			for spoke_index in range(5):
				var angle := TAU * spoke_index / 5.0
				var spoke: MeshInstance3D = world._box(vehicle, Vector3(side * 1.002, 0.34 + cos(angle) * 0.078, z + sin(angle) * 0.078), Vector3(0.018, 0.124, 0.029), "steel")
				spoke.rotation.x = angle
		var lamp: MeshInstance3D = world._box(vehicle, Vector3(side * 0.57, 0.65, -2.067), Vector3(0.34, 0.10, 0.05), "light")
		lamp.material_override = lights
		world._box(vehicle, Vector3(side * 0.61, 0.67, 2.134), Vector3(0.24, 0.12, 0.035), "red")
	world._box(vehicle, Vector3(0, 0.57, -2.095), Vector3(0.72 if pickup else 0.55, 0.19, 0.044), "trim")
	for slat in range(3):
		world._box(vehicle, Vector3(0, 0.515 + slat * 0.055, -2.122), Vector3(0.64 if pickup else 0.49, 0.016, 0.023), "steel")
	world._box(vehicle, Vector3(0, 0.43, -2.06), Vector3(1.60, 0.095, 0.14), "steel")
	world._box(vehicle, Vector3(0, 0.43, 2.09), Vector3(1.58, 0.10, 0.14), "trim")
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
