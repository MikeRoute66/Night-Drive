extends Node3D

const CHUNK_SIZE := 56.0
const CHUNK_RADIUS := 2
const BEND_INTERVAL := 144.0
const ROAD_CENTER := 20.0
const PLAYER_HEIGHT := 1.75
const ROAD_HALF_WIDTH := 3.8
const PARK := Vector3(-0.47, 0, 33.0)
const CAR_YAW := 0.0

var rng := RandomNumberGenerator.new()
var materials: Dictionary = {}
var road_noise := FastNoiseLite.new()
var forest_chunks: Dictionary[Vector2i, Node3D] = {}
var road_chunks: Dictionary[int, Node3D] = {}
var active_chunk := Vector2i.ZERO
var ground_mesh: BoxMesh
var trunk_mesh: CylinderMesh
var needle_mesh: ArrayMesh
var rock_mesh: SphereMesh
var player: CharacterBody3D
var car: CharacterBody3D
var checkpoint := preload("res://border_checkpoint.gd").new()
@export var sky_camera: Camera3D

var camera: Camera3D
var steering_wheel: Node3D
var road_headlight: SpotLight3D
var headlight_lenses: StandardMaterial3D
var headlights_on := true
var driving := false
var seized_vehicle: CharacterBody3D
var flashlight: SpotLight3D
var pistol: Node3D
var pistol_flash: OmniLight3D
var pistol_sound: AudioStreamPlayer
var pistol_cooldown := 0.0
var shot_requested := false
var yaw := PI
var pitch := -0.07
var speed := 0.0
var wheels: Array[Node3D] = []


func _ready() -> void:
	rng.seed = 12763
	_make_materials()
	_make_lighting()
	_make_landscape()
	_make_shop()
	_make_car()
	_make_player()
	_stream_landscape(player.position)
	_update_camera(0.0)


func _make_materials() -> void:
	_surface("grass", "#374632", "#75805a", 0.035, 0.24)
	_surface("dirt", "#645540", "#a38c67", 0.055, 0.24)
	_surface("asphalt", "#343639", "#686965", 0.18, 0.32)
	_surface("concrete", "#747065", "#aaa69b", 0.09, 0.32)
	_surface("siding", "#665342", "#9a8062", 0.035, 0.38)
	_surface("roof", "#333738", "#535657", 0.12, 0.40)
	_surface("bark", "#433327", "#78634c", 0.06, 0.45)
	_surface("stone", "#4c514a", "#959184", 0.055, 0.8)
	for entry in [
		["needle_dark", "#2c4034"], ["needle_mid", "#425744"], ["needle_light", "#53654a"],
		["undergrowth", "#5a6743"], ["paint", "#c89954"], ["white", "#d3caba"],
		["trim", "#373d37"], ["bay", "#302d27"], ["tire", "#242624"],
		["glass", "#4b6969"], ["body", "#b14332"], ["steel", "#a5a299"],
		["red", "#ae342a"], ["light", "#fff1ca"], ["tool", "#8d332a"],
		["pickup", "#8e663e"], ["sedan", "#4e777e"], ["skin", "#b9917d"], ["uniform", "#637963"]
	]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(entry[1])
		mat.roughness = 0.38 if entry[0] in ["body", "glass", "steel"] else 0.9
		materials[entry[0]] = mat


func _surface(key: String, low: String, high: String, frequency: float, scale_uv: float) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi_range(0, 1000000)
	noise.frequency = frequency
	noise.fractal_octaves = 4
	var tile := NoiseTexture2D.new()
	tile.width = 192
	tile.height = 192
	tile.seamless = true
	tile.noise = noise
	var colors := Gradient.new()
	colors.colors = PackedColorArray([Color(low), Color(high)])
	tile.color_ramp = colors
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tile
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.roughness = 1.0
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * scale_uv
	materials[key] = mat


func _make_lighting() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#07101e")
	sky_material.sky_horizon_color = Color("#18293b")
	sky_material.ground_horizon_color = Color("#172838")
	sky_material.ground_bottom_color = Color("#0b1420")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#adc1e0")
	environment.ambient_light_energy = 0.23
	environment.fog_enabled = true
	environment.fog_light_color = Color("#172635")
	environment.fog_density = 0.008
	# The foreground renders to a transparent viewport, so the sort can identify sky.
	sky_camera.environment = environment.duplicate()
	environment.background_mode = Environment.BG_COLOR
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	sky_material.sun_angle_max = 0.0
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-41, -32, 0)
	moon.light_color = Color("#b9d0ff")
	moon.light_energy = 0.22
	add_child(moon)


