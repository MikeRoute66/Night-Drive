extends Node3D

const ROAD_RADIUS := 20.0
const STRAIGHT := 33.0
const ROAD_HALF_WIDTH := 3.8
const PARK := Vector3(6, 0, 25.6)
const CAR_YAW := -PI / 2.0

var rng := RandomNumberGenerator.new()
var materials: Dictionary = {}
var road: PackedVector3Array
var player: CharacterBody3D
var car: CharacterBody3D
var camera: Camera3D
var steering_wheel: Node3D
var hud: Label
var hint: Label
var driving := false
var yaw := PI
var pitch := -0.07
var speed := 0.0
var wheels: Array[Node3D] = []
var motion := Transform3D.IDENTITY


func _ready() -> void:
	rng.seed = 12763
	_make_materials()
	_make_lighting()
	_make_road()
	_make_shop()
	_make_forest()
	_make_car()
	_make_player()
	_make_hud()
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
		["red", "#ae342a"], ["light", "#fff1ca"], ["tool", "#8d332a"]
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
	sky_material.sky_top_color = Color("#65869b")
	sky_material.sky_horizon_color = Color("#d5d7c6")
	sky_material.ground_horizon_color = Color("#c6c8b6")
	sky_material.ground_bottom_color = Color("#626855")
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#dbe5db")
	environment.ambient_light_energy = 0.53
	environment.fog_enabled = true
	environment.fog_light_color = Color("#bbc6b9")
	environment.fog_density = 0.0055
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-41, -32, 0)
	sun.light_color = Color("#ffedca")
	sun.light_energy = 0.85
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 72
	add_child(sun)


func _make_road() -> void:
	_box(self, Vector3(0, -0.32, 0), Vector3(204, 0.64, 164), "grass", true)
	for i in range(45):
		road.append(Vector3(lerpf(-STRAIGHT, STRAIGHT, i / 45.0), 0.04, ROAD_RADIUS))
	for i in range(56):
		var angle := PI * i / 56.0
		road.append(Vector3(STRAIGHT + ROAD_RADIUS * sin(angle), 0.04, ROAD_RADIUS * cos(angle)))
	for i in range(45):
		road.append(Vector3(lerpf(STRAIGHT, -STRAIGHT, i / 45.0), 0.04, -ROAD_RADIUS))
	for i in range(56):
		var angle := PI * i / 56.0
		road.append(Vector3(-STRAIGHT - ROAD_RADIUS * sin(angle), 0.04, -ROAD_RADIUS * cos(angle)))
	_ribbon(0.0, 4.8, 0.014, "dirt")
	_ribbon(0.0, ROAD_HALF_WIDTH, 0.03, "asphalt")
	_ribbon(-3.45, 0.055, 0.038, "white")
	_ribbon(3.45, 0.055, 0.038, "white")
	for i in range(0, road.size() - 1, 4):
		var direction := road[i + 1] - road[i]
		var dash := _box(self, road[i] + direction * 0.55, Vector3(0.13, 0.008, direction.length() * 1.15), "paint")
		dash.rotation.y = atan2(direction.x, direction.z)
	_box(self, Vector3(1, -0.045, 31), Vector3(28, 0.14, 19), "dirt")
	_box(self, Vector3(-4, -0.025, 28.4), Vector3(13, 0.13, 10), "concrete")
	for x in [-96, 96]:
		_collision_box(self, Vector3(x, 2, 0), Vector3(1, 5, 150))
	for z in [-72, 72]:
		_collision_box(self, Vector3(0, 2, z), Vector3(194, 5, 1))


func _ribbon(offset: float, width: float, height: float, key: String) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in road.size():
		var next := (i + 1) % road.size()
		var right := _road_side(i)
		var next_right := _road_side(next)
		var a := road[i] + right * (offset - width)
		var b := road[i] + right * (offset + width)
		var c := road[next] + next_right * (offset - width)
		var d := road[next] + next_right * (offset + width)
		for vertex: Vector3 in [a, c, b, b, c, d]:
			mesh.set_normal(Vector3.UP)
			mesh.add_vertex(Vector3(vertex.x, height, vertex.z))
	_instance(self, mesh.commit(), materials[key])


