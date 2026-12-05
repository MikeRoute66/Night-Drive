shader_type canvas_item;
render_mode unshaded;

#include "res://spiral.gdshaderinc"

uniform highp sampler2D scene_frame : filter_nearest, repeat_disable;
uniform int input_count;
uniform vec2 buffer_size;

void fragment() {
	ivec2 at = ivec2(UV * buffer_size);
	highp int start = (at.y * BUFFER_WIDTH + at.x) * BLOCK_SIZE;
	ivec2 size = textureSize(scene_frame, 0);
	float maximum = 0.0;
	for (int i = 0; i < BLOCK_SIZE && start + i < input_count; i++) {
		maximum = max(maximum, sample_score(scene_frame, size, start + i));
	}
	COLOR = pack_score(maximum);
}