func _make_landscape() -> void:
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(collider)
	add_child(floor_body)

	_box(self, Vector3(1, -0.045, 31), Vector3(28, 0.14, 19), "dirt")
	_box(self, Vector3(-4, -0.025, 28.4), Vector3(13, 0.13, 10), "concrete")

	rng.randomize()
	road_noise.seed = rng.randi_range(0, 2147483647)
	ground_mesh = BoxMesh.new()
	ground_mesh.size = Vector3(CHUNK_SIZE, 0.08, CHUNK_SIZE)
	trunk_mesh = CylinderMesh.new()
	trunk_mesh.top_radius = 0.54
	trunk_mesh.bottom_radius = 1.0
	trunk_mesh.height = 1
	trunk_mesh.radial_segments = 7
	trunk_mesh.rings = 0
	needle_mesh = _pine_mesh()
	rock_mesh = SphereMesh.new()
	rock_mesh.radius = 1
	rock_mesh.height = 2
	rock_mesh.radial_segments = 7
	rock_mesh.rings = 3


func _stream_landscape(at: Vector3) -> void:
	var center := Vector2i(floori(at.x / CHUNK_SIZE), floori(at.z / CHUNK_SIZE))
	if center == active_chunk and not forest_chunks.is_empty():
		return
	var road_column_changed := center.x != active_chunk.x or road_chunks.is_empty()
	active_chunk = center

	for cell: Vector2i in forest_chunks.keys():
		var offset := (cell - center).abs()
		if maxi(offset.x, offset.y) > CHUNK_RADIUS:
			forest_chunks[cell].queue_free()
			forest_chunks.erase(cell)
	for z in range(center.y - CHUNK_RADIUS, center.y + CHUNK_RADIUS + 1):
		for x in range(center.x - CHUNK_RADIUS, center.x + CHUNK_RADIUS + 1):
			var cell := Vector2i(x, z)
			if not forest_chunks.has(cell):
				forest_chunks[cell] = _make_forest_chunk(cell)

	if road_column_changed:
		for x: int in road_chunks.keys():
			if absi(x - center.x) > CHUNK_RADIUS:
				road_chunks[x].queue_free()
				road_chunks.erase(x)
		for x in range(center.x - CHUNK_RADIUS, center.x + CHUNK_RADIUS + 1):
			if not road_chunks.has(x):
				road_chunks[x] = _make_road_chunk(x)


func _road_z(x: float) -> float:
	# Between bends, both ends of each segment flatten into a straight.
	var distance := maxf(0.0, absf(x) - 40.0)
	var section := floori(distance / BEND_INTERVAL)
	var progress := fposmod(distance, BEND_INTERVAL) / BEND_INTERVAL
	var direction := signf(x)
	var start := 0.0
	if section > 0:
		start = _bend_offset(section, direction)
	return ROAD_CENTER + lerpf(start, _bend_offset(section + 1, direction), smoothstep(0.18, 0.82, progress))


func _bend_offset(section: int, direction: float) -> float:
	return road_noise.get_noise_1d(section * 389.0 * direction) * 45.0


func _make_road_chunk(column: int) -> Node3D:
	var chunk := Node3D.new()
	add_child(chunk)
	chunk.position.x = column * CHUNK_SIZE
	var steps := int(CHUNK_SIZE) / 2
	var centerline := PackedFloat32Array()
	for i in range(steps + 1):
		centerline.append(_road_z(chunk.position.x + i * 2.0))
	_ribbon(chunk, centerline, 0.0, 4.8, 0.014, "dirt")
	_ribbon(chunk, centerline, 0.0, ROAD_HALF_WIDTH, 0.03, "asphalt")
	_ribbon(chunk, centerline, -3.45, 0.055, 0.038, "white")
	_ribbon(chunk, centerline, 3.45, 0.055, 0.038, "white")
	_ribbon(chunk, centerline, 0.0, 0.07, 0.04, "paint", 4)
	return chunk


func _ribbon(parent: Node3D, centerline: PackedFloat32Array, offset: float, width: float, height: float, key: String, stride := 1) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, centerline.size() - 1, stride):
		var start := Vector3(i * 2.0, height, centerline[i] + offset)
		var finish := Vector3((i + 1) * 2.0, height, centerline[i + 1] + offset)
		var across := Vector3(0, 0, width)
		var a := start - across
		var b := start + across
		var c := finish - across
		var d := finish + across
		for vertex: Vector3 in [a, c, b, b, c, d]:
			mesh.set_normal(Vector3.UP)
			mesh.add_vertex(vertex)
	_instance(parent, mesh.commit(), materials[key])


