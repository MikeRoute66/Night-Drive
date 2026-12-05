shader_type canvas_item;
render_mode unshaded;

uniform highp sampler2D scene_frame : filter_nearest, repeat_disable;
uniform sampler2D preceding : filter_nearest, repeat_disable;

float brightness(highp vec3 color) {
	highp ivec3 rgb = ivec3(floor(color * 255.0 + 0.5));
	return float((rgb.r * 2126 + rgb.g * 7152 + rgb.b * 722 + 5000) / 10000);
}

float unpack_score(vec2 value) {
	vec2 digits = floor(value * 15.0 + 0.5);
	return digits.x * 16.0 + digits.y;
}

void fragment() {
	ivec2 size = textureSize(scene_frame, 0);
	ivec2 at = min(ivec2(UV * vec2(size)), size - ivec2(1));
	int block = at.x / 32;
	vec4 original = texelFetch(scene_frame, at, 0);
	if (original.a < 0.5) {
		discard;
	}
	float score = brightness(original.rgb);
	float maximum = unpack_score(texelFetch(preceding, ivec2(block, at.y), 0).rg);
	// Each survivor equals or exceeds the brightest earlier pixel on its row.
	for (int x = block * 32; x < at.x && maximum <= score; x++) {
		vec4 pixel = texelFetch(scene_frame, ivec2(x, at.y), 0);
		if (pixel.a >= 0.5) {
			maximum = max(maximum, brightness(pixel.rgb));
		}
	}
	// Overlay only rejected pixels; the scene underneath supplies the original color.
	if (score >= maximum) {
		discard;
	}
	COLOR = vec4(0.0, 0.0, 0.0, 1.0);
}
