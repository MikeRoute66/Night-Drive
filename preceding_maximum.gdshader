shader_type canvas_item;
render_mode unshaded;

uniform sampler2D blocks : filter_nearest, repeat_disable;

float unpack_score(vec2 value) {
	vec2 digits = floor(value * 15.0 + 0.5);
	return digits.x * 16.0 + digits.y;
}

vec2 pack_score(float value) {
	return vec2(floor(value / 16.0), mod(value, 16.0)) / 15.0;
}

void fragment() {
	ivec2 size = textureSize(blocks, 0);
	ivec2 at = ivec2(UV * vec2(size));
	int half_start = at.x < size.x / 2 ? 0 : size.x / 2;
	float maximum = 0.0;
	for (int i = half_start; i < at.x; i++) {
		maximum = max(maximum, unpack_score(texelFetch(blocks, ivec2(i, at.y), 0).rg));
	}
	COLOR = vec4(pack_score(maximum), 0.0, 1.0);
}