func _make_shop() -> void:
	var shop := Node3D.new()
	add_child(shop)
	shop.position = Vector3(-4, 0.04, 33)
	_box(shop, Vector3(0, -0.02, 0), Vector3(13, 0.12, 8.2), "concrete")
	_box(shop, Vector3(0, 1.65, 4), Vector3(13, 3.3, 0.23), "siding", true)
	for x in [-6.4, 6.4]:
		_box(shop, Vector3(x, 1.65, 0), Vector3(0.23, 3.3, 8), "siding", true)
	_box(shop, Vector3(-3.82, 1.65, -4), Vector3(5.36, 3.3, 0.28), "siding", true)
	_box(shop, Vector3(0.61, 1.65, -4), Vector3(1.40, 3.3, 0.28), "siding", true)
	_box(shop, Vector3(-0.61, 2.68, -4), Vector3(1.06, 1.24, 0.28), "siding", true)
	_box(shop, Vector3(6.15, 1.65, -4), Vector3(0.7, 3.3, 0.28), "siding", true)
	_box(shop, Vector3(3.45, 3.08, -4), Vector3(4.7, 0.46, 0.28), "siding", true)
	_box(shop, Vector3(0, 3.41, 0), Vector3(13.8, 0.30, 8.9), "roof", true)
	for side in [-1, 1]:
		var panel := _box(shop, Vector3(0, 3.98, side * 2.28), Vector3(13.8, 0.14, 4.73), "roof")
		panel.rotation.x = side * 0.23
		for i in range(-13, 14):
			var seam := _box(shop, Vector3(i * 0.51, 4.055, side * 2.28), Vector3(0.027, 0.05, 4.73), "trim")
			seam.rotation.x = panel.rotation.x
	_box(shop, Vector3(0, 3.57, -4.05), Vector3(13.2, 0.20, 0.28), "trim")
	for y in range(1, 12):
		_box(shop, Vector3(-3.82, y * 0.27, -4.151), Vector3(5.36, 0.019, 0.035), "bay")
		_box(shop, Vector3(0.61, y * 0.27, -4.151), Vector3(1.40, 0.019, 0.035), "bay")
	for x in [1.25, 5.82]:
		_box(shop, Vector3(x, 1.43, -4.18), Vector3(0.17, 2.86, 0.21), "steel")
	_box(shop, Vector3(3.53, 2.8, -4.2), Vector3(4.75, 0.2, 0.22), "steel")
	_box(shop, Vector3(-1.4, 3.05, -4.23), Vector3(0.31, 0.13, 0.20), "light")
	var porch_lamp := OmniLight3D.new()
	shop.add_child(porch_lamp)
	porch_lamp.position = Vector3(-1.4, 2.95, -4.52)
	porch_lamp.light_color = Color("#ffd6a1")
	porch_lamp.light_energy = 1.15
	porch_lamp.omni_range = 9.0
	for y in [2.93, 3.03, 3.13]:
		_box(shop, Vector3(3.54, y, -4.21), Vector3(4.55, 0.035, 0.22), "trim")
	_box(shop, Vector3(-4.65, 1.64, -4.19), Vector3(2.45, 1.15, 0.18), "trim")
	_box(shop, Vector3(-4.65, 1.64, -4.3), Vector3(2.25, 0.96, 0.07), "glass")
	_box(shop, Vector3(-4.65, 1.64, -4.36), Vector3(0.055, 1.0, 0.08), "trim")
	_box(shop, Vector3(-2.78, 2.77, -4.23), Vector3(5.85, 0.6, 0.18), "trim")
	_sign(shop, "PINE JUNCTION  /  AUTO REPAIR", Vector3(-2.78, 2.77, -4.34), PI, 0.008, 35)
	_box(shop, Vector3(4.45, 0.49, 3.38), Vector3(2.55, 0.96, 0.64), "tool", true)
	_box(shop, Vector3(4.45, 1.01, 3.38), Vector3(2.68, 0.13, 0.73), "bark")
	for y in [0.28, 0.51, 0.74]:
		_box(shop, Vector3(4.45, y, 3.03), Vector3(2.22, 0.032, 0.1), "steel")
	for z in [-0.9, 1.8]:
		_box(shop, Vector3(3.3, 3.17, z), Vector3(2.2, 0.09, 0.16), "light")
		var lamp := OmniLight3D.new()
		shop.add_child(lamp)
		lamp.position = Vector3(3.3, 2.95, z)
		lamp.light_color = Color("#fff0cb")
		lamp.light_energy = 0.75
		lamp.omni_range = 5.5
	for x in [-7.06, 6.99]:
		for i in range(3):
			_cylinder(shop, Vector3(x, 0.17 + 0.27 * i, -2.0), 0.40, 0.25, "tire")
	_box(self, Vector3(16, 1.15, 25.5), Vector3(0.16, 2.3, 0.16), "bark", true)
	_box(self, Vector3(16, 2.11, 25.5), Vector3(2.7, 0.73, 0.17), "trim")
	_sign(self, "AUTO REPAIR", Vector3(16, 2.12, 25.4), PI, 0.009, 34)
	_box(shop, Vector3(0.95, 1.58, 1.05), Vector3(0.15, 3.15, 5.65), "siding", true)
	_box(shop, Vector3(-4.8, 0.27, 2.85), Vector3(2.3, 0.48, 1.12), "bark", true)
	_box(shop, Vector3(-4.8, 0.56, 2.85), Vector3(2.24, 0.17, 1.08), "concrete")
	_box(shop, Vector3(-4.46, 0.66, 2.85), Vector3(1.45, 0.07, 1.09), "pickup")
	_box(shop, Vector3(-5.63, 0.69, 2.85), Vector3(0.49, 0.13, 0.75), "light")
	_sign(shop, "QUARTERS", Vector3(-4.8, 1.60, 3.86), PI, 0.005, 30)
	var bedside_light := OmniLight3D.new()
	shop.add_child(bedside_light)
	bedside_light.position = Vector3(-4.8, 2.48, 2.3)
	bedside_light.omni_range = 5.0
	bedside_light.light_color = Color("#ffe2ab")
	bedside_light.light_energy = 0.8
	add_child(checkpoint)
	checkpoint.setup(self, shop, get_node("../../.."))


