shader_type canvas_item;
render_mode unshaded;

uniform highp sampler2D scene_frame : filter_nearest, repeat_disable;
uniform sampler2D preceding : filter_nearest, repeat_disable;

float brightness(highp vec3 color) {
	highp ivec3 rgb = ivec3(floor(color * 255.0 + 0.5));
	return float((rgb.r * 2126 + rgb.g * 7152 + rgb.b * 722 + 20000) / 40000);
}

float unpack_score(vec2 value) {
	vec2 digits = floor(value * 15.0 + 0.5);
	return digits.x * 16.0 + digits.y;
}

void fragment() {
	ivec2 size = textureSize(scene_frame, 0);
	ivec2 at = min(ivec2(UV * vec2(size)), size - ivec2(1));
	int block = (size.y - 1 - at.y) / 32;
	vec3 original = texelFetch(scene_frame, at, 0).rgb;
	float score = brightness(original);
	float maximum = unpack_score(texelFetch(preceding, ivec2(at.x, block), 0).rg);
	// Each survivor equals or exceeds the brightest pixel below it in the column.
	for (int y = size.y - 1 - block * 32; y > at.y && maximum <= score; y--) {
		maximum = max(maximum, brightness(texelFetch(scene_frame, ivec2(at.x, y), 0).rgb));
	}
	COLOR = vec4(score >= maximum ? original : vec3(0.0), 1.0);
}
