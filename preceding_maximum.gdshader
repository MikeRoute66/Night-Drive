shader_type canvas_item;
render_mode unshaded;

#include "res://spiral.gdshaderinc"

uniform sampler2D blocks : filter_nearest, repeat_disable;
uniform int input_count;
uniform vec2 buffer_size;

void fragment() {
	ivec2 at = ivec2(UV * buffer_size);
	highp int start = (at.y * BUFFER_WIDTH + at.x) * BLOCK_SIZE;
	float maximum = 0.0;
	for (int i = 0; i < BLOCK_SIZE && start + i < input_count; i++) {
		maximum = max(maximum, read_score(blocks, start + i));
	}
	COLOR = pack_score(maximum);
}