func _sign(parent: Node3D, words: String, at: Vector3, angle: float, pixel: float, font_size: int) -> void:
	var sign := Label3D.new()
	sign.text = words
	sign.font_size = font_size
	sign.pixel_size = pixel
	sign.outline_size = 0
	sign.modulate = Color("#f2dcae")
	sign.rotation.y = angle
	parent.add_child(sign)
	sign.position = at


func _make_forest_chunk(cell: Vector2i) -> Node3D:
	var chunk := Node3D.new()
	add_child(chunk)
	chunk.position = Vector3(cell.x * CHUNK_SIZE, 0, cell.y * CHUNK_SIZE)
	_instance(chunk, ground_mesh, materials["grass"]).position = Vector3(CHUNK_SIZE / 2.0, -0.04, CHUNK_SIZE / 2.0)
	var tree_body := StaticBody3D.new()
	chunk.add_child(tree_body)

	var trunks: Array[Transform3D] = []
	var crowns: Array[Array] = [[], [], []]
	var stones: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	for i in range(86):
		var point := _forest_point()
		var world_point := chunk.position + point
		if _distance_from_road(world_point) < 5.9 or _in_lot(world_point, 1.8):
			continue
		# A parked car can outlive the forest chunk around it.
		if world_point.distance_squared_to(car.position) < 9.0:
			continue
		var height := rng.randf_range(4.0, 10.5)
		var width := rng.randf_range(0.15, 0.30)
		trunks.append(_transform(point + Vector3.UP * height * 0.39, Vector3(width, height * 0.78, width), 0.0))
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(width * 1.6, 2.0, width * 1.6)
		collider.shape = shape
		tree_body.add_child(collider)
		collider.position = point + Vector3.UP

		var crown_width := height * rng.randf_range(0.18, 0.29)
		var spin := rng.randf_range(0, TAU)
		for tier in range(4):
			var base_height := height * (0.50 + tier * 0.135)
			var tier_width := crown_width * (1.0 - tier * 0.19)
			crowns[(tier + i % 2) % 3].append(_transform(
				point + Vector3.UP * base_height,
				Vector3(tier_width, height * 0.45, tier_width),
				spin + tier * 0.61
			))
	for i in range(43):
		var point := _forest_point()
		var world_point := chunk.position + point
		if _distance_from_road(world_point) < 4.9 or _in_lot(world_point, 0.7):
			continue
		var size := rng.randf_range(0.19, 0.89)
		var spin := rng.randf_range(0, TAU)
		if i % 5 == 0:
			stones.append(_transform(point + Vector3.UP * size * 0.12, Vector3(size, size * 0.58, size * 0.78), spin))
		else:
			shrubs.append(_transform(point + Vector3.UP * size * 0.14, Vector3(size, size * 0.64, size), spin))
	_batch(chunk, trunk_mesh, "bark", trunks)
	for i in range(3):
		_batch(chunk, needle_mesh, ["needle_dark", "needle_mid", "needle_light"][i], crowns[i])
	_batch(chunk, rock_mesh, "stone", stones)
	_batch(chunk, needle_mesh, "undergrowth", shrubs)
	return chunk


func _forest_point() -> Vector3:
	return Vector3(rng.randf_range(0.0, CHUNK_SIZE), 0, rng.randf_range(0.0, CHUNK_SIZE))


func _pine_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array[Vector3] = []
	for i in range(12):
		var angle := TAU * i / 12.0
		var spread := 1.0 if i % 2 == 0 else 0.68
		ring.append(Vector3(cos(angle) * spread, -0.34 - (i % 3) * 0.065, sin(angle) * spread))
	for i in ring.size():
		var next := (i + 1) % ring.size()
		for point: Vector3 in [Vector3(0.03, 0.64, 0.0), ring[i], ring[next], Vector3(0, -0.24, 0), ring[next], ring[i]]:
			surface.set_smooth_group(-1)
			surface.add_vertex(point)
	surface.generate_normals()
	return surface.commit()


