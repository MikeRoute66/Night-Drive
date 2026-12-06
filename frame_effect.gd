extends Control

@onready var scene_view: SubViewport = $Game/Scene
@onready var overlay: ColorRect = $Effect
var blocks: SubViewport
var preceding: SubViewport


func _ready() -> void:
	blocks = _pass(preload("res://block_maximum.gdshader"), "scene_frame", scene_view.get_texture())
	preceding = _pass(preload("res://preceding_maximum.gdshader"), "blocks", blocks.get_texture())
	RenderingServer.viewport_set_parent_viewport(blocks.get_viewport_rid(), preceding.get_viewport_rid())
	var material := ShaderMaterial.new()
	material.shader = preload("res://stalin_sort.gdshader")
	material.set_shader_parameter("scene_frame", scene_view.get_texture())
	material.set_shader_parameter("preceding", preceding.get_texture())
	overlay.material = material
	scene_view.size_changed.connect(_resize_buffers)
	_resize_buffers()
	if OS.has_feature("web"):
		await _warm_web_view()
		JavaScriptBridge.eval("window.dispatchEvent(new Event('night-drive:first-frame'));")


func _warm_web_view() -> void:
	# GLES can compile new material and lighting combinations on first sight.
	# Draw the traffic and close-up once while the browser still covers the canvas.
	var world := $Game/Scene/World
	world.set_physics_process(false)
	var preview: Node3D = world.station.make_loading_preview()
	world.camera.position = Vector3(9, 1.64, 23)
	for angle in [-PI / 2.0, -PI / 2.0 - 1.0, -PI / 2.0 + 1.0, PI / 2.0, 0.0]:
		world.camera.rotation = Vector3(-0.07, angle, 0.0)
		world.sky_camera.rotation = world.camera.rotation
		await RenderingServer.frame_post_draw
	preview.hide()
	preview.queue_free()
	world._update_camera(0.0)
	world.set_physics_process(true)
	await RenderingServer.frame_post_draw


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_SPACE and event.pressed and not event.echo:
		overlay.visible = not overlay.visible
		var update_mode := SubViewport.UPDATE_ALWAYS if overlay.visible else SubViewport.UPDATE_DISABLED
		blocks.render_target_update_mode = update_mode
		preceding.render_target_update_mode = update_mode
		# Parent viewports render after their children, so all passes read the same frame.
		var destination := preceding if overlay.visible else get_viewport()
		RenderingServer.viewport_set_parent_viewport(scene_view.get_viewport_rid(), destination.get_viewport_rid())
		get_viewport().set_input_as_handled()


func _resize_buffers() -> void:
	var dimensions := Vector2i(ceili(scene_view.size.x / 32.0), scene_view.size.y)
	blocks.size = dimensions
	preceding.size = dimensions


func _pass(shader: Shader, input_name: String, input_texture: Texture2D) -> SubViewport:
	var buffer := SubViewport.new()
	buffer.disable_3d = true
	buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(buffer)
	var color := ColorRect.new()
	color.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buffer.add_child(color)
	color.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter(input_name, input_texture)
	color.material = material
	return buffer