func _road_side(i: int) -> Vector3:
	var direction := road[(i + 1) % road.size()] - road[posmod(i - 1, road.size())]
	return Vector3(-direction.z, 0, direction.x).normalized()


func _make_shop() -> void:
	var shop := Node3D.new()
	add_child(shop)
	shop.position = Vector3(-4, 0.04, 33)
	_box(shop, Vector3(0, -0.02, 0), Vector3(13, 0.12, 8.2), "concrete")
	_box(shop, Vector3(0, 1.65, 4), Vector3(13, 3.3, 0.23), "siding", true)
	for x in [-6.4, 6.4]:
		_box(shop, Vector3(x, 1.65, 0), Vector3(0.23, 3.3, 8), "siding", true)
	_box(shop, Vector3(-2.6, 1.65, -4), Vector3(7.8, 3.3, 0.28), "siding", true)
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
		_box(shop, Vector3(-2.6, y * 0.27, -4.151), Vector3(7.8, 0.019, 0.035), "bay")
	for x in [1.25, 5.82]:
		_box(shop, Vector3(x, 1.43, -4.18), Vector3(0.17, 2.86, 0.21), "steel")
	_box(shop, Vector3(3.53, 2.8, -4.2), Vector3(4.75, 0.2, 0.22), "steel")
	for y in [2.93, 3.03, 3.13]:
		_box(shop, Vector3(3.54, y, -4.21), Vector3(4.55, 0.035, 0.22), "trim")
	_box(shop, Vector3(-4.65, 1.64, -4.19), Vector3(2.45, 1.15, 0.18), "trim")
	_box(shop, Vector3(-4.65, 1.64, -4.3), Vector3(2.25, 0.96, 0.07), "glass")
	_box(shop, Vector3(-4.65, 1.64, -4.36), Vector3(0.055, 1.0, 0.08), "trim")
	_box(shop, Vector3(-0.6, 1.02, -4.17), Vector3(1.03, 2, 0.13), "trim")
	_box(shop, Vector3(-0.25, 1.05, -4.27), Vector3(0.11, 0.06, 0.13), "steel")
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


func _make_forest() -> void:
	var trunks: Array[Transform3D] = []
	var crowns: Array[Array] = [[], [], []]
	var stones: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	for i in range(940):
		var point := Vector3(rng.randf_range(-103, 103), 0, rng.randf_range(-82, 82))
		var road_distance := _distance_from_road(point)
		if road_distance < 5.9 or _in_lot(point, 1.8):
			continue
		var height := rng.randf_range(4.0, 10.5)
		var width := rng.randf_range(0.15, 0.30)
		trunks.append(_transform(point + Vector3.UP * height * 0.39, Vector3(width, height * 0.78, width), 0.0))
		if absf(point.x) < 95 and absf(point.z) < 71:
			_collision_box(self, point + Vector3.UP, Vector3(width * 1.6, 2.0, width * 1.6))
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
	for i in range(480):
		var point := Vector3(rng.randf_range(-84, 84), 0, rng.randf_range(-61, 61))
		if _distance_from_road(point) < 4.9 or _in_lot(point, 0.7):
			continue
		var size := rng.randf_range(0.19, 0.89)
		var spin := rng.randf_range(0, TAU)
		if i % 5 == 0:
			stones.append(_transform(point + Vector3.UP * size * 0.12, Vector3(size, size * 0.58, size * 0.78), spin))
		else:
			shrubs.append(_transform(point + Vector3.UP * size * 0.14, Vector3(size, size * 0.64, size), spin))
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.54
	trunk.bottom_radius = 1.0
	trunk.height = 1
	trunk.radial_segments = 7
	trunk.rings = 0
	_batch(trunk, "bark", trunks)
	var needles := _pine_mesh()
	for i in range(3):
		_batch(needles, ["needle_dark", "needle_mid", "needle_light"][i], crowns[i])
	var rock := SphereMesh.new()
	rock.radius = 1
	rock.height = 2
	rock.radial_segments = 7
	rock.rings = 3
	_batch(rock, "stone", stones)
	_batch(needles, "undergrowth", shrubs)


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