func _transform(at: Vector3, scale_by: Vector3, angle: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, angle).scaled(scale_by), at)


func _batch(parent: Node3D, mesh: Mesh, key: String, transforms: Array) -> void:
	if transforms.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i, transforms[i])
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = multi
	batch.material_override = materials[key]
	parent.add_child(batch)


func _distance_from_road(point: Vector3) -> float:
	return absf(point.z - _road_z(point.x))


func _in_lot(point: Vector3, margin: float) -> bool:
	return point.x > -13 - margin and point.x < 18 + margin and point.z > 23 - margin and point.z < 41 + margin

func _make_car() -> void:
	car = CharacterBody3D.new()
	car.name = "SportCoupe"
	add_child(car)
	car.position = PARK
	car.rotation.y = CAR_YAW
	car.floor_snap_length = 0.24
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.96, 1.35, 4.36)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	car.add_child(collider)
	collider.position.y = 0.675

	# Cross sections run from the low nose to the short, raised tail.
	_shell(car, "body", [
		[-2.19, 0.69, 0.39, 0.57], [-1.98, 0.89, 0.32, 0.67],
		[-1.36, 0.99, 0.30, 0.75], [-0.49, 0.91, 0.30, 0.83],
		[0.64, 0.91, 0.30, 0.85], [1.34, 1.00, 0.30, 0.84],
		[1.94, 0.92, 0.33, 0.80], [2.13, 0.78, 0.39, 0.74]
	], 0.11)
	_box(car, Vector3(0, 0.37, -2.05), Vector3(1.52, 0.09, 0.27), "trim")
	_box(car, Vector3(0, 0.49, -2.16), Vector3(0.90, 0.14, 0.07), "trim")
	_box(car, Vector3(0, 0.42, 2.06), Vector3(1.46, 0.13, 0.19), "trim")
	_box(car, Vector3(0, 0.88, 1.94), Vector3(1.49, 0.075, 0.19), "body")
	headlight_lenses = materials["light"].duplicate()
	headlight_lenses.emission = Color("#fff0d6")
	headlight_lenses.emission_energy_multiplier = 1.4
	for side in [-1.0, 1.0]:
		var headlight := _box(car, Vector3(side * 0.64, 0.624, -2.04), Vector3(0.34, 0.046, 0.27), "light")
		headlight.rotation.y = side * 0.28
		headlight.rotation.x = 0.17
		headlight.material_override = headlight_lenses
		var tail := _box(car, Vector3(side * 0.61, 0.69, 2.075), Vector3(0.29, 0.085, 0.063), "red")
		tail.rotation.y = side * 0.31
		_box(car, Vector3(side * 0.93, 0.42, -0.01), Vector3(0.06, 0.11, 1.51), "trim")
		_box(car, Vector3(side * 0.90, 0.77, 0.50), Vector3(0.043, 0.033, 0.14), "trim")
		_box(car, Vector3(side * 0.94, 0.91, -0.52), Vector3(0.23, 0.12, 0.18), "body")
		for z in [-1.35, 1.34]:
			var wheel := Node3D.new()
			car.add_child(wheel)
			wheel.position = Vector3(side * 0.88, 0.36, z)
			wheels.append(wheel)
			var rubber := _cylinder(wheel, Vector3.ZERO, 0.36, 0.31, "tire")
			rubber.rotation.z = PI / 2
			var rim := _cylinder(wheel, Vector3(side * 0.157, 0, 0), 0.246, 0.021, "trim")
			rim.rotation.z = PI / 2
			for spoke in range(5):
				var angle := spoke * TAU / 5.0
				var bar := _box(wheel, Vector3(side * 0.174, cos(angle) * 0.10, sin(angle) * 0.10), Vector3(0.024, 0.21, 0.041), "steel")
				bar.rotation.x = angle

	road_headlight = SpotLight3D.new()
	car.add_child(road_headlight)
	road_headlight.position = Vector3(0, 0.63, -2.25)
	road_headlight.rotation_degrees.x = -5.0
	road_headlight.light_color = Color("#fff1d5")
	road_headlight.light_energy = 6.0
	road_headlight.spot_range = 47.0
	road_headlight.spot_angle = 31.0
	road_headlight.spot_angle_attenuation = 1.0
	road_headlight.spot_attenuation = 0.65
	_set_headlights(headlights_on)

	var windshield := PackedVector3Array([
		Vector3(-0.78, 0.83, -0.68), Vector3(0.78, 0.83, -0.68),
		Vector3(0.59, 1.36, 0.10), Vector3(-0.59, 1.36, 0.10)
	])
	var rear_glass := PackedVector3Array([
		Vector3(0.80, 0.84, 1.56), Vector3(-0.80, 0.84, 1.56),
		Vector3(-0.57, 1.33, 0.77), Vector3(0.57, 1.33, 0.77)
	])
	var glazing := StandardMaterial3D.new()
	glazing.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glazing.cull_mode = BaseMaterial3D.CULL_DISABLED
	glazing.albedo_color = Color(0.29, 0.45, 0.47, 0.20)
	glazing.roughness = 0.3
	_panel(windshield, glazing)
	_panel(rear_glass, glazing)
	for glass in [windshield, rear_glass]:
		for corner in range(4):
			_bar(glass[corner], glass[(corner + 1) % 4], 0.052, "trim")
	for side in [-1.0, 1.0]:
		_panel(PackedVector3Array([
			Vector3(side * 0.78, 0.83, -0.68), Vector3(side * 0.80, 0.84, 1.56),
			Vector3(side * 0.57, 1.33, 0.77), Vector3(side * 0.59, 1.36, 0.10)
		]), glazing)
		_bar(Vector3(side * 0.75, 0.84, 0.75), Vector3(side * 0.57, 1.33, 0.77), 0.046, "trim")
	_shell(car, "body", [[0.06, 0.62, 1.32, 1.37], [0.78, 0.60, 1.29, 1.35]], 0.025)
	var liner := _box(car, Vector3(0, 1.299, 0.42), Vector3(1.15, 0.043, 0.72), "trim")
	liner.rotation.x = 0.04
	for x in [-0.36, 0.36]:
		var seat := _box(car, Vector3(x, 1.0, 0.87), Vector3(0.47, 0.45, 0.16), "tire")
		seat.rotation.x = -0.14
	_box(car, Vector3(0, 0.845, -0.57), Vector3(1.52, 0.15, 0.33), "trim")
	_box(car, Vector3(0, 0.844, -0.33), Vector3(1.53, 0.11, 0.22), "tire")
	_box(car, Vector3(0, 0.843, 0.17), Vector3(1.49, 0.033, 0.86), "trim")
	_box(car, Vector3(-0.34, 0.935, -0.52), Vector3(0.43, 0.12, 0.18), "tire")
	for x in [-0.43, -0.25]:
		var dial := _cylinder(car, Vector3(x, 0.945, -0.418), 0.054, 0.025, "steel")
		dial.rotation.x = PI / 2.0
		_box(car, Vector3(x, 0.952, -0.402), Vector3(0.010, 0.043, 0.009), "red")

	steering_wheel = Node3D.new()
	car.add_child(steering_wheel)
	steering_wheel.position = Vector3(-0.34, 0.928, -0.22)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.145
	rim.outer_radius = 0.184
	rim.rings = 20
	rim.ring_segments = 10
	_instance(steering_wheel, rim, materials["tire"]).rotation.x = PI / 2.0
	_box(steering_wheel, Vector3.ZERO, Vector3(0.29, 0.042, 0.042), "trim")
	_box(steering_wheel, Vector3(0, -0.074, 0), Vector3(0.042, 0.16, 0.042), "trim")
	_box(steering_wheel, Vector3.ZERO, Vector3(0.10, 0.075, 0.055), "steel")


