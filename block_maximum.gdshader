shader_type canvas_item;
render_mode unshaded;

uniform highp sampler2D scene_frame : filter_nearest, repeat_disable;

float brightness(highp vec3 color) {
	highp ivec3 rgb = ivec3(floor(color * 255.0 + 0.5));
	return float((rgb.r * 2126 + rgb.g * 7152 + rgb.b * 722 + 5000) / 10000);
}

// Spread each digit across its channel so framebuffer dithering cannot change the score.
vec2 pack_score(float value) {
	return vec2(floor(value / 16.0), mod(value, 16.0)) / 15.0;
}

void fragment() {
	ivec2 size = textureSize(scene_frame, 0);
	ivec2 at = ivec2(UV * vec2(ivec2((size.x + 31) / 32, size.y)));
	int start = at.x * 32;
	float maximum = 0.0;
	for (int i = 0; i < 32; i++) {
		if (start + i >= size.x) {
			break;
		}
		vec4 pixel = texelFetch(scene_frame, ivec2(start + i, at.y), 0);
		if (pixel.a >= 0.5) {
			maximum = max(maximum, brightness(pixel.rgb));
		}
	}
	COLOR = vec4(pack_score(maximum), 0.0, 1.0);
}
