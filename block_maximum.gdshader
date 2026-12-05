shader_type canvas_item;
render_mode unshaded;

uniform highp sampler2D scene_frame : filter_nearest, repeat_disable;

float brightness(highp vec3 color) {
	highp ivec3 rgb = ivec3(floor(color * 255.0 + 0.5));
	return float((rgb.r * 2126 + rgb.g * 7152 + rgb.b * 722 + 20000) / 40000);
}

// Spread each digit across its channel so framebuffer dithering cannot change the score.
vec2 pack_score(float value) {
	return vec2(floor(value / 16.0), mod(value, 16.0)) / 15.0;
}

void fragment() {
	ivec2 size = textureSize(scene_frame, 0);
	int blocks_per_half = (size.x + 63) / 64;
	ivec2 at = ivec2(UV * vec2(ivec2(blocks_per_half * 2, size.y)));
	bool from_right = at.x >= blocks_per_half;
	int start = (at.x % blocks_per_half) * 32;
	int half_width = (size.x + (from_right ? 0 : 1)) / 2;
	float maximum = 0.0;
	for (int i = 0; i < 32; i++) {
		if (start + i >= half_width) {
			break;
		}
		int x = from_right ? size.x - 1 - (start + i) : start + i;
		maximum = max(maximum, brightness(texelFetch(scene_frame, ivec2(x, at.y), 0).rgb));
	}
	COLOR = vec4(pack_score(maximum), 0.0, 1.0);
}