func _set_headlights(enabled: bool) -> void:
	headlights_on = enabled
	headlight_lenses.emission_enabled = enabled
	road_headlight.visible = enabled


func _shell(parent: Node3D, key: String, sections: Array, bevel: float) -> void:
	var rings: Array[PackedVector3Array] = []
	for section in sections:
		var z: float = section[0]
		var width: float = section[1]
		var low: float = section[2]
		var high: float = section[3]
		rings.append(PackedVector3Array([
			Vector3(-width + bevel, low, z), Vector3(-width, low + bevel * 0.5, z),
			Vector3(-width, high - bevel * 0.5, z), Vector3(-width + bevel, high, z),
			Vector3(width - bevel, high, z), Vector3(width, high - bevel * 0.5, z),
			Vector3(width, low + bevel * 0.5, z), Vector3(width - bevel, low, z)
		]))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(rings.size() - 1):
		for corner in range(8):
			var next := (corner + 1) % 8
			_quad(surface, rings[i][corner], rings[i][next], rings[i + 1][next], rings[i + 1][corner])
	for i in range(1, 7):
		for vertex: Vector3 in [rings[0][0], rings[0][i + 1], rings[0][i], rings[-1][0], rings[-1][i], rings[-1][i + 1]]:
			surface.set_smooth_group(-1)
			surface.add_vertex(vertex)
	surface.generate_normals()
	_instance(parent, surface.commit(), materials[key])


