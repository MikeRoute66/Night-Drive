shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

void fragment() {
	float widening = mix(0.18, 0.58, UV.y);
	float across = 1.0 - smoothstep(widening * 0.30, widening, abs(UV.x - 0.5));
	float falloff = (1.0 - smoothstep(0.14, 1.0, UV.y)) * smoothstep(0.0, 0.10, UV.y);
	ALBEDO = vec3(0.92, 0.73, 0.49);
	ALPHA = across * falloff * 0.20;
}