func _batch(mesh: Mesh, key: String, transforms: Array) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i, transforms[i])
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = multi
	batch.material_override = materials[key]
	add_child(batch)


func _distance_from_road(point: Vector3) -> float:
	var center := Vector2(clampf(point.x, -STRAIGHT, STRAIGHT), 0)
	return absf(Vector2(point.x, point.z).distance_to(center) - ROAD_RADIUS)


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
	_shell("body", [
		[-2.19, 0.69, 0.39, 0.57], [-1.98, 0.89, 0.32, 0.67],
		[-1.36, 0.99, 0.30, 0.75], [-0.49, 0.91, 0.30, 0.83],
		[0.64, 0.91, 0.30, 0.85], [1.34, 1.00, 0.30, 0.84],
		[1.94, 0.92, 0.33, 0.80], [2.13, 0.78, 0.39, 0.74]
	], 0.11)
	_box(car, Vector3(0, 0.37, -2.05), Vector3(1.52, 0.09, 0.27), "trim")
	_box(car, Vector3(0, 0.49, -2.16), Vector3(0.90, 0.14, 0.07), "trim")
	_box(car, Vector3(0, 0.42, 2.06), Vector3(1.46, 0.13, 0.19), "trim")
	_box(car, Vector3(0, 0.88, 1.94), Vector3(1.49, 0.075, 0.19), "body")
	for side in [-1.0, 1.0]:
		var headlight := _box(car, Vector3(side * 0.64, 0.624, -2.04), Vector3(0.34, 0.046, 0.27), "light")
		headlight.rotation.y = side * 0.28
		headlight.rotation.x = 0.17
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
	_shell("body", [[0.06, 0.62, 1.32, 1.37], [0.78, 0.60, 1.29, 1.35]], 0.025)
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


func _shell(key: String, sections: Array, bevel: float) -> void:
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
	_instance(car, surface.commit(), materials[key])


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
	capsule.height = 1.75
	var collider := CollisionShape3D.new()
	collider.shape = capsule
	player.add_child(collider)
	collider.position.y = capsule.height / 2.0
	camera = Camera3D.new()
	camera.fov = 73
	camera.far = 182
	add_child(camera)
	camera.make_current()


func _make_hud() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var title := Label.new()
	title.text = "PINE JUNCTION"
	title.position = Vector2(25, 19)
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color("#f2dcae")
	ui.add_child(title)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left = 23
	panel.offset_bottom = -22
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#141c17de")
	style.content_margin_left = 15
	style.content_margin_right = 15
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	style.border_width_left = 2
	style.border_color = Color("#eab874")
	panel.add_theme_stylebox_override("panel", style)
	ui.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	hint = Label.new()
	hint.modulate = Color("#f2dcae")
	stack.add_child(hint)
	hud = Label.new()
	hud.add_theme_font_size_override("font_size", 15)
	stack.add_child(hud)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not driving:
		yaw -= event.relative.x * 0.0024
		pitch = clampf(pitch - event.relative.y * 0.0024, -1.42, 1.42)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_E:
				_toggle_car()
			KEY_R:
				if driving:
					car.position = PARK
					car.rotation.y = CAR_YAW
					speed = 0.0
					car.velocity = Vector3.ZERO
					_update_camera(0.0)


func _toggle_car() -> void:
	if not driving:
		if player.position.distance_to(car.position) > 3.2:
			return
		driving = true
		player.collision_layer = 0
		player.collision_mask = 0
		_update_camera(0.0)
		return
	if absf(speed) > 1.8:
		return
	var probe := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.75
	probe.shape = capsule
	probe.exclude = [player.get_rid()]
	for side in [-1, 1]:
		var exit_point: Vector3 = car.position + car.basis.x * side * 1.65
		probe.transform = Transform3D(Basis.IDENTITY, exit_point + Vector3.UP)
		if not get_world_3d().direct_space_state.intersect_shape(probe, 1).is_empty():
			continue
		player.position = exit_point + Vector3.UP * 0.05
		player.velocity = Vector3.ZERO
		player.collision_layer = 1
		player.collision_mask = 1
		driving = false
		speed = 0.0
		yaw = car.rotation.y
		pitch = -0.07
		_update_camera(0.0)
		return