func _panel(points: PackedVector3Array, mat: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(surface, points[0], points[1], points[2], points[3])
	surface.generate_normals()
	_instance(car, surface.commit(), mat)


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex: Vector3 in [a, b, c, a, c, d]:
		surface.set_smooth_group(-1)
		surface.add_vertex(vertex)


func _bar(from: Vector3, to: Vector3, width: float, key: String) -> void:
	var bar := _box(car, (from + to) / 2.0, Vector3(width, width, from.distance_to(to)), key)
	bar.look_at(car.to_global(to), Vector3.UP)


func _make_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	add_child(player)
	player.position = Vector3(3.8, 0.07, 18.5)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = PLAYER_HEIGHT
	var collider := CollisionShape3D.new()
	collider.shape = capsule
	player.add_child(collider)
	collider.position.y = capsule.height / 2.0
	camera = Camera3D.new()
	camera.fov = 73
	camera.far = 110
	add_child(camera)
	camera.make_current()
	_make_player_gear()


func _make_player_gear() -> void:
	flashlight = SpotLight3D.new()
	camera.add_child(flashlight)
	flashlight.position = Vector3(-0.12, -0.07, 0.0)
	flashlight.spot_range = 24.0
	flashlight.spot_angle = 26.0
	flashlight.light_color = Color("#fff4d7")
	flashlight.light_energy = 2.4
	flashlight.hide()

	pistol = Node3D.new()
	camera.add_child(pistol)
	pistol.position = Vector3(0.19, -0.18, -0.37)
	_box(pistol, Vector3(0, 0.01, -0.08), Vector3(0.05, 0.045, 0.23), "steel")
	_box(pistol, Vector3(0, -0.056, -0.012), Vector3(0.047, 0.13, 0.075), "trim")
	_box(pistol, Vector3(0, 0.034, -0.17), Vector3(0.013, 0.013, 0.015), "light")
	pistol.hide()
	pistol_flash = OmniLight3D.new()
	pistol.add_child(pistol_flash)
	pistol_flash.position.z = -0.24
	pistol_flash.light_color = Color("#ffba66")
	pistol_flash.light_energy = 4.0
	pistol_flash.omni_range = 4.0
	pistol_flash.hide()
	pistol_sound = AudioStreamPlayer.new()
	pistol_sound.stream = preload("res://assets/sounds/pistol.wav")
	add_child(pistol_sound)


func _fire() -> void:
	if driving or checkpoint.in_conversation() or not pistol.visible or pistol_cooldown > 0:
		return
	pistol_cooldown = 0.32
	pistol_sound.play()
	pistol_flash.show()
	pistol.rotation.x = 0.21
	var start := camera.global_position
	var end := start - camera.global_basis.z * 45.0
	var query := PhysicsRayQueryParameters3D.create(start, end, 3, [player.get_rid()])
	var impact := get_world_3d().direct_space_state.intersect_ray(query)
	if not impact.is_empty():
		checkpoint.hit_attacker(impact.collider)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if checkpoint.is_game_lost():
			get_viewport().set_input_as_handled()
			get_tree().reload_current_scene.call_deferred()
		elif checkpoint.accepts_dialogue_click():
			checkpoint.advance_conversation()
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if checkpoint.is_game_lost():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not checkpoint.in_conversation():
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				shot_requested = true
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not driving:
		yaw -= event.relative.x * 0.0024
		pitch = clampf(pitch - event.relative.y * 0.0024, -1.42, 1.42)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_E:
				if driving or not checkpoint.interact(camera, player):
					_toggle_car()
			KEY_F:
				if not driving and not checkpoint.in_conversation():
					flashlight.visible = not flashlight.visible
			KEY_1:
				if not driving and not checkpoint.in_conversation():
					pistol.visible = not pistol.visible
			KEY_H:
				if driving and seized_vehicle == null:
					_set_headlights(not headlights_on)
			KEY_R:
				if driving and seized_vehicle == null:
					car.position = PARK
					car.rotation.y = CAR_YAW
					speed = 0.0
					car.velocity = Vector3.ZERO
					_stream_landscape(car.position)
					_update_camera(0.0)


func _active_vehicle() -> CharacterBody3D:
	return seized_vehicle if seized_vehicle != null else car


func _toggle_car() -> void:
	if not driving:
		var candidate: CharacterBody3D = checkpoint.available_impound()
		if candidate != null and player.position.distance_to(candidate.to_global(Vector3(-0.9, 0, 0))) < 3.2:
			seized_vehicle = candidate
		elif player.position.distance_to(car.position) > 3.2:
			return
		pistol.hide()
		flashlight.hide()
		driving = true
		player.collision_layer = 0
		player.collision_mask = 0
		_update_camera(0.0)
		return
	if absf(speed) > 1.8:
		return
	var vehicle := _active_vehicle()
	var probe := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = PLAYER_HEIGHT
	probe.shape = capsule
	probe.exclude = [player.get_rid()]
	for side in [-1, 1]:
		var exit_point: Vector3 = vehicle.position + vehicle.basis.x * side * 1.65
		probe.transform = Transform3D(Basis.IDENTITY, exit_point + Vector3.UP)
		if not get_world_3d().direct_space_state.intersect_shape(probe, 1).is_empty():
			continue
		player.position = exit_point + Vector3.UP * 0.05
		player.velocity = Vector3.ZERO
		player.collision_layer = 1
		player.collision_mask = 1
		driving = false
		speed = 0.0
		yaw = vehicle.rotation.y
		if seized_vehicle != null:
			seized_vehicle = null
			checkpoint.parked_impound(vehicle)
		pitch = -0.07
		_update_camera(0.0)
		return


func _axis(positive: Key, alternate_positive: Key, negative: Key, alternate_negative: Key) -> float:
	return float(Input.is_physical_key_pressed(positive) or Input.is_physical_key_pressed(alternate_positive)) - float(Input.is_physical_key_pressed(negative) or Input.is_physical_key_pressed(alternate_negative))


func _physics_process(delta: float) -> void:
	if checkpoint.is_game_lost():
		return
	var throttle := _axis(KEY_W, KEY_UP, KEY_S, KEY_DOWN)
	var steering := _axis(KEY_D, KEY_RIGHT, KEY_A, KEY_LEFT)
	if driving:
		_drive(delta, throttle, steering)
	elif checkpoint.in_conversation():
		player.velocity = Vector3.ZERO
	else:
		var direction := Vector3(steering, 0.0, -throttle).limit_length().rotated(Vector3.UP, yaw)
		var pace := 7.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 4.3
		player.velocity.x = direction.x * pace
		player.velocity.z = direction.z * pace
		player.velocity.y -= 22.0 * delta
		player.move_and_slide()
	_stream_landscape(_active_vehicle().position if driving else player.position)
	_update_camera(delta)
	pistol_cooldown = maxf(0.0, pistol_cooldown - delta)
	pistol_flash.visible = pistol_cooldown > 0.27
	pistol.rotation.x = move_toward(pistol.rotation.x, 0.0, delta * 2.0)
	if shot_requested:
		shot_requested = false
		_fire()
	checkpoint.tick(delta, camera, player, driving)


func _drive(delta: float, throttle: float, steering: float) -> void:
	var vehicle := _active_vehicle()
	var on_road := _distance_from_road(vehicle.position) < ROAD_HALF_WIDTH
	var max_speed := 23.0 if on_road else 12.0
	var target := throttle * (max_speed if throttle > 0 else 7.0)
	var acceleration := 12.0 if throttle != 0.0 else 5.0
	if Input.is_physical_key_pressed(KEY_B):
		target = 0.0
		acceleration = 28.0
	speed = move_toward(speed, target, acceleration * delta)
	vehicle.rotation.y -= steering * signf(speed) * minf(absf(speed) * 0.29, 1.65) * delta
	var forward := -vehicle.basis.z
	vehicle.velocity = forward * speed + Vector3.DOWN * 3.0
	vehicle.move_and_slide()
	for i in vehicle.get_slide_collision_count():
		if absf(vehicle.get_slide_collision(i).get_normal().dot(forward)) > 0.35:
			speed = move_toward(speed, 0.0, 35.0 * delta)
			break
	if vehicle != car:
		return
	steering_wheel.rotation.z = lerpf(steering_wheel.rotation.z, -steering * 0.92, minf(delta * 10.0, 1.0))
	for wheel in wheels:
		wheel.rotate_x(-speed * delta / 0.36)


func _update_camera(delta: float) -> void:
	if driving:
		var vehicle := _active_vehicle()
		var seat := Vector3(-0.34, 1.19, 0.60) if vehicle == car else Vector3(-0.37, 1.24, -0.42)
		camera.position = vehicle.to_global(seat)
		camera.rotation = Vector3(-0.11, vehicle.rotation.y, 0.0)
	else:
		camera.position = player.position + Vector3.UP * 1.64
		camera.rotation = Vector3(pitch, yaw, 0.0)
	var target_fov := 73.0 + absf(speed) * 0.28 if driving else 73.0
	camera.fov = lerpf(camera.fov, target_fov, minf(delta * 5.0, 1.0))
	sky_camera.rotation = camera.rotation
	sky_camera.fov = camera.fov


func _instance(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	parent.add_child(instance)
	return instance


func _box(parent: Node3D, at: Vector3, size: Vector3, key: String, solid := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := _instance(parent, mesh, materials[key])
	instance.position = at
	if solid:
		_collision_box(parent, at, size)
	return instance


func _cylinder(parent: Node3D, at: Vector3, radius: float, height: float, key: String) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 0
	var instance := _instance(parent, mesh, materials[key])
	instance.position = at
	return instance


func _collision_box(parent: Node3D, at: Vector3, size: Vector3) -> CollisionShape3D:
	var body := StaticBody3D.new()
	parent.add_child(body)
	body.position = at
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	return collider
