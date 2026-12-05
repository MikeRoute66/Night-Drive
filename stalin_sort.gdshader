shader_type canvas_item;
render_mode unshaded;

#include "res://spiral.gdshaderinc"

uniform highp sampler2D scene_frame : filter_nearest, repeat_disable;
uniform sampler2D maxima_32 : filter_nearest, repeat_disable;
uniform sampler2D maxima_1024 : filter_nearest, repeat_disable;
uniform sampler2D maxima_32768 : filter_nearest, repeat_disable;
uniform sampler2D maxima_1048576 : filter_nearest, repeat_disable;

float earlier_max(sampler2D buffer, highp int first, highp int stop, float threshold) {
	float maximum = 0.0;
	for (highp int i = first; i < stop && maximum <= threshold; i++) {
		maximum = max(maximum, read_score(buffer, i));
	}
	return maximum;
}

void fragment() {
	ivec2 size = textureSize(scene_frame, 0);
	ivec2 at = min(ivec2(UV * vec2(size)), size - ivec2(1));
	ivec2 from_center = at - (size - 1) / 2;
	highp int rank = spiral_rank(from_center);
	vec3 original = texelFetch(scene_frame, at, 0).rgb;
	float score = brightness(original);
	// Accept larger brightness drops near the crosshair so the focal area stays legible.
	float focus_radius = 0.42 * float(min(size.x, size.y));
	float allowance = floor(64.0 * clamp(1.0 - length(vec2(from_center)) / focus_radius, 0.0, 1.0));
	float threshold = score + allowance;
	highp int group_4 = rank / 1048576;
	highp int group_3 = rank / 32768;
	highp int group_2 = rank / 1024;
	highp int group_1 = rank / 32;

	// Each level checks the preceding groups covered by neither the larger groups nor the pixel loop.
	float maximum = earlier_max(maxima_1048576, 0, group_4, threshold);
	if (maximum <= threshold) {
		maximum = max(maximum, earlier_max(maxima_32768, group_4 * BLOCK_SIZE, group_3, threshold));
	}
	if (maximum <= threshold) {
		maximum = max(maximum, earlier_max(maxima_1024, group_3 * BLOCK_SIZE, group_2, threshold));
	}
	if (maximum <= threshold) {
		maximum = max(maximum, earlier_max(maxima_32, group_2 * BLOCK_SIZE, group_1, threshold));
	}
	for (highp int i = group_1 * BLOCK_SIZE; i < rank && maximum <= threshold; i++) {
		maximum = max(maximum, sample_score(scene_frame, size, i));
	}
	COLOR = vec4(threshold >= maximum ? original : vec3(0.0), 1.0);
}