func _axis(positive: Key, alternate_positive: Key, negative: Key, alternate_negative: Key) -> float:
	return float(Input.is_physical_key_pressed(positive) or Input.is_physical_key_pressed(alternate_positive)) - float(Input.is_physical_key_pressed(negative) or Input.is_physical_key_pressed(alternate_negative))


func _physics_process(delta: float) -> void:
	var throttle := _axis(KEY_W, KEY_UP, KEY_S, KEY_DOWN)
	var steering := _axis(KEY_D, KEY_RIGHT, KEY_A, KEY_LEFT)
	if driving:
		_drive(delta, throttle, steering)
	else:
		var direction := Vector3(steering, 0.0, -throttle).limit_length().rotated(Vector3.UP, yaw)
		var pace := 7.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 4.3
		player.velocity.x = direction.x * pace
		player.velocity.z = direction.z * pace
		player.velocity.y -= 22.0 * delta
		player.move_and_slide()
	_update_camera(delta)
	_update_hud()


func _drive(delta: float, throttle: float, steering: float) -> void:
	var on_road := _distance_from_road(car.position) < ROAD_HALF_WIDTH
	var max_speed := 23.0 if on_road else 12.0
	var target := throttle * (max_speed if throttle > 0 else 7.0)
	var acceleration := 12.0 if throttle != 0.0 else 5.0
	if Input.is_physical_key_pressed(KEY_B):
		target = 0.0
		acceleration = 28.0
	speed = move_toward(speed, target, acceleration * delta)
	car.rotation.y -= steering * signf(speed) * minf(absf(speed) * 0.29, 1.65) * delta
	var forward := -car.basis.z
	car.velocity = forward * speed + Vector3.DOWN * 3.0
	car.move_and_slide()
	for i in car.get_slide_collision_count():
		if absf(car.get_slide_collision(i).get_normal().dot(forward)) > 0.35:
			speed = move_toward(speed, 0.0, 35.0 * delta)
			break
	steering_wheel.rotation.z = lerpf(steering_wheel.rotation.z, -steering * 0.92, minf(delta * 10.0, 1.0))
	for wheel in wheels:
		wheel.rotate_x(-speed * delta / 0.36)


func _update_camera(delta: float) -> void:
	if driving:
		camera.position = car.to_global(Vector3(-0.34, 1.19, 0.60))
		camera.rotation = Vector3(-0.11, car.rotation.y, 0.0)
	else:
		camera.position = player.position + Vector3.UP * 1.64
		camera.rotation = Vector3(pitch, yaw, 0.0)
	var target_fov := 73.0 + absf(speed) * 0.28 if driving else 73.0
	camera.fov = lerpf(camera.fov, target_fov, minf(delta * 5.0, 1.0))


func _update_hud() -> void:
	if driving:
		hint.text = "%02d km/h    /    %s" % [roundi(absf(speed) * 3.6), "PAVED ROAD" if _distance_from_road(car.position) < ROAD_HALF_WIDTH else "OFF ROAD"]
		hud.text = "WASD / Arrows  Drive     B  Brake     E  Exit at low speed     R  Reset     Space  Sort pixels"
	else:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			hint.text = "Click the scene to look around"
		elif player.position.distance_to(car.position) <= 3.2:
			hint.text = "E  Get in the coupe"
		else:
			hint.text = "On foot"
		hud.text = "WASD / Arrows  Walk     Mouse  Look     Shift  Run     Esc  Release mouse     Space  Sort pixels"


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


func _collision_box(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	parent.add_child(body)
	body.position = at
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
