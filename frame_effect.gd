extends Control

const BLOCK_SIZE := 32
const BUFFER_WIDTH := 1024
const BUFFER_LEVELS := 4

@onready var scene_view: SubViewport = $Game/Scene
@onready var overlay: ColorRect = $Effect
var buffers: Array[SubViewport] = []
var buffer_materials: Array[ShaderMaterial] = []


func _ready() -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://stalin_sort.gdshader")
	material.set_shader_parameter("scene_frame", scene_view.get_texture())
	overlay.material = material

	var source := scene_view
	var span := 1
	for level in BUFFER_LEVELS:
		var shader := preload("res://block_maximum.gdshader") if level == 0 else preload("res://preceding_maximum.gdshader")
		var input_name := "scene_frame" if level == 0 else "blocks"
		var target := _pass(shader, input_name, source.get_texture())
		if level > 0:
			RenderingServer.viewport_set_parent_viewport(source.get_viewport_rid(), target.get_viewport_rid())
		span *= BLOCK_SIZE
		material.set_shader_parameter("maxima_%d" % span, target.get_texture())
		source = target

	scene_view.size_changed.connect(_resize_buffers)
	_resize_buffers()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_SPACE and event.pressed and not event.echo:
		overlay.visible = not overlay.visible
		var update_mode := SubViewport.UPDATE_ALWAYS if overlay.visible else SubViewport.UPDATE_DISABLED
		for buffer in buffers:
			buffer.render_target_update_mode = update_mode
		# Parent viewports render after their children, so all passes read the same frame.
		var destination := buffers[0] if overlay.visible else get_viewport()
		RenderingServer.viewport_set_parent_viewport(scene_view.get_viewport_rid(), destination.get_viewport_rid())
		get_viewport().set_input_as_handled()


func _resize_buffers() -> void:
	var radius := maxi(scene_view.size.x, scene_view.size.y) / 2
	var diameter := radius * 2 + 1
	var count := diameter * diameter
	for i in buffers.size():
		buffer_materials[i].set_shader_parameter("input_count", count)
		count = ceili(count / float(BLOCK_SIZE))
		var dimensions := Vector2i(BUFFER_WIDTH, maxi(2, ceili(count / float(BUFFER_WIDTH))))
		buffers[i].size = dimensions
		buffer_materials[i].set_shader_parameter("buffer_size", Vector2(dimensions))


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
	buffers.append(buffer)
	buffer_materials.append(material)
	return buffer
